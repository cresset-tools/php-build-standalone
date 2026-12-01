# xhprof — hierarchical function-level profiler (xhprof_enable() /
# xhprof_disable()). Built via the just-installed bin/phpize. No bundled
# C-lib. The PECL tarball also carries the xhprof_lib / xhprof_html PHP
# report UI; only the extension (extension/) is built and shipped.
#
# `xhprofSpec` is the value from sources.xhprofVersions.<series>.
{ mkDep, pkgs, php, xhprofSpec }:
mkDep {
  name = "xhprof";
  buildScript = ./build-xhprof.sh;
  version = xhprofSpec.version;
  src = pkgs.fetchurl { inherit (xhprofSpec) url sha256; };
  deps = [ php ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
