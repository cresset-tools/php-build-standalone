#!/usr/bin/env bash
# Gate F: the glibc symbol floor. Every ELF under the given roots may only
# require symbol versions that a glibc 2.17 system provides.
#
#   audit-glibc-floor.sh <dir>...
#
# The CentOS 7 sysroot makes the floor hold at link time, but nothing
# checked the result: a compiler can emit calls to runtime helpers that
# live in newer libgcc_s / libstdc++, and a dep's build can pick up a
# symbol from outside the sysroot. Reading .gnu.version_r is how a
# manylinux auditor proves the promise, so this does the same.
#
# Caps are manylinux2014's (the CentOS 7 baseline the sysroot is):
#   glibc sonames  GLIBC_2.17
#   libgcc_s.so.1  GCC_4.8.0
#   libstdc++.so.6 GLIBCXX_3.4.19, CXXABI_1.3.7
# GLIBC_PRIVATE is never allowed. Versioned needs against bundled libs
# (OPENSSL_3.0.0, ...) are ours to satisfy and are not checked here.
#
# Prints the highest version required per (soname, version family) as a
# summary, then fails listing every offending file.
set -euo pipefail

[ "$#" -gt 0 ] || { echo "usage: $0 <dir>..." >&2; exit 2; }

# version_le A B: true when dotted version A <= B.
version_le() {
  [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]
}

# cap_for SONAME FAMILY: the highest allowed version, or empty when the
# soname is not a system library (not checked), or "none" when the family
# is not allowed against that soname at all.
cap_for() {
  case "$1" in
    libc.so.6|libm.so.6|libdl.so.2|libpthread.so.0|librt.so.1|libresolv.so.2|libutil.so.1|ld-linux-x86-64.so.2|libcrypt.so.1|libnsl.so.1)
      case "$2" in GLIBC) echo 2.17 ;; *) echo none ;; esac ;;
    libgcc_s.so.1)
      case "$2" in GCC) echo 4.8.0 ;; GLIBC) echo 2.17 ;; *) echo none ;; esac ;;
    libstdc++.so.6)
      case "$2" in GLIBCXX) echo 3.4.19 ;; CXXABI) echo 1.3.7 ;; *) echo none ;; esac ;;
    *) echo "" ;;
  esac
}

declare -A highest
bad=""
checked=0

while IFS= read -r -d '' f; do
  head -c4 "$f" 2>/dev/null | grep -q $'^\x7fELF' || continue
  checked=$((checked + 1))
  soname=""
  # readelf -V: "File: libc.so.6  Cnt: 3" opens a block of
  # "Name: GLIBC_2.14  Flags: none  Version: 4" lines.
  while IFS= read -r line; do
    case "$line" in
      *"File: "*)
        soname="${line#*File: }"; soname="${soname%% *}" ;;
      *"Name: "*)
        [ -n "$soname" ] || continue
        name="${line#*Name: }"; name="${name%% *}"
        if [ "$name" = "GLIBC_PRIVATE" ]; then
          bad+="$f: $soname $name"$'\n'; continue
        fi
        family="${name%%_[0-9]*}"; ver="${name#"${family}"_}"
        [ "$family" != "$name" ] || continue
        cap="$(cap_for "$soname" "$family")"
        [ -n "$cap" ] || continue
        key="$soname $family"
        if [ -z "${highest[$key]:-}" ] || ! version_le "$ver" "${highest[$key]}"; then
          highest[$key]="$ver"
        fi
        if [ "$cap" = "none" ] || ! version_le "$ver" "$cap"; then
          bad+="$f: $soname $name (cap ${cap})"$'\n'
        fi ;;
    esac
  done < <(readelf -V --wide "$f" 2>/dev/null | sed -n '/Version needs section/,$p')
done < <(find "$@" -type f -print0)

echo "glibc floor: $checked ELF files checked; highest required:"
for key in "${!highest[@]}"; do
  echo "  $key ${highest[$key]}"
done | sort

if [ -n "$bad" ]; then
  echo "FAIL: symbol versions above the glibc 2.17 floor:" >&2
  printf '%s' "$bad" >&2
  exit 1
fi
