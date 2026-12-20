#!/usr/bin/env bash
set -euo pipefail

# Reproducible ARM64 Android qpdf CLI build.
# Run from repository root in GitHub Actions with Android NDK + CMake installed.

ROOT="$PWD"
WORK="$ROOT/.native-build"
NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK:-}}"
ABI="arm64-v8a"
API="26"

if [[ -z "$NDK" || ! -f "$NDK/build/cmake/android.toolchain.cmake" ]]; then
  echo "ANDROID_NDK_HOME must point to an installed Android NDK" >&2
  exit 2
fi

rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

git clone --depth 1 --branch 3.1.3 https://github.com/libjpeg-turbo/libjpeg-turbo.git
git clone --depth 1 --branch v12.4.3 https://github.com/qpdf/qpdf.git

JPEG="$WORK/libjpeg-turbo"
QPDF="$WORK/qpdf"
PREFIX="$WORK/prefix"
TOOLCHAIN="$NDK/build/cmake/android.toolchain.cmake"

cmake -S "$JPEG" -B "$JPEG/build-android" \
  -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
  -DANDROID_ABI="$ABI" \
  -DANDROID_PLATFORM="android-$API" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DENABLE_STATIC=ON \
  -DENABLE_SHARED=OFF \
  -DWITH_TURBOJPEG=OFF \
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON

cmake --build "$JPEG/build-android" --parallel
cmake --install "$JPEG/build-android"

cmake -S "$QPDF" -B "$QPDF/build-android" \
  -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN" \
  -DANDROID_ABI="$ABI" \
  -DANDROID_PLATFORM="android-$API" \
  -DCMAKE_C_COMPILER_TARGET="aarch64-linux-android$API" \
  -DCMAKE_CXX_COMPILER_TARGET="aarch64-linux-android$API" \
  -DCMAKE_VERBOSE_MAKEFILE=ON \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_PREFIX_PATH="$PREFIX" \
  -DCMAKE_FIND_ROOT_PATH="$PREFIX" \
  -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
  -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY \
  -DUSE_IMPLICIT_CRYPTO=OFF \
  -DREQUIRE_CRYPTO_NATIVE=ON \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_DOC=OFF \
  -DINSTALL_MANUAL=OFF \
  -DINSTALL_EXAMPLES=OFF \
  -DINSTALL_PKGCONFIG=OFF \
  -DINSTALL_CMAKE_PACKAGE=OFF

cmake --build "$QPDF/build-android" --target qpdf --parallel --verbose
mkdir -p "$ROOT/app/src/main/assets/qpdf/$ABI"
cp "$QPDF/build-android/qpdf/qpdf" "$ROOT/app/src/main/assets/qpdf/$ABI/qpdf"
chmod 755 "$ROOT/app/src/main/assets/qpdf/$ABI/qpdf"

file "$ROOT/app/src/main/assets/qpdf/$ABI/qpdf"
