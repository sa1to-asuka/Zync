# SCUNet model provenance and validation

Upstream: https://github.com/cszn/SCUNet (Apache-2.0, LICENSE included).
Official weights: https://github.com/cszn/KAIR/releases/download/v1.0/scunet_color_real_psnr.pth

The shipped model is the real-photo PSNR variant, not the GAN variant. It has
17,946,072 parameters. No Nikon-specific training or Bayer denoising is claimed.
LibRaw demosaics full NEF/NRW data before this RGB model is applied.

`network_scunet.py` is upstream source with the unused `thop` import removed
and the deprecated `timm.models.layers` import changed to `timm.layers`.
Download the official weights next to `export_model.py`, install torch, onnx,
onnxruntime, numpy, einops and timm, then run `python export_model.py`.
The legacy ONNX exporter uses opset 17 and a fixed 1x3x384x384 input.
The exporter checks the model, compares PyTorch against ONNX, and checks a
noisy flat patch. Different dependency versions can change serialized hashes;
update the Android SHA constant only after checking conversion accuracy.

Android uses ONNX Runtime 1.30 CPU, two intra-op threads, one job at a time.
Both thread pools disable spinning. Direct input/output buffers and tensors
are reused across tiles, with pinned output to avoid a Java output copy.
Tile origins are multiples of 64, with stride 256. Each 384-pixel tile keeps
its central 320 pixels. The 64-pixel overlaps use separable tapered weights.
A 384-scanline accumulation ring and disk output avoid full-image float tensors.
`check_tiles.py` compares this algorithm against a full-image PyTorch result.
`tiles-validation.json` records the synthetic validation, not a phone benchmark
or a measurement of photographic quality. Validation environment: Python 3.12,
PyTorch 2.13 CPU and ONNX Runtime 1.31.1. Android inference needs device testing.

The output SHA-256 and conversion checks are recorded in the bundled model
manifest. Keep SCUNet's Apache license in distributed assets. The weights are
bundled in each APK once; no network request is made for inference.

`optimize_mobile.py --weights PATH --output DIR` exports both sizes and checks
conversion accuracy, synthetic noise and seams. `optimization-validation.json`
records the same-thread desktop comparison. `threads-validation.json` compares
the old four-thread configuration with the new configurations; these are desktop
measurements, not Android throughput, power or temperature measurements.
The model and original image resolution are unchanged by this optimization.

Android checks OS thermal status (API 29+) and battery temperature. At moderate
thermal status it reduces duty cycle; severe status or battery >=42 C pauses
between tiles. Resume requires status <=light and battery <=39.5 C, when known.
Battery temperature is only a fallback sensor, not SoC temperature. Rest and
cooling waits poll cancellation every 100 ms. RunOptions termination interrupts
an active inference on cancel. `ThermalPolicyCheck.kt` runs the same policy on
the host JVM. Real-device temperature and runtime still require validation.
