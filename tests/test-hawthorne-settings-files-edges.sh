#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# Two edges of the settings files Hawthorne reads (core-0.3.1 review, C-30: R13-R16), on both mock kits.
# HW_EXTRA_MANAGED_DIR points at a managed directory in $WORK (never written under /etc).
#   1. A file holding two JSON documents isn't one settings file: the dry run warns naming it, preflight FAILs naming
#      it (no other FAIL), and its rules are not read. Project file and drop-in.
#   2. A symlinked drop-in is read (its deny rule shows); so is a symlinked managed-settings.d.
#   3. A dangling symlinked drop-in is reported like a bad file: preflight FAILs naming it, the dry run warns.
# Synthetic data only. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
mkdir -p "$HOME/.claude"
cat > "$WORK/bin/claude" <<'EOS'
#!/usr/bin/env bash
[[ "${1:-}" == --help ]] && { echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; }
exit 0
EOS
printf '#!/usr/bin/env bash\ncat > /dev/null\n' > "$WORK/bin/notify"
cat > "$WORK/bin/mock-verify" <<'EOS'
#!/usr/bin/env bash
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOS
cat > "$WORK/bin/ws-verify" <<'EOS'
#!/usr/bin/env bash
n=0; for b in src/*/build.sh; do [[ -f "$b" ]] || continue; (cd "${b%/build.sh}" && bash build.sh) || { echo "ws-verify ${1:-quick}: FAILED ($b)"; exit 1; }; n=$((n + 1)); done
echo "ws-verify ${1:-quick}: OK ($n repos)"
EOS
chmod +x "$WORK/bin/"*
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
X="$WORK/xmanaged"; export HW_EXTRA_MANAGED_DIR="$X"
mkdir -p "$X"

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
  local m=$1 slug=$2 root_re x_re
  root_re=$(re "$PWD"); x_re=$(re "$X")

  hw preflight "$slug"; code "$m: preflight passes with no extra files" 0
  hw init "$slug" --budget 1h --delegation-file "$WORK/deleg.md"; code "$m: init" 0

  # ---- 1. two JSON documents in one file
  printf '%s\n%s\n' '{"permissions": {"deny": ["Bash(git merge *)"]}}' '{"permissions": {"deny": ["Bash(git switch *)"]}}' > .claude/settings.json
  dry; code "$m: the dry run with a two-document project file" 0
  warns "$m two documents (project)" "($root_re/)?\.claude/settings\.json"
  hasnt "$m: its deny rules aren't read" 'Bash\(git (merge|switch) \*\)'
  pf_fails "$m two documents (project)" "$slug" "($root_re/)?\.claude/settings\.json"
  rm -f .claude/settings.json
  mkdir -p "$X/managed-settings.d"
  printf '{"a": 1}\n{"b": 2}\n' > "$X/managed-settings.d/m.json"
  dry; code "$m: the dry run with a two-document drop-in" 0
  warns "$m two documents (drop-in)" "$x_re/managed-settings\.d/m\.json"
  pf_fails "$m two documents (drop-in)" "$slug" "$x_re/managed-settings\.d/m\.json"
  rm -f "$X/managed-settings.d/m.json"

  # ---- 2. a symlinked drop-in, and a symlinked managed-settings.d
  mkdir -p "$WORK/real"
  printf '%s\n' '{"permissions": {"deny": ["Bash(git switch *)"]}}' > "$WORK/real/s.json"
  ln -s "$WORK/real/s.json" "$X/managed-settings.d/s.json"
  dry; code "$m: the dry run with a symlinked drop-in" 0
  has "$m: the symlinked drop-in's deny rule shows" "git switch x .*Bash\(git switch \*\) \[$x_re/managed-settings\.d/s\.json\]"
  hw preflight "$slug"; code "$m: preflight passes with it" 0
  rm -f "$X/managed-settings.d/s.json"; rmdir "$X/managed-settings.d"
  mkdir -p "$WORK/realdir"; cp "$WORK/real/s.json" "$WORK/realdir/t.json"
  ln -s "$WORK/realdir" "$X/managed-settings.d"
  dry; code "$m: the dry run with a symlinked managed-settings.d" 0
  has "$m: its drop-in's deny rule shows" "git switch x .*Bash\(git switch \*\) \[$x_re/managed-settings\.d/t\.json\]"
  rm -f "$X/managed-settings.d"; mkdir -p "$X/managed-settings.d"

  # ---- 3. a dangling symlinked drop-in is reported, not skipped
  ln -s "$WORK/nowhere.json" "$X/managed-settings.d/dead.json"
  dry; code "$m: the dry run with a dangling drop-in still runs" 0
  warns "$m dangling drop-in" "$x_re/managed-settings\.d/dead\.json"
  pf_fails "$m dangling drop-in" "$slug" "$x_re/managed-settings\.d/dead\.json"
  rm -f "$X/managed-settings.d/dead.json"
  hw preflight "$slug"; code "$m: and preflight passes again once it is gone" 0
}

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
