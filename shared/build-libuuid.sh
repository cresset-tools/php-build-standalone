#!/usr/bin/env bash
# Build libuuid (and nothing else) out of the util-linux tarball into
# ${PBS_DEPS}. --disable-all-programs turns every program and library off;
# --enable-libuuid turns the one we want back on.

set -euo pipefail

: "${PBS_SRC_LIBUUID:?}"
: "${PBS_VER_LIBUUID:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"

src_dir="$PBS_SOURCES/util-linux-${PBS_VER_LIBUUID}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_LIBUUID" -C "$PBS_SOURCES"
cd "$src_dir"

./configure \
  --prefix="$PBS_DEPS" \
  --libdir="$PBS_DEPS/lib" \
  --disable-static \
  --enable-shared \
  --disable-all-programs \
  --enable-libuuid \
  --disable-nls \
  --disable-bash-completion \
  --disable-asciidoc \
  --disable-poman \
  --without-python \
  --without-systemd \
  --without-udev \
  --without-ncursesw \
  --without-ncurses \
  --without-tinfo \
  --without-readline \
  --without-cryptsetup

make -j"$NIX_BUILD_CORES"
make install

# Man pages are off (no asciidoctor); share/ only holds leftovers.
rm -rf "$PBS_DEPS/share" "$PBS_DEPS/bin" "$PBS_DEPS/sbin" "$PBS_DEPS/lib"/*.la

lib="$PBS_DEPS/lib/libuuid.${PBS_LIB_EXT}"
[ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
[ -e "$PBS_DEPS/include/uuid/uuid.h" ] || { echo "FATAL: uuid/uuid.h not installed" >&2; exit 1; }
pbs_audit_lib "$lib" libuuid
echo "libuuid OK"
