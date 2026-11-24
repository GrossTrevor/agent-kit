#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stub bodies
# shellcheck disable=SC2154  # rc and out are set by the sourced fixtures
# core-0.3.1 review finding 6 (C-14; R18, R21): when every probe try fails, only an existing settings file that holds
# exactly one JSON document, an object, whose .sandbox.failIfUnavailable isn't true can give false (and the opt-in, and
# an absent file). An empty file, two documents, a top-level array and a non-object .sandbox are unknown: they keep
# true, with the kept-true warning. New file: tests/test-install-sandbox-retry.sh is locked. Runs under tests/lib.sh's
# throwaway HOME with bwrap, uname and sleep stubbed first on PATH; the installer's function only. Synthetic data.
set -uo pipefail
CORE_T=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib.sh
. "$CORE_T/tests/lib.sh"
unset KI_ALLOW_SANDBOX_FAIL_OPEN KI_PROBE_TRIES KI_PROBE_SLEEP

LIB="$CORE/lib/install/hooks.sh"
W03="bwrap is missing or can't run here, so Claude Code's sandbox may be unavailable: sandbox.failIfUnavailable is false"

stub() { mkdir -p "${1%/*}"; printf '#!/usr/bin/env bash\n%s\n' "$2" > "$1"; chmod 755 "$1"; }
stub "$WORK/st/uname" 'echo Linux'
stub "$WORK/st/bwrap" 'echo "bwrap: setting up uid map: Permission denied" >&2; exit 1'
stub "$WORK/st/sleep" 'exit 0'
STUBS="$WORK/st:$PATH"
EX="$WORK/existing"; mkdir -p "$EX" "$WORK/scratch"

# put <name> <content>: a settings file with exactly that content.
put() { printf '%s' "$2" > "$EX/$1.json"; }
put empty ''
put blank $'\n  \n'
put two-true-first '{"sandbox":{"failIfUnavailable":true}} {}'
put two-false-first '{"sandbox":{"failIfUnavailable":false}} {"sandbox":{"failIfUnavailable":true}}'
put array '[{"sandbox":{"failIfUnavailable":false}}]'
put sandbox-string '{"sandbox":"yes"}'
put sandbox-array '{"sandbox":[true]}'
put sandbox-absent '{"permissions":{"deny":[]}}'
put sandbox-empty '{"sandbox":{}}'
put false '{"sandbox":{"failIfUnavailable":false}}'
put true '{"sandbox":{"failIfUnavailable":true}}'

val="" warns=""
ss() {
  local f=$1; shift
  out=$(cd "$WORK/scratch" && env PATH="$STUBS" KI_PROBE_SLEEP=0 "$@" "$BASH" -c 'set -euo pipefail; . "$1"
    ki_sandbox_setting v "$2"; printf "value=%s\n---\n" "$v"; ki_warnings' _ "$LIB" "$f" 2>&1); rc=$?
  val=$(sed -n 's/^value=//p' <<<"$out" | head -n 1)
  warns=${out#*$'\n---'}; warns=${warns#$'\n'}
}
kept_in() { grep -E 'bwrap' <<<"$warns" | grep -E 'kept|keeps|keeping' | grep -qE 'true'; }
w03_in() { grep -qFx -- "$W03" <<<"$warns"; }

keeps() { # <name> <label>
  ss "$EX/$1.json"
  eq "C-14: $2 keeps true" "$val" true
  if kept_in; then ok; else bad "C-14: $2: warns that it kept true"; fi
  if w03_in; then bad "C-14: $2: no 'is false' warning"; else ok; fi
}
lowers() { # <label> <file> [env...]
  local l=$1 f=$2; shift 2
  ss "$f" "$@"
  eq "C-14: $l gives false" "$val" false
  if w03_in; then ok; else bad "C-14: $l: warns with 0.3.0's line"; fi
}

keeps empty "an empty settings file"
keeps blank "a whitespace-only settings file"
keeps two-true-first "two documents, true first"
keeps two-false-first "two documents, false first"
keeps array "a top-level array"
keeps sandbox-string "a string .sandbox"
keeps sandbox-array "an array .sandbox"
keeps true "an explicit true"
lowers "an absent file" "$EX/absent.json"
lowers ".sandbox absent" "$EX/sandbox-absent.json"
lowers "an empty .sandbox" "$EX/sandbox-empty.json"
lowers "an explicit false" "$EX/false.json"
lowers "the opt-in over an empty file" "$EX/empty.json" KI_ALLOW_SANDBOX_FAIL_OPEN=1
lowers "the opt-in over two documents" "$EX/two-true-first.json" KI_ALLOW_SANDBOX_FAIL_OPEN=1
finish
