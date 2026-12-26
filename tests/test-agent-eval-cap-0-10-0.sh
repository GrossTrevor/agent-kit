#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # backquotes, stub code and jq programs in single quotes must not expand here
# `agent-eval.sh run` on an incomplete label whose spend has reached --max-usd (core-0-10-0-measure D-4 A, review
# finding F4): it's refused before any session, so no isolation check is paid for a sweep that can't start a try.
# Beside it: a label one cent under the limit goes on, and so does the same label once the limit is raised.
#
# No session starts here. The CLI and bwrap are stubs in $WORK/bin, first on PATH, and every call of `run` checks that
# first (R26). The stub's costs are $0.50 for the isolation check and $0.75 a try.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED CLAUDECODE KIT_STATUS_NOW IN_BWRAP
for v in $(compgen -v EVAL_); do unset "$v"; done
WORK=$(cd "$WORK" && pwd -P)
FX="$CORE/tests/fixtures/agent-eval"
mkdir -p "$WORK/s"
S=""

# ---- the stubs, and the check that they're the ones found (R26)
{
  printf '#!/usr/bin/env bash\nW=%q\n' "$WORK"
  cat <<'STUB'
STUB
  printf '. %q\n' "$FX/run/claude-stub.sh"
} > "$WORK/bin/claude"
cp "$FX/run/help.txt" "$WORK/help.txt"
cat > "$WORK/bin/bwrap" <<'STUB'
#!/usr/bin/env bash
work=""
while (( $# )); do
  case "$1" in
    --) shift; break ;;
    --bind) work=$2; shift 3 ;;
    --ro-bind|--symlink|--setenv) shift 3 ;;
    --dev|--proc|--tmpfs|--chdir) shift 2 ;;
    --unshare-all|--die-with-parent|--new-session|--clearenv) shift ;;
    *) echo "bwrap: the stub doesn't know $1" >&2; exit 97 ;;
  esac
done
cd "$work" || exit 98
exec env -i PATH=/usr/local/bin:/usr/bin:/bin HOME=/nonexistent LC_ALL=C "$@"
STUB
chmod 755 "$WORK/bin/claude" "$WORK/bin/bwrap"
stubbed() { hash -r; [[ "$(type -P claude)" == "$WORK/bin/claude" && "$(type -P bwrap)" == "$WORK/bin/bwrap" ]]; }
if stubbed; then ok; else out="$(type -P claude) $(type -P bwrap)"; bad "the stubs are the ones on PATH (R26); nothing was run"; finish; exit 1; fi

# ---- a small core with one task of its own
base="$WORK/base" A=zq-alpha
mkdir -p "$base/tests" "$base/skills"
for x in VERSION bin lib hooks rules agents templates tools; do cp -R "$CORE/$x" "$base/$x"; done
cp -R "$CORE/skills/verify" "$base/skills/verify"; cp -R "$CORE/tests/mocks" "$base/tests/mocks"
rm -rf "$base/tools/eval/tasks"
d="$base/tools/eval/tasks/$A"
mkdir -p "$d/repo" "$d/hidden"
jq -n '{agent: null, checks: "x", prompt: "Do the first part.", timeout_seconds: 600, allow: ["git status"]}' > "$d/task.json"
printf '#!/usr/bin/env bash\necho checked\n' > "$d/repo/checks.sh"; echo '# x' > "$d/hidden/check.sh"
printf '#!/usr/bin/env bash\necho x >> "${EVAL_CORE%%/src}/graded"\ngrep -q "all good" "$2" && echo PASS || echo "FAIL hidden-tests"\n' > "$d/grade.sh"; chmod 755 "$d/grade.sh"
git init -q -b main "$base"; git -C "$base" add -A -f; git -C "$base" commit -qm core || { bad "the scratch core"; finish; exit 1; }

scenario() {  # scenario <name> <behave.sh text>: sets S
  S="$WORK/s/$1"; mkdir -p "$S/log" "$S/t"; cp -a "$base" "$S/src"; printf '%s\n' "$2" > "$S/behave.sh"
}
sessions() { cat "$S/log/sessions" 2>/dev/null | wc -l; }
started() { grep -vc ' check$' "$S/log/sessions" 2>/dev/null || true; }
sweep() {  # sweep <tag> <arguments of run...>: leaves <tag>.out, .err, .rc, .json, and how many sessions and tries it started
  local tag=$1 all before; shift
  stubbed || { : > "$WORK/unsafe"; return; }
  all=$(sessions) before=$(started)
  (cd "$S" && env TMPDIR="$S/t" timeout -k 10 240 "$S/src/tools/agent-eval.sh" run --label x --task "$A" "$@" > "$S/$tag.out" 2> "$S/$tag.err" < /dev/null; echo $? > "$S/$tag.rc")
  echo "$(( $(sessions) - all ))" > "$S/$tag.sessions"; echo "$(( $(started) - before ))" > "$S/$tag.tries"
  cp "$S/src/.agent/eval/x.json" "$S/$tag.json" 2>/dev/null
}

# Two tries wanted; the first run's limit lets one start. Then the same command at each limit under test.
s_at() {  # s_at <name> <the second run's --max-usd>
  scenario "$1" 'USD=0.75; [[ $KEY != check ]] || USD=0.5'
  sweep one --tries 2 --jobs 1 --max-usd 1.25; sweep two --tries 2 --jobs 1 --max-usd "$2"; sweep three --tries 2 --jobs 1 --max-usd 50
}
# At its limit because of a try that wasn't run (a usage limit), and by unread dollars alone.
s_notrun() {
  scenario notrun 'USD=0.75; [[ $KEY != check ]] || USD=0.5
[[ $KEY == check || -e $S/again ]] || session() { init; result ".is_error = true | .api_error_status = 429"; }'
  sweep one --tries 1 --max-usd 1.25; touch "$S/again"; sweep two --tries 1 --max-usd 1.25; sweep three --tries 1 --max-usd 50
}
s_unread() {
  scenario unread '[[ $KEY == check || -e $S/again ]] || session() { init; }'
  sweep one --tries 2 --jobs 1 --max-usd 4; touch "$S/again"; sweep two --tries 2 --jobs 1 --max-usd 4; sweep three --tries 2 --jobs 1 --max-usd 50
}
s_at same 1.25 & s_at below 1 & s_at above 1.26 & s_notrun & s_unread &
wait

at() { S="$WORK/s/$1"; out=$(cat "$S/$2.out" "$S/$2.err" 2>/dev/null); rc=$(cat "$S/$2.rc" 2>/dev/null); }
file() { cat "$S/$1" 2>/dev/null; }
if [[ -e "$WORK/unsafe" || -e "$WORK/lost" ]]; then out=$(cat "$WORK/lost" 2>/dev/null); bad "every run found the stubs, and stayed in its scenario (R26)"; else ok; fi

for s in same below notrun unread; do
  at "$s" one; code "$s: the control: the label is incomplete" 1; eq "$s: the control: the check ran" "$(( $(file one.sessions) - $(file one.tries) ))" 1
  at "$s" two; code "$s: refused" 2; has "$s: and says it's incomplete" 'x is incomplete'; has "$s: and names the flag" '--max-usd'
  eq "$s: before any session" "$(file two.sessions)" 0; eq "$s: its file as it was" "$(file two.json)" "$(file one.json)"
  at "$s" three; code "$s: a higher limit finishes it" 0; eq "$s: with one check" "$(( $(file three.sessions) - $(file three.tries) ))" 1
done
at above two; code "a cent of room: not refused" 1; eq "the check runs" "$(file two.sessions)" 1
at above three; code "a higher limit finishes it" 0
finish
