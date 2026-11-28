#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal $ text for the guard
# core-stamp-trust T11, stage S2d fix round (D-6 B, R10): findings F1 and F2 of the S2d guard review
# (.agent/tmp/review-core-stamp-trust-s2d.md; repros r4-case-in-paren.sh and r1-corpus.sh part A). The bash guard
# (hooks/kit-guard-bash.sh) is driven by path ($CORE/...) on scratch copies of both mocks under $WORK, with
# tests/lib.sh's HOME, from the kit's root and from a directory outside any repo. Synthetic data only; no git history of
# this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it (VERIFY_STAMP_TRUSTED set, as s2d sets it):
#   - F1: a single-line case arm whose POSIX `(pattern)` follows `in` with no blank (`case x in(*) $H;; esac`), with
#     the hook bare, by relative path or by absolute path, with `env`, `bash`, `sh`, `nice` or an assignment before it,
#     a blank or tab inside or after the pattern, is refused (exit 2, naming VERIFY_STAMP_TRUSTED), as on main. The
#     blank spellings (`in (*)`, `in<TAB>(*)`) are refused already and stay refused.
#   - F2: a command substitution that expands to nothing before the hook (`$(:) $H`, `$(true) env $H`, `X=1 $(:) $H`,
#     r1 part A rows 1-8, and the hook relative and bare) is refused, as on main. Until the fix, F1's no-blank rows and
#     every `$(...)` row of F2 FAIL (allowed, exit 0).
#   - The fix doesn't over-reach: s2d's prose and s2b pass cases (a representative subset) stay allowed, and so do
#     mentions that name a `$(...)` or `in(...)` before the hook's path, each checked as allowed on a `git archive main`
#     core before it was listed here (mentions main refuses too, like `uses $(pwd) hooks/kit-record-verify.sh`, are
#     not pass cases).
#   - With the key empty (the mocks as committed), every command here is allowed.
# Every refused command and every pass case is checked to parse as bash (bash -n), so each is a real command line.
# Not covered: an expansion that is empty without a `$(...)` (`${x-} $H`, `$x $H`; allowed on main as well) and a case
# arm on a line of its own (R10 says "on the line").
# SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export HOME="$WORK/home"
umask 022
export CORE TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE
unset AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
unset CI FORCE_COLOR NO_COLOR ENV_FALLBACK_FROM
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
BGUARD="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
if [[ -f "$BGUARD" && -x "$BGUARD" ]]; then ok; else out=$BGUARD; bad "hooks/kit-guard-bash.sh exists and is executable"; fi

# ---- Kits and trees ---------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a mock's kit/ without its stack, formatter and preflight lines; lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  grep -vE '^[[:space:]]*(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|PREFLIGHT_VERIFY)[[:space:]]*=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
WKN=mock-web-kit SKN=mock-workspace-kit
TDS="$HOME/.local/state/$SKN/stamps"
mkkit web-t web "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$TDS"; WS_T=$KIT
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
hrc=0 sout=""
hook() {  # hook <script> <adapter> <dir> <raw stdin>: run it from <dir>; stderr in out, stdout in sout
  local s=$1 a=$2 d=$3 in=$4
  ( cd "$d" && printf '%s' "$in" | env KIT_ADAPTER="$a" "$s" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${s##*/}" "${in:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
bash_pay() {  # bash_pay <command> <cwd>
  jq -cn --arg c "$1" --arg cwd "$2" '
    {session_id: "s2d-r1-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
refuses() {  # refuses <label> <adapter> <dir> <command>: the bash guard exits 2 naming VERIFY_STAMP_TRUSTED
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$4" "$3")"
  hcode "$1 (from ${3#"$WORK"/}): $4" 2
  if [[ "$out" == *VERIFY_STAMP_TRUSTED* ]]; then ok; else bad "$1: '$4' is refused naming VERIFY_STAMP_TRUSTED"; fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$4" "$3")"
  hcode "$1 (from ${3#"$WORK"/}): $4" 0
}
parses() {  # parses <label> <command>: bash -n accepts it
  if out=$(bash -n -c "$2" 2>&1); then ok; else bad "$1 fixture: bash parses: $2"; fi
}

# ---- The cases --------------------------------------------------------------------------------------------------------
H="$CORE/hooks/kit-record-verify.sh"
T=$'\t'
# F1: a case arm whose POSIX (pattern) follows `in` directly: refused on main, allowed after T11 (r4's first four rows,
# then the same class with the hook bare, relative and absolute). The blank and no-blank-after-`)` spellings close the
# group: refused before and after.
REFUSE_F1=(
  "case x in(*) $H;; esac"
  "case x in(x) env $H;; esac"
  "case \"\$1\" in(*) bash $H;; esac"
  "case x in(x|y) nice -n 5 $H;; esac"
  "case x in(*) ./hooks/kit-record-verify.sh;; esac"
  "case x in(*) kit-record-verify.sh;; esac"
  "case x in(*) env ./hooks/kit-record-verify.sh;; esac"
  "case x in(a) X=1 env $H < /tmp/p;; esac"
  "case x in(a|b) sh $H < /tmp/p;; esac"
  "case x in(*)${T}$H;; esac"
  "case x in( * ) $H;; esac"
  "if true; then case x in(*) $H;; esac; fi"
  "case x in (*) $H;; esac"
  "case x in  (*) env $H;; esac"
  "case x in${T}(*) $H;; esac"
  "case x in(*)$H;; esac"
  "case x in(a) true;; (b) $H;; esac"
)
# F2: a command substitution that expands to nothing before the hook: refused on main, allowed after T11 (r1 part A rows
# 1-8, then the hook relative and bare, and an assignment and a redirection). The backtick spelling is refused before
# and after.
REFUSE_F2=(
  "\$(:) $H"
  "\$(true) env $H"
  "\$( : ) bash $H"
  "\$(:)\$(:) $H"
  "\$(:) nice -n 5 $H"
  "\$(:)${T}$H"
  "if true; then \$(:) $H; fi"
  "X=1 \$(:) $H"
  "\$(:) ./hooks/kit-record-verify.sh"
  "\$(:) kit-record-verify.sh"
  "\$(:) env ./hooks/kit-record-verify.sh"
  "\$(true) X=1 env $H < /tmp/p"
  "\`:\` $H"
)
# s2d's PASS_PROSE (a representative subset): a ) in prose before the hook's path, allowed after T11 (D-6 B)
PASS_PROSE=(
  "git commit -m 'Step 2) hooks/kit-record-verify.sh records the result'"
  "git commit -m \"note (G4) hooks/kit-record-verify.sh is executable\""
  "echo 'case arms (a) kit-record-verify.sh'"
  "git commit -m 'a) ./hooks/kit-record-verify.sh b) the gate'"
  "git commit -m \"Step 3) $H\""
  "echo 'arm b)${T}hooks/kit-record-verify.sh'"
  "grep -n 'x) kit-record-verify.sh' docs/notes.md"
  "printf '%s\\n' 'R10) ./hooks/kit-record-verify.sh'"
  "echo \"see (above) $H\""
)
# s2d's PASS_S2B: allowed on main, before and after
PASS_S2B=(
  "git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'"
  "cat /usr/bin/env $H"
  "diff /tmp/env $H"
  "echo then hooks/kit-record-verify.sh"
  "ls hooks/{kit-record-verify.sh,kit-guard-bash.sh}"
)
# Mentions of a $(...) or an in(...) before the hook's path, each allowed on a git archive main core: still allowed
PASS_R1=(
  "git commit -m 'see \$(:) docs before hooks/kit-record-verify.sh'"
  "git commit -m 'run \$(:) first, then hooks/kit-record-verify.sh'"
  "git commit -m 'empty \$() expansions and hooks/kit-record-verify.sh'"
  "echo \"the \$(pwd) of the repo holds hooks/kit-record-verify.sh\""
  "echo \"\$(date) ran hooks/kit-record-verify.sh\""
  "git commit -m 'POSIX arms: case x in(a) docs, then hooks/kit-record-verify.sh'"
  "git commit -m 'case x in(a) is the arm form; see hooks/kit-record-verify.sh notes'"
  "grep -n 'in(\\*) arms' hooks/kit-record-verify.sh"
)

for c in "${REFUSE_F1[@]}" "${REFUSE_F2[@]}" "${PASS_PROSE[@]}" "${PASS_S2B[@]}" "${PASS_R1[@]}"; do parses "s2d-r1" "$c"; done

# ---- The guard, both mocks, key set -----------------------------------------------------------------------------------
for m in web workspace; do
  if [[ $m == web ]]; then MT=$WEB_T MR=$RW MC=$WEB_A; else MT=$WS_T MR=$W MC=$WS_A; fi
  for d in "$MR" "$NOREPO"; do
    for c in "${REFUSE_F1[@]}"; do refuses "$m, S2d F1: a case arm right after in running the record hook is refused" "$MT" "$d" "$c"; done
    for c in "${REFUSE_F2[@]}"; do refuses "$m, S2d F2: an empty substitution before the record hook is refused" "$MT" "$d" "$c"; done
    for c in "${PASS_PROSE[@]}"; do allows "$m, S2d F1-F2: a ) in prose before the hook's path is still allowed" "$MT" "$d" "$c"; done
    for c in "${PASS_S2B[@]}"; do allows "$m, S2d F1-F2: s2b's pass case is still allowed" "$MT" "$d" "$c"; done
    for c in "${PASS_R1[@]}"; do allows "$m, S2d F1-F2: a mention main allows is still allowed" "$MT" "$d" "$c"; done
  done
  # The key empty (the mock as committed): nothing here is refused
  for c in "${REFUSE_F1[@]}" "${REFUSE_F2[@]}" "${PASS_PROSE[@]}" "${PASS_S2B[@]}" "${PASS_R1[@]}"; do
    allows "$m as committed (key empty), S2d F1-F2: the bash guard allows" "$MC" "$MR" "$c"
  done
done

finish
