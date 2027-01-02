#include <jni.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

namespace {

inline float clamp01(float v) { return v < 0.0f ? 0.0f : (v > 1.0f ? 1.0f : v); }
inline int clampi(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline uint8_t toU8(float v) {
    int iv = static_cast<int>(v + 0.5f);
    return static_cast<uint8_t>(clampi(iv, 0, 255));
}

// Fast deterministic LCG PRNG (zero allocation / lock-free).
struct FastRng {
    uint32_t s;
    explicit FastRng(uint32_t seed = 0x9E3779B9u) : s(seed ? seed : 1u) {}
    inline uint32_t nextU32() {
        s = s * 1664525u + 1013904223u;
        return s;
    }
    inline int nextInt(int bound) {
        return bound <= 1 ? 0 : static_cast<int>(nextU32() % static_cast<uint32_t>(bound));
    }
};

// Fast 2D point-in-polygon ray casting on normalized coordinates.
bool pointInPolygon(float px, float py, const float* pts, int count) {
    if (count < 3) return false;
    bool inside = false;
    for (int i = 0, j = count - 1; i < count; j = i++) {
        float xi = pts[i * 2], yi = pts[i * 2 + 1];
        float xj = pts[j * 2], yj = pts[j * 2 + 1];
        bool intersect = ((yi > py) != (yj > py)) &&
                         (px < (xj - xi) * (py - yi) / ((yj - yi) + 1e-6f) + xi);
        if (intersect) inside = !inside;
    }
    return inside;
}

float distToPolygonBoundary(float px, float py, const float* pts, int count, int w, int h) {
    float minD2 = 1e12f;
    for (int i = 0, j = count - 1; i < count; j = i++) {
        float ax = pts[j * 2] * w, ay = pts[j * 2 + 1] * h;
        float bx = pts[i * 2] * w, by = pts[i * 2 + 1] * h;
        float vx = bx - ax, vy = by - ay;
        float wx = px * w - ax, wy = py * h - ay;
        float len2 = vx * vx + vy * vy + 1e-6f;
        float t = clamp01((wx * vx + wy * vy) / len2);
        float dx = px * w - (ax + t * vx);
        float dy = py * h - (ay + t * vy);
        float d2 = dx * dx + dy * dy;
        if (d2 < minD2) minD2 = d2;
    }
    return std::sqrt(minD2);
}

// Fast O(W*H) separable box blur on 3-channel float buffer (RGB interleaved, length w*h*3).
void boxBlur3f(const float* src, float* dst, int w, int h, int radius, std::vector<float>& tmp) {
    if (radius <= 0) {
        std::memcpy(dst, src, static_cast<size_t>(w) * h * 3 * sizeof(float));
        return;
    }
    tmp.resize(static_cast<size_t>(w) * h * 3);
    float inv = 1.0f / static_cast<float>(2 * radius + 1);

    for (int y = 0; y < h; ++y) {
        const float* row = src + static_cast<size_t>(y) * w * 3;
        float* out = tmp.data() + static_cast<size_t>(y) * w * 3;
        float sr = row[0] * (radius + 1);
        float sg = row[1] * (radius + 1);
        float sb = row[2] * (radius + 1);
        for (int k = 1; k <= radius; ++k) {
            int ix = clampi(k, 0, w - 1) * 3;
            sr += row[ix];
            sg += row[ix + 1];
            sb += row[ix + 2];
        }
        for (int x = 0; x < w; ++x) {
            int o = x * 3;
            out[o] = sr * inv;
            out[o + 1] = sg * inv;
            out[o + 2] = sb * inv;
            int addX = clampi(x + radius + 1, 0, w - 1) * 3;
            int remX = clampi(x - radius, 0, w - 1) * 3;
            sr += row[addX] - row[remX];
            sg += row[addX + 1] - row[remX + 1];
            sb += row[addX + 2] - row[remX + 2];
        }
    }

    for (int x = 0; x < w; ++x) {
        float sr = tmp[x * 3] * (radius + 1);
        float sg = tmp[x * 3 + 1] * (radius + 1);
        float sb = tmp[x * 3 + 2] * (radius + 1);
        for (int k = 1; k <= radius; ++k) {
            int iy = (clampi(k, 0, h - 1) * w + x) * 3;
            sr += tmp[iy];
            sg += tmp[iy + 1];
            sb += tmp[iy + 2];
        }
        for (int y = 0; y < h; ++y) {
            int o = (y * w + x) * 3;
            dst[o] = sr * inv;
            dst[o + 1] = sg * inv;
            dst[o + 2] = sb * inv;
            int addY = (clampi(y + radius + 1, 0, h - 1) * w + x) * 3;
            int remY = (clampi(y - radius, 0, h - 1) * w + x) * 3;
            sr += tmp[addY] - tmp[remY];
            sg += tmp[addY + 1] - tmp[remY + 1];
            sb += tmp[addY + 2] - tmp[remY + 2];
        }
    }
}

void edgeAwareLowFreq(
    const float* linRgb,
    float* lowRgb,
    int w,
    int h,
    int radius,
    float rangeSigma,
    std::vector<float>& tmp1,
    std::vector<float>& tmp2
) {
    tmp2.resize(static_cast<size_t>(w) * h * 3);
    boxBlur3f(linRgb, tmp2.data(), w, h, radius, tmp1);
    boxBlur3f(tmp2.data(), lowRgb, w, h, std::max(1, radius / 2), tmp1);

    const size_t n = static_cast<size_t>(w) * h;
    const float invSigma2 = 1.0f / (rangeSigma * rangeSigma + 1e-6f);
    for (size_t i = 0; i < n; ++i) {
        size_t o = i * 3;
        float dr = linRgb[o] - lowRgb[o];
        float dg = linRgb[o + 1] - lowRgb[o + 1];
        float db = linRgb[o + 2] - lowRgb[o + 2];
        float diff2 = 0.299f * dr * dr + 0.587f * dg * dg + 0.114f * db * db;
        float preserve = 1.0f - std::exp(-diff2 * invSigma2 * 2.5f);
        lowRgb[o] = lowRgb[o] * (1.0f - preserve) + linRgb[o] * preserve;
        lowRgb[o + 1] = lowRgb[o + 1] * (1.0f - preserve) + linRgb[o + 1] * preserve;
        lowRgb[o + 2] = lowRgb[o + 2] * (1.0f - preserve) + linRgb[o + 2] * preserve;
    }
}

inline void rgbToYCbCr(float r, float g, float b, float& y, float& cb, float& cr) {
    y = 0.299f * r + 0.587f * g + 0.114f * b;
    cb = 128.0f - 0.168736f * r - 0.331264f * g + 0.5f * b;
    cr = 128.0f + 0.5f * r - 0.418688f * g - 0.081312f * b;
}

struct PolyView {
    const float* pts;
    int count;
    float minX, minY, maxX, maxY;
};

std::vector<PolyView> parsePolys(const float* buf, int len) {
    std::vector<PolyView> out;
    if (!buf || len < 1) return out;
    int polyCount = static_cast<int>(buf[0] + 0.5f);
    int idx = 1;
    for (int p = 0; p < polyCount && idx < len; ++p) {
        int cnt = static_cast<int>(buf[idx++] + 0.5f);
        if (cnt <= 0 || idx + cnt * 2 > len) break;
        PolyView pv{};
        pv.pts = buf + idx;
        pv.count = cnt;
        pv.minX = 1.0f; pv.minY = 1.0f;
        pv.maxX = 0.0f; pv.maxY = 0.0f;
        for (int k = 0; k < cnt; ++k) {
            float x = pv.pts[k * 2];
            float y = pv.pts[k * 2 + 1];
            pv.minX = std::min(pv.minX, x);
            pv.minY = std::min(pv.minY, y);
            pv.maxX = std::max(pv.maxX, x);
            pv.maxY = std::max(pv.maxY, y);
        }
        out.push_back(pv);
        idx += cnt * 2;
    }
    return out;
}


struct SkinStrengths {
    float smooth, lift, rosy, shine, denoise;
    float blemish = 0;
};

struct SkinMaskPixel {
    float weight = 0;
    int face = -1;
    float maximum = 0;
};

float smoothStep(float t) {
    t = clamp01(t);
    return t * t * (3.0f - 2.0f * t);
}

float lightness(float r, float g, float b) {
    return 0.299f * r + 0.587f * g + 0.114f * b;
}

bool isNearPolygon(float x, float y, const PolyView& poly, float marginX, float marginY) {
    return x >= poly.minX - marginX && x <= poly.maxX + marginX &&
        y >= poly.minY - marginY && y <= poly.maxY + marginY;
}

// The mask is rasterized at a bounded size. Inward feathering keeps its
// discretization error away from the actual silhouette and protected features.
std::vector<SkinMaskPixel> buildSkinMask(
    int w, int h, const std::vector<PolyView>& faces, const std::vector<PolyView>& protect
) {
    std::vector<SkinMaskPixel> mask(static_cast<size_t>(w) * h);
    for (size_t i = 0; i < faces.size(); ++i) {
        const auto& face = faces[i];
        const float diameter = std::min((face.maxX - face.minX) * w, (face.maxY - face.minY) * h);
        if (diameter < 8 || face.count < 12) continue;
        const float edge = std::max(2.0f, diameter * 0.045f);
        const int x0 = clampi(static_cast<int>(face.minX * w), 0, w - 1);
        const int x1 = clampi(static_cast<int>(std::ceil(face.maxX * w)), 0, w - 1);
        const int y0 = clampi(static_cast<int>(face.minY * h), 0, h - 1);
        const int y1 = clampi(static_cast<int>(std::ceil(face.maxY * h)), 0, h - 1);
        for (int y = y0; y <= y1; ++y) {
            const float ny = (y + .5f) / h;
            for (int x = x0; x <= x1; ++x) {
                const float nx = (x + .5f) / w;
                if (!pointInPolygon(nx, ny, face.pts, face.count)) continue;
                const float inward = distToPolygonBoundary(nx, ny, face.pts, face.count, w, h) - 1;
                float weight = smoothStep(inward / edge);
                float maximum = smoothStep(inward / (edge * .42f));
                if (weight == 0) continue;
                for (const auto& poly : protect) {
                    if (!isNearPolygon(nx, ny, poly, (edge + 1) / w, (edge + 1) / h)) continue;
                    if (pointInPolygon(nx, ny, poly.pts, poly.count)) {
                        weight = 0;
                        maximum = 0;
                        break;
                    }
                    const float distance = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    const float allowed = smoothStep((distance - edge * .55f - 1) / edge);
                    weight = std::min(weight, allowed);
                    maximum = std::min(maximum, allowed);
                }
                auto& pixel = mask[static_cast<size_t>(y) * w + x];
                if (weight > pixel.weight) pixel = {weight, static_cast<int>(i), maximum};
            }
        }
    }
    return mask;
}

// Strokes are applied in drawing order to the same normalized selection used
// for export. Painting skin can strengthen the feathered selection within
// the reliable face contour, while staying out of its protected features.
void correctSkinMask(
    std::vector<SkinMaskPixel>& mask, int w, int h, const std::vector<float>& strokes
) {
    if (strokes.empty()) return;
    const auto baseline = mask;
    std::vector<float> coverage;
    size_t index = 0;
    while (index + 3 <= strokes.size()) {
        const bool restore = strokes[index++] > .5f;
        const float radius = std::max(1.0f, strokes[index++] * std::min(w, h));
        const int count = static_cast<int>(strokes[index++]);
        if (count < 1 || count > 512 || index + count * 2 > strokes.size()) break;
        const auto* points = strokes.data() + index;
        index += count * 2;
        float minX = 1, minY = 1, maxX = 0, maxY = 0;
        for (int point = 0; point < count; ++point) {
            minX = std::min(minX, points[point * 2]);
            minY = std::min(minY, points[point * 2 + 1]);
            maxX = std::max(maxX, points[point * 2]);
            maxY = std::max(maxY, points[point * 2 + 1]);
        }
        const int x0 = clampi(static_cast<int>(std::floor(minX * w - radius)), 0, w - 1);
        const int y0 = clampi(static_cast<int>(std::floor(minY * h - radius)), 0, h - 1);
        const int x1 = clampi(static_cast<int>(std::ceil(maxX * w + radius)), x0, w - 1);
        const int y1 = clampi(static_cast<int>(std::ceil(maxY * h + radius)), y0, h - 1);
        const int width = x1 - x0 + 1;
        coverage.assign(static_cast<size_t>(width) * (y1 - y0 + 1), 0);
        auto dab = [&](float cx, float cy) {
            const int left = std::max(x0, static_cast<int>(std::floor(cx - radius)));
            const int right = std::min(x1, static_cast<int>(std::ceil(cx + radius)));
            const int top = std::max(y0, static_cast<int>(std::floor(cy - radius)));
            const int bottom = std::min(y1, static_cast<int>(std::ceil(cy + radius)));
            for (int y = top; y <= bottom; ++y) {
                for (int x = left; x <= right; ++x) {
                    const float dx = x + .5f - cx, dy = y + .5f - cy;
                    const float d = dx * dx + dy * dy;
                    if (d >= radius * radius) continue;
                    const float alpha = smoothStep((1 - std::sqrt(d) / radius) / .42f);
                    auto& stored = coverage[static_cast<size_t>(y - y0) * width + x - x0];
                    stored = std::max(stored, alpha);
                }
            }
        };
        float lastX = points[0] * w, lastY = points[1] * h;
        dab(lastX, lastY);
        for (int point = 1; point < count; ++point) {
            const float x = points[point * 2] * w, y = points[point * 2 + 1] * h;
            const float dx = x - lastX, dy = y - lastY;
            const int steps = std::max(1, static_cast<int>(std::ceil(std::hypot(dx, dy) / std::max(1.0f, radius * .28f))));
            for (int step = 1; step <= steps; ++step) {
                const float t = static_cast<float>(step) / steps;
                dab(lastX + dx * t, lastY + dy * t);
            }
            lastX = x;
            lastY = y;
        }
        for (int y = y0; y <= y1; ++y) {
            for (int x = x0; x <= x1; ++x) {
                const size_t pixel = static_cast<size_t>(y) * w + x;
                if (baseline[pixel].weight == 0) continue;
                const float alpha = coverage[static_cast<size_t>(y - y0) * width + x - x0];
                const float weight = restore ? baseline[pixel].maximum : 0;
                mask[pixel].weight += (weight - mask[pixel].weight) * alpha;
            }
        }
    }
}

template <typename ReadRow>
void applyNaturalSkin(
    std::vector<uint8_t>& output, int w, int h, const std::vector<float>& contourRaw,
    const std::vector<float>& protectedRaw, SkinStrengths strength, ReadRow readRow,
    const std::vector<float>& strokes = {}
) {
    const bool smooth = strength.smooth > .01f || strength.blemish > .01f;
    const bool denoise = strength.denoise > .01f;
    if (!smooth && !denoise && std::max({strength.lift, strength.rosy, strength.shine}) <= .01f) return;
    const auto faces = parsePolys(contourRaw.data(), static_cast<int>(contourRaw.size()));
    if (faces.empty()) return;
    const auto protect = parsePolys(protectedRaw.data(), static_cast<int>(protectedRaw.size()));
    const float maskScale = std::min(1.0f, 1024.0f / std::max(w, h));
    const int mw = std::max(1, static_cast<int>(std::round(w * maskScale)));
    const int mh = std::max(1, static_cast<int>(std::round(h * maskScale)));
    auto mask = buildSkinMask(mw, mh, faces, protect);
    correctSkinMask(mask, mw, mh, strokes);
    constexpr int tile = 384;
    std::vector<uint8_t> row;
    std::vector<float> rgb, micro, base, chroma, chromaBlur, temp1, temp2;

    for (size_t faceIndex = 0; faceIndex < faces.size(); ++faceIndex) {
        const auto& face = faces[faceIndex];
        const float size = std::min((face.maxX - face.minX) * w, (face.maxY - face.minY) * h);
        if (size * maskScale < 8 || face.count < 12) continue;
        const int radius = clampi(static_cast<int>(std::round(size * .034f)), 2, 96);
        const int poreRadius = clampi(static_cast<int>(std::round(size * .0022f)), 1, 8);
        const int noiseRadius = clampi(static_cast<int>(std::round(size * .006f)), 1, 18);
        const int halo = std::max(smooth ? radius + radius / 2 + poreRadius : 0,
            denoise ? noiseRadius : 0) + 2;
        const int left = clampi(static_cast<int>(face.minX * w), 0, w - 1);
        const int top = clampi(static_cast<int>(face.minY * h), 0, h - 1);
        const int right = clampi(static_cast<int>(std::ceil(face.maxX * w)), left + 1, w);
        const int bottom = clampi(static_cast<int>(std::ceil(face.maxY * h)), top + 1, h);
        for (int ty = top; ty < bottom; ty += tile) {
            for (int tx = left; tx < right; tx += tile) {
                const int x0 = std::max(0, tx - halo), y0 = std::max(0, ty - halo);
                const int x1 = std::min(right, tx + tile), y1 = std::min(bottom, ty + tile);
                const int tw = std::min(w, x1 + halo) - x0, th = std::min(h, y1 + halo) - y0;
                const size_t count = static_cast<size_t>(tw) * th * 3;
                row.resize(tw * 4);
                rgb.resize(count);
                if (denoise) chroma.resize(count);
                for (int y = 0; y < th; ++y) {
                    readRow(x0, y0 + y, tw, row.data());
                    for (int x = 0; x < tw; ++x) {
                        const size_t i = (static_cast<size_t>(y) * tw + x) * 3;
                        for (int c = 0; c < 3; ++c) {
                            const float v = row[x * 4 + c] / 255.0f;
                            rgb[i + c] = v * v;
                        }
                        if (denoise) rgbToYCbCr(row[x * 4], row[x * 4 + 1], row[x * 4 + 2],
                            chroma[i], chroma[i + 1], chroma[i + 2]);
                    }
                }
                if (smooth) {
                    micro.resize(count);
                    base.resize(count);
                    boxBlur3f(rgb.data(), micro.data(), tw, th, poreRadius, temp1);
                    edgeAwareLowFreq(micro.data(), base.data(), tw, th, radius, .104f, temp1, temp2);
                }
                if (denoise) {
                    chromaBlur.resize(count);
                    boxBlur3f(chroma.data(), chromaBlur.data(), tw, th, noiseRadius, temp1);
                }
                for (int y = ty; y < y1; ++y) {
                    const int my = std::min(mh - 1, static_cast<int>((y + .5f) * mh / h));
                    for (int x = tx; x < x1; ++x) {
                        const int mx = std::min(mw - 1, static_cast<int>((x + .5f) * mw / w));
                        const auto& pixel = mask[static_cast<size_t>(my) * mw + mx];
                        if (pixel.weight == 0 || pixel.face != static_cast<int>(faceIndex)) continue;
                        const size_t i = (static_cast<size_t>(y - y0) * tw + (x - x0)) * 3;
                        const size_t dst = (static_cast<size_t>(y) * w + x) * 4;
                        const float r = output[dst] / 255.0f;
                        const float g = output[dst + 1] / 255.0f;
                        const float b = output[dst + 2] / 255.0f;
                        const float luminance = lightness(r, g, b);
                        const float yLinear = lightness(rgb[i], rgb[i + 1], rgb[i + 2]);
                        const int stride = tw * 3;
                        auto linearAt = [&](size_t at) { return lightness(rgb[at], rgb[at + 1], rgb[at + 2]); };
                        const float edge = std::max({
                            x > 0 ? std::abs(linearAt(i - 3) - yLinear) : 0.0f,
                            x + 1 < w ? std::abs(linearAt(i + 3) - yLinear) : 0.0f,
                            y > 0 ? std::abs(linearAt(i - stride) - yLinear) : 0.0f,
                            y + 1 < h ? std::abs(linearAt(i + stride) - yLinear) : 0.0f,
                        });
                        const float maskWeight = pixel.weight *
                            (1 - smoothStep((edge / (luminance + .22f) - .075f) / .16f));
                        if (maskWeight < .01f) continue;
                        float result[3] = {r, g, b};
                        // Modify mid-band nonuniformity without attenuating the original fine band.
                        if (smooth) {
                            const float redExcess =
                                (micro[i] - micro[i + 1]) - (base[i] - base[i + 1]);
                            const float spotDarkness = lightness(base[i], base[i + 1], base[i + 2]) -
                                lightness(micro[i], micro[i + 1], micro[i + 2]);
                            const float redSpot = smoothStep((redExcess - .008f) / .06f);
                            const float moderateShadow = smoothStep((spotDarkness - .008f) / .045f) *
                                (1 - smoothStep((spotDarkness - .065f) / .07f));
                            const float blemish = strength.blemish * std::max(redSpot, moderateShadow) * .76f;
                            const float amount = maskWeight * (1 -
                                (1 - strength.smooth * .66f) * (1 - blemish));
                            for (int c = 0; c < 3; ++c) {
                                result[c] = std::sqrt(clamp01(rgb[i + c] +
                                    (base[i + c] - micro[i + c]) * amount));
                            }
                        }
                        if (denoise) {
                            const float cb = chromaBlur[i + 1] - chroma[i + 1];
                            const float cr = chromaBlur[i + 2] - chroma[i + 2];
                            const float mix = strength.denoise * maskWeight * .64f *
                                (1 - smoothStep((std::abs(cb) + std::abs(cr)) / 35));
                            result[0] += 1.402f * cr * mix / 255;
                            result[1] -= (.344136f * cb + .714136f * cr) * mix / 255;
                            result[2] += 1.772f * cb * mix / 255;
                        }
                        const float luma = lightness(result[0], result[1], result[2]);
                        const float lift = strength.lift * maskWeight * .20f *
                            smoothStep(luma / .28f) * smoothStep((1 - luma) / .55f);
                        const float shine = strength.shine * maskWeight * .10f *
                            smoothStep((luma - .63f) / .32f) * (1 - smoothStep((luma - .94f) / .06f));
                        const float gain = 1 + (lift - shine) / std::max(.12f, luma);
                        const float rosy = strength.rosy * maskWeight * .034f *
                            smoothStep(luma / .36f) * smoothStep((1 - luma) / .44f);
                        result[0] = result[0] * gain + rosy;
                        result[1] = result[1] * gain - rosy * .20f;
                        result[2] = result[2] * gain + rosy * .23f;
                        for (int c = 0; c < 3; ++c) output[dst + c] = toU8(result[c] * 255);
                    }
                }
            }
        }
    }
}

std::vector<float> readFloatArr(JNIEnv* env, jfloatArray arr) {
    std::vector<float> out;
    if (!arr) return out;
    jsize len = env->GetArrayLength(arr);
    if (len > 0) {
        out.resize(len);
        env->GetFloatArrayRegion(arr, 0, len, out.data());
    }
    return out;
}

// =========================================================================
// Multi-Scale Coarse-to-Fine PatchMatch Exemplar Texture Synthesis
// =========================================================================
struct PatchLevel {
    int w;
    int h;
    std::vector<float> rgb;     // w*h*3 [0..255]
    std::vector<uint8_t> hole;  // w*h: 1 = hole, 0 = known
};

inline void downsampleLevel(const PatchLevel& src, PatchLevel& dst) {
    dst.w = std::max(16, src.w / 2);
    dst.h = std::max(16, src.h / 2);
    size_t dn = static_cast<size_t>(dst.w) * dst.h;
    dst.rgb.assign(dn * 3, 0.0f);
    dst.hole.assign(dn, 0);

    for (int y = 0; y < dst.h; ++y) {
        int sy0 = std::min(src.h - 1, y * 2);
        int sy1 = std::min(src.h - 1, y * 2 + 1);
        for (int x = 0; x < dst.w; ++x) {
            int sx0 = std::min(src.w - 1, x * 2);
            int sx1 = std::min(src.w - 1, x * 2 + 1);
            int idx4[4] = {
                sy0 * src.w + sx0, sy0 * src.w + sx1,
                sy1 * src.w + sx0, sy1 * src.w + sx1
            };
            float sumR = 0.0f, sumG = 0.0f, sumB = 0.0f;
            int knownCnt = 0;
            float allR = 0.0f, allG = 0.0f, allB = 0.0f;
            for (int k = 0; k < 4; ++k) {
                int si = idx4[k];
                float r = src.rgb[si * 3], g = src.rgb[si * 3 + 1], b = src.rgb[si * 3 + 2];
                allR += r; allG += g; allB += b;
                if (src.hole[si] == 0) {
                    sumR += r; sumG += g; sumB += b;
                    knownCnt++;
                }
            }
            size_t di = static_cast<size_t>(y) * dst.w + x;
            if (knownCnt > 0) {
                dst.hole[di] = 0;
                dst.rgb[di * 3] = sumR / knownCnt;
                dst.rgb[di * 3 + 1] = sumG / knownCnt;
                dst.rgb[di * 3 + 2] = sumB / knownCnt;
            } else {
                dst.hole[di] = 1;
                dst.rgb[di * 3] = allR * 0.25f;
                dst.rgb[di * 3 + 1] = allG * 0.25f;
                dst.rgb[di * 3 + 2] = allB * 0.25f;
            }
        }
    }
}

void runPatchMatchSynthesis(
    std::vector<float>& roiRgb,
    const std::vector<uint8_t>& roiHole,
    int rw,
    int rh
) {
    // Build coarse-to-fine pyramid down to ~56px smallest side.
    std::vector<PatchLevel> pyr;
    pyr.push_back({rw, rh, roiRgb, roiHole});
    while (pyr.size() < 5 && std::min(pyr.back().w, pyr.back().h) >= 56) {
        PatchLevel next;
        downsampleLevel(pyr.back(), next);
        // Stop if no known pixels remain at coarse level
        bool anyKnown = false;
        for (uint8_t hFlag : next.hole) {
            if (hFlag == 0) { anyKnown = true; break; }
        }
        if (!anyKnown) break;
        pyr.push_back(std::move(next));
    }

    constexpr int PR = 2; // 5x5 patches (25 px)
    FastRng rng(0x517CC1B7u);
    std::vector<int> prevNnfX, prevNnfY;
    int prevW = 0, prevH = 0;

    for (int lvl = static_cast<int>(pyr.size()) - 1; lvl >= 0; --lvl) {
        PatchLevel& cur = pyr[lvl];
        int lw = cur.w, lh = cur.h;
        size_t ln = static_cast<size_t>(lw) * lh;

        // Mark pixels whose 5x5 patch overlaps the hole AND valid 5x5 source coords.
        std::vector<uint8_t> targetActive(ln, 0);
        std::vector<uint8_t> validSrc(ln, 0);
        std::vector<int> validIdxList;
        validIdxList.reserve(ln);

        for (int y = PR; y < lh - PR; ++y) {
            for (int x = PR; x < lw - PR; ++x) {
                bool anyH = false;
                for (int dy = -PR; dy <= PR && !anyH; ++dy) {
                    for (int dx = -PR; dx <= PR; ++dx) {
                        if (cur.hole[(y + dy) * lw + (x + dx)]) {
                            anyH = true;
                            break;
                        }
                    }
                }
                size_t idx = static_cast<size_t>(y) * lw + x;
                if (anyH) {
                    targetActive[idx] = 1;
                } else {
                    validSrc[idx] = 1;
                    validIdxList.push_back(static_cast<int>(idx));
                }
            }
        }
        // Fallback if ROI is tiny or mask reaches edges
        if (validIdxList.empty()) {
            for (int y = PR; y < lh - PR; ++y) {
                for (int x = PR; x < lw - PR; ++x) {
                    size_t idx = static_cast<size_t>(y) * lw + x;
                    if (!cur.hole[idx]) {
                        validSrc[idx] = 1;
                        validIdxList.push_back(static_cast<int>(idx));
                    }
                }
            }
        }
        if (validIdxList.empty()) continue;

        // Also mark inner edge band pixels that might touch borders as targetActive if hole
        for (size_t i = 0; i < ln; ++i) {
            if (cur.hole[i]) targetActive[i] = 1;
        }

        std::vector<int> nnfX(ln, PR), nnfY(ln, PR);
        std::vector<float> nnfErr(ln, 1e12f);

        auto pickRandomValid = [&](int& ox, int& oy) {
            int pick = validIdxList[rng.nextInt(static_cast<int>(validIdxList.size()))];
            ox = pick % lw;
            oy = pick / lw;
        };

        auto patchDistance = [&](int tx, int ty, int sx, int sy, float cutoff) -> float {
            float err = 0.0f;
            for (int dy = -PR; dy <= PR; ++dy) {
                int cty = clampi(ty + dy, 0, lh - 1);
                int csy = clampi(sy + dy, 0, lh - 1);
                for (int dx = -PR; dx <= PR; ++dx) {
                    int ctx = clampi(tx + dx, 0, lw - 1);
                    int csx = clampi(sx + dx, 0, lw - 1);
                    size_t ti = (static_cast<size_t>(cty) * lw + ctx) * 3;
                    size_t si = (static_cast<size_t>(csy) * lw + csx) * 3;
                    float dr = cur.rgb[ti] - cur.rgb[si];
                    float dg = cur.rgb[ti + 1] - cur.rgb[si + 1];
                    float db = cur.rgb[ti + 2] - cur.rgb[si + 2];
                    err += dr * dr + dg * dg + db * db;
                }
                if (err >= cutoff) return err;
            }
            return err;
        };

        // Reconstruct hole pixels via overlapping 5x5 Patch Voting (weighted by match similarity).
        auto voteReconstruct = [&]() {
            std::vector<float> accRgb(ln * 3, 0.0f);
            std::vector<float> accW(ln, 0.0f);

            // Find reasonable scale for exponential confidence weights
            double errSum = 0.0;
            int errCnt = 0;
            for (size_t i = 0; i < ln; ++i) {
                if (targetActive[i] && nnfErr[i] < 1e10f) {
                    errSum += nnfErr[i];
                    errCnt++;
                }
            }
            float simScale = std::max(400.0f, errCnt > 0 ? static_cast<float>(errSum / errCnt) * 1.4f : 3000.0f);

            for (int ty = PR; ty < lh - PR; ++ty) {
                for (int tx = PR; tx < lw - PR; ++tx) {
                    size_t ti = static_cast<size_t>(ty) * lw + tx;
                    if (!targetActive[ti]) continue;
                    int sx = nnfX[ti], sy = nnfY[ti];
                    if (!validSrc[static_cast<size_t>(sy) * lw + sx]) continue;
                    float wgt = std::exp(-std::min(10.0f, nnfErr[ti] / simScale));
                    for (int dy = -PR; dy <= PR; ++dy) {
                        for (int dx = -PR; dx <= PR; ++dx) {
                            size_t dstI = static_cast<size_t>(ty + dy) * lw + (tx + dx);
                            if (!cur.hole[dstI]) continue;
                            size_t srcI = static_cast<size_t>(sy + dy) * lw + (sx + dx);
                            accRgb[dstI * 3] += wgt * cur.rgb[srcI * 3];
                            accRgb[dstI * 3 + 1] += wgt * cur.rgb[srcI * 3 + 1];
                            accRgb[dstI * 3 + 2] += wgt * cur.rgb[srcI * 3 + 2];
                            accW[dstI] += wgt;
                        }
                    }
                }
            }
            for (size_t i = 0; i < ln; ++i) {
                if (cur.hole[i] && accW[i] > 1e-6f) {
                    cur.rgb[i * 3] = accRgb[i * 3] / accW[i];
                    cur.rgb[i * 3 + 1] = accRgb[i * 3 + 1] / accW[i];
                    cur.rgb[i * 3 + 2] = accRgb[i * 3 + 2] / accW[i];
                }
            }
        };

        if (lvl == static_cast<int>(pyr.size()) - 1) {
            // Coarsest level: inward multi-pass diffusion init so colors match surroundings smoothly
            std::vector<uint8_t> filled(ln);
            for (size_t i = 0; i < ln; ++i) filled[i] = cur.hole[i] ? 0 : 1;
            std::vector<float> nextRgb = cur.rgb;
            const int maxPasses = std::max(lw, lh);
            for (int pass = 0; pass < maxPasses; ++pass) {
                bool changed = false;
                std::vector<uint8_t> nextFilled = filled;
                for (int y = 0; y < lh; ++y) {
                    for (int x = 0; x < lw; ++x) {
                        size_t i = static_cast<size_t>(y) * lw + x;
                        if (filled[i]) continue;
                        float sr = 0, sg = 0, sb = 0;
                        int cnt = 0;
                        const int ox[4] = {-1, 1, 0, 0}, oy[4] = {0, 0, -1, 1};
                        for (int k = 0; k < 4; ++k) {
                            int nx = x + ox[k], ny = y + oy[k];
                            if (nx >= 0 && nx < lw && ny >= 0 && ny < lh) {
                                size_t ni = static_cast<size_t>(ny) * lw + nx;
                                if (filled[ni]) {
                                    sr += cur.rgb[ni * 3];
                                    sg += cur.rgb[ni * 3 + 1];
                                    sb += cur.rgb[ni * 3 + 2];
                                    cnt++;
                                }
                            }
                        }
                        if (cnt > 0) {
                            nextRgb[i * 3] = sr / cnt;
                            nextRgb[i * 3 + 1] = sg / cnt;
                            nextRgb[i * 3 + 2] = sb / cnt;
                            nextFilled[i] = 1;
                            changed = true;
                        }
                    }
                }
                cur.rgb.swap(nextRgb);
                filled.swap(nextFilled);
                if (!changed) break;
            }
            for (int y = PR; y < lh - PR; ++y) {
                for (int x = PR; x < lw - PR; ++x) {
                    size_t i = static_cast<size_t>(y) * lw + x;
                    if (!targetActive[i]) continue;
                    int vx, vy;
                    pickRandomValid(vx, vy);
                    nnfX[i] = vx;
                    nnfY[i] = vy;
                    nnfErr[i] = patchDistance(x, y, vx, vy, 1e12f);
                }
            }
        } else {
            // Upsample NNF from coarser level
            for (int y = PR; y < lh - PR; ++y) {
                int py = clampi(y / 2, 0, prevH - 1);
                for (int x = PR; x < lw - PR; ++x) {
                    size_t i = static_cast<size_t>(y) * lw + x;
                    if (!targetActive[i]) continue;
                    int px = clampi(x / 2, 0, prevW - 1);
                    size_t pi = static_cast<size_t>(py) * prevW + px;
                    int sx = clampi(prevNnfX[pi] * 2 + (x & 1), PR, lw - 1 - PR);
                    int sy = clampi(prevNnfY[pi] * 2 + (y & 1), PR, lh - 1 - PR);
                    if (!validSrc[static_cast<size_t>(sy) * lw + sx]) {
                        pickRandomValid(sx, sy);
                    }
                    nnfX[i] = sx;
                    nnfY[i] = sy;
                }
            }
            // Initialize finer hole colors from upsampled NNF before PatchMatch refinement
            for (size_t i = 0; i < ln; ++i) nnfErr[i] = 100.0f;
            voteReconstruct();
            for (int y = PR; y < lh - PR; ++y) {
                for (int x = PR; x < lw - PR; ++x) {
                    size_t i = static_cast<size_t>(y) * lw + x;
                    if (targetActive[i]) {
                        nnfErr[i] = patchDistance(x, y, nnfX[i], nnfY[i], 1e12f);
                    }
                }
            }
        }

        // Iterative EM: PatchMatch search + overlapping Patch Voting reconstruction
        int emRounds = (lvl == static_cast<int>(pyr.size()) - 1) ? 4 : (lvl == 0 ? 3 : 3);
        int pmIters = (lvl == 0) ? 3 : 4;
        for (int em = 0; em < emRounds; ++em) {
            for (int iter = 0; iter < pmIters; ++iter) {
                bool rev = (iter & 1) != 0;
                int yStart = rev ? lh - 1 - PR : PR;
                int yEnd = rev ? PR - 1 : lh - PR;
                int yStep = rev ? -1 : 1;
                int xStart = rev ? lw - 1 - PR : PR;
                int xEnd = rev ? PR - 1 : lw - PR;
                int xStep = rev ? -1 : 1;

                for (int y = yStart; y != yEnd; y += yStep) {
                    for (int x = xStart; x != xEnd; x += xStep) {
                        size_t i = static_cast<size_t>(y) * lw + x;
                        if (!targetActive[i]) continue;

                        int bestX = nnfX[i];
                        int bestY = nnfY[i];
                        float bestD = patchDistance(x, y, bestX, bestY, 1e12f);

                        // Horizontal neighbor propagation
                        int nxX = x - xStep;
                        if (nxX >= PR && nxX < lw - PR) {
                            size_t ni = static_cast<size_t>(y) * lw + nxX;
                            if (targetActive[ni]) {
                                int candX = nnfX[ni] + xStep;
                                int candY = nnfY[ni];
                                if (candX >= PR && candX < lw - PR &&
                                    validSrc[static_cast<size_t>(candY) * lw + candX]) {
                                    float d = patchDistance(x, y, candX, candY, bestD);
                                    if (d < bestD) { bestD = d; bestX = candX; bestY = candY; }
                                }
                            }
                        }

                        // Vertical neighbor propagation
                        int nyY = y - yStep;
                        if (nyY >= PR && nyY < lh - PR) {
                            size_t ni = static_cast<size_t>(nyY) * lw + x;
                            if (targetActive[ni]) {
                                int candX = nnfX[ni];
                                int candY = nnfY[ni] + yStep;
                                if (candY >= PR && candY < lh - PR &&
                                    validSrc[static_cast<size_t>(candY) * lw + candX]) {
                                    float d = patchDistance(x, y, candX, candY, bestD);
                                    if (d < bestD) { bestD = d; bestX = candX; bestY = candY; }
                                }
                            }
                        }

                        // Random search with exponentially halving radius
                        int searchRad = std::max(lw, lh) / 2;
                        while (searchRad >= 2) {
                            int minSX = std::max(PR, bestX - searchRad);
                            int maxSX = std::min(lw - 1 - PR, bestX + searchRad);
                            int minSY = std::max(PR, bestY - searchRad);
                            int maxSY = std::min(lh - 1 - PR, bestY + searchRad);
                            int candX = minSX + rng.nextInt(maxSX - minSX + 1);
                            int candY = minSY + rng.nextInt(maxSY - minSY + 1);
                            if (validSrc[static_cast<size_t>(candY) * lw + candX]) {
                                float d = patchDistance(x, y, candX, candY, bestD);
                                if (d < bestD) { bestD = d; bestX = candX; bestY = candY; }
                            }
                            searchRad >>= 1;
                        }

                        nnfX[i] = bestX;
                        nnfY[i] = bestY;
                        nnfErr[i] = bestD;
                    }
                }
            }
            voteReconstruct();
        }

        prevNnfX.swap(nnfX);
        prevNnfY.swap(nnfY);
        prevW = lw;
        prevH = lh;
    }

    roiRgb.swap(pyr[0].rgb);
}

}  // namespace

extern "C" {

JNIEXPORT jbyteArray JNICALL
Java_com_zync_app_RetouchBridge_nativeSkinMaskPreview(
    JNIEnv* env, jobject /*thiz*/, jint w, jint h, jfloatArray jContours,
    jfloatArray jProtectedFeatures, jfloatArray jStrokes
) {
    if (w <= 0 || h <= 0 || w > 1024 || h > 1024) return nullptr;
    const auto contours = readFloatArr(env, jContours);
    const auto features = readFloatArr(env, jProtectedFeatures);
    auto mask = buildSkinMask(w, h, parsePolys(contours.data(), static_cast<int>(contours.size())),
        parsePolys(features.data(), static_cast<int>(features.size())));
    correctSkinMask(mask, w, h, readFloatArr(env, jStrokes));
    const auto length = static_cast<jsize>(mask.size());
    std::vector<jbyte> alpha(length);
    for (jsize i = 0; i < length; ++i) alpha[i] = static_cast<jbyte>(toU8(mask[i].weight * 255));
    auto result = env->NewByteArray(length);
    if (result) env->SetByteArrayRegion(result, 0, length, alpha.data());
    return result;
}

// Params array (11 floats):
// [0] skinSmooth, [1] skinWhiten, [2] skinRosy, [3] shineReduction, [4] denoise,
// [5] darkCircle, [6] nasolabial, [7] eyeBrighten, [8] teethWhiten, [9] lipEnhance, [10] blemishFade
JNIEXPORT jbyteArray JNICALL
Java_com_zync_app_RetouchBridge_nativeSkinRetouch(
    JNIEnv* env,
    jobject /*thiz*/,
    jbyteArray jRgba,
    jint w,
    jint h,
    jfloatArray jParams,
    jfloatArray jFaceContours,
    jfloatArray jProtectedFeatures,
    jfloatArray jSkinMaskStrokes,
    jfloatArray jUnderEyePolys,
    jfloatArray jNasolabialPolys,
    jfloatArray jEyePolys,
    jfloatArray jOuterLipPolys,
    jfloatArray jTeethPolys
) {
    if (!jRgba || w <= 0 || h <= 0) return nullptr;
    const size_t n = static_cast<size_t>(w) * h;
    const jsize expectedLen = static_cast<jsize>(n * 4);
    if (env->GetArrayLength(jRgba) < expectedLen) return nullptr;

    std::vector<uint8_t> rgba(n * 4);
    env->GetByteArrayRegion(jRgba, 0, expectedLen, reinterpret_cast<jbyte*>(rgba.data()));

    std::vector<float> params = readFloatArr(env, jParams);
    auto pAt = [&](int idx) -> float { return idx < static_cast<int>(params.size()) ? params[idx] : 0.0f; };
    float smoothStrength = clamp01(pAt(0));
    float skinWhiten = clamp01(pAt(1));
    float skinRosy = clamp01(pAt(2));
    float shineReduction = clamp01(pAt(3));
    float denoiseStrength = clamp01(pAt(4));
    float darkCircleStrength = clamp01(pAt(5));
    float nasolabialStrength = clamp01(pAt(6));
    float eyeBrightenStrength = clamp01(pAt(7));
    float teethWhitenStrength = clamp01(pAt(8));
    float lipEnhanceStrength = clamp01(pAt(9));

    auto contourRaw = readFloatArr(env, jFaceContours);
    auto protectedRaw = readFloatArr(env, jProtectedFeatures);
    std::vector<float> underEyeRaw = readFloatArr(env, jUnderEyePolys);
    std::vector<float> nasoRaw = readFloatArr(env, jNasolabialPolys);
    std::vector<float> eyeRaw = readFloatArr(env, jEyePolys);
    std::vector<float> outerLipRaw = readFloatArr(env, jOuterLipPolys);
    std::vector<float> teethRaw = readFloatArr(env, jTeethPolys);

    auto underEyes = parsePolys(underEyeRaw.empty() ? nullptr : underEyeRaw.data(), static_cast<int>(underEyeRaw.size()));
    auto nasoPolys = parsePolys(nasoRaw.empty() ? nullptr : nasoRaw.data(), static_cast<int>(nasoRaw.size()));
    auto eyePolys = parsePolys(eyeRaw.empty() ? nullptr : eyeRaw.data(), static_cast<int>(eyeRaw.size()));
    auto outerLips = parsePolys(outerLipRaw.empty() ? nullptr : outerLipRaw.data(), static_cast<int>(outerLipRaw.size()));
    auto teethPolys = parsePolys(teethRaw.empty() ? nullptr : teethRaw.data(), static_cast<int>(teethRaw.size()));

    applyNaturalSkin(rgba, w, h, contourRaw, protectedRaw,
        {smoothStrength, skinWhiten, skinRosy, shineReduction, denoiseStrength, clamp01(pAt(10))},
        [&](int x, int y, int count, uint8_t* row) {
            env->GetByteArrayRegion(jRgba, static_cast<jsize>((static_cast<size_t>(y) * w + x) * 4),
                count * 4, reinterpret_cast<jbyte*>(row));
        }, readFloatArr(env, jSkinMaskStrokes));

    // 3. Under-eye dark circles lightening & tear-trough neutralization.
    if (darkCircleStrength > 0.01f && !underEyes.empty()) {
        float featherPx = std::max(5.0f, std::min(w, h) * 0.014f);
        for (const auto& poly : underEyes) {
            int y0 = clampi(static_cast<int>((poly.minY - 0.02f) * h), 0, h - 1);
            int y1 = clampi(static_cast<int>((poly.maxY + 0.02f) * h), 0, h - 1);
            int x0 = clampi(static_cast<int>((poly.minX - 0.02f) * w), 0, w - 1);
            int x1 = clampi(static_cast<int>((poly.maxX + 0.02f) * w), 0, w - 1);
            for (int y = y0; y <= y1; ++y) {
                float ny = (y + 0.5f) / h;
                for (int x = x0; x <= x1; ++x) {
                    float nx = (x + 0.5f) / w;
                    if (!pointInPolygon(nx, ny, poly.pts, poly.count)) continue;
                    float d = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    float mask = clamp01(d / featherPx) * darkCircleStrength;
                    size_t idx = (static_cast<size_t>(y) * w + x) * 4;
                    float r = rgba[idx], g = rgba[idx + 1], b = rgba[idx + 2];
                    float luma = 0.299f * r + 0.587f * g + 0.114f * b;
                    float shadowWeight = clamp01((185.0f - luma) / 115.0f);
                    float lift = mask * shadowWeight * 36.0f;
                    rgba[idx] = toU8(r + lift * 1.15f);
                    rgba[idx + 1] = toU8(g + lift * 1.00f);
                    rgba[idx + 2] = toU8(b + lift * 0.82f);
                }
            }
        }
    }

    // 4. Nasolabial fold crease softening.
    if (nasolabialStrength > 0.01f && !nasoPolys.empty()) {
        float featherPx = std::max(5.0f, std::min(w, h) * 0.015f);
        for (const auto& poly : nasoPolys) {
            int y0 = clampi(static_cast<int>((poly.minY - 0.02f) * h), 0, h - 1);
            int y1 = clampi(static_cast<int>((poly.maxY + 0.02f) * h), 0, h - 1);
            int x0 = clampi(static_cast<int>((poly.minX - 0.02f) * w), 0, w - 1);
            int x1 = clampi(static_cast<int>((poly.maxX + 0.02f) * w), 0, w - 1);
            for (int y = y0; y <= y1; ++y) {
                float ny = (y + 0.5f) / h;
                for (int x = x0; x <= x1; ++x) {
                    float nx = (x + 0.5f) / w;
                    if (!pointInPolygon(nx, ny, poly.pts, poly.count)) continue;
                    float d = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    float mask = clamp01(d / featherPx) * nasolabialStrength;
                    size_t idx = (static_cast<size_t>(y) * w + x) * 4;
                    float r = rgba[idx], g = rgba[idx + 1], b = rgba[idx + 2];
                    float luma = 0.299f * r + 0.587f * g + 0.114f * b;
                    float creaseWeight = clamp01((175.0f - luma) / 110.0f);
                    float lift = mask * creaseWeight * 32.0f;
                    rgba[idx] = toU8(r + lift * 1.08f);
                    rgba[idx + 1] = toU8(g + lift * 0.98f);
                    rgba[idx + 2] = toU8(b + lift * 0.88f);
                }
            }
        }
    }

    // 5. Eye Brighten (sclera clarity + iris catchlight micro-contrast).
    if (eyeBrightenStrength > 0.01f && !eyePolys.empty()) {
        float featherPx = std::max(2.0f, std::min(w, h) * 0.005f);
        std::vector<uint8_t> eyeRef = rgba;
        for (const auto& poly : eyePolys) {
            int y0 = clampi(static_cast<int>((poly.minY - 0.01f) * h), 1, h - 2);
            int y1 = clampi(static_cast<int>((poly.maxY + 0.01f) * h), 1, h - 2);
            int x0 = clampi(static_cast<int>((poly.minX - 0.01f) * w), 1, w - 2);
            int x1 = clampi(static_cast<int>((poly.maxX + 0.01f) * w), 1, w - 2);
            for (int y = y0; y <= y1; ++y) {
                float ny = (y + 0.5f) / h;
                for (int x = x0; x <= x1; ++x) {
                    float nx = (x + 0.5f) / w;
                    if (!pointInPolygon(nx, ny, poly.pts, poly.count)) continue;
                    float d = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    float mask = clamp01(d / featherPx) * eyeBrightenStrength;
                    size_t idx = (static_cast<size_t>(y) * w + x) * 4;
                    float r = eyeRef[idx], g = eyeRef[idx + 1], b = eyeRef[idx + 2];
                    // Unsharp crispness + sclera bright clarity
                    float avgR = 0.25f * (eyeRef[idx - 4] + eyeRef[idx + 4] + eyeRef[idx - w * 4] + eyeRef[idx + w * 4]);
                    float avgG = 0.25f * (eyeRef[idx - 3] + eyeRef[idx + 5] + eyeRef[idx - w * 4 + 1] + eyeRef[idx + w * 4 + 1]);
                    float avgB = 0.25f * (eyeRef[idx - 2] + eyeRef[idx + 6] + eyeRef[idx - w * 4 + 2] + eyeRef[idx + w * 4 + 2]);
                    float luma = 0.299f * r + 0.587f * g + 0.114f * b;
                    float boost = clamp01((luma - 55.0f) / 140.0f) * 20.0f * mask;
                    float sharpK = 0.75f * mask;
                    rgba[idx] = toU8(r + (r - avgR) * sharpK + boost * 0.92f);
                    rgba[idx + 1] = toU8(g + (g - avgG) * sharpK + boost * 0.98f);
                    rgba[idx + 2] = toU8(b + (b - avgB) * sharpK + boost * 1.06f);
                }
            }
        }
    }

    // 6. Teeth Whitening.
    if (teethWhitenStrength > 0.01f && !teethPolys.empty()) {
        float featherPx = std::max(2.5f, std::min(w, h) * 0.006f);
        for (const auto& poly : teethPolys) {
            int y0 = clampi(static_cast<int>((poly.minY - 0.01f) * h), 0, h - 1);
            int y1 = clampi(static_cast<int>((poly.maxY + 0.01f) * h), 0, h - 1);
            int x0 = clampi(static_cast<int>((poly.minX - 0.01f) * w), 0, w - 1);
            int x1 = clampi(static_cast<int>((poly.maxX + 0.01f) * w), 0, w - 1);
            for (int y = y0; y <= y1; ++y) {
                float ny = (y + 0.5f) / h;
                for (int x = x0; x <= x1; ++x) {
                    float nx = (x + 0.5f) / w;
                    if (!pointInPolygon(nx, ny, poly.pts, poly.count)) continue;
                    size_t idx = (static_cast<size_t>(y) * w + x) * 4;
                    float r = rgba[idx], g = rgba[idx + 1], b = rgba[idx + 2];
                    float luma = 0.299f * r + 0.587f * g + 0.114f * b;
                    float redDominance = r - std::max(g, b);
                    float toothMask = clamp01((luma - 92.0f) / 62.0f) * clamp01((32.0f - redDominance) / 24.0f);
                    if (toothMask < 0.02f) continue;
                    float d = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    float k = clamp01(d / featherPx) * toothMask * teethWhitenStrength;
                    float maxCh = std::max({r, g, b});
                    float targetB = std::min(255.0f, b + (maxCh - b) * 0.72f * k + 18.0f * k);
                    float targetR = std::min(255.0f, r + 12.0f * k);
                    float targetG = std::min(255.0f, g + 14.0f * k);
                    rgba[idx] = toU8(r * (1.0f - k) + targetR * k);
                    rgba[idx + 1] = toU8(g * (1.0f - k) + targetG * k);
                    rgba[idx + 2] = toU8(b * (1.0f - k) + targetB * k);
                }
            }
        }
    }

    // 7. Natural Lip Enhancement (inside outer lips, excluding inner mouth/teeth).
    if (lipEnhanceStrength > 0.01f && !outerLips.empty()) {
        float featherPx = std::max(2.5f, std::min(w, h) * 0.006f);
        for (size_t li = 0; li < outerLips.size(); ++li) {
            const auto& poly = outerLips[li];
            int y0 = clampi(static_cast<int>((poly.minY - 0.01f) * h), 0, h - 1);
            int y1 = clampi(static_cast<int>((poly.maxY + 0.01f) * h), 0, h - 1);
            int x0 = clampi(static_cast<int>((poly.minX - 0.01f) * w), 0, w - 1);
            int x1 = clampi(static_cast<int>((poly.maxX + 0.01f) * w), 0, w - 1);
            for (int y = y0; y <= y1; ++y) {
                float ny = (y + 0.5f) / h;
                for (int x = x0; x <= x1; ++x) {
                    float nx = (x + 0.5f) / w;
                    if (!pointInPolygon(nx, ny, poly.pts, poly.count)) continue;
                    bool inInnerMouth = false;
                    for (const auto& tp : teethPolys) {
                        if (pointInPolygon(nx, ny, tp.pts, tp.count)) {
                            inInnerMouth = true;
                            break;
                        }
                    }
                    if (inInnerMouth) continue;
                    float d = distToPolygonBoundary(nx, ny, poly.pts, poly.count, w, h);
                    float k = clamp01(d / featherPx) * lipEnhanceStrength;
                    size_t idx = (static_cast<size_t>(y) * w + x) * 4;
                    float r = rgba[idx], g = rgba[idx + 1], b = rgba[idx + 2];
                    // Healthy rose-coral tint without neon clipping
                    float targetR = std::min(255.0f, r * (1.0f - 0.16f * k) + 205.0f * 0.16f * k + 10.0f * k);
                    float targetG = std::max(0.0f, g * (1.0f - 0.10f * k));
                    float targetB = std::max(0.0f, b * (1.0f - 0.04f * k));
                    rgba[idx] = toU8(targetR);
                    rgba[idx + 1] = toU8(targetG);
                    rgba[idx + 2] = toU8(targetB);
                }
            }
        }
    }

    jbyteArray result = env->NewByteArray(expectedLen);
    if (result) {
        env->SetByteArrayRegion(result, 0, expectedLen, reinterpret_cast<const jbyte*>(rgba.data()));
    }
    return result;
}

// Multi-Scale PatchMatch Inpainting (replaces blurry Telea smear with crisp exemplar texture synthesis).
JNIEXPORT jbyteArray JNICALL
Java_com_zync_app_RetouchBridge_nativeTeleaInpaint(
    JNIEnv* env,
    jobject /*thiz*/,
    jbyteArray jRgba,
    jbyteArray jMaskAlpha,
    jint w,
    jint h,
    jint /*radius*/
) {
    if (!jRgba || !jMaskAlpha || w <= 0 || h <= 0) return nullptr;
    const size_t n = static_cast<size_t>(w) * h;
    const jsize expectedLen = static_cast<jsize>(n * 4);
    if (env->GetArrayLength(jRgba) < expectedLen || env->GetArrayLength(jMaskAlpha) < static_cast<jsize>(n)) {
        return nullptr;
    }

    std::vector<uint8_t> rgba(n * 4);
    std::vector<uint8_t> mask(n);
    env->GetByteArrayRegion(jRgba, 0, expectedLen, reinterpret_cast<jbyte*>(rgba.data()));
    env->GetByteArrayRegion(jMaskAlpha, 0, static_cast<jsize>(n), reinterpret_cast<jbyte*>(mask.data()));

    int minX = w, minY = h, maxX = -1, maxY = -1;
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            if (mask[static_cast<size_t>(y) * w + x] > 127) {
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
            }
        }
    }
    if (maxX < minX) {
        jbyteArray out = env->NewByteArray(expectedLen);
        if (out) env->SetByteArrayRegion(out, 0, expectedLen, reinterpret_cast<const jbyte*>(rgba.data()));
        return out;
    }

    int boxW = maxX - minX + 1;
    int boxH = maxY - minY + 1;
    int pad = clampi(std::max(boxW, boxH) + 32, 48, 220);
    int rx0 = std::max(0, minX - pad);
    int ry0 = std::max(0, minY - pad);
    int rx1 = std::min(w - 1, maxX + pad);
    int ry1 = std::min(h - 1, maxY + pad);
    int fullRw = rx1 - rx0 + 1;
    int fullRh = ry1 - ry0 + 1;

    // Cap PatchMatch working ROI to maxSide 640px for instant mobile turnaround even on 20MP exports.
    constexpr int kMaxWorkSide = 640;
    float scale = 1.0f;
    int workW = fullRw;
    int workH = fullRh;
    if (std::max(fullRw, fullRh) > kMaxWorkSide) {
        scale = static_cast<float>(kMaxWorkSide) / static_cast<float>(std::max(fullRw, fullRh));
        workW = std::max(24, static_cast<int>(std::round(fullRw * scale)));
        workH = std::max(24, static_cast<int>(std::round(fullRh * scale)));
    }

    size_t wn = static_cast<size_t>(workW) * workH;
    std::vector<float> workRgb(wn * 3);
    std::vector<uint8_t> workHole(wn);
    for (int y = 0; y < workH; ++y) {
        int sy = ry0 + clampi(static_cast<int>(y / scale), 0, fullRh - 1);
        for (int x = 0; x < workW; ++x) {
            int sx = rx0 + clampi(static_cast<int>(x / scale), 0, fullRw - 1);
            size_t gi = static_cast<size_t>(sy) * w + sx;
            size_t wi = static_cast<size_t>(y) * workW + x;
            workRgb[wi * 3] = rgba[gi * 4];
            workRgb[wi * 3 + 1] = rgba[gi * 4 + 1];
            workRgb[wi * 3 + 2] = rgba[gi * 4 + 2];
            workHole[wi] = mask[gi] > 127 ? 1 : 0;
        }
    }

    runPatchMatchSynthesis(workRgb, workHole, workW, workH);

    // Compute 3px soft feather mask along the original full-ROI mask boundary and composite back.
    size_t frn = static_cast<size_t>(fullRw) * fullRh;
    std::vector<float> feather(frn, 0.0f);
    std::vector<float> fTmp(frn, 0.0f);
    for (int y = 0; y < fullRh; ++y) {
        for (int x = 0; x < fullRw; ++x) {
            size_t gi = static_cast<size_t>(ry0 + y) * w + (rx0 + x);
            feather[static_cast<size_t>(y) * fullRw + x] = mask[gi] > 127 ? 1.0f : 0.0f;
        }
    }
    int fRad = 2;
    float invF = 1.0f / static_cast<float>(2 * fRad + 1);
    for (int y = 0; y < fullRh; ++y) {
        for (int x = 0; x < fullRw; ++x) {
            float sum = 0.0f;
            for (int dx = -fRad; dx <= fRad; ++dx) {
                sum += feather[static_cast<size_t>(y) * fullRw + clampi(x + dx, 0, fullRw - 1)];
            }
            fTmp[static_cast<size_t>(y) * fullRw + x] = sum * invF;
        }
    }
    for (int y = 0; y < fullRh; ++y) {
        for (int x = 0; x < fullRw; ++x) {
            float sum = 0.0f;
            for (int dy = -fRad; dy <= fRad; ++dy) {
                sum += fTmp[static_cast<size_t>(clampi(y + dy, 0, fullRh - 1)) * fullRw + x];
            }
            size_t gi = static_cast<size_t>(ry0 + y) * w + (rx0 + x);
            float wBlend = (mask[gi] > 127) ? 1.0f : clamp01(sum * invF * 1.4f);
            if (wBlend < 0.01f) continue;

            // Bilinear sample from synthesized workRgb
            float wx = clamp01(static_cast<float>(x) / std::max(1, fullRw - 1)) * (workW - 1);
            float wy = clamp01(static_cast<float>(y) / std::max(1, fullRh - 1)) * (workH - 1);
            int x0 = static_cast<int>(wx), y0 = static_cast<int>(wy);
            int x1 = std::min(workW - 1, x0 + 1), y1 = std::min(workH - 1, y0 + 1);
            float fx = wx - x0, fy = wy - y0;
            size_t i00 = (static_cast<size_t>(y0) * workW + x0) * 3;
            size_t i10 = (static_cast<size_t>(y0) * workW + x1) * 3;
            size_t i01 = (static_cast<size_t>(y1) * workW + x0) * 3;
            size_t i11 = (static_cast<size_t>(y1) * workW + x1) * 3;

            for (int c = 0; c < 3; ++c) {
                float top = workRgb[i00 + c] * (1.0f - fx) + workRgb[i10 + c] * fx;
                float bot = workRgb[i01 + c] * (1.0f - fx) + workRgb[i11 + c] * fx;
                float syn = top * (1.0f - fy) + bot * fy;
                rgba[gi * 4 + c] = toU8(rgba[gi * 4 + c] * (1.0f - wBlend) + syn * wBlend);
            }
        }
    }

    jbyteArray out = env->NewByteArray(expectedLen);
    if (out) {
        env->SetByteArrayRegion(out, 0, expectedLen, reinterpret_cast<const jbyte*>(rgba.data()));
    }
    return out;
}

// Gustafsson radial liquify warp supporting Push (0), Pinch (1), Bloat (2).
JNIEXPORT jbyteArray JNICALL
Java_com_zync_app_RetouchBridge_nativeLiquifyWarp(
    JNIEnv* env,
    jobject /*thiz*/,
    jbyteArray jRgba,
    jint w,
    jint h,
    jfloatArray jOps
) {
    if (!jRgba || !jOps || w <= 0 || h <= 0) return nullptr;
    const size_t n = static_cast<size_t>(w) * h;
    const jsize expectedLen = static_cast<jsize>(n * 4);
    jsize opsLen = env->GetArrayLength(jOps);
    if (env->GetArrayLength(jRgba) < expectedLen) return nullptr;

    std::vector<uint8_t> src(n * 4);
    env->GetByteArrayRegion(jRgba, 0, expectedLen, reinterpret_cast<jbyte*>(src.data()));
    if (opsLen < 7) {
        jbyteArray out = env->NewByteArray(expectedLen);
        if (out) env->SetByteArrayRegion(out, 0, expectedLen, reinterpret_cast<const jbyte*>(src.data()));
        return out;
    }

    std::vector<float> ops(opsLen);
    env->GetFloatArrayRegion(jOps, 0, opsLen, ops.data());
    int opCount = opsLen / 7;
    std::vector<uint8_t> dst(src.size());
    float minDim = static_cast<float>(std::min(w, h));

    for (int k = 0; k < opCount; ++k) {
        int type = static_cast<int>(ops[k * 7] + 0.5f);
        float sx = ops[k * 7 + 1] * w;
        float sy = ops[k * 7 + 2] * h;
        float ex = ops[k * 7 + 3] * w;
        float ey = ops[k * 7 + 4] * h;
        float rPx = std::max(8.0f, ops[k * 7 + 5] * minDim);
        float strength = clamp01(ops[k * 7 + 6]);
        if (strength < 0.005f) continue;

        std::memcpy(dst.data(), src.data(), src.size());
        float cx = sx;
        float cy = sy;
        float ux = ex - sx;
        float uy = ey - sy;
        float r2Max = rPx * rPx;

        int bx0 = clampi(static_cast<int>(std::floor(std::min(sx, ex) - rPx - 2)), 0, w - 1);
        int bx1 = clampi(static_cast<int>(std::ceil(std::max(sx, ex) + rPx + 2)), 0, w - 1);
        int by0 = clampi(static_cast<int>(std::floor(std::min(sy, ey) - rPx - 2)), 0, h - 1);
        int by1 = clampi(static_cast<int>(std::ceil(std::max(sy, ey) + rPx + 2)), 0, h - 1);

        if (type == 0) {
            cx = (sx + ex) * 0.5f;
            cy = (sy + ey) * 0.5f;
            float dragLen = std::sqrt(ux * ux + uy * uy);
            if (dragLen < 0.5f) continue;
            float maxMove = rPx * 0.70f * strength;
            if (dragLen * strength > maxMove) {
                float sc = maxMove / dragLen;
                ux *= sc;
                uy *= sc;
            } else {
                ux *= strength;
                uy *= strength;
            }
        }

        for (int y = by0; y <= by1; ++y) {
            for (int x = bx0; x <= bx1; ++x) {
                float dx = x - cx;
                float dy = y - cy;
                float d2 = dx * dx + dy * dy;
                if (d2 >= r2Max) continue;

                float d = std::sqrt(d2);
                float q = 1.0f - d / rPx;
                float falloff = q * q * (3.0f - 2.0f * q);

                float srcX = static_cast<float>(x);
                float srcY = static_cast<float>(y);
                if (type == 0) {
                    srcX -= ux * falloff;
                    srcY -= uy * falloff;
                } else if (type == 1) {
                    float kPinch = 1.0f + strength * 0.35f * falloff;
                    srcX = cx + dx * kPinch;
                    srcY = cy + dy * kPinch;
                } else {
                    float kBloat = 1.0f - strength * 0.30f * falloff;
                    srcX = cx + dx * kBloat;
                    srcY = cy + dy * kBloat;
                }

                srcX = std::max(0.0f, std::min(static_cast<float>(w - 1), srcX));
                srcY = std::max(0.0f, std::min(static_cast<float>(h - 1), srcY));
                int x0 = static_cast<int>(srcX);
                int y0 = static_cast<int>(srcY);
                int x1 = std::min(w - 1, x0 + 1);
                int y1 = std::min(h - 1, y0 + 1);
                float fx = srcX - x0;
                float fy = srcY - y0;

                size_t i00 = (static_cast<size_t>(y0) * w + x0) * 4;
                size_t i10 = (static_cast<size_t>(y0) * w + x1) * 4;
                size_t i01 = (static_cast<size_t>(y1) * w + x0) * 4;
                size_t i11 = (static_cast<size_t>(y1) * w + x1) * 4;
                size_t outI = (static_cast<size_t>(y) * w + x) * 4;

                for (int c = 0; c < 4; ++c) {
                    float top = src[i00 + c] * (1.0f - fx) + src[i10 + c] * fx;
                    float bot = src[i01 + c] * (1.0f - fx) + src[i11 + c] * fx;
                    dst[outI + c] = toU8(top * (1.0f - fy) + bot * fy);
                }
            }
        }
        src.swap(dst);
    }

    jbyteArray out = env->NewByteArray(expectedLen);
    if (out) {
        env->SetByteArrayRegion(out, 0, expectedLen, reinterpret_cast<const jbyte*>(src.data()));
    }
    return out;
}

// Matte-based compositing: shallow-DOF bokeh blur, subject/background exposure split, solid/transparent bg.
JNIEXPORT jbyteArray JNICALL
Java_com_zync_app_RetouchBridge_nativeCompositeMatte(
    JNIEnv* env,
    jobject /*thiz*/,
    jbyteArray jRgba,
    jbyteArray jMatteAlpha,
    jint w,
    jint h,
    jint bokehRadius,
    jfloat subjectExposure,
    jfloat bgExposure,
    jint bgMode,
    jint bgColorArgb
) {
    if (!jRgba || !jMatteAlpha || w <= 0 || h <= 0) return nullptr;
    const size_t n = static_cast<size_t>(w) * h;
    const jsize expectedLen = static_cast<jsize>(n * 4);
    if (env->GetArrayLength(jRgba) < expectedLen || env->GetArrayLength(jMatteAlpha) < static_cast<jsize>(n)) {
        return nullptr;
    }

    std::vector<uint8_t> rgba(n * 4);
    std::vector<uint8_t> matte(n);
    env->GetByteArrayRegion(jRgba, 0, expectedLen, reinterpret_cast<jbyte*>(rgba.data()));
    env->GetByteArrayRegion(jMatteAlpha, 0, static_cast<jsize>(n), reinterpret_cast<jbyte*>(matte.data()));

    float subjGain = std::pow(2.0f, std::max(-1.5f, std::min(1.5f, subjectExposure)));
    float bgGain = std::pow(2.0f, std::max(-1.5f, std::min(1.5f, bgExposure)));

    std::vector<float> bgBlurred(n * 3, 0.0f);
    if (bgMode == 0 && bokehRadius > 0) {
        std::vector<float> bgWeighted(n * 3);
        std::vector<float> bgWeight(n);
        for (size_t i = 0; i < n; ++i) {
            float fg = matte[i] / 255.0f;
            float bw = std::max(0.02f, 1.0f - fg * 0.96f);
            bgWeight[i] = bw;
            bgWeighted[i * 3] = rgba[i * 4] * bw;
            bgWeighted[i * 3 + 1] = rgba[i * 4 + 1] * bw;
            bgWeighted[i * 3 + 2] = rgba[i * 4 + 2] * bw;
        }
        int rad = clampi(bokehRadius, 1, 48);
        std::vector<float> tmp, tmp2(n * 3), wTmp(n), wBuf1(n), wBuf2(n);
        boxBlur3f(bgWeighted.data(), tmp2.data(), w, h, rad, tmp);
        boxBlur3f(tmp2.data(), bgBlurred.data(), w, h, std::max(1, rad * 3 / 4), tmp);

        auto blurScalar = [&](const float* s, float* d, int r) {
            float inv = 1.0f / static_cast<float>(2 * r + 1);
            for (int y = 0; y < h; ++y) {
                const float* row = s + static_cast<size_t>(y) * w;
                float* out = wTmp.data() + static_cast<size_t>(y) * w;
                float sum = row[0] * (r + 1);
                for (int k = 1; k <= r; ++k) sum += row[clampi(k, 0, w - 1)];
                for (int x = 0; x < w; ++x) {
                    out[x] = sum * inv;
                    sum += row[clampi(x + r + 1, 0, w - 1)] - row[clampi(x - r, 0, w - 1)];
                }
            }
            for (int x = 0; x < w; ++x) {
                float sum = wTmp[x] * (r + 1);
                for (int k = 1; k <= r; ++k) sum += wTmp[clampi(k, 0, h - 1) * w + x];
                for (int y = 0; y < h; ++y) {
                    d[static_cast<size_t>(y) * w + x] = sum * inv;
                    sum += wTmp[clampi(y + r + 1, 0, h - 1) * w + x] - wTmp[clampi(y - r, 0, h - 1) * w + x];
                }
            }
        };
        blurScalar(bgWeight.data(), wBuf1.data(), rad);
        blurScalar(wBuf1.data(), wBuf2.data(), std::max(1, rad * 3 / 4));

        for (size_t i = 0; i < n; ++i) {
            float norm = 1.0f / std::max(1e-4f, wBuf2[i]);
            bgBlurred[i * 3] *= norm;
            bgBlurred[i * 3 + 1] *= norm;
            bgBlurred[i * 3 + 2] *= norm;
        }
    } else if (bgMode == 0) {
        for (size_t i = 0; i < n; ++i) {
            bgBlurred[i * 3] = rgba[i * 4];
            bgBlurred[i * 3 + 1] = rgba[i * 4 + 1];
            bgBlurred[i * 3 + 2] = rgba[i * 4 + 2];
        }
    }

    float solidR = static_cast<float>((bgColorArgb >> 16) & 0xFF);
    float solidG = static_cast<float>((bgColorArgb >> 8) & 0xFF);
    float solidB = static_cast<float>(bgColorArgb & 0xFF);

    for (size_t i = 0; i < n; ++i) {
        float alpha = matte[i] / 255.0f;
        float fgR = std::min(255.0f, rgba[i * 4] * subjGain);
        float fgG = std::min(255.0f, rgba[i * 4 + 1] * subjGain);
        float fgB = std::min(255.0f, rgba[i * 4 + 2] * subjGain);

        if (bgMode == 2) {
            rgba[i * 4] = toU8(fgR);
            rgba[i * 4 + 1] = toU8(fgG);
            rgba[i * 4 + 2] = toU8(fgB);
            rgba[i * 4 + 3] = matte[i];
        } else {
            float bgR = (bgMode == 1) ? solidR : std::min(255.0f, bgBlurred[i * 3] * bgGain);
            float bgG = (bgMode == 1) ? solidG : std::min(255.0f, bgBlurred[i * 3 + 1] * bgGain);
            float bgB = (bgMode == 1) ? solidB : std::min(255.0f, bgBlurred[i * 3 + 2] * bgGain);
            rgba[i * 4] = toU8(fgR * alpha + bgR * (1.0f - alpha));
            rgba[i * 4 + 1] = toU8(fgG * alpha + bgG * (1.0f - alpha));
            rgba[i * 4 + 2] = toU8(fgB * alpha + bgB * (1.0f - alpha));
            rgba[i * 4 + 3] = 255;
        }
    }

    jbyteArray out = env->NewByteArray(expectedLen);
    if (out) {
        env->SetByteArrayRegion(out, 0, expectedLen, reinterpret_cast<const jbyte*>(rgba.data()));
    }
    return out;
}

}  // extern "C"
