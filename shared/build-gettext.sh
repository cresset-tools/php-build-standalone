#!/usr/bin/env bash
# Build libintl from GNU gettext's gettext-runtime/ into ${PBS_DEPS}.
#
# gettext-runtime decides whether to build intl/ through AM_GNU_GETTEXT:
# it builds the bundled libintl when the C library has no usable gettext,
# which on macOS is always. --disable-nls would make it skip intl/
# entirely, so NLS stays on. Everything else (libasprintf, the java/C#
# bindings, the gettext/ngettext/envsubst programs) is not shipped:
# configure the whole runtime, build it, and install intl/ alone.

set -euo pipefail

: "${PBS_SRC_GETTEXT:?}"
: "${PBS_VER_GETTEXT:?}"
: "${PBS_SOURCES:?}"
: "${PBS_DEPS:?}"
: "${PBS_DEP_LIBICONV:?gettext needs the bundled libiconv}"

src_dir="$PBS_SOURCES/gettext-${PBS_VER_GETTEXT}"
rm -rf "$src_dir"
mkdir -p "$PBS_SOURCES"
tar -xf "$PBS_SRC_GETTEXT" -C "$PBS_SOURCES"
cd "$src_dir/gettext-runtime"

./configure \
  --prefix="$PBS_DEPS" \
  --libdir="$PBS_DEPS/lib" \
  --disable-static \
  --enable-shared \
  --disable-java \
  --disable-csharp \
  --disable-libasprintf \
  --disable-curses \
  --disable-acl \
  --disable-xattr \
  --without-emacs \
  --without-git \
  --with-libiconv-prefix="$PBS_DEP_LIBICONV"

make -j"$NIX_BUILD_CORES"
[ -d intl ] || { echo "FATAL: gettext-runtime configured without intl/ (USE_INCLUDED_LIBINTL=no)" >&2; exit 1; }
make -C intl install
rm -rf "$PBS_DEPS/share" "$PBS_DEPS/lib"/*.la "$PBS_DEPS/lib/charset.alias"

lib="$PBS_DEPS/lib/libintl.${PBS_LIB_EXT}"
[ -e "$lib" ] || { echo "FATAL: $lib not produced" >&2; exit 1; }
[ -e "$PBS_DEPS/include/libintl.h" ] || { echo "FATAL: libintl.h not installed" >&2; exit 1; }
pbs_audit_lib "$lib" libintl
echo "gettext OK"
