# ds — php-ds data structures (Ds\Vector, Ds\Map, Ds\Set, …). Built via
# the just-installed bin/phpize. No bundled C-lib.
#
# Pinned to the 1.x API that the php-ds/php-ds polyfill and its users
# target; ds 2.0 removed Vector, Deque, Stack, Queue and PriorityQueue.
# 1.8 declares <min>8.2.0</min>, so 8.1 has no build
# (sources.extensionUnavailable).
#
# `dsSpec` is the value from sources.dsVersions.<series>.
{ mkDep, pkgs, php, dsSpec }:
mkDep {
  name = "ds";
  buildScript = ./build-ds.sh;
  version = dsSpec.version;
  src = pkgs.fetchurl { inherit (dsSpec) url sha256; };
  deps = [ php ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
