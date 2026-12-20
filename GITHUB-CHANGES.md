# GitHub changes (v7)

## Edited
- `.github/workflows/android.yml`: pin Gradle 8.10.2 (no wrapper in repo; AGP 8.7.3 needs >= 8.9), put SDK CMake 3.31.6 + Ninja on PATH, upload native build logs even on failure, timeout, least-privilege permissions.
- `scripts/build-qpdf-android-arm64.sh`: qpdf finds zlib/libjpeg via pkg-config, which returned the HOST x86_64 zlib and missed ARM64 libjpeg. Now uses an isolated pkg-config dir with ARM64-only zlib.pc/libjpeg.pc, plus Ninja, per-step logs and diagnostics.
- `.gitignore`: had literal `\n` text on one line, so nothing was ignored.
- `MainActivity.kt`: `\\n` showed as literal "\n" in the UI.
- README/assets README: qpdf version now matches the script (12.4.3).

## Not yet verified
No NDK build could be run here. If it still fails, download the `native-build-logs` artifact and send `05-qpdf-build.log`.
