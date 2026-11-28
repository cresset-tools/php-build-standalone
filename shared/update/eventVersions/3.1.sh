#!/usr/bin/env bash
# event, 3.1.x line.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update event '^3\.1\.'
