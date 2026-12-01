# mailparse — RFC 822 / MIME message parsing (mailparse_msg_parse() and
# friends), used by php-mime-mail-parser. Built via the just-installed
# bin/phpize. No bundled C-lib.
#
# `mailparseSpec` is the value from sources.mailparseVersions.<series>.
{ mkDep, pkgs, php, mailparseSpec }:
mkDep {
  name = "mailparse";
  buildScript = ./build-mailparse.sh;
  version = mailparseSpec.version;
  src = pkgs.fetchurl { inherit (mailparseSpec) url sha256; };
  deps = [ php ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
