# Ultimate PDF Compressor — Android qpdf integration scaffold

Native Kotlin Android project for offline PDF optimization.

## Current capabilities
- Android Storage Access Framework input and output.
- Copies source PDFs to app-private cache using a 1 MiB streaming buffer.
- Does not overwrite the original.
- Invokes a bundled Android qpdf executable when one is supplied for the device ABI.
- Uses object-stream generation, generalized stream decoding, Flate recompression and compression level 9.
- Runs `qpdf --check` on the generated PDF before offering it for export.
- Reports original/output sizes and whether the result is smaller.

## Important status and limitations
**The source project now contains a GitHub Actions build script for qpdf ARM64.** The workflow attempts to compile qpdf 12.4.4 and libjpeg-turbo 3.1.3 with the Android NDK, then places the executable in the APK assets. The binary is generated during CI, not checked into this ZIP. To build locally, install Android NDK/CMake and run `bash scripts/build-qpdf-android-arm64.sh`. To supply a prebuilt binary manually, place it in:
- `app/src/main/assets/qpdf/arm64-v8a/qpdf`
- `app/src/main/assets/qpdf/armeabi-v7a/qpdf`
- `app/src/main/assets/qpdf/x86_64/qpdf`

The app copies the matching asset to private storage at runtime. The workflow targets ARM64 only; add equivalent builds for other ABIs before distributing to those devices. A desktop Linux qpdf binary will not work on Android.

`qpdf --check` validates PDF syntax/structure; it does **not** prove decoded image pixels are identical. The app therefore does not claim forensic image-identity verification. The qpdf operation does not request downsampling or JPEG conversion, but strict pixel-by-pixel validation remains a planned feature.

## Build
1. Open the project in Android Studio.
2. Install Android SDK Platform 35 and JDK 17.
3. Sync Gradle.
4. Build > Build APK(s).
5. Debug APK: `app/build/outputs/apk/debug/app-debug.apk`.

GitHub Actions uses the Android SDK preinstalled on the Ubuntu 24.04 runner (avoiding the retired `sdkmanager tools` setup call), installs the required platform/NDK/CMake packages, cross-compiles qpdf for Android ARM64, then builds and uploads the debug APK. The first CI run is the real validation of the cross-build script; this archive has not been run through GitHub Actions.

## Compression behavior
Command used:
```bash
qpdf --object-streams=generate --compress-streams=y \
  --decode-level=generalized --recompress-flate --compression-level=9 \
  input.pdf output.pdf
qpdf --check output.pdf
```

This can reduce eligible PDF streams and object overhead. JPEG/JPX image streams are not transcoded to lower quality. Already compressed images may not shrink. The output may be larger; compare sizes and retain the original.

## Planned next steps
1. Reproducible qpdf Android builds for supported ABIs.
2. Package qpdf and required shared libraries automatically in CI.
3. Add decoded-image extraction and pixel-level verification for supported image filters.
4. Keep output only when verification passes and the result is smaller.
5. Add batch queue, cancellation, progress reporting, and detailed reports.
