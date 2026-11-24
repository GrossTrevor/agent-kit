#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# The settings files Hawthorne reads (core-0.3.1 C-30: R13-R16) and preflight's flag check (C-29, design §5), on both
# mock kits. HW_EXTRA_MANAGED_DIR points at a managed directory in $WORK, which the reader adds after the real
# /etc/claude-code (never written here, and it may or may not exist, so order is asserted only among the test's files).
#   1. A good set of files: preflight passes and says the settings files parse.
#   2. managed-settings.d/a.json and b.json are read after managed-settings.json, in the order a then b (b is written
#      first). Seen through the overlay's merged sandbox block, where the later file's scalar wins; the keys are the
#      test's own, so a real managed file can't collide.
#   3. A deny rule from a drop-in shows in the dry run, with the drop-in's path.
#   4. An empty project file and an empty drop-in are still skipped without a word (R16).
#   5. A non-JSON project file, user file or drop-in: the dry run warns naming it (stdout and stderr), and preflight
#      FAILs naming it, with no other FAIL.
#   6. A claude whose --help lacks --disallowedTools FAILs preflight, with no other FAIL. The good stub lists all four
#      flags, so it passes before and after the check is added.
# Synthetic data only. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
mkdir -p "$HOME/.claude" "$WORK/oldbin"
# A claude for preflight only: --help with every flag a run needs. The old one lacks --disallowedTools.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == --help ]] && { echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; }
exit 0
EOF
cat > "$WORK/oldbin/claude" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == --help ]] && { echo "--settings --permission-prompts --permission-mode"; exit 0; }
exit 0
EOF
printf '#!/usr/bin/env bash\ncat > /dev/null\n' > "$WORK/bin/notify"
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOF
cat > "$WORK/bin/ws-verify" <<'EOF'
#!/usr/bin/env bash
n=0; for b in src/*/build.sh; do [[ -f "$b" ]] || continue; (cd "${b%/build.sh}" && bash build.sh) || { echo "ws-verify ${1:-quick}: FAILED ($b)"; exit 1; }; n=$((n + 1)); done
echo "ws-verify ${1:-quick}: OK ($n repos)"
EOF
chmod +x "$WORK/bin/"* "$WORK/oldbin/claude"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# The user's file turns the sandbox on; the test's managed directory adds a file and two drop-ins.
USER_FILE="$HOME/.claude/settings.json"
printf '%s\n' '{"permissions": {"deny": ["Bash(rm -rf *)"]}, "sandbox": {"enabled": true, "hwOrderU": "user", "hwOrderUM": "user"}}' > "$USER_FILE"
cp "$USER_FILE" "$WORK/user-settings.good"
X="$WORK/xmanaged"; export HW_EXTRA_MANAGED_DIR="$X"
mkdir -p "$X/managed-settings.d"
printf '%s\n' '{"permissions": {"deny": ["Bash(git merge --no-ff *)"]}, "sandbox": {"hwOrderAB": "b"}}' > "$X/managed-settings.d/b.json"
touch -d @1700000000 "$X/managed-settings.d/b.json"
printf '%s\n' '{"permissions": {"deny": ["Bash(git switch *)"]}, "sandbox": {"hwOrderMA": "a", "hwOrderAB": "a"}}' > "$X/managed-settings.d/a.json"
printf '%s\n' '{"sandbox": {"hwOrderUM": "managed", "hwOrderMA": "managed"}}' > "$X/managed-settings.json"

hw() { run hawthorne "$@"; }
re() { sed 's/[][\.*^$+?(){}|/]/\\&/g' <<<"$1"; }  # a path as an ERE that matches only itself
fails() { grep -c '^FAIL' <<<"$out"; }
spec() {  # spec <specs dir> <slug>: requirements and a one-task plan, approved
  local dir=$1 slug=$2; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  # shellcheck disable=SC2016  # the backticks are markdown
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$VCMD" > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
dry() {  # dry: the dry run, with stdout in $out and stderr in $err
  local e="$WORK/dry.err"
  out=$(hawthorne dry-run 2>"$e"); rc=$?; err=$(cat "$e")
  if (( SHOW )); then printf '\n$ hawthorne dry-run\n%s\n[stderr]\n%s\n' "$out" "$err"; fi
}
warns() {  # warns <label> <path ERE>: the dry run warns, on stdout and stderr, that the file isn't JSON
  local w="warning +$2 isn't valid JSON: Claude Code ignores it"
  has "$1: the dry run's listing warns naming it" "$w"
  local keep=$out; out=$err; has "$1: and so does its stderr" "$w"; out=$keep
}
pf_fails() {  # pf_fails <label> <slug> <path ERE>: preflight FAILs naming the file, and on nothing else
  hw preflight "$2"; code "$1: preflight fails" 1
  has "$1: naming the file" "^FAIL +$3 isn't valid JSON"
  eq "$1: and that is the only FAIL" "$(fails)" 1
}

suite() {  # suite <mock> <slug>, from inside the kit's root
  local m=$1 slug=$2 root_re home_re x_re
  root_re=$(re "$PWD"); home_re=$(re "$HOME"); x_re=$(re "$X")

  # ---- 1. a good set of files
  hw preflight "$slug"; code "$m: preflight passes with good files" 0
  has "$m: and says the settings files parse" '^ok +settings files parse'
  eq "$m: no FAIL" "$(fails)" 0
  hw init "$slug" --budget 1h --delegation-file "$WORK/deleg.md"; code "$m: init" 0

  # ---- 2. and 3. drop-ins: their deny rules show, and their place in the order
  dry; code "$m: the dry run" 0
  has "$m: a.json's deny rule shows, with its path" "git switch x .*Bash\(git switch \*\) \[$x_re/managed-settings\.d/a\.json\]"
  has "$m: so does b.json's" "git merge --no-ff x .*Bash\(git merge --no-ff \*\) \[$x_re/managed-settings\.d/b\.json\]"
  hasnt "$m: no file is called invalid" "isn't valid JSON"
  hw overlay; code "$m: overlay" 0
  local ov=.agent/hawthorne/settings.json
  eq "$m: the user's own sandbox keys are still read" "$(jq -r '.sandbox.hwOrderU' "$ov")" user
  eq "$m: the extra managed-settings.json comes after the user's file" "$(jq -r '.sandbox.hwOrderUM' "$ov")" managed
  eq "$m: a.json comes after managed-settings.json" "$(jq -r '.sandbox.hwOrderMA' "$ov")" a
  eq "$m: b.json comes after a.json, though written first" "$(jq -r '.sandbox.hwOrderAB' "$ov")" b

  # ---- 4. empty files stay silent
  : > .claude/settings.local.json; : > "$X/managed-settings.d/c.json"
  dry; code "$m: the dry run with empty files" 0
  out+=$'\n'"$err"; hasnt "$m: an empty project file isn't mentioned" 'settings\.local\.json'
  hasnt "$m: nor an empty drop-in" 'c\.json'; hasnt "$m: nothing is called invalid" "isn't valid JSON"
  hw preflight "$slug"; code "$m: preflight passes with empty files" 0
  hasnt "$m: and names neither" 'settings\.local\.json|c\.json'
  rm -f .claude/settings.local.json "$X/managed-settings.d/c.json"

  # ---- 5. files that aren't JSON
  printf '{"permissions": {"deny": [\n' > .claude/settings.json
  dry; code "$m: the dry run with a bad project file still runs" 0
  warns "$m project file" "($root_re/)?\.claude/settings\.json"
  pf_fails "$m project file" "$slug" "($root_re/)?\.claude/settings\.json"
  rm -f .claude/settings.json

  printf 'sandbox = on\n' > "$USER_FILE"
  dry; code "$m: the dry run with a bad user file still runs" 0
  warns "$m user file" "(~|$home_re)/\.claude/settings\.json"
  pf_fails "$m user file" "$slug" "(~|$home_re)/\.claude/settings\.json"
  cp "$WORK/user-settings.good" "$USER_FILE"

  printf '{"permissions": oops}\n' > "$X/managed-settings.d/z.json"
  dry; code "$m: the dry run with a bad drop-in still runs" 0
  warns "$m drop-in" "$x_re/managed-settings\.d/z\.json"
  pf_fails "$m drop-in" "$slug" "$x_re/managed-settings\.d/z\.json"
  rm -f "$X/managed-settings.d/z.json"

  # ---- 6. a claude without --disallowedTools
  PATH="$WORK/oldbin:$PATH" run hawthorne preflight "$slug"; code "$m: preflight fails on an old claude" 1
  has "$m: naming the missing flag" '^FAIL .*--disallowedTools'
  eq "$m: and that is the only FAIL" "$(fails)" 1
  hw preflight "$slug"; code "$m: and passes again with the good one" 0
}

# ================================================================================================================
# mocks/web: one repo
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit .claude packages/ui
printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"workspaces":["packages/*"],"scripts":{"test":"node --test"}}\n' > package.json
printf '{"lockfileVersion":3}\n' > package-lock.json; printf '{"name":"ui"}\n' > packages/ui/package.json
printf '.agent/\n.claude/worktrees/\n.claude/settings.json\n.claude/settings.local.json\n' > .git/info/exclude
git add -A; git commit -qm "workspaces"
spec docs/specs sfweb; git add -A docs; git commit -qm "spec sfweb"
suite web sfweb

# ================================================================================================================
# mocks/workspace: repos under src/
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src" "$ROOT/.claude"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add -A; git -C "src/$p" commit -qm build
done
export MOCK_NOW=1900000000; echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
spec specs sfws
suite workspace sfws

finish
