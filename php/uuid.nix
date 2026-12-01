# uuid — PECL bindings for util-linux libuuid: uuid_create(), uuid_parse(),
# uuid_is_valid() and friends. Built via the just-installed bin/phpize.
# Links the bundled libuuid (on Darwin too; see shared/libuuid.nix).
#
# `uuidSpec` is the value from sources.uuidVersions.<series>.
{ mkDep, pkgs, php, libuuid, uuidSpec }:
mkDep {
  name = "uuid";
  buildScript = ./build-uuid.sh;
  version = uuidSpec.version;
  src = pkgs.fetchurl { inherit (uuidSpec) url sha256; };
  deps = [ php libuuid ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
