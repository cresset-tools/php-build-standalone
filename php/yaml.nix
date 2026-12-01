# yaml — PECL bindings for libyaml: yaml_parse() / yaml_emit() and the
# yaml_parse_file() / yaml_emit_file() helpers. Built via the
# just-installed bin/phpize, mirroring ssh2.nix. Links the bundled libyaml.
#
# `yamlSpec` is the value from sources.yamlVersions.<series>.
{ mkDep, pkgs, php, libyaml, yamlSpec }:
mkDep {
  name = "yaml";
  buildScript = ./build-yaml.sh;
  version = yamlSpec.version;
  src = pkgs.fetchurl { inherit (yamlSpec) url sha256; };
  deps = [ php libyaml ];
  extraInputs = with pkgs; [ autoconf automake libtool m4 pkg-config ];
}
