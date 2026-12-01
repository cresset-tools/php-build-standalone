#!/usr/bin/env bash
# Build yaml.so/.dylib (the yaml PECL extension) against our just-built PHP.
# See php/yaml.nix.
#
# phpize + configure + make + staged install, with the resulting .so
# copied into this dep's $out so tarball-extension.nix can package it as a
# separately addressable extension artifact (same shape as build-ssh2.sh).
#
# config.m4 probes --with-yaml=<prefix> for include/yaml.h and links
# -lyaml from <prefix>/lib; without a prefix it scans /usr/local and /usr,
# so the bundled prefix is always passed.

set -euo pipefail

: "${PBS_SRC_YAML:?}"
: "${PBS_VER_YAML:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?yaml needs the PHP derivation for phpize/php-config}"
: "${PBS_DEP_LIBYAML:?yaml needs libyaml}"

src_dir="$PBS_SOURCES/yaml-${PBS_VER_YAML}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_YAML" -C "$PBS_SOURCES"
cd "$src_dir"

"$PBS_DEP_PHP/bin/phpize"

./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --with-yaml="$PBS_DEP_LIBYAML"

make -j"$NIX_BUILD_CORES"

# php-config reports PHP's $out as extension_dir; stage the install and
# copy the module into this derivation's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

so="$(find "$PBS_DEPS/__staging" -name yaml.so -type f | head -1)"
if [ -z "$so" ]; then
  echo "FATAL: yaml.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" yaml.so
echo "yaml OK ($rel)"
