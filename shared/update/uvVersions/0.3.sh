#!/usr/bin/env bash
# uv, 0.3.x line: the default series (extensionMatrix) for 8.1-8.5. The
# 0.3.1 key exists only for 8.6; when this one reaches 0.3.1 too, fold the
# 8.6 row of extensionMatrix back into it.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update uv '^0\.3\.'
