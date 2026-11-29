# mongodb — the official MongoDB driver extension (MongoDB\Driver\*,
# MongoDB\BSON\*), the layer mongodb/mongodb (the PHP library) sits on.
# Built via the just-installed bin/phpize, mirroring ssh2.nix.
#
# libmongoc, libbson and libmongocrypt are vendored in the PECL tarball
# and compiled into mongodb.so, so the only bundled C-libs it links are
# openssl (TLS, SCRAM and client-side encryption crypto), zlib and libzstd
# (wire compression). See build-mongodb.sh for the configure choices.
#
# `mongodbSpec` is the value from sources.mongodbVersions.<series>.
{ mkDep, pkgs, php, openssl, zlib, zstd, mongodbSpec }:
mkDep {
  name = "mongodb";
  buildScript = ./build-mongodb.sh;
  version = mongodbSpec.version;
  src = pkgs.fetchurl { inherit (mongodbSpec) url sha256; };
  deps = [ php openssl zlib zstd ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
