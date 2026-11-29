#!/usr/bin/env bash
# Build libde265 as a shared library into ${PBS_DEPS}.
# HEVC decoder backend for libheif. 1.1.0 dropped the autotools build,
# so this is CMake.
#
# Decode-only: the encoder and every tool (dec265, sherlock265, the
# internal development tools, fuzzers) stay off. SDL is turned off
# explicitly; find_package(SDL2) would otherwise pick up a host copy.
# SIMD stays on: the SSE4.1/AVX2/AVX-512 kernels are compiled per
# file and chosen by CPU detection at runtime, as in the autotools build.

set -euo pipefail

: "${PBS_SRC_LIBDE265:?}"
: "${PBS_VER_LIBDE265:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"

src_dir="$PBS_SOURCES/libde265-${PBS_VER_LIBDE265}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_LIBDE265" -C "$PBS_SOURCES"
cd "$src_dir"

mkdir -p build
cd build
cmake -G "Unix Makefiles" \
  -DCMAKE_INSTALL_PREFIX="$PBS_DEPS" \
  -DCMAKE_INSTALL_LIBDIR="$PBS_DEPS/lib" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-}" \
  -DBUILD_SHARED_LIBS=ON \
  -DENABLE_DECODER=OFF \
  -DENABLE_ENCODER=OFF \
  -DENABLE_SHERLOCK265=OFF \
  -DENABLE_INTERNAL_DEVELOPMENT_TOOLS=OFF \
  -DWITH_FUZZERS=OFF \
  -DENABLE_SDL=OFF \
  ..

make -j"$NIX_BUILD_CORES"
make install

rm -rf "$PBS_DEPS/bin"
rm -rf "$PBS_DEPS/lib/cmake"
rm -rf "$PBS_DEPS/share"

lib="$PBS_DEPS/lib/libde265.${PBS_LIB_EXT}"
[ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
pbs_audit_lib "$lib" libde265
echo "libde265 OK"
