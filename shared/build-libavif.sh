#!/usr/bin/env bash
# Build libavif as a shared library into ${PBS_DEPS}, with libaom as its
# only codec (AVIF_CODEC_AOM=SYSTEM: found through aom.pc).
#
# Every other optional input is off explicitly — libyuv and libsharpyuv
# would otherwise be picked up from the host if present, and the apps
# want libjpeg/libpng/zlib we do not need here. gd does its own RGB<->YUV
# conversion through libavif's built-in fallback path.

set -euo pipefail

: "${PBS_SRC_LIBAVIF:?}"
: "${PBS_VER_LIBAVIF:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_LIBAOM:?libavif needs libaom}"

src_dir="$PBS_SOURCES/libavif-${PBS_VER_LIBAVIF}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_LIBAVIF" -C "$PBS_SOURCES"
cd "$src_dir"

export PKG_CONFIG_PATH="$PBS_DEP_LIBAOM/lib/pkgconfig"

mkdir -p build
cd build
cmake -G "Unix Makefiles" \
  -DCMAKE_INSTALL_PREFIX="$PBS_DEPS" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-}" \
  -DBUILD_SHARED_LIBS=ON \
  -DAVIF_CODEC_AOM=SYSTEM \
  -DAVIF_CODEC_AOM_DECODE=ON \
  -DAVIF_CODEC_AOM_ENCODE=ON \
  -DAVIF_CODEC_DAV1D=OFF \
  -DAVIF_CODEC_LIBGAV1=OFF \
  -DAVIF_CODEC_RAV1E=OFF \
  -DAVIF_CODEC_SVT=OFF \
  -DAVIF_CODEC_AVM=OFF \
  -DAVIF_LIBYUV=OFF \
  -DAVIF_LIBSHARPYUV=OFF \
  -DAVIF_LIBXML2=OFF \
  -DAVIF_JPEG=OFF \
  -DAVIF_ZLIBPNG=OFF \
  -DAVIF_BUILD_APPS=OFF \
  -DAVIF_BUILD_TESTS=OFF \
  -DAVIF_BUILD_EXAMPLES=OFF \
  ..

make -j"$NIX_BUILD_CORES"
make install

rm -rf "$PBS_DEPS/bin" "$PBS_DEPS/lib/cmake" "$PBS_DEPS/share"

lib="$PBS_DEPS/lib/libavif.${PBS_LIB_EXT}"
[ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
[ -e "$PBS_DEPS/lib/pkgconfig/libavif.pc" ] || { echo "FATAL: libavif.pc not produced — PHP's --with-avif uses pkg-config" >&2; exit 1; }
pbs_audit_lib "$lib" libavif
echo "libavif OK"
