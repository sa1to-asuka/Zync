# Zync

<p align="center">
  <img src="assets/icons/zync_logo.svg" width="112" height="112" alt="Zync logo" />
</p>

<p align="center">
  <strong>Nikon Z-series wireless/USB tethering, AI framing &amp; grading, on-device AI retouch, spectral film, and watermark studio.</strong>
</p>

<p align="center">
  <a href="README.md">English</a> |
  <a href="README.zh-CN.md">简体中文</a> |
  <a href="README.ja.md">日本語</a>
</p>

Zync is an open-source Flutter and Kotlin/C++ photography studio built for Nikon Z-series mirrorless cameras (Z 30, Z 50II, Z fc, Z f, Z 6, Z 8, etc.): connect directly over Wi-Fi PTP/IP (both camera AP and LAN STA modes) or USB OTG PTP without any vendor account, cloud service, or proprietary SDK. It spans live view remote capture, AI Composition Coach, camera gallery browsing with resumable chunked transfers, 208 in-camera `.NP3` Picture Control recipes with 11 cloud preview scenes, 16-bit RAW & SpektraFilm optical processing, On-Device AI Retouch Studio (15-control wavelet/468-point portrait retouch, PatchMatch/LaMa magic erase, liquify, MODNet/BiRefNet FP16 matting), AI Smart Color Grading, free-drag watermark layers, and mixed JPG/NEF pan/zoom collages.

Zync 4.0.0 refreshes the phone and tablet interfaces with a shared glass-inspired darkroom design, updated editor and viewer controls, and a persistent appearance setting for the glass effect.

Zync 4.0.1 adds a persistent device layout choice, keeps photo viewing in portrait on phones, and updates the Shoot & Transfer switch colors. It also improves Bluetooth GPS delivery, shows EXIF coordinates in photo details, and refreshes the camera gallery incrementally.

- Project: <https://github.com/sa1to-asuka/Zync>
- Version: `4.2.0+37`
- License: MIT
- Primary platform: Android (adaptive phone & tablet split-pane UI)
- Languages: English / 简体中文 / 日本語

## Highlights

| Area | What Zync provides |
| --- | --- |
| Camera connection | Wi-Fi PTP/IP (AP + STA modes), USB OTG PTP, and BLE GPS `0x2007` coordinate sync |
| AI Live-View Coach 2.0 | BYOK vision/reasoning models highlight the best cropped composition (`portrait`/`landscape`) inside cluttered scenes, offer actionable lighting/timing tips, one-tap AF on subject, and exposure/`.NP3` sync |
| Capture | Live view, remote shutter, exposure sliders, tap-to-focus, manual focus, interval shooting, focus bracketing, exposure bracketing, HDR, recording control, peaking, zebra & histogram |
| Gallery & Transfer | Date-grouped timeline and clean 1:1 photo wall, configurable album layout/filter memory, automatic photo EXIF and Nikon MP4/MOV video capture-date detection, region-decoded HD viewing, segmented NEF/NRW embedded previews, 512 KB resumable downloads with `0x9431` 4 GiB+ video support, byte-accurate transfer queue 2.0, full download-format selection, Shoot & Transfer, foreground service, and mixed JPG/PNG/NEF collage studio |
| Settings center | Dedicated Album & Browsing and Wireless & Transfer panels, fixed defaults separated from last-use memory, per-group reset, immediate application, and safe 3.4.1 migration |
| On-Device AI Retouch | 14 portrait controls (ML Kit 468-point face mesh + C++17 3-band wavelet skin smoothing + 5 presets), Magic Erase (multi-scale PatchMatch texture synthesis + LaMa 512 AI inpainting, brush/lasso, `1.0×–5.0×` pinch-zoom, 2.5× magnifier loupe), interactive Liquify, and MODNet/BiRefNet FP16 matting with ModelScope-first 6-thread parallel downloads |
| AI Smart Color Grading 2.0 | Sends a fast downscaled preview and Zync's built-in filter, SpektraFilm & preset catalog to AI for top 3 curated recipes with per-photo fine-tuning, hold-to-compare, and natural-language refinement |
| Watermark studio | 6-tab studio (`Frames / Presets / Film / Retouch / Denoise / Geometry`), 16 templates, EXIF editing pill, free-drag artistic text & SVG logo layers, cloud Chinese artistic fonts, compact preset strip, and 20 SpektraFilm optical film profiles |
| Picture Control studio | 208 built-in recipes across 8 categories (including 121 `1dlut-z30-filters` recipes), **Favorites** filter & pin-to-top, 11 GitHub-hosted cloud preview scenes (zero APK bloat, SHA-256 dual-layer cache invalidation, zero-lag Isolate rendering), PTP/IP C1–C9 read/write, Flexible Color (`0310`) conversion, and 257-point curve previews |
| Video editor | Multi-clip timeline, `.cube` 3D LUT grading, keyframes, waveform/vectorscope/RGB parade/histogram, and 1080p/4K export |
| Security & Onboarding | 4-step onboarding, non-intrusive on-demand AI API Key setup tutorial, Android Keystore (AES-256-GCM) key vault, cellular bypass in camera AP, and SHA-256 release verification |

## AI Engine (BYOK)

Zync supports both **OpenAI-compatible** and **Anthropic-compatible** endpoints with user-supplied API keys for cloud **AI Composition Coach** and **AI Smart Color Grading** (strictly decoupled from the offline ONNX Runtime / Google ML Kit retouch & inpainting models):

- **Quick provider templates**: DeepSeek Official, Alibaba Bailian (Qwen-VL), Zhipu (GLM-4V), SiliconFlow, Volcengine Ark, Google Gemini, OpenAI Official, Anthropic Claude, OpenRouter, and local Ollama.
- **Cellular Bypass on Camera AP**: Android `CellularHttpBridge` routes single AI HTTP calls over mobile data when the phone is joined to a camera's offline Wi-Fi hotspot without breaking PTP/IP.
- **Text-Only Model Bridge & JSON Auto-Repair**: Automatically computes a 3×3 spatial luminance/RGB/saturation/Sobel-edge telemetry summary when text-only endpoints (such as `deepseek-chat` / `deepseek-reasoner`) reject raw `image_url` blocks, and repairs truncated JSON / unclosed `<think>` reasoning blocks.
- **Hardware Key Isolation**: Keys are stored exclusively in Android Keystore AES-256-GCM prefs and masked in all UI displays and diagnostics.

## Connection modes

### Wi-Fi PTP/IP

Supports both **camera AP mode** (join the access point created by the camera) and **LAN STA mode** (discover and pair over `_ptp._tcp` Bonjour on the same local network). The Wi-Fi transport uses separate command and event TCP channels, configurable port and heartbeat settings, and `0x000D` keep-alive probing intended to prevent the camera from sleeping during a session.

### USB PTP

Connect the camera with a USB OTG cable and select the camera's PTP mode. Zync uses the Android USB Host API to open a standard Still Image session, browse the camera, receive events, and download files. USB transfers use the same queue and export history as Wi-Fi transfers.

### Bluetooth LSS

The Bluetooth Low Energy LSS path is experimental and hidden by default. It is not required for normal Wi-Fi or USB transfer.

## Features

### Capture (live view)

- Stream the camera live view over Wi-Fi PTP/IP or USB PTP and release the shutter from the phone.
- Read and write exposure mode, aperture, shutter speed, ISO, and exposure compensation. Every write is read back and compared, so a change the camera silently ignored is reported instead of presented as success.
- Tap the frame to move the focus point, or press the focus button to focus at the center.
- A capture is confirmed by a new object handle appearing in the camera listing, never by the shutter response code. A timeout is reported as "may not have completed" and is never retried automatically.
- Captured photos can be queued for transfer automatically through the existing Shoot & Transfer switch.
- Adjust aperture, shutter speed, ISO and exposure compensation with sliders. Dragging only previews the value; the camera is written once, when you let go.
- Only what the current exposure mode allows is editable. In A mode the shutter speed and ISO are greyed out with an explanation, instead of failing silently.
- Focus peaking, zebra stripes, a luminance histogram, composition grid and framing guides are computed on-device from the preview and never affect the exported file.
- Hold the manual-focus arrows to rack focus, or press the AF button to run a real autofocus cycle.
- Interval shooting: choose an interval, a shot count and a start delay, then let it run. Captures still go through Shoot & Transfer.
- In-camera HDR: the body merges two exposures into one JPEG (`0xD130`–`0xD133`), optionally keeping both originals on the card.
- After a bracket or focus-stack sequence you can merge the frames in the app. The originals always stay on the camera card; the merged copy is share-resolution and is written to the folder you chose.
- Photo/video mode switch with in-app recording control: start and stop recording from the phone, watch the REC timer and stereo audio meters, and see the same state when you press the red button on the body (the live-view header carries the recording flag).
- Exposure bracketing across EV, shutter or ISO: pick the number of frames and the step, and the original value is always restored afterwards — even if you stop halfway or the camera rejects a write.
- Focus stacking: step the focus motor a fixed number of pulses between frames, optionally returning to the start point when the sequence ends.
- On phones live view is a full-screen tool opened from the home grid; on tablets it is a two-pane workspace with a side panel. Live view and remote capture are verified on the Nikon Z 30; other bodies may behave differently and the screen says so.

### Camera gallery

- **Date-grouped chronological timeline**: Both Camera Card and Exported tabs group items by capture/modified date newest-first (omitting the current year such as `Dec 17`, keeping the year for older photos such as `Dec 1, 2025`, and collecting undated files under `Unknown Date`).
- **Clean 1:1 square photo wall**: Removes repetitive filenames (`DSC_0253.JPG`), file sizes (`6.4 MB`), and redundant **Exported** / **Unsynced** badges from grid cards, keeping only subtle overlays for `RAW`/`JPG+RAW`/`MP4`, synced checkmarks, and edit badges (Overwrite / Save As).
- **Card storage progress bar**: Reads camera storage capacity via standard PTP `GetStorageInfo (0x1005)` and displays used/total usage (e.g. `5.4GB/256GB`) with a rounded progress bar in the header (aggregates dual slots, refreshes after deletes, and auto-hides when unsupported).
- **Faster multi-select & refresh**: Supports long-press drag selection across date sections, per-day select-all toggles inside date headers, and pull-to-refresh on the Exported tab.
- Browse NEF/NRW files using local previews, camera thumbnails or embedded JPEGs read over PTP. Zoom the preview for RAW-only photos and inspect the JPEG at 100% for paired photos. Use Download or RAW grading to access the full RAW file.
- Inspect photos with visible-region `BitmapRegionDecoder` tiles above the old 2048 px limit, all eight EXIF orientations, configurable double-tap and maximum zoom, true 100% pixel inspection, and smooth preview-to-detail replacement that keeps the viewed position.
- Use coordinated single-finger, pinch, double-tap, horizontal page swipe, and pull-to-close gestures. Download individual files or selections after choosing JPEG only, RAW only, JPEG + RAW, JPEG first, or missing formats; the picker previews file counts, bytes, and skipped items.
- Delete local or camera-side items when supported, jump straight to editing via **Process**, and create pan/zoom collages from mixed JPG / PNG / NEF (RAW) selections (videos are automatically skipped).

### Transfer engine

- Use `GetPartialObject` for streaming downloads in 512 KB chunks.
- Transfer queue 2.0 persists task order, byte offsets, pause state, and retry state, then resumes from the exact byte after an app kill or reconnect. Camera handles are re-resolved by storage, name, capture time, and size, and ambiguous matches are reported instead of guessed.
- Show byte-accurate overall and per-file progress, live speed, ETA, transferred bytes, and separate current/waiting/failed/completed sections. Reorder waiting tasks, prioritize one photo, and pause, resume, cancel, or retry individual items.
- Files larger than 4 GiB switch to `0x9431 GetPartialObject64`, so long videos are not truncated at the 32-bit offset boundary.
- A Wi-Fi drop or USB unplug pauses the queue without discarding user-paused tasks; reconnect automatically refreshes handles and resumes eligible transfers. Temporary errors use bounded retries with backoff, while storage and permission failures show actionable guidance.
- Check free space before download, validate temporary and final byte lengths, identify duplicates by card/name/time/size/source instead of name alone, and allow a missing or damaged local copy to be downloaded again.
- Keep transfers alive in the background with a foreground service and progress notification.
- Listen for `ObjectAdded` events to implement optional capture-to-phone auto-transfer.
- Save exported photos under `/DCIM/Zync` and maintain export history.

### Watermark studio

- Built around a swipe-guarded 6-tab editing dock (**Frames / Presets / Film / Retouch / Denoise / Geometry**), preventing accidental tab switches while dragging sliders or switching AI models.
- Choose from 16 gallery-oriented watermark layouts, including blurred borders, Polaroid paper, dark glass, editorial caption, film perforation, gradient caption, and minimal line styles.
- Adjust border scale, accent color, card color, corner radius, opacity, typography, and spacing, and place free-drag, scalable, rotatable artistic text and SVG brand emblem layers (4 bundled SIL OFL English fonts + 6 cloud-downloadable Chinese artistic fonts).
- Toggle camera model, lens, exposure settings, GPS metadata, and capture date independently; read EXIF automatically and write dimensions, orientation, camera, lens, exposure, focal length, and timestamp back on export (JPEG 95/92/85 or lossless PNG).
- Merge film presets and manual adjustments into one **Presets** panel: horizontal preset strip, collapsible slider groups, animated preset transitions, and personal presets with save, rename, overwrite, and delete.
- **Film Simulation** uses a standalone native port of the [spektrafilm](https://github.com/andreavolpato/spektrafilm) spectral engine: 20 real film profiles, 8 print papers, negative direct scan, measured H&D density curves, DIR couplers, halation, silver-halide grain, and enlarger filter balance.

### Local photo denoising

Build 27 reduces repeated inference with 384-pixel tiles and a 256-pixel stride, reuses input/output buffers, and uses two CPU threads with spinning disabled. OS thermal status and battery temperature control sustained load; overheating pauses processing, with automatic resume after cooling. The weights and original resolution are unchanged. Desktop time per usable pixel fell by about 35% against the previous four-thread configuration. This is not a phone speed or temperature measurement; cooling pauses increase total elapsed time.

Open **Watermark Studio → Denoise** (between Retouch and Geometry), enable denoising, then adjust strength and export. Official **SCUNet real-photo PSNR** weights (17.95M parameters, ~71 MiB ONNX) are bundled for offline ONNX Runtime CPU inference at original resolution. Aligned tiles use overlapping weighted blending; previews, strength changes and comparisons reuse the full-resolution result. First processing can take minutes; phone timing has not been measured. NEF/NRW uses full LibRaw decoding followed by RGB AI denoising, rather than a Bayer model or embedded JPEG. Use **View original → tap an area** to open the square comparison; drag either half to move both views. Neutral RAW exports cache decoded pixels and avoid intermediate PNG/JPEG encoding. FFDNet, NAFNet, MIRNetv2 and ncnn remain research references.

### On-Device AI Retouch Studio

- **Portrait Retouch (3 categories × 15 studio controls + 5 presets)**: Uses offline Google ML Kit 468-point 3D Face Mesh landmarks and a C++17 3-band wavelet skin pipeline that flattens mid-frequency blemishes while preserving natural micro-pore texture. Covers **Skin** (smooth, blemish fade, cool whiten, rosy, de-shine, denoise), **Features** (dark circle, nasolabial softening, eye brighten, teeth whiten, lip enhance), **Sculpt** (face slim, chin shrink, eye enlarge, nose slim), and one-tap presets (`Reset / Natural / Porcelain / Sculpted / Men Clean`). Select all faces or one face in group photos, and adjust the full portrait effect with one intensity slider.
- **Magic Erase (PatchMatch + LaMa AI)**: Dual engines featuring C++17 multi-scale coarse-to-fine PatchMatch exemplar texture synthesis (offline, zero model required, avoiding mosaic blur) and ONNX Runtime `LaMa 512` inpainting. Supports **Brush** and **Lasso** modes, queued multi-stroke AI confirmation, **1.0×–5.0× pinch-zoom & pan**, and an auto-dodging **2.5× floating magnifier loupe**.
- **Liquify**: Interactive push, pinch, and bloat warps with adjustable radius and strength alongside zoom inspection.
- **Subject Matting & Bokeh (MODNet + BiRefNet FP16)**: Extract subjects with `MODNet Portrait (24.7 MB)` or universal `BiRefNet HD FP16 (109.2 MB)`, adjust aperture bokeh, subject exposure, and background exposure, or swap to white, light gray, ID blue, or transparent backgrounds.
- **Fast On-Demand Model Manager**: Large AI models are never bundled in the APK. `MODNet` and `BiRefNet FP16` prioritize ModelScope mirrors with concurrent mirror speed racing, **6-thread HTTP `Range` parallel chunk downloads**, live `MB/s` speed telemetry, local `.onnx/.ort` file import, and a 10-step undo/redo history.

### Picture Control studio

- Read and write in-camera custom Picture Controls over PTP/IP (`0x90CC` / `0x90CD`) into slots C1–C9, with read-back verification.
- Includes **208 built-in recipes** across 8 categories (incorporating all 121 community/tonal recipes from `1dlut-z30-filters`), **Favorites** pin-to-top filtering, quick remove & restore, and local NP3/NCP library management (import from Files/WeChat/QQ, rename, share, or batch-assign across C1–C9).
- Activate a stored slot as the camera's current Picture Control (`0xD200`), back up camera slots to the phone, and parse Flexible Color (`0310`) recipes into standard NP3 before writing.
- Preview recipes on **11 GitHub-hosted cloud sample scenes** (zero APK size overhead, dual-layer revision + SHA-256 cache validation, background `compute` Isolate rendering + GPU `ColorMatrix` instant switching) with a draggable before/after split and a 257-point tone curve.

### Video editor

- Trim, reorder, and concatenate clips with a multi-clip timeline and chapter markers.
- Grade with exposure, tone, color wheels, keyframes, and a `.cube` LUT.
- Inspect waveform, vectorscope, RGB parade, and histogram scopes.
- Export 1080p or 4K at H.264 or HEVC; HDR input is tone-mapped to SDR.

### Color and editing

- Apply film-inspired color groups and classic stock looks.
- Fine-tune exposure, contrast, highlights, shadows, temperature, tint, saturation, sharpness, vignette, and grain.
- Combine color edits with a watermark template in the same export flow.
- Compare the edited result with the original before saving.

### Responsive interface and navigation

- Dark and light themes with system-theme support.
- Bottom navigation on narrow phone layouts and a left navigation rail at 600 dp and above.
- Consistent back behavior: close top-level editors and dialogs first, then leave selection modes, return to the Connect tab, and require a second back action before exiting.

### Settings center

- **Album & Browsing** controls separate camera/local gallery layouts, fixed filters, double-tap zoom, maximum zoom, automatic HD detail, adjacent-photo preload, RAW loading timing, RAW fast preview, and delete confirmation.
- **Wireless & Transfer** controls connection keep-alive and heartbeat, manual download format and prompts, remembered choices, interrupted-transfer recovery, retries, notifications, Shoot & Transfer, and RAW syncing.
- Each memory switch separates the fixed default from the latest confirmed choice. Turning memory off uses the fixed default; changing a default in Settings also updates the current remembered value; cancelling the download picker keeps the previous confirmed selection.
- Reset is scoped to one group. Existing connection, Shoot & Transfer, layout, and filter preferences migrate from 3.4.1, with safe defaults for missing or invalid fields.

## Workflow

1. Enable Wi-Fi on the Nikon Z camera or connect it by USB OTG.
2. Open **Connect** and establish a PTP/IP or USB PTP session.
3. Open **Camera Gallery**, select files, and add them to the transfer queue.
4. Open **Watermark Studio** to apply a template, edits, and optional custom branding.
5. Export the finished JPEG to the phone.

## Compatibility

- Intended for Nikon Z-series mirrorless cameras.
- Android 7.0 (API 24) or later.
- Wi-Fi mode supports both camera AP hotspots and LAN STA networks (on cameras supporting wireless LAN pairing).
- USB mode requires OTG support and a camera that exposes a standard PTP Still Image interface with Bulk IN/OUT endpoints.
- Behavior can vary by camera model, firmware, cable, and Android USB controller. Real-device feedback is welcome.
- iOS and desktop targets have not been fully validated.

Zync is an independent third-party project. It is not affiliated with Nikon, does not use a Nikon proprietary SDK, and uses the Nikon and Z-series names only to describe compatibility. All trademarks belong to their respective owners.

## Requirements

- Flutter with Dart 3.0 or later. The project declares Flutter 3.10 or later.
- Android SDK with compile SDK 36.
- JDK 17.
- Android NDK `28.2.13676358` and CMake `3.22.1` for the native LibRaw, SpektraFilm, and C++17 Retouch engines.

## Getting started

```bash
git clone https://github.com/sa1to-asuka/Zync.git
cd Zync
flutter pub get
flutter run
```

## Build

Recommended for phones: build split-per-ABI APKs (`arm64-v8a` ~95 MB, `armeabi-v7a` ~80 MB), or a universal APK (~224 MB). Large ONNX retouch models and 11 Picture Control sample images are downloaded on demand rather than bundled into the APK:

```bash
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
flutter build apk --release --target-platform android-arm,android-arm64
```

Outputs are written to:

```text
build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
build/app/outputs/flutter-apk/app-release.apk
```

### Windows build path

Flutter release AOT builds fail when the project path contains non-ASCII characters. Map an ASCII drive letter with `subst` before building:

```powershell
subst S: "D:\path\to\Zync"
Set-Location S:\
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

### Release signing

If `android/key.properties` is absent, the build falls back to debug signing for local testing. Configure a release keystore before distributing an APK:

```bash
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties
```

Fill in the generated passwords and paths in `android/key.properties`. Both the properties file and `*.jks` files are ignored by Git.

### Installation troubleshooting

Three APKs are produced: `Zync-release-<ver>-arm64-v8a.apk` (recommended for modern 64-bit phones), `Zync-release-<ver>.apk` (universal), and `Zync-release-<ver>-armeabi-v7a.apk` (older 32-bit devices).

If Android refuses to install:

1. Uninstall any older Zync build first if it was signed with a different debug/upload key.
2. Allow "Install unknown apps" for the browser or file manager you use.
3. Verify you are installing an ABI compatible with your device (`arm64-v8a` for modern Android devices).

### Release assets and update integrity

Zync checks releases at <https://github.com/sa1to-asuka/Zync/releases>. Publish the APKs and matching `.sha256` checksum file:

```text
Zync-release-4.0.1.apk
Zync-release-4.0.1-arm64-v8a.apk
Zync-release-4.0.1-armeabi-v7a.apk
Zync-release-4.0.1.apk.sha256
Zync-release-4.0.1-arm64-v8a.apk.sha256
Zync-release-4.0.1-armeabi-v7a.apk.sha256
```

Each checksum file uses the matching APK filename:

```text
<sha256>  Zync-release-4.0.1.apk
<sha256>  Zync-release-4.0.1-arm64-v8a.apk
<sha256>  Zync-release-4.0.1-armeabi-v7a.apk
```

The in-app updater verifies the checksum before installation and refuses to install a mismatched file.

### Tests and analysis

```bash
flutter test
dart analyze
```

## Project layout

```text
zync/
├── assets/
│   ├── fonts/               Bundled English artistic fonts
│   ├── icons/               Application icon & camera brand SVG emblems
│   └── recipes/             Built-in NP3 & 1dlut-z30-filters recipe catalogs
├── cloud_assets/pc_preview/ 11 GitHub-hosted Picture Control cloud sample photos + manifest
├── android/                 Android host, USB PTP, BLE, ONNX/ML Kit bridge & C++ RAW/Retouch engines
├── lib/
│   ├── core/                Constants, settings, theme, and utilities
│   ├── protocol/            PTP/IP, USB PTP, and camera driver layers
│   ├── engine/              Transfer, AI, on-device retouch, Picture Control, watermark, video & update logic
│   └── ui/                  Screens, widgets, and adaptive navigation
├── test/                    Unit, widget, and design consistency gate tests
├── docs/                    Protocol and release notes
└── pubspec.yaml
```

The protocol, engine, and UI layers are kept separate. Camera access is exposed through driver interfaces so that additional transports or camera-specific behavior can be added without coupling it to the interface layer.

## Protocol references

The Wi-Fi and USB transports follow the public Picture Transfer Protocol model:

- ISO 15740 / PIMA 15740 for PTP operations, datasets, responses, and USB Bulk-Only containers.
- [gPhoto PTP/IP documentation](http://www.gphoto.org/doc/ptpip.php) for PTP/IP packet types, handshake behavior, and data-phase layout.
- [Android USB Host API](https://developer.android.com/guide/topics/connectivity/usb/host) for USB device discovery, interfaces, endpoints, and bulk transfers.
- [libgphoto2](https://github.com/gphoto/libgphoto2) as a public reference for PTP/IP and Nikon operation behavior.

`docs/protocol-sources.md` contains additional implementation notes. Zync does not copy third-party source code into its protocol implementation.

## Open-source acknowledgements

Thank you to the maintainers and contributors of the projects below. Each project remains the property of its authors and is governed by its own license.

### Core projects and protocol references

| Project | Purpose | License |
| --- | --- | --- |
| [ImageToolbox](https://github.com/T8RIN/ImageToolbox) | Image processing, filters, on-device ONNX model management, LaMa inpainting, and matting architecture reference | Apache-2.0 |
| [Recipe Lab](https://github.com/voxivoid/recipe-lab-sony-pmca) | Color-recipe and film-look data structure reference | GPL-3.0 |
| [Spektrafilm](https://github.com/andreavolpato/spektrafilm) | Standalone native spectral film engine: H&D density curves, DIR couplers, halation, silver-halide grain, print paper rendering | Code GPL-3.0 / profiles CC BY-SA 4.0 |
| [NICO](https://github.com/haecksenwerk/nico) | USB live view, focus-point selection, and exposure property read/write reference | MIT |
| [Shotdeck](https://github.com/Fluoro-Antimonic-Acid/Shotdeck) | Live-view, capture, and object-confirmation behavior reference | GPL-3.0 |
| [OpenCine](https://github.com/erik-sutton95/OpenCine) | Z-series capability tiers, PTP/IP `0x000D` keep-alive probe, `0x9431` chunking, and live-view header telemetry reference | Apache-2.0 |
| [OpenZCine](https://github.com/erik-sutton95/OpenZCine) | Reconnect state machine: per-attempt timeout, total recovery budget, backoff, and storm debouncing reference | Apache-2.0 |
| [digiCamControl](https://github.com/dukus/digiCamControl) | Bracketing sequence generation, parameter restoration, and A-B focus-stacking interaction reference | MIT |
| [airnef](https://github.com/besi/airnef) | Resumable-download validation approach reference; no source code reused | GPL-3.0 |
| [LutCameraPro](https://github.com/laodamanbaout/LutCameraPro-) | PTP/IP live-view and connection-boundary reference | Apache-2.0 |
| [1dlut-z30-filters](https://github.com/haotiandi1011-lgtm/1dlut-z30-filters) | Z 30 tone-curve payload layout, 121 community/tonal recipes, and C1-C9 write-back verification reference | MIT |
| [aero-shutter](https://github.com/subhashraveendran/aero-shutter) | Wi-Fi PTP/IP import behavior reference | MIT |
| [NikonCameraControl](https://github.com/youdangshi/NikonCameraControl) | Android remote-control and transfer flow reference | MIT |
| [SnapBridge-Enhanced](https://github.com/MXWF0/SnapBridge-Enhanced) | Nikon connection flow and interaction reference | No license file currently declared |
| [nsg](https://github.com/hurui200320/nsg) | Nikon protocol and device-capability reference | AGPL-3.0 |
| [libgphoto2](https://github.com/gphoto/libgphoto2) | PTP/IP and Nikon operation-code reference | LGPL-2.1 |
| [ptplibrary](https://github.com/laheller/ptplibrary) | PTP/IP and USB PTP behavior reference | No license file currently declared |
| [ptpip](https://github.com/mmattes/ptpip) | PTP/IP implementation reference | Apache-2.0 |
| [libptp](https://github.com/Fimagena/libptp) | PTP/IP and USB PTP implementation reference | LGPL-2.1 |
| [NikonCopy](https://github.com/Zephyrion-Yuan/NikonCopy) | Android USB OTG PTP file-access reference | No license file currently declared |
| [furble](https://github.com/gkoh/furble) | Nikon BLE shutter control & `0x2007` GPS coordinate sync reference | MIT |
| [nikongeotag](https://github.com/rjmendez/nikongeotag) | Nikon BLE smart-device protocol reference | GPL-3.0 |
| [semi-utils](https://github.com/leslievan/semi-utils) | Camera EXIF watermark template layouts (mat, blur shadow, capsule, brand match & GPS) reference | Apache-2.0 |
| [Copicseal](https://github.com/copicseal/copicseal) | Camera parameter bar, borderless & retro film date-stamp watermark typography reference | Apache-2.0 |
| [PicSeal](https://github.com/pipiqiang/PicSeal) | Camera model detection, brand-styled watermark generation & EXIF preservation reference | MIT |
| [camera-watermark](https://github.com/myWsq/camera-watermark) | Mirrorless/DSLR EXIF watermark composition & customization UX reference | MIT |
| [zf-capture-one-helper](https://github.com/open-nikonz/zf-capture-one-helper) | Nikon Z `_ptp._tcp` Bonjour TXT fields & STA wireless pairing handshake sequence reference | Apache-2.0 |
| [openai-openapi](https://github.com/openai/openai-openapi) | OpenAI-compatible multimodal vision API specification reference for Zync BYOK AI Coach & Grading | MIT |
| [anthropic-sdk-python](https://github.com/anthropics/anthropic-sdk-python) | Anthropic Messages API protocol reference for Zync BYOK AI Coach & Grading | Apache-2.0 |
| [Google Fonts · English Artistic Fonts](https://github.com/google/fonts) | Bundled Playfair Display, Cinzel, Caveat & JetBrains Mono typefaces | SIL OFL-1.1 |
| [LXGW WenKai / Zhuque Fangsong / ZCOOL / Ma Shan Zheng](https://github.com/lxgw/LxgwWenKai) | On-demand cloud Chinese artistic fonts (LXGW WenKai, Zhuque Fangsong, ZCOOL XiaoWei, etc.) | SIL OFL-1.1 |
| [LaMa (Large Mask Inpainting)](https://github.com/advimman/lama) | High-resolution Fourier convolution image inpainting model (on-demand download for AI magic erase) | Apache-2.0 |
| [MODNet](https://github.com/ZHKKKe/MODNet) | Lightweight real-time portrait & hair matting model (on-demand download for aperture bokeh & background swap) | Apache-2.0 |
| [BiRefNet](https://github.com/ZhengPeng7/BiRefNet) | High-precision bilateral dichotomous image segmentation model (on-demand download for universal subject matting) | MIT |

### Picture Control recipes and preview material

| Project | Purpose | License |
| --- | --- | --- |
| [Z30-Recipes](https://github.com/yekong-nasa/Z30-Recipes) | Nikon Z30 PTP/IP (`0x90CC`/`0x90CD`/`0xD200`) Picture Control read/write and NP3/NCP parsing reference | MIT |
| [NikonNP3](https://github.com/Timor88/NikonNP3) | Nikon NP3 creative color recipe collection and category reference | Community-shared |
| [nikon-flexible-color-picture-control](https://github.com/ssssota/nikon-flexible-color-picture-control) | Nikon Flexible Color NP3 (0310) binary offsets and color-mixer structure reference | MIT |
| [Nikon Imaging](https://www.nikon-image.com/) | Sample photographs for approximate Picture Control previews (Z 30 / Z fc / Z f / Z 8) | Nikon sample display terms |
| [Pakutaso](https://www.pakutaso.com/) | Cloud sample photographs (portrait, street, sakura, nature, ocean, starry sky, sunset) for Picture Control preview | Pakutaso free material terms |
| [影视飓风 (YSJF)](https://www.ysjf.com/index) | Landscape and nature sample material acknowledgement | Free sample material terms |

### Runtime and foundational dependencies

| Project | Purpose | License |
| --- | --- | --- |
| [Flutter](https://github.com/flutter/flutter) | Cross-platform UI and runtime | BSD-3-Clause |
| [Dart SDK](https://github.com/dart-lang/sdk) | Dart language and runtime | BSD-3-Clause |
| [LibRaw](https://github.com/LibRaw/LibRaw) | Camera RAW decoding | LGPL-2.1 / CDDL-1.0 |
| [SCUNet](https://github.com/cszn/SCUNet) | Bundled real-photo PSNR weights and full-resolution neural denoising | Apache-2.0 |
| [FFDNet](https://github.com/cszn/FFDNet) | Fast and flexible image denoising algorithm reference for the on-device denoise tool | License not declared |
| [NAFNet](https://github.com/megvii-research/NAFNet) | Image restoration and denoising network architecture reference | [MIT / Apache-2.0 (BasicSR)](https://github.com/megvii-research/NAFNet/blob/main/LICENSE) |
| [MIRNetv2](https://github.com/swz30/MIRNetv2) | Low-light enhancement and image denoising research reference | [Academic Public License (noncommercial)](https://github.com/swz30/MIRNetv2/blob/main/LICENSE.md) |
| [ncnn](https://github.com/Tencent/ncnn) | Android Vulkan/CPU neural-network inference backend reference | BSD-3-Clause |
| [AndroidX Media3](https://github.com/androidx/media) | Video playback, frame extraction, and editing | Apache-2.0 |
| [Kotlin](https://github.com/JetBrains/kotlin) | Android native language and runtime | Apache-2.0 |
| [flutter_svg](https://github.com/dnfield/flutter_svg) | SVG rendering | MIT |
| [image](https://github.com/brendan-duncan/image) | Image encoding and processing | MIT |
| [exif](https://github.com/bigflood/dartexif) | EXIF metadata reading and writing | MIT |
| [crypto](https://github.com/dart-lang/crypto) | SHA-256 and digest algorithms | BSD-3-Clause |
| [intl](https://github.com/dart-lang/i18n) | Internationalization and date formatting | BSD-3-Clause |
| [path_provider](https://github.com/flutter/packages/tree/main/packages/path_provider) | Platform directory resolution | BSD-3-Clause |
| [video_player](https://github.com/flutter/packages/tree/main/packages/video_player) | Video playback support | BSD-3-Clause |
| [archive](https://github.com/brendan-duncan/archive) | ZIP archive extraction for recipe packs & font bundles | MIT |
| [flutter_localizations](https://github.com/flutter/flutter/tree/master/packages/flutter_localizations) | Localization delegates & multi-language resource loading | BSD-3-Clause |
| [animations](https://github.com/flutter/packages/tree/main/packages/animations) | Material motion transitions (FadeThrough / SharedAxis) | BSD-3-Clause |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | On-device neural network inference runtime for Android (XNNPACK) | MIT |
| [Google ML Kit Face Mesh](https://developers.google.com/ml-kit/vision/face-mesh-detection) | Offline 468-point 3D face mesh detection driving portrait retouch & sculpt | Apache-2.0 |
| [PixelTart](https://github.com/pengtiantai2/PixelTart-Public/blob/main/docs/ARCHITECTURE.md) | Workflow reference for refining portrait masks and checking full-resolution results | Design reference |
| [FabSoften](https://research.samsung.com/research-papers/FabSoften-Face-Beautification-via-Dynamic-Skin-Smoothing-Guided) | Research reference for protecting edges and retaining skin texture | Research reference |
| [GPUPixel](https://github.com/pixpark/gpupixel) | Visual reference for portrait smoothing and brightening | Apache-2.0 |
| [RapidRetouch](https://github.com/crispin81/RapidRetouch) | Design reference for frequency separation and local brightening controls | AGPL-3.0 |

Zync 4.1.0 groups verified capture sequences in both the camera card and exported gallery. The workspace saves camera originals locally before processing. It provides video synthesis with playback preview, pixel stacking, and separate star averaging and star-trail modes for up to 512 frames. Pixel stacking can reconstruct a PNG above 100 MP when the original resolution and subpixel coverage are sufficient.

Zync 4.2.0 improves burst detection and composition previews, adds a visual skin mask with manual corrections, and improves background downloads and camera transfer. Android video playback now uses native platform views in the album viewer, video editor and sequence preview to address black-screen playback.

### Camera sequence references

| Project | Reference | Upstream license |
| --- | --- | --- |
| [ExifTool](https://github.com/exiftool/exiftool) | Nikon and EXIF metadata tag reference | Perl Artistic License / GPL |
| [focus-stack](https://github.com/PetteriAimonen/focus-stack) | Focus stacking and frame alignment reference | MIT |
| [OpenCV](https://github.com/opencv/opencv) | Image registration research reference | Apache-2.0 |
| [STScI Drizzle](https://github.com/spacetelescope/drizzle) | Subpixel alignment and astronomical resampling research reference | BSD-3-Clause |
| [Handheld Multi-Frame Super-Resolution](https://github.com/Jamy-L/Handheld-Multi-Frame-Super-Resolution) | Handheld burst super-resolution research reference | MIT |

### Design references

The Zync 4.0.0 interface draws on these published design guidelines.

- [Apple HIG — Materials](https://developer.apple.com/design/human-interface-guidelines/materials) · Liquid Glass and visual separation between content and controls
- [Apple HIG — Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) · Centered floating phone tabs above scrolling content
- [Apple HIG — Designing for iPhone Duo](https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo) · Right-side vertical tablet navigation and dedicated control space
- [Android Developers — Canonical layouts](https://developer.android.com/develop/ui/compose/layouts/adaptive/canonical-layouts) · Adaptive gallery list-detail and editor supporting panes

The same acknowledgement data is available in the app under **Settings → About Zync → Project & Licenses → Open-source Acknowledgements**. Projects without a declared license are listed for transparency and are not described as open source.

## Contributors

- [sa1to-asuka](https://github.com/sa1to-asuka) — author and maintainer
- Claude (Anthropic) — AI pair-programming assistant for implementation, tests, and documentation

## License

Zync is released under the [MIT License](LICENSE). Issues and pull requests are welcome at <https://github.com/sa1to-asuka/Zync>.
