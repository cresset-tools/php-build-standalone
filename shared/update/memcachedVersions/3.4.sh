#!/usr/bin/env bash
# memcached, 3.4.x line.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update memcached '^3\.4\.'
