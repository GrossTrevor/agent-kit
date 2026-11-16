#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-verify T13 (R24): the formatter hook, hooks/kit-format-and-lint.sh, on the workspace mock (several git repos
# under src/, the marker and the config at the workspace root), driven as Claude Code drives a PostToolUse hook (the
# JSON payload on stdin; exit 2 hands stderr back to Claude). T12 covers the web mock; together both mocks have a
# blocked and an allowed case. The root is kit_scope's, as for S1's hooks:
# - a file in a workspace repo: the root is the workspace root, the config (VENDORED_PATHS) is the workspace root's, the
#   module runs there and the message names the file relative to it. Blocked (1, and a broken formatter), allowed (0),
#   not claimed (3, then nothing left);
# - a linked worktree of a workspace repo, inside the workspace and outside it: the root is the worktree. Blocked and
#   allowed;
# - a VENDORED_PATHS path from the workspace root's config: allowed, no module runs;
# - a file outside the workspace (no marker above it), and a file that isn't there: allowed, no module runs.
# Every kit is a copy of the workspace mock's kit/ with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped,
# then exactly the FORMATTERS lines a case needs appended. Synthetic data only; needs no git history. SHOW=1 prints
# each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # the hook and git print physical paths
HOOK="$CORE/hooks/kit-format-and-lint.sh"
unset VENDORED_PATHS FORMATTERS AGENT_IMPLEMENTER
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-format-and-lint.sh exists and is executable"; fi

# ---- A stub formatter module ---------------------------------------------------------------------------------------
# mods/fa.sh logs "fa <cwd> <args>" to calls.log, prints fmt/fa.out (if any) and exits with fmt/fa.exit's first line
# (3, "not my file", when there is none). Every other verb exits 3.
mkdir -p "$WORK/mods" "$WORK/fmt"
cat > "$WORK/mods/fa.sh" <<EOF
#!/usr/bin/env bash
printf '%s %s %s\n' fa "\$(pwd -P)" "\$*" >> "$WORK/calls.log"
[[ "\${1:-}" == format ]] || exit 3
[[ -f "$WORK/fmt/fa.out" ]] && cat "$WORK/fmt/fa.out"
code=3
[[ -f "$WORK/fmt/fa.exit" ]] && IFS= read -r code < "$WORK/fmt/fa.exit"
exit "\${code:-3}"
EOF
chmod +x "$WORK/mods/fa.sh"
FA="$WORK/mods/fa.sh"
fmt() {  # fmt <exit> [<lines of output>]: what the stub does next
  printf '%s\n' "$1" > "$WORK/fmt/fa.exit"
  if (( $# > 1 )); then printf '%s\n' "${@:2}" > "$WORK/fmt/fa.out"; else rm -f "$WORK/fmt/fa.out"; fi
}

# The workspace mock's kit/, pinned, with FORMATTERS=<the stub>.
mkdir -p "$WORK/kits/ws"; cp -r "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws/"
A="$WORK/kits/ws/kit/adapter.conf"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$A"
printf 'FORMATTERS=%s\n' "$FA" >> "$A"

# ---- The workspace: the marker and config at its root, two repos under src/ ------------------------------------
WS="$WORK/ws"; mkdir -p "$WS/.wskit"
printf 'BASE_BRANCH=main\nVENDORED_PATHS=src/pkga/vendor/lib/\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WS/src/$p"; mkdir -p "$WS/src/$p/src"
  printf 'export const %s = 1;\n' "$p" > "$WS/src/$p/src/app.ts"
  printf '.claude/worktrees/\n' > "$WS/src/$p/.git/info/exclude"
done
mkdir -p "$WS/src/pkga/vendor/lib"; printf 'module.exports = 1;\n' > "$WS/src/pkga/vendor/lib/v.js"
for p in pkga pkgb; do git -C "$WS/src/$p" add -A; git -C "$WS/src/$p" commit -qm app; done
# Linked worktrees of pkga: one inside the workspace, one outside it (its config still comes from the workspace root).
WTI="$WS/src/pkga/.claude/worktrees/wt"; git -C "$WS/src/pkga" worktree add -q -b feature/in "$WTI" main
WTO="$WORK/wt-out"; git -C "$WS/src/pkga" worktree add -q -b feature/out "$WTO" main
# A repo outside the workspace: no marker above it.
PLAIN="$WORK/plain"; new_git "$PLAIN"; mkdir -p "$PLAIN/src"; printf 'export const c = 3;\n' > "$PLAIN/src/app.ts"

# ---- Driving the hook ----------------------------------------------------------------------------------------------
hrc=0 calls=""
payload() {  # payload <tool> <file> <cwd>: the PostToolUse payload Claude Code sends after an edit
  jq -n --arg t "$1" --arg f "$2" --arg cwd "$3" '
    {session_id: "test", transcript_path: "", cwd: $cwd, hook_event_name: "PostToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
                  else {file_path: $f, old_string: "1", new_string: "2"} end),
     tool_response: {filePath: $f, success: true}}'
}
hook() {  # hook <tool> <file> <cwd>: run the hook from cwd; stderr in $out, exit in $hrc, the module log in $calls
  local p
  p=$(payload "$1" "$2" "$3") || exit 2
  rm -f "$WORK/calls.log"
  ( cd "$3" && printf '%s' "$p" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")
  calls=""; [[ -f "$WORK/calls.log" ]] && calls=$(<"$WORK/calls.log")
  if (( SHOW )); then printf '\n$ hook %s %s (cwd %s)\nexit %s\n%s\ncalls:\n%s\n' "$1" "$2" "$3" "$hrc" "$out" "$calls"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
ncalls() { if [[ -z "$calls" ]]; then echo 0; else grep -c . <<<"$calls"; fi; }
called_at() {  # called_at <label> <root> <rel>: the module was asked once, to format <rel> (or its absolute path), in <root>
  local cw verb arg
  cw=$(awk 'NR == 1 { print $2 }' <<<"$calls"); verb=$(awk 'NR == 1 { print $3 }' <<<"$calls")
  arg=$(awk 'NR == 1 { $1 = ""; $2 = ""; $3 = ""; sub(/^ +/, ""); print }' <<<"$calls")
  eq "$1: the module is asked once" "$(ncalls)" 1
  eq "$1: the module runs with its cwd at the root" "$cw" "$2"
  eq "$1: it is asked to format" "$verb" format
  if [[ "$arg" == "$3" || "$arg" == "$2/$3" ]]; then ok; else out="args: $arg"; bad "$1: the module is given the edited file"; fi
}
none_called() { eq "$1: no module runs" "$(ncalls)" 0; }

# ---- A file in a workspace repo: the root and the config are the workspace root's ------------------------------
F="$WS/src/pkga/src/app.ts" R=src/pkga/src/app.ts
probs=(); for i in $(seq 1 35); do probs+=("$(printf 'problem-%02d %s:%d synthetic rule' "$i" "$R" "$i")"); done
fmt 1 "${probs[@]}"
hook Edit "$F" "$WS"
hcode "ws repo: problems left after auto-fix block (exit 2)" 2
hasf "ws repo: the message names the file relative to the workspace root" "Lint errors remain in $R after auto-fix"
has "ws repo: with the formatter's first line" 'problem-01 src/pkga/src/app\.ts:1 '
hasnt "ws repo: and no more than 30 lines" 'problem-31'
called_at "ws repo, blocked" "$WS" "$R"

hook Write "$F" "$WS/src/pkga"
hcode "ws repo, cwd inside the repo: still blocks" 2
hasf "ws repo, cwd inside the repo: the same message, relative to the workspace root" "Lint errors remain in $R after auto-fix"
called_at "ws repo, cwd inside the repo" "$WS" "$R"

hook Edit "$WS/src/pkgb/src/app.ts" "$WS"
hcode "ws repo: the other repo blocks too" 2
hasf "ws repo: its path, relative to the workspace root" "Lint errors remain in src/pkgb/src/app.ts after auto-fix"
called_at "ws repo, the other repo" "$WS" "src/pkgb/src/app.ts"

fmt 4 "synthetic noise"
hook Edit "$F" "$WS"
hcode "ws repo: a broken formatter (exit 4) blocks" 2
has "ws repo: it names the entry and the exit" 'formatter [^ ]*fa(\.sh)? failed \(exit 4\)'
hasnt "ws repo: and isn't reported as lint errors" 'Lint errors remain'

fmt 0
hook Edit "$F" "$WS"
hcode "ws repo: clean (0) allows" 0
eq "ws repo, clean: nothing on stderr" "$out" ""
called_at "ws repo, clean" "$WS" "$R"

fmt 3
hook Edit "$F" "$WS"
hcode "ws repo: not claimed (3), no entry left, allows" 0
eq "ws repo, not claimed: nothing on stderr" "$out" ""
called_at "ws repo, not claimed" "$WS" "$R"

# ---- VENDORED_PATHS from the workspace root's config -----------------------------------------------------------
fmt 1 "problem-01 src/pkga/vendor/lib/v.js:1 synthetic rule"
hook Edit "$WS/src/pkga/vendor/lib/v.js" "$WS"
hcode "ws vendored: a path inside the workspace's VENDORED_PATHS allows" 0
none_called "ws vendored"
hook Edit "$WS/src/pkga/vendor/lib/v.js" "$WS/src/pkga"
hcode "ws vendored, cwd inside the repo: allows" 0
none_called "ws vendored, cwd inside the repo"
# The same relative path in the other repo isn't vendored: VENDORED_PATHS is relative to the workspace root.
mkdir -p "$WS/src/pkgb/vendor/lib"; printf 'module.exports = 2;\n' > "$WS/src/pkgb/vendor/lib/v.js"
hook Edit "$WS/src/pkgb/vendor/lib/v.js" "$WS"
hcode "ws vendored: the other repo's vendor/lib isn't in VENDORED_PATHS, so it blocks" 2
called_at "ws, not vendored" "$WS" "src/pkgb/vendor/lib/v.js"

# ---- Linked worktrees of a workspace repo: the root is the worktree --------------------------------------------
for wt in "$WTI" "$WTO"; do
  if [[ "$wt" == "$WTI" ]]; then where="worktree inside the workspace"; else where="worktree outside the workspace"; fi
  printf 'export const pkga = 2;\n' > "$wt/src/app.ts"
  fmt 1 "problem-01 src/app.ts:1 synthetic rule"
  hook Edit "$wt/src/app.ts" "$wt"
  hcode "$where: problems left block (exit 2)" 2
  hasf "$where: the message names the file relative to the worktree" "Lint errors remain in src/app.ts after auto-fix"
  hasf "$where: with the formatter's output" "problem-01 src/app.ts:1 synthetic rule"
  called_at "$where, blocked" "$wt" "src/app.ts"
  hook Edit "$wt/src/app.ts" "$WS"
  hcode "$where, cwd at the workspace root: the file's checkout decides, and it blocks" 2
  called_at "$where, cwd at the workspace root" "$wt" "src/app.ts"
  fmt 0
  hook Edit "$wt/src/app.ts" "$wt"
  hcode "$where: clean (0) allows" 0
  eq "$where, clean: nothing on stderr" "$out" ""
  called_at "$where, clean" "$wt" "src/app.ts"
  fmt 3
  hook Edit "$wt/src/app.ts" "$wt"
  hcode "$where: not claimed (3) allows" 0
  called_at "$where, not claimed" "$wt" "src/app.ts"
done

# ---- Outside the workspace, and a file that isn't there --------------------------------------------------------
fmt 1 "problem-01 src/app.ts:1 synthetic rule"
hook Edit "$PLAIN/src/app.ts" "$PLAIN"
hcode "a repo outside the workspace allows" 0
none_called "outside the workspace"
hook Edit "$PLAIN/src/app.ts" "$WS"
hcode "and so it does with the payload's cwd at the workspace root" 0
none_called "outside the workspace, cwd at the workspace root"
hook Edit "$WS/src/pkga/src/gone.ts" "$WS"
hcode "ws repo: a file that isn't there allows" 0
none_called "ws repo, missing file"

cd "$WORK" || exit 2
finish
