# brotli — brotli_compress() / brotli_uncompress(), the compress.brotli://
# stream wrapper and an optional brotli output handler. Built via the
# just-installed bin/phpize.
#
# Google's libbrotli (C) is vendored in the PECL tarball and compiled in,
# the same arrangement as zstd / lz4; --with-libbrotli (system library)
# is not passed. No bundled C-lib input.
#
# `brotliSpec` is the value from sources.brotliVersions.<series>.
{ mkDep, pkgs, php, brotliSpec }:
mkDep {
  name = "brotli";
  buildScript = ./build-brotli.sh;
  version = brotliSpec.version;
  src = pkgs.fetchurl { inherit (brotliSpec) url sha256; };
  deps = [ php ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
