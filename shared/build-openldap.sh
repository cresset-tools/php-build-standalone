#!/usr/bin/env bash
# Build OpenLDAP's client libraries (libldap, liblber) into ${PBS_DEPS}.
#
# Only include/ and libraries/ are built and installed: the top-level
# `make install` would also build and install the ldap* client tools,
# which nothing here ships.
#
# sysconfdir=/etc and localstatedir=/var are compiled into libldap as the
# ldap.conf location (/etc/openldap/ldap.conf) and the default ldapi://
# socket. Left at their defaults they would point into this store path,
# which is meaningless once the library is relocated into a tarball. The
# install goes through DESTDIR so libldap's install step can write its
# sample ldap.conf somewhere other than the real /etc; only the prefix
# subtree of the staging dir is kept.

set -euo pipefail

: "${PBS_SRC_OPENLDAP:?}"
: "${PBS_VER_OPENLDAP:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_OPENSSL:?openldap needs openssl for ldaps:// and StartTLS}"

src_dir="$PBS_SOURCES/openldap-${PBS_VER_OPENLDAP}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_OPENLDAP" -C "$PBS_SOURCES"
cd "$src_dir"

./configure \
  --prefix="$PBS_DEPS" \
  --libdir="$PBS_DEPS/lib" \
  --sysconfdir=/etc \
  --localstatedir=/var \
  --disable-static \
  --enable-shared \
  --disable-slapd \
  --disable-debug \
  --without-cyrus-sasl \
  --without-fetch \
  --without-systemd \
  --without-argon2 \
  --with-tls=openssl

make depend
make -C include -j"$NIX_BUILD_CORES"
make -C libraries -j"$NIX_BUILD_CORES"

stage="$PBS_SOURCES/openldap-stage"
rm -rf "$stage"
make -C include install DESTDIR="$stage"
make -C libraries install DESTDIR="$stage"
cp -a "$stage$PBS_DEPS/." "$PBS_DEPS/"
rm -rf "$stage"
rm -f "$PBS_DEPS/lib"/*.la

for l in libldap liblber; do
  lib="$PBS_DEPS/lib/$l.${PBS_LIB_EXT}"
  [ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
  pbs_audit_lib "$lib" "$l"
done
[ -e "$PBS_DEPS/include/ldap.h" ] || { echo "FATAL: ldap.h not installed" >&2; exit 1; }
# TLS has to be compiled in: ext/ldap's ldap_start_tls() and ldaps://
# both go through libldap's TLS layer, and configure only warns when it
# cannot find a backend.
grep -q '^#define HAVE_OPENSSL 1' include/portable.h \
  || { echo "FATAL: openldap configured without OpenSSL TLS" >&2; exit 1; }
echo "openldap OK"
