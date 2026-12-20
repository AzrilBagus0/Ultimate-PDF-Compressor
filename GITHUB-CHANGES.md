# GitHub changes for this revision

## Edited
- `scripts/build-qpdf-android-arm64.sh`
  - Explicitly sets the qpdf C and C++ compiler target to `aarch64-linux-android26` for the ARM64 Android build.
  - Enables verbose qpdf build output so any remaining linker failure exposes the complete link command in Actions logs.

## Added
- No new files.

## Deleted
- No files.

## Verification status
- The uploaded Actions log showed qpdf's static library built, then the qpdf executable link failed with `--fix-cortex-a53-843419 is only supported on AArch64 targets`.
- This change explicitly sets the Clang target triple and adds diagnostics. It has not yet been verified by a successful GitHub Actions run.
