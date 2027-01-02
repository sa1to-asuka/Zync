import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'sequence_compositor.dart';

enum PhotoStackMode { focus, exposure, stars, pixels, trails }

typedef PhotoStackInput = ({List<String> paths, PhotoStackMode mode});

class PhotoStackResult {
  const PhotoStackResult(
    this.bytes,
    this.width,
    this.height,
    this.registration,
  );
  int get used => registration.length;
  final List<({int index, double x, double y})> registration;
  final Uint8List bytes;
  final int width;
  final int height;

  (int, int) estimateFullSize(int width, int height) {
    final xs = registration.map((sample) => (sample.x * width).round());
    final ys = registration.map((sample) => (sample.y * height).round());
    return (
      width + xs.reduce(math.min) - xs.reduce(math.max),
      height + ys.reduce(math.min) - ys.reduce(math.max),
    );
  }
}

void runStackPreview((SendPort, PhotoStackInput) request) {
  final (port, input) = request;
  final result = stackSequencePhotos(input, onProgress: port.send);
  Isolate.exit(port, (result,));
}

/// Aligns bounded-size previews and crops their shared valid rectangle.
/// Registration uses zero-mean correlation rather than absolute brightness.
PhotoStackResult? stackSequencePhotos(
  PhotoStackInput input, {
  void Function(double)? onProgress,
}) {
  final streaming =
      input.mode == PhotoStackMode.stars ||
      input.mode == PhotoStackMode.pixels ||
      input.mode == PhotoStackMode.trails;
  final trails = input.mode == PhotoStackMode.trails;
  final linear = List.generate(256, (v) => math.pow(v / 255, 2.2).toDouble());
  Float32List? sums;
  final frames = <img.Image>[];
  final offsets = <({int x, int y})>[];
  final indices = <int>[];
  img.Image? reference;
  var left = 0;
  var top = 0;
  var right = 0;
  var bottom = 0;
  void accumulate(Float32List buffer, int offset, int channel) {
    final value = linear[channel];
    buffer[offset] = trails
        ? math.max(buffer[offset], value)
        : buffer[offset] + value;
  }

  for (final (index, path) in input.paths.indexed) {
    onProgress?.call(index / input.paths.length);
    img.Image? decoded;
    try {
      decoded = img.decodeImage(File(path).readAsBytesSync());
    } on Exception {
      continue;
    }
    if (decoded == null) continue;
    final frame = img.bakeOrientation(decoded);
    reference ??= frame;
    if (reference.width != frame.width || reference.height != frame.height) {
      continue;
    }
    final offset = indices.isEmpty || trails
        ? (x: 0, y: 0)
        : _register(reference, frame);
    if (offset == null) continue;
    if (indices.isEmpty) {
      right = frame.width;
      bottom = frame.height;
    }
    left = math.max(left, -offset.x);
    top = math.max(top, -offset.y);
    right = math.min(right, frame.width - offset.x);
    bottom = math.min(bottom, frame.height - offset.y);
    indices.add(index);
    offsets.add(offset);
    if (!streaming) {
      frames.add(frame);
      continue;
    }
    final buffer = sums ??= Float32List(frame.width * frame.height * 3);
    final sample = frame.getPixel(0, 0);
    for (var y = top; y < bottom; y++) {
      var at = (y * frame.width + left) * 3;
      for (var x = left; x < right; x++) {
        frame.getPixel(x + offset.x, y + offset.y, sample);
        accumulate(buffer, at, sample.r.toInt());
        accumulate(buffer, at + 1, sample.g.toInt());
        accumulate(buffer, at + 2, sample.b.toInt());
        at += 3;
      }
    }
  }
  if (indices.length < 2 || right <= left || bottom <= top) return null;
  final width = right - left;
  final height = bottom - top;
  final img.Image output;
  if (streaming) {
    final buffer = sums!;
    final count = trails ? 1 : indices.length;
    int encode(int index) =>
        (math.pow(buffer[index] / count, 1 / 2.2) * 255).round();
    output = img.Image(width: width, height: height, numChannels: 3);
    for (var y = 0; y < height; y++) {
      var at = ((top + y) * reference!.width + left) * 3;
      for (var x = 0; x < width; x++, at += 3) {
        output.setPixelRgb(x, y, encode(at), encode(at + 1), encode(at + 2));
      }
    }
  } else {
    final aligned = [
      for (var i = 0; i < frames.length; i++)
        img.copyCrop(
          frames[i],
          x: left + offsets[i].x,
          y: top + offsets[i].y,
          width: width,
          height: height,
        ),
    ];
    output = input.mode == PhotoStackMode.focus
        ? SequenceCompositor.fuseFocusStack(aligned)
        : SequenceCompositor.fuseExposures(aligned);
  }
  final result = PhotoStackResult(
    img.encodeJpg(output, quality: 96),
    width,
    height,
    [
      for (final (i, offset) in offsets.indexed)
        (
          index: indices[i],
          x: offset.x / reference!.width,
          y: offset.y / reference.height,
        ),
    ],
  );
  onProgress?.call(1);
  return result;
}

({int x, int y})? _register(img.Image reference, img.Image frame) {
  final longest = math.max(reference.width, reference.height);
  final scale = math.max(1, (longest / 160).round());
  final a = img.copyResize(
    reference,
    width: reference.width ~/ scale,
    interpolation: img.Interpolation.average,
  );
  final b = img.copyResize(
    frame,
    width: a.width,
    interpolation: img.Interpolation.average,
  );
  var best = -.01;
  var bx = 0;
  var by = 0;
  final limit = math.min(10, math.min(a.width, a.height) ~/ 6);
  for (var y = -limit; y <= limit; y++) {
    for (var x = -limit; x <= limit; x++) {
      final score = _correlation(a, b, x, y, limit, 2);
      if (score > best) {
        best = score;
        bx = x;
        by = y;
      }
    }
  }
  if (best < .65 || bx.abs() == limit || by.abs() == limit) return null;
  var dx = bx * scale;
  var dy = by * scale;
  best = -1;
  for (var y = by * scale - scale; y <= by * scale + scale; y++) {
    for (var x = bx * scale - scale; x <= bx * scale + scale; x++) {
      final score = _correlation(
        reference,
        frame,
        x,
        y,
        (limit + 1) * scale,
        6,
      );
      if (score > best) {
        best = score;
        dx = x;
        dy = y;
      }
    }
  }
  return best < .6 ? null : (x: dx, y: dy);
}

double _correlation(
  img.Image a,
  img.Image b,
  int dx,
  int dy,
  int margin,
  int stride,
) {
  var sa = 0.0;
  var sb = 0.0;
  var aa = 0.0;
  var bb = 0.0;
  var ab = 0.0;
  var count = 0;
  for (var y = margin; y < a.height - margin; y += stride) {
    for (var x = margin; x < a.width - margin; x += stride) {
      final av = a.getPixel(x, y).luminance;
      final bv = b.getPixel(x + dx, y + dy).luminance;
      sa += av;
      sb += bv;
      aa += av * av;
      bb += bv * bv;
      ab += av * bv;
      count++;
    }
  }
  if (count == 0) return -1;
  final variance = (aa - sa * sa / count) * (bb - sb * sb / count);
  return variance <= 0 ? -1 : (ab - sa * sb / count) / math.sqrt(variance);
}
