# The tool bundles the index publishes (sections/tool/<name>), keyed by
# the sources.nix attr each one is versioned by. Single source of truth
# for three consumers that must agree:
#
#   - flake.nix builds allReleases' tool half FROM this list and asserts
#     it names exactly the tool releases it has, so a tool can't be
#     published without appearing here.
#   - scripts/auto-freeze-superseded.sh freezes the prior version of
#     every entry on a forward bump.
#   - scripts/lint-frozen-coverage.sh fails a bump whose prior version
#     isn't frozen, and checks every entry resolves in sources.nix.
#
# Before this list, both scripts carried their own hardcoded copy
# (mariadb/redis/mkcert + mysql/opensearch); erlang, rabbitmq, jdk and
# mailpit were missing, so the 2026-11-29 bump dropped rabbitmq 4.2.6
# and erlang 27.3.4.11 from the index unfrozen and broke `bougie start`.
#
# flat:        sources.<name> is one {version, …} pin; tags are
#              <name>-<version>-<target>-<flavor>, frozen into
#              frozen/<name>.json.
# versionMaps: sources.<name>Versions is a series → {version, …} map
#              fanned out into several concurrently published versions;
#              same tag shape and frozen file as `flat`. Listed so the
#              scripts don't mistake them for PHP-bound extension maps,
#              whose tags are <ext>-<version>+php<minor>-….
#
# Tag versions replace `+` with `_` (jdk 21.0.11+10 publishes as
# jdk-21.0.11_10-…); the scripts apply the same substitution.
{
  flat = [
    "erlang"
    "jdk"
    "mailpit"
    "mariadb"
    "mkcert"
    "rabbitmq"
    "redis"
  ];
  versionMaps = [
    "mysql"
    "opensearch"
  ];
}
