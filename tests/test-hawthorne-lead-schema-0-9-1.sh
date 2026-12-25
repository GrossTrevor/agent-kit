#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-9-1 R22 (B-287, D-6 A): the lead's result schema holds no $schema key at any depth. CLI 2.1.358 refuses the
# 2020-12 one, and every lead session then exits at launch. That a session's argument is this file, and what else the
# schema must hold, is tests/test-hawthorne-lead-result.sh's. Needs no git history and starts no CLI.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SCHEMA_FILE="$CORE/lib/hawthorne/lead-result.schema.json"

out=$(jq -r 'type' "$SCHEMA_FILE" 2>&1); rc=$?
code "R22: the schema file is readable JSON" 0
eq "R22: and holds one object" "$out" object
# shellcheck disable=SC2016  # $schema is the key's name
out=$(jq -c '[paths | select(.[-1] == "$schema")]' "$SCHEMA_FILE" 2>&1); rc=$?
code "R22: its keys can be listed" 0
eq "R22: no \$schema key at any depth" "$out" "[]"

finish
