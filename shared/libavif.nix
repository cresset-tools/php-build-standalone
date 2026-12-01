# libavif — AVIF (AV1 in HEIF) image container library, behind PHP's
# ext/gd --with-avif (imageavif / imagecreatefromavif). Uses libaom for
# both directions; see libaom.nix. Cmake-based.
{ mkDep, libaom }:
mkDep {
  name = "libavif";
  deps = [ libaom ];
}
