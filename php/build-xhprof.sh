#!/usr/bin/env bash
# Build xhprof.so/.dylib (the xhprof PECL extension) against our just-built PHP.
# See php/xhprof.nix.
#
# phpize + configure + make + staged install, with the resulting .so
# copied into this dep's $out so tarball-extension.nix can package it as a
# separately addressable extension artifact (same shape as build-ssh2.sh).
#
# The extension sources live in extension/ inside the tarball, next to
# the PHP report UI, so phpize runs there.

set -euo pipefail

: "${PBS_SRC_XHPROF:?}"
: "${PBS_VER_XHPROF:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?xhprof needs the PHP derivation for phpize/php-config}"

src_dir="$PBS_SOURCES/xhprof-${PBS_VER_XHPROF}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_XHPROF" -C "$PBS_SOURCES"
cd "$src_dir/extension"

"$PBS_DEP_PHP/bin/phpize"

./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --enable-xhprof

make -j"$NIX_BUILD_CORES"

# php-config reports PHP's $out as extension_dir; stage the install and
# copy the module into this derivation's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

so="$(find "$PBS_DEPS/__staging" -name xhprof.so -type f | head -1)"
if [ -z "$so" ]; then
  echo "FATAL: xhprof.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" xhprof.so
echo "xhprof OK ($rel)"
