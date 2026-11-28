#!/usr/bin/env bash
# uv for PHP 8.6 (extensionMatrix). Pinned at 0.3.1, tracking later 0.3.x.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update uv '^0\.3\.'
