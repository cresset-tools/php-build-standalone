#!/usr/bin/env bash
# igbinary, 3.2.x line. The pin is on 3.2.17RC1 (see sources.nix), so until
# the final ships pbs_pick_latest lets it follow later RCs; once it is on a
# final it only takes finals.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update igbinary '^3\.2\.'
