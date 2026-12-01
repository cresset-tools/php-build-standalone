#!/usr/bin/env bash
# Build brotli.so/.dylib (the brotli PECL extension) against our just-built PHP.
# See php/brotli.nix.
#
# phpize + configure + make + staged install, with the resulting .so
# copied into this dep's $out so tarball-extension.nix can package it as a
# separately addressable extension artifact (same shape as build-ssh2.sh).
#
# Without --with-libbrotli, config.m4 compiles the vendored brotli/c
# sources into brotli.so. Its APCu serializer hook is keyed on apcu's
# header being in PHP's include dir, which it never is here.

set -euo pipefail

: "${PBS_SRC_BROTLI:?}"
: "${PBS_VER_BROTLI:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?brotli needs the PHP derivation for phpize/php-config}"

src_dir="$PBS_SOURCES/brotli-${PBS_VER_BROTLI}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_BROTLI" -C "$PBS_SOURCES"
cd "$src_dir"

"$PBS_DEP_PHP/bin/phpize"

./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --enable-brotli

make -j"$NIX_BUILD_CORES"

# php-config reports PHP's $out as extension_dir; stage the install and
# copy the module into this derivation's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

so="$(find "$PBS_DEPS/__staging" -name brotli.so -type f | head -1)"
if [ -z "$so" ]; then
  echo "FATAL: brotli.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" brotli.so
echo "brotli OK ($rel)"
