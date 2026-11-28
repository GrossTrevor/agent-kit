#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal $ text for the guard
# core-stamp-trust T11, stage S2d (D-6 B, R10): finding 1 of the S2c fix-round guard review
# (.agent/tmp/review-core-stamp-trust-s2c-r2.md; docs/proposals/core-stamp-trust-review-s2c-r2.md). The bash guard
# (hooks/kit-guard-bash.sh) is driven by path ($CORE/...) on scratch copies of both mocks under $WORK, with
# tests/lib.sh's HOME, from the kit's root and from a directory outside any repo. Synthetic data only; no git history of
# this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it (VERIFY_STAMP_TRUSTED set, as s2c sets it):
#   - A `)` that only sits in prose before the record hook's path (a commit message, echo or grep text: "Step 2)",
#     "(G4)", "(a)"), with the hook given bare, by relative path or by absolute path, is allowed (exit 0), as on be009cd
#     and on main before S2c's fix round merged. That round's bare `)` command start refuses these: until T11's fix
#     to lib/kit-rules.sh, this group FAILS.
#   - A case arm's `)` before the hook is still refused (exit 2, naming VERIFY_STAMP_TRUSTED): after `case ... in` on
#     the line, after a `;;` (with or without blanks, a later arm, a third arm), a `;&` or `;;&` fallthrough, a POSIX
#     `(pattern)`, an arm with no blank or a tab after its `)`, and a case word holding a `|`.
#   - S2c's r3 shapes (tests/test-stamp-trust-review-s2c.sh g4c_runs) and the refusals of the review's g4-corpus.sh
#     part C are still refused; part C's pass rows (s2b's pass cases) still pass.
#   - With the key empty (the mocks as committed), every command here is allowed.
# Every refused command and every pass case is checked to parse as bash (bash -n), so each is a real command line.
# Not covered: a case arm on a line of its own, with its `case ... in` on an earlier line (R10 says "on the line").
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
    {session_id: "s2d-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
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
# A `)` in prose, then the hook's path: allowed on be009cd, refused by S2c's fix round's bare `)` (finding 1). The first
# three are the review's part B; the rest are the same class, with the hook bare, relative and absolute.
PASS_PROSE=(
  "git commit -m 'Step 2) hooks/kit-record-verify.sh records the result'"
  "git commit -m \"note (G4) hooks/kit-record-verify.sh is executable\""
  "echo 'case arms (a) kit-record-verify.sh'"
  "git commit -m 'Part 1) kit-record-verify.sh keeps its payload'"
  "git commit -m \"fix (R10) $H is run by Claude Code only\""
  "git commit -m 'a) ./hooks/kit-record-verify.sh b) the gate'"
  "git commit -m 'Steps: 1)  hooks/kit-record-verify.sh, 2) the gate'"
  "git commit -m \"Step 3) $H\""
  "echo '1) hooks/kit-record-verify.sh 2) hooks/kit-guard-bash.sh'"
  "echo \"see (above) $H\""
  "echo 'arm b)${T}hooks/kit-record-verify.sh'"
  "grep -n 'x) kit-record-verify.sh' docs/notes.md"
  "grep -rn 'Step 2) hooks/kit-record-verify.sh' docs"
  "printf '%s\\n' 'R10) ./hooks/kit-record-verify.sh'"
)
# The review's g4-corpus.sh part C pass rows (s2b's pass cases): allowed before and after
PASS_S2B=(
  "git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'"
  "cat /usr/bin/env $H"
  "diff /tmp/env $H"
  "echo then hooks/kit-record-verify.sh"
  "ls hooks/{kit-record-verify.sh,kit-guard-bash.sh}"
)
# A case arm's `)` before the hook: refused before and after (R10: after `case ... in` or a `;;` on the line)
REFUSE_ARMS=(
  "case x in *) env $H < /tmp/p;; esac"
  "case x in a) $H;; esac"
  "case \"\$y\" in a|b) bash $H;; esac"
  "case x in a) true;; b) $H;; esac"
  "case x in a) :;;*) $H;; esac"
  "case x in a) :;;*)$H;; esac"
  "case x in a) true;;b) $H < /tmp/p;; esac"
  "case x in a) true ;; b) env $H;; esac"
  "case x in a) true;; b) :;; c) $H;; esac"
  "case x in a) true;; b|c) $H;; esac"
  "case x in (a) $H;; esac"
  "case x in *)$H;; esac"
  "case x in a)${T}$H;; esac"
  "case x in *) ./hooks/kit-record-verify.sh;; esac"
  "case x in *) kit-record-verify.sh;; esac"
  "case x in *) X=1 env $H < /tmp/p;; esac"
  "case x in *) nice -n 5 $H;; esac"
  "case \$1 in start) sh $H < /tmp/p;; esac"
  "case \"a|b\" in x) $H;; esac"
  "case x in a) true;& *) $H;; esac"
  "case x in a) true;;& *) $H;; esac"
  "if true; then case x in *) $H;; esac; fi"
  "case x in a) true;; esac; case y in b) $H;; esac"
)
# S2c's r3 shapes (tests/test-stamp-trust-review-s2c.sh g4c_runs), then g4-corpus.sh part C's other refusals
REFUSE_R3=(
  "X=1 eval $H < /tmp/p"
  "X=1 env $H < /tmp/p"
  "printf x | X=1 xargs $H"
  "nice -n 5 env $H < /tmp/p"
  "setsid env $H < /tmp/p"
  "stdbuf -oL env $H < /tmp/p"
  "flock /tmp/l env $H < /tmp/p"
  "case x in *) env $H < /tmp/p;; esac"
  "bash -c ' env $H < /tmp/p'"
  "bash -c 'X=1 env $H < /tmp/p'"
  "sh -c '  eval $H < /tmp/p'"
  "env $H < /tmp/p"
  "timeout 5 $H < /tmp/p"
)

for c in "${PASS_PROSE[@]}" "${PASS_S2B[@]}" "${REFUSE_ARMS[@]}" "${REFUSE_R3[@]}"; do parses "s2d" "$c"; done

# ---- The guard, both mocks, key set -----------------------------------------------------------------------------------
for m in web workspace; do
  if [[ $m == web ]]; then MT=$WEB_T MR=$RW MC=$WEB_A; else MT=$WS_T MR=$W MC=$WS_A; fi
  for d in "$MR" "$NOREPO"; do
    for c in "${PASS_PROSE[@]}"; do allows "$m, S2d: a ) in prose before the hook's path is allowed, as on be009cd" "$MT" "$d" "$c"; done
    for c in "${PASS_S2B[@]}"; do allows "$m, S2d: s2b's pass case is still allowed" "$MT" "$d" "$c"; done
    for c in "${REFUSE_ARMS[@]}"; do refuses "$m, S2d: a case arm running the record hook is still refused" "$MT" "$d" "$c"; done
    for c in "${REFUSE_R3[@]}"; do refuses "$m, S2d: S2c's r3 shape or part C refusal is still refused" "$MT" "$d" "$c"; done
  done
  # The key empty (the mock as committed): nothing here is refused
  for c in "${PASS_PROSE[@]}" "${PASS_S2B[@]}" "${REFUSE_ARMS[@]}" "${REFUSE_R3[@]}"; do
    allows "$m as committed (key empty), S2d: the bash guard allows" "$MC" "$MR" "$c"
  done
done

finish
