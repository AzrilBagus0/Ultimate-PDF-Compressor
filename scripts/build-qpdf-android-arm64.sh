#!/usr/bin/env bash
set -euo pipefail

# Reproducible ARM64 Android qpdf CLI build (run from repo root).

ROOT="$PWD"
WORK="$ROOT/.native-build"
LOGS="$ROOT/native-build-logs"
NDK="${ANDROID_NDK_HOME:-${ANDROID_NDK:-}}"
ABI="arm64-v8a"
API="26"
QPDF_TAG="v12.4.3"
JPEG_TAG="3.1.3"

if [[ -z "$NDK" || ! -f "$NDK/build/cmake/android.toolchain.cmake" ]]; then
  echo "ANDROID_NDK_HOME must point to an installed Android NDK" >&2
  exit 2
fi

rm -rf "$WORK" "$LOGS"
mkdir -p "$WORK" "$LOGS"

# On any failure: show the tail of the log and list every object/archive that
# is NOT aarch64 (the lld "--fix-cortex-a53-843419 ... AArch64 targets" error
# means something in the link is the wrong architecture).
diagnose() {
  echo "::group::Build failed - diagnostics"
  for f in "$LOGS"/*.log; do
    [[ -f "$f" ]] && { echo "--- tail of $f"; tail -n 60 "$f"; }
  done
  echo "--- non-aarch64 object files:"
  find "$WORK" -name '*.o' -print0 2>/dev/null \
    | xargs -0 -r file 2>/dev/null | grep -v -i 'aarch64' | head -n 40 || true
  echo "--- CMake cache compiler/linker settings:"
  grep -E 'CMAKE_(C|CXX)_COMPILER:|CMAKE_(C|CXX)_COMPILER_TARGET|CMAKE_EXE_LINKER_FLAGS|CMAKE_SYSTEM_PROCESSOR|ANDROID_ABI|JPEG_|ZLIB_' \
    "$WORK"/qpdf/build-android/CMakeCache.txt 2>/dev/null | head -n 40 || true
  echo "::endgroup::"
}
trap diagnose ERR

cd "$WORK"
git clone --depth 1 --branch "$JPEG_TAG" https://github.com/libjpeg-turbo/libjpeg-turbo.git
git clone --depth 1 --branch "$QPDF_TAG"  https://github.com/qpdf/qpdf.git

JPEG="$WORK/libjpeg-turbo"
QPDF="$WORK/qpdf"
PREFIX="$WORK/prefix"
TOOLCHAIN="$NDK/build/cmake/android.toolchain.cmake"

COMMON=(
  -G Ninja
  -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN"
  -DANDROID_ABI="$ABI"
  -DANDROID_PLATFORM="android-$API"
  -DANDROID_STL=c++_static
  -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_INSTALL_PREFIX="$PREFIX"
  -DCMAKE_POSITION_INDEPENDENT_CODE=ON
)

# --- libjpeg-turbo (static) ---
cmake -S "$JPEG" -B "$JPEG/build-android" "${COMMON[@]}" \
  -DENABLE_STATIC=ON -DENABLE_SHARED=OFF -DWITH_TURBOJPEG=OFF \
  2>&1 | tee "$LOGS/01-jpeg-configure.log"
cmake --build "$JPEG/build-android" 2>&1 | tee "$LOGS/02-jpeg-build.log"
cmake --install "$JPEG/build-android" 2>&1 | tee "$LOGS/03-jpeg-install.log"

# --- qpdf CLI ---
# Root cause of the earlier "--fix-cortex-a53-843419 is only supported on AArch64"
# error: qpdf's CMake resolved zlib to the HOST library (/usr/lib/x86_64-linux-gnu)
# and added it to the ARM64 link. So zlib/jpeg are pinned explicitly to the NDK
# sysroot / our ARM64 prefix, and CMAKE_FIND_ROOT_PATH is NOT overridden.
SYSROOT="$NDK/toolchains/llvm/prebuilt/linux-x86_64/sysroot"
ZLIB_A="$SYSROOT/usr/lib/aarch64-linux-android/libz.a"
ZLIB_SO="$SYSROOT/usr/lib/aarch64-linux-android/$API/libz.so"
if   [[ -f "$ZLIB_A"  ]]; then ZLIB_LIB="$ZLIB_A"
elif [[ -f "$ZLIB_SO" ]]; then ZLIB_LIB="$ZLIB_SO"
else echo "NDK zlib not found under $SYSROOT" >&2; exit 4; fi
JPEG_LIB="$PREFIX/lib/libjpeg.a"
[[ -f "$JPEG_LIB" ]] || { echo "ARM64 libjpeg not found: $JPEG_LIB" >&2; exit 4; }

# qpdf locates zlib/libjpeg through pkg-config. On the runner that returns the HOST
# x86_64 zlib and cannot see our ARM64 libjpeg, so give pkg-config an isolated search
# dir that only contains ARM64 .pc files.
PC="$WORK/pkgconfig"
mkdir -p "$PC"
cp "$PREFIX"/lib/pkgconfig/*.pc "$PC/" 2>/dev/null || true
cat > "$PC/zlib.pc" <<PCEOF
prefix=$SYSROOT/usr
libdir=$(dirname "$ZLIB_LIB")
includedir=$SYSROOT/usr/include

Name: zlib
Description: zlib compression library (Android NDK sysroot)
Version: 1.3.1
Libs: -L\${libdir} -lz
Cflags: -I\${includedir}
PCEOF
[[ -f "$PC/libjpeg.pc" ]] || cat > "$PC/libjpeg.pc" <<PCEOF
prefix=$PREFIX
libdir=$PREFIX/lib
includedir=$PREFIX/include

Name: libjpeg
Description: libjpeg-turbo (ARM64)
Version: $JPEG_TAG
Libs: -L\${libdir} -ljpeg
Cflags: -I\${includedir}
PCEOF
echo "--- pkg-config files:"; ls "$PC"; cat "$PC/zlib.pc"

export PKG_CONFIG_LIBDIR="$PC"
export PKG_CONFIG_PATH=""

cmake -S "$QPDF" -B "$QPDF/build-android" "${COMMON[@]}" \
  -DZLIB_LIBRARY="$ZLIB_LIB" \
  -DZLIB_INCLUDE_DIR="$SYSROOT/usr/include" \
  -DZLIB_LIB_PATH="$ZLIB_LIB" \
  -DZLIB_H_PATH="$SYSROOT/usr/include" \
  -DJPEG_LIBRARY="$JPEG_LIB" \
  -DJPEG_INCLUDE_DIR="$PREFIX/include" \
  -DLIBJPEG_LIB_PATH="$JPEG_LIB" \
  -DLIBJPEG_H_PATH="$PREFIX/include" \
  -DUSE_IMPLICIT_CRYPTO=OFF \
  -DREQUIRE_CRYPTO_NATIVE=ON \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_DOC=OFF \
  -DINSTALL_MANUAL=OFF \
  -DINSTALL_EXAMPLES=OFF \
  -DINSTALL_PKGCONFIG=OFF \
  -DINSTALL_CMAKE_PACKAGE=OFF \
  2>&1 | tee "$LOGS/04-qpdf-configure.log"

# Fail early if any host (x86_64) path leaked into the configuration.
if grep -i -E 'zlib|jpeg' "$QPDF/build-android/CMakeCache.txt" | grep -q 'x86_64-linux-gnu'; then
  echo "Host x86_64 zlib/jpeg path leaked into the Android configuration:" >&2
  grep -i -E 'zlib|jpeg' "$QPDF/build-android/CMakeCache.txt" | grep 'x86_64-linux-gnu' >&2
  exit 5
fi

cmake --build "$QPDF/build-android" --target qpdf --verbose 2>&1 | tee "$LOGS/05-qpdf-build.log"

OUT="$ROOT/app/src/main/jniLibs/$ABI"
mkdir -p "$OUT"
cp "$QPDF/build-android/qpdf/qpdf" "$OUT/libqpdf.so"
chmod 755 "$OUT/libqpdf.so"

file "$OUT/libqpdf.so" | tee "$LOGS/06-result.log"
file "$OUT/libqpdf.so" | grep -qi 'aarch64' || { echo "Built qpdf is not aarch64!" >&2; exit 3; }
