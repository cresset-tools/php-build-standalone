# Shared helpers sourced by per-package update scripts.
# Source as:  . "$(dirname "$0")/../../scripts/update-lib.sh"
#
# Functions:
#   pbs_emit_update VERSION URL SHA256
#       Print the JSON the orchestrator expects on stdout, then exit 0.
#   pbs_emit_noop
#       Print "{}" on stdout (orchestrator treats as no-op), then exit 0.
#   pbs_prefetch_sha256 URL
#       Echo the sha256 of the URL's content (hex). Uses nix-prefetch-url
#       so the hash is computed the same way fetchurl does.
#   pbs_prefetch_hash URL
#       Same, in the algorithm the pin carries ($PBS_HASH_ALGO: sha256, or
#       sha512 for rabbitmq / opensearch). Pair it with pbs_emit_update,
#       which names the hash field the same way.
#   pbs_is_prerelease VERSION
#       True when VERSION carries a prerelease marker (alpha/beta/rc/dev/
#       pre, or the bare a/b forms), the way update.py's guard reads it.
#   pbs_pick_latest [ALLOW_PRERELEASE]
#       Read versions on stdin, print the newest by update.py's ordering
#       (numeric, prerelease below its final). Prereleases are dropped
#       unless ALLOW_PRERELEASE is 1; the default is 1 only when the
#       current pin ($PBS_OLD_VERSION) is itself a prerelease, so a pin
#       on an alpha can follow it to the final but a final never moves
#       onto the next alpha.
#   pbs_latest_pecl PACKAGE VERSION_REGEX
#       Newest PECL release of PACKAGE whose version matches VERSION_REGEX,
#       chosen as pbs_pick_latest does. Ignores PECL's stability label: it
#       calls all of uv `beta` and igbinary 3.2.17RC1 `stable`.
#   pbs_pecl_url PACKAGE VERSION
#       PECL's canonical download URL for that release (from its REST
#       record, so the case PECL uses — LZF-1.7.0.tgz — is preserved).
#   pbs_pecl_update PACKAGE VERSION_REGEX
#       pbs_latest_pecl + pbs_pecl_url + prefetch + emit, for the common
#       case of a PECL extension pinned to its PECL tarball.
#   pbs_latest_github_release OWNER/REPO [TAG_REGEX]
#       Echo the latest non-prerelease tag name from GitHub. TAG_REGEX
#       (extended POSIX) filters which tag names are considered; defaults
#       to "^v?[0-9].*" to skip pre-releases / odd tags.
#   pbs_strip_v VERSION
#       Strip a leading "v" (so "v1.2.3" -> "1.2.3").
#   pbs_die MSG
#       Print to stderr and exit 1.
#
# All helpers are stdout-clean except pbs_emit_*: write progress/log
# output to stderr only. The orchestrator parses stdout strictly.

set -euo pipefail

pbs_die() {
  echo "FATAL: $*" >&2
  exit 1
}

pbs_log() {
  echo "[$PBS_PNAME] $*" >&2
}

pbs_emit_update() {
  local v="$1" u="$2" s="$3"
  printf '{"version":"%s","url":"%s","%s":"%s"}\n' "$v" "$u" "${PBS_HASH_ALGO:-sha256}" "$s"
}

pbs_emit_noop() {
  printf '{}\n'
}

pbs_strip_v() {
  echo "${1#v}"
}

# Compute sha256 of a URL using nix-prefetch-url. Caches in /tmp keyed
# by URL hash so re-runs of the same URL within a session are cheap.
pbs_prefetch_sha256() {
  local url="$1"
  local cache="/tmp/pbs-update-prefetch.$(echo -n "$url" | sha256sum | cut -c1-16)"
  if [ -s "$cache" ]; then
    cat "$cache"
    return 0
  fi
  local hash
  hash=$(nix-prefetch-url --type sha256 "$url" 2>/dev/null) \
    || pbs_die "nix-prefetch-url failed for $url"
  # nix-prefetch-url emits SRI-base32 by default; convert to hex (which
  # is what sources.nix uses everywhere).
  local hex
  hex=$(nix-hash --type sha256 --to-base16 "$hash" 2>/dev/null) \
    || pbs_die "nix-hash conversion failed for $hash"
  printf '%s' "$hex" > "$cache"
  printf '%s' "$hex"
}

pbs_prefetch_hash() {
  local url="$1" algo="${PBS_HASH_ALGO:-sha256}"
  case "$algo" in
    sha256) pbs_prefetch_sha256 "$url" ;;
    sha512)
      local hash
      hash=$(nix-prefetch-url --type sha512 "$url" 2>/dev/null) \
        || pbs_die "nix-prefetch-url failed for $url"
      nix-hash --type sha512 --to-base16 "$hash" 2>/dev/null \
        || pbs_die "nix-hash conversion failed for $hash"
      ;;
    *) pbs_die "unsupported hash algorithm '$algo'" ;;
  esac
}

pbs_is_prerelease() {
  [[ "$1" =~ [0-9][._-]?([Dd][Ee][Vv]|[Aa][Ll][Pp][Hh][Aa]|[Bb][Ee][Tt][Aa]|[Pp][Rr][Ee]|[Rr][Cc]|[AaBb])\.?[0-9]*$ ]]
}

pbs_pick_latest() {
  local allow="${1:-}"
  if [ -z "$allow" ]; then
    allow=0
    pbs_is_prerelease "${PBS_OLD_VERSION:-}" && allow=1
  fi
  local v picked
  picked=$(
    while IFS= read -r v; do
      [ -n "$v" ] || continue
      if [ "$allow" != 1 ] && pbs_is_prerelease "$v"; then continue; fi
      printf '%s\n' "$v"
    done | python3 -I -c '
import sys
sys.path.insert(0, sys.argv[1])
from update import version_key
vs = [l.strip() for l in sys.stdin if l.strip()]
print(max(vs, key=version_key) if vs else "")
' "$(dirname "${BASH_SOURCE[0]}")"
  ) || pbs_die "version sort failed"
  [ -n "$picked" ] || return 1
  printf '%s\n' "$picked"
}

pbs_latest_pecl() {
  local pkg="$1" regex="$2" xml ver
  xml=$(curl -fsSL "https://pecl.php.net/rest/r/${pkg,,}/allreleases.xml") \
    || pbs_die "PECL REST lookup failed for $pkg"
  ver=$(printf '%s' "$xml" | sed -n 's|.*<v>\([^<]*\)</v>.*|\1|p' \
    | grep -E "$regex" | pbs_pick_latest) \
    || pbs_die "no PECL release of $pkg matches /$regex/"
  printf '%s\n' "$ver"
}

pbs_pecl_url() {
  local pkg="$1" ver="$2" base
  base=$(curl -fsSL "https://pecl.php.net/rest/r/${pkg,,}/$ver.xml" \
    | sed -n 's|.*<g>\([^<]*\)</g>.*|\1|p') \
    || pbs_die "PECL REST release lookup failed for $pkg $ver"
  [ -n "$base" ] || pbs_die "no download URL in PECL's $pkg $ver release record"
  printf '%s.tgz\n' "$base"
}

pbs_pecl_update() {
  local ver url sha
  ver=$(pbs_latest_pecl "$1" "$2")
  url=$(pbs_pecl_url "$1" "$ver")
  # Assigned, not inlined into pbs_emit_update's arguments: set -e does
  # not fire on a failed $(...) used as an argument, so a 404 would be
  # emitted as an update with an empty hash.
  sha=$(pbs_prefetch_hash "$url")
  pbs_emit_update "$ver" "$url" "$sha"
}

# Latest GitHub release tag. Uses /releases (not /tags) so draft/
# prerelease entries are filtered upstream. TAG_REGEX further filters.
# Requires GITHUB_TOKEN env var to be unset or a valid PAT (rate-limit
# bypass; unauthenticated works for occasional runs).
pbs_latest_github_release() {
  local repo="$1"
  local tag_regex="${2:-^v?[0-9].*}"
  local auth=()
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi
  # Iterate the first page of /releases (non-prerelease, sorted newest
  # first by GitHub) and return the first tag matching tag_regex.
  local tag
  tag=$(
    curl -fsSL "${auth[@]}" \
      -H 'Accept: application/vnd.github+json' \
      "https://api.github.com/repos/$repo/releases?per_page=30" \
    | jq -r '.[] | select(.draft==false and .prerelease==false) | .tag_name'
  ) || pbs_die "GitHub API failed for $repo"
  echo "$tag" | grep -E "$tag_regex" | head -n1 \
    || pbs_die "no GitHub release tag of $repo matches /$tag_regex/"
}

# Latest git tag from a remote, by `sort -V`. Useful for projects with
# no GitHub release listing (gitlab-only, custom forges) or where you
# want tags-not-releases.
pbs_latest_git_tag() {
  local url="$1"
  local tag_regex="${2:-^v?[0-9].*}"
  git ls-remote --tags --refs "$url" 2>/dev/null \
    | awk -F'/' '{print $NF}' \
    | grep -E "$tag_regex" \
    | sort -V \
    | tail -n1 \
    || pbs_die "no git tag of $url matches /$tag_regex/"
}

# Latest filename from a plain Apache/nginx directory index. Usage:
#   pbs_latest_dir_index URL FILENAME_REGEX
# Returns the matching filename (not the full URL). The regex must
# include version-capturing parens so `sort -V` orders correctly; we
# `sort -V` on the full filename for simplicity.
pbs_latest_dir_index() {
  local url="$1"
  local fname_regex="$2"
  curl -fsSL "$url" \
    | grep -oE "href=\"[^\"]*\"" \
    | sed -E 's/^href="([^"]+)"$/\1/' \
    | grep -E "$fname_regex" \
    | sort -V -u \
    | tail -n1 \
    || pbs_die "no entry in $url matches /$fname_regex/"
}
