# libaom, the AV1 reference codec. Encoder and decoder for libavif, which
# PHP's ext/gd uses for imageavif() / imagecreatefromavif(). gd needs an
# encoder, so a decode-only codec (dav1d) would not do on its own; aom
# covers both with one library.
#
# nasm assembles the x86 SIMD kernels; without it aom would have to be
# built for a generic CPU, and AV1 encoding is already slow. It is a
# build tool only. On aarch64 the NEON kernels are C intrinsics.
{ mkDep, pkgs }:
mkDep {
  name = "libaom";
  extraInputs = [ pkgs.nasm ];
}
