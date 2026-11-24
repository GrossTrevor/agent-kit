#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# A settings file that is valid JSON but not one object (core-0.3.1 review, C-30): false, null, 1, "x" and [] each count
# as bad, like a file that doesn't parse. Claude Code ignores them, so a run would go without the file's rules. Null is
# bad too, as in the installer's ki_sandbox_setting (a top-level null is not an object). hw_settings_bad feeds both the
# dry run's warning and preflight's FAIL, so those are what is asserted. On both mock kits, with HW_EXTRA_MANAGED_DIR
# at a managed directory in $WORK (never written under /etc):
#   1. As the project's .claude/settings.json and as a managed drop-in, each value: the dry run warns naming the file
#      (stdout and stderr), and preflight FAILs naming it and on nothing else.
#   2. An object (even an empty one) still passes: preflight passes, the dry run has no warning, and a deny rule in a
#      drop-in object is read.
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
  local m=$1 slug=$2 root_re x_re v k=0 f
  root_re=$(re "$PWD"); x_re=$(re "$X")
  mkdir -p "$X/managed-settings.d"

  hw preflight "$slug"; code "$m: preflight passes with no extra files" 0
  hw init "$slug" --budget 1h --delegation-file "$WORK/deleg.md"; code "$m: init" 0

  # ---- 1. each value that is JSON but not one object
  for v in 'false' 'null' '1' '"x"' '[]'; do
    k=$((k + 1))
    printf '%s\n' "$v" > .claude/settings.json
    dry; code "$m: the dry run with $v as the project file" 0
    warns "$m $v (project)" "($root_re/)?\.claude/settings\.json"
    pf_fails "$m $v (project)" "$slug" "($root_re/)?\.claude/settings\.json"
    rm -f .claude/settings.json
    f="$X/managed-settings.d/m$k.json"
    printf '%s\n' "$v" > "$f"
    dry; code "$m: the dry run with $v as a drop-in" 0
    warns "$m $v (drop-in)" "$x_re/managed-settings\.d/m$k\.json"
    pf_fails "$m $v (drop-in)" "$slug" "$x_re/managed-settings\.d/m$k\.json"
    rm -f "$f"
  done

  # ---- 2. an object still passes
  printf '%s\n' '{}' > .claude/settings.json
  printf '%s\n' '{"permissions": {"deny": ["Bash(git switch *)"]}}' > "$X/managed-settings.d/ok.json"
  dry; code "$m: the dry run with objects" 0
  hasnt "$m: no warning for an object" "isn't valid JSON"
  has "$m: the drop-in's deny rule is read" "Bash\(git switch \*\) \[$x_re/managed-settings\.d/ok\.json\]"
  hw preflight "$slug"; code "$m: preflight passes with objects" 0
  rm -f .claude/settings.json "$X/managed-settings.d/ok.json"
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
