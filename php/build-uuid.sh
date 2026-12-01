#!/usr/bin/env bash
# Build uuid.so/.dylib (the uuid PECL extension) against our just-built PHP.
# See php/uuid.nix.
#
# phpize + configure + make + staged install, with the resulting .so
# copied into this dep's $out so tarball-extension.nix can package it as a
# separately addressable extension artifact (same shape as build-ssh2.sh).
#
# config.m4 looks for <prefix>/include/uuid/uuid.h in --with-uuid's
# prefix and then /usr/local and /usr, and links -luuid; the bundled
# prefix is always passed so the host's copy is never found first.

set -euo pipefail

: "${PBS_SRC_UUID:?}"
: "${PBS_VER_UUID:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?uuid needs the PHP derivation for phpize/php-config}"
: "${PBS_DEP_LIBUUID:?uuid needs libuuid}"

src_dir="$PBS_SOURCES/uuid-${PBS_VER_UUID}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_UUID" -C "$PBS_SOURCES"
cd "$src_dir"

"$PBS_DEP_PHP/bin/phpize"

# config.m4's PHP_CHECK_FUNC_LIB probes for the optional functions
# (uuid_type, uuid_variant, uuid_time, uuid_generate_md5/sha1) link a
# test program against -luuid and then *run* it. The bundled libuuid is
# not on any default search path, so without this the run fails, the
# probe reports "yes" from the link step anyway, and every optional
# function is silently compiled out.
env "$PBS_RPATH_VAR=$PBS_DEP_LIBUUID/lib" ./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --with-uuid="$PBS_DEP_LIBUUID"

for _def in HAVE_UUID_TYPE HAVE_UUID_VARIANT HAVE_UUID_TIME \
            HAVE_UUID_GENERATE_MD5 HAVE_UUID_GENERATE_SHA1; do
  grep -q "^#define $_def 1" config.h \
    || { echo "FATAL: $_def not defined — the libuuid probe failed" >&2; exit 1; }
done

make -j"$NIX_BUILD_CORES"

# php-config reports PHP's $out as extension_dir; stage the install and
# copy the module into this derivation's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

so="$(find "$PBS_DEPS/__staging" -name uuid.so -type f | head -1)"
if [ -z "$so" ]; then
  echo "FATAL: uuid.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" uuid.so
echo "uuid OK ($rel)"
