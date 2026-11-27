#!/usr/bin/env bash
# PostToolUse hook (Bash), kit-enabled checkouts only: will record a bare verify pass in the trusted stamp
# (VERIFY_STAMP_TRUSTED). This is the stub: core-stamp-trust T4 fills it in. It exits 0 at once, prints nothing and
# writes nothing, whatever its stdin holds. It never blocks (PostToolUse can't undo a call).
exit 0
