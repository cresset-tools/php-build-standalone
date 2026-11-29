#!/usr/bin/env bash
# Build mongodb.so/.dylib (the mongodb PECL extension) against our
# just-built PHP and the bundled openssl, zlib and libzstd. See
# php/mongodb.nix.
#
# Mirrors build-ssh2.sh: phpize + configure + make + staged install,
# with the resulting .so copied into this dep's $out so
# tarball-extension.nix can package it as a separately addressable
# extension artifact.
#
# Every libmongoc feature probe defaults to `auto`, which would quietly
# follow whatever the build host has, so each one is pinned:
#   --with-mongodb-system-libs=no   compile the vendored libmongoc /
#                                   libbson / libmongocrypt in
#   --with-mongodb-ssl=openssl      the bundled openssl on both Linux and
#                                   Darwin (not Secure Transport), so TLS
#                                   behaves the same on every target
#   --with-mongodb-zlib=system      bundled zlib via pkg-config
#   --with-mongodb-zstd=yes         bundled libzstd via pkg-config
#   --with-mongodb-snappy=no        no bundled libsnappy (php-ext-snappy
#                                   vendors its own copy)
#   --with-mongodb-sasl=no          GSSAPI/Kerberos needs cyrus-sasl, which
#                                   is not bundled; SCRAM and X.509 auth
#                                   need only openssl
#   --with-mongodb-client-side-encryption=yes
#                                   the vendored libmongocrypt, on openssl
# After configure, the generated mongoc-config.h is checked so a probe
# that silently fell through cannot ship.

set -euo pipefail

: "${PBS_SRC_MONGODB:?}"
: "${PBS_VER_MONGODB:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_PHP:?mongodb needs the PHP derivation for phpize/php-config}"
: "${PBS_DEP_OPENSSL:?mongodb needs the bundled openssl}"
: "${PBS_DEP_ZLIB:?mongodb needs the bundled zlib}"
: "${PBS_DEP_ZSTD:?mongodb needs the bundled zstd}"

src_dir="$PBS_SOURCES/mongodb-${PBS_VER_MONGODB}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_MONGODB" -C "$PBS_SOURCES"
cd "$src_dir"

# libmongoc's accept() prototype probe (ax_prototype.m4) compiles each
# candidate with CPPFLAGS="-Werror". On Darwin our clang wrapper carries
# link-side flags (-Wl,-headerpad_max_install_names) that clang reports
# as unused on a compile-only step, so every candidate fails and configure
# stops with "accept unable to find a working combination".
# -Qunused-arguments suppresses that warning's emission, as in
# build-opentelemetry.sh and build-spx.sh. Linux's wrapper already bakes in
# -Wno-unused-command-line-argument, so this is Darwin-only.
if [ -n "${MACOSX_DEPLOYMENT_TARGET:-}" ]; then
  export CFLAGS="${CFLAGS:-} -Qunused-arguments"
fi

export PKG_CONFIG_PATH="$PBS_DEP_OPENSSL/lib/pkgconfig:$PBS_DEP_ZLIB/lib/pkgconfig:$PBS_DEP_ZSTD/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"

"$PBS_DEP_PHP/bin/phpize"

./configure \
  --with-php-config="$PBS_DEP_PHP/bin/php-config" \
  --enable-mongodb \
  --with-mongodb-system-libs=no \
  --with-mongodb-ssl=openssl \
  --with-mongodb-zlib=system \
  --with-mongodb-zstd=yes \
  --with-mongodb-snappy=no \
  --with-mongodb-sasl=no \
  --with-mongodb-client-side-encryption=yes

cfg="$(find . -name mongoc-config.h -path '*/mongoc/*' -not -name '*.in' | head -1)"
[ -n "$cfg" ] || { echo "FATAL: mongoc-config.h not generated" >&2; exit 1; }
for def in MONGOC_ENABLE_SSL_OPENSSL MONGOC_ENABLE_CRYPTO_LIBCRYPTO \
           MONGOC_ENABLE_COMPRESSION_ZLIB MONGOC_ENABLE_COMPRESSION_ZSTD \
           MONGOC_ENABLE_CLIENT_SIDE_ENCRYPTION; do
  grep -Eq "^#define ${def} 1\$" "$cfg" \
    || { echo "FATAL: $def is not enabled in $cfg" >&2; grep -E "${def}" "$cfg" >&2 || true; exit 1; }
done

make -j"$NIX_BUILD_CORES"

# Same staged-install dance as build-imagick.sh: php-config reports
# PHP's $out as extension_dir, but we install into mongodb's own $out.
make install INSTALL_ROOT="$PBS_DEPS/__staging"

mongodb_so="$(find "$PBS_DEPS/__staging" -name mongodb.so -type f | head -1)"
if [ -z "$mongodb_so" ]; then
  echo "FATAL: mongodb.so not produced under $PBS_DEPS/__staging" >&2
  find "$PBS_DEPS/__staging" -type f >&2
  exit 1
fi

rel="${mongodb_so#$PBS_DEPS/__staging}"
rel="${rel#$PBS_DEP_PHP}"

mkdir -p "$PBS_DEPS$(dirname "$rel")"
cp "$mongodb_so" "$PBS_DEPS$rel"
rm -rf "$PBS_DEPS/__staging"

pbs_audit_lib "$PBS_DEPS$rel" mongodb.so
echo "mongodb OK ($rel)"
