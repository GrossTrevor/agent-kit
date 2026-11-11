#!/usr/bin/env bash
# The mock kit's own PreToolUse Bash guard: blocks one deploy CLI, as a kit's guard would. Exit 2 blocks.
cmd=$(jq -r '.tool_input.command // empty')
if grep -Eq '(^|[[:space:];&|])mockdeploy([[:space:]]|$)' <<<"$cmd"; then echo "mock guard: no deploys" >&2; exit 2; fi
exit 0
