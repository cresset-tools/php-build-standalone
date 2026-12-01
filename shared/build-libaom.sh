#!/usr/bin/env bash
# Build libaom as a shared library into ${PBS_DEPS}.
#
# Library only: apps (aomenc/aomdec), examples, tools, tests, test data
# and docs are off (the tests would otherwise download test vectors at
# configure time; aomenc does not even compile against musl, which hides
# ftello/fseeko without _LARGEFILE64_SOURCE). ENABLE_APPS is its own
# switch, separate from ENABLE_EXAMPLES. CPU features are detected at
# runtime, so one build serves every x86_64 / aarch64 machine.
#
# Darwin: aom enables CMake's ASM language for the arm64 kernels, and
# CMake 4's CMakeFindBinUtils then insists on finding install_name_tool,
# which the toolchain does not put on PATH. Point it at the system one,
# the same binary mkDep's Darwin post-build hook uses.

set -euo pipefail

: "${PBS_SRC_LIBAOM:?}"
: "${PBS_VER_LIBAOM:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"

src_dir="$PBS_SOURCES/libaom-${PBS_VER_LIBAOM}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_LIBAOM" -C "$PBS_SOURCES"

darwin_args=()
if [ "$(uname -s)" = Darwin ]; then
  darwin_args+=(-DCMAKE_INSTALL_NAME_TOOL=/usr/bin/install_name_tool)
fi

# aom refuses in-source builds.
build_dir="$PBS_SOURCES/libaom-build"
rm -rf "$build_dir"
mkdir -p "$build_dir"
cd "$build_dir"
cmake -G "Unix Makefiles" \
  -DCMAKE_INSTALL_PREFIX="$PBS_DEPS" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_INSTALL_INCLUDEDIR=include \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-}" \
  -DBUILD_SHARED_LIBS=ON \
  -DENABLE_APPS=OFF \
  -DENABLE_DOCS=OFF \
  -DENABLE_EXAMPLES=OFF \
  -DENABLE_TESTS=OFF \
  -DENABLE_TESTDATA=OFF \
  -DENABLE_TOOLS=OFF \
  -DCONFIG_RUNTIME_CPU_DETECT=1 \
  "${darwin_args[@]}" \
  "$src_dir"

make -j"$NIX_BUILD_CORES"
make install

rm -rf "$PBS_DEPS/bin" "$PBS_DEPS/lib/cmake" "$PBS_DEPS/share"
rm -f "$PBS_DEPS/lib"/*.a

lib="$PBS_DEPS/lib/libaom.${PBS_LIB_EXT}"
[ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
[ -e "$PBS_DEPS/lib/pkgconfig/aom.pc" ] || { echo "FATAL: aom.pc not produced — libavif finds aom via pkg-config" >&2; exit 1; }
pbs_audit_lib "$lib" libaom
echo "libaom OK"
