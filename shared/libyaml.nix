# libyaml bundled-dep derivation. The YAML 1.1 parser/emitter behind the
# `yaml` PECL extension (yaml_parse / yaml_emit). Autotools template: the
# release tarball ships a pre-generated configure. The tarball unpacks to
# yaml-<ver>/, not libyaml-<ver>/.
{ mkDep }:
mkDep {
  name = "libyaml";
  builder = "autotools";
  srcSubdir = v: "yaml-${v}";
  auditLibs = [ "libyaml" ];
}
