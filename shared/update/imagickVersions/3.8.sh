#!/usr/bin/env bash
# imagick, 3.8.x line.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update imagick '^3\.8\.'
