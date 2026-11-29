# libde265 bundled-dep derivation. HEVC/H.265 decoder, used as the
# decoder backend for libheif. Decode-only — we don't bundle x265
# (the encoder) because imagick's typical use is HEIC read, not
# write, and skipping x265 keeps the dep tree small + sidesteps the
# GPL-licensed encoder.
#
# CMake-based since 1.1.0 (the autotools build is gone); see
# build-libde265.sh.
{ mkDep }:
mkDep {
  name = "libde265";
}
