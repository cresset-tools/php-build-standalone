#!/usr/bin/env bash
# Build mailparse.so/.dylib (the mailparse PECL extension) against our just-built PHP.
# See php/mailparse.nix.
#
# phpize + configure + make + staged install, with the resulting .so
# copied into this dep's $out so tarball-extension.nix can package it as a
# separately addressable extension artifact (same shape as build-ssh2.sh).

set -euo pipefail

: "${PBS_SRC_MAILPARSE:?}"
: "${PBS_VER_MAILPARSE:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?mailparse needs the PHP derivation for phpize/php-config}"

src_dir="$PBS_SOURCES/mailparse-${PBS_VER_MAILPARSE}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_MAILPARSE" -C "$PBS_SOURCES"
cd "$src_dir"

"$PBS_DEP_PHP/bin/phpize"

./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --enable-mailparse

make -j"$NIX_BUILD_CORES"

# php-config reports PHP's $out as extension_dir; stage the install and
# copy the module into this derivation's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

so="$(find "$PBS_DEPS/__staging" -name mailparse.so -type f | head -1)"
if [ -z "$so" ]; then
  echo "FATAL: mailparse.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" mailparse.so
echo "mailparse OK ($rel)"
