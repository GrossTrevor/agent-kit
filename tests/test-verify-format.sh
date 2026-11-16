#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal ${...} and $(...) text
# core-verify T12 (R24, R38): the formatter hook, hooks/kit-format-and-lint.sh, driven as Claude Code drives a
# PostToolUse hook (the JSON payload on stdin; exit 2 hands stderr back to Claude), on the web mock with stub formatter
# modules in $WORK. Then its hooks/kit-hooks.json entry, and kit-info health on the workspace mock: the format hook off
# in its own words, the Stop gate's WARN line byte for byte as S1 has it.
# - Blocked (exit 2): problems left (format exits 1: "Lint errors remain in <rel> after auto-fix" and the first 30 lines
#   of the formatter's output), and a broken formatter (any other exit: "formatter <entry> failed (exit <n>)").
# - Allowed (exit 0): clean; not claimed (3, then no entry left); FORMATTERS empty; a file outside a kit-enabled root;
#   a path inside VENDORED_PATHS; a file that isn't there. The last three never offer the file to a formatter.
# - Entries in order: 3 asks the next entry, 0 stops and allows. The module runs with its cwd at the root.
# - R38, statically: the hook reads its adapter keys with ka_val only.
# Every kit is a copy of a mock's kit/ with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, then exactly
# the FORMATTERS lines a case needs appended. Synthetic data only; needs no git history. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # the hook and git print physical paths
HOOK="$CORE/hooks/kit-format-and-lint.sh"
unset VENDORED_PATHS FORMATTERS AGENT_IMPLEMENTER
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-format-and-lint.sh exists and is executable"; fi

# ---- Stub formatter modules ----------------------------------------------------------------------------------------
# mods/<name>.sh: the format verb's double. It logs "<name> <cwd> <args>" to calls.log, prints fmt/<name>.out (if
# any) on stdout, and exits with fmt/<name>.exit's first line (3, "not my file", when there is none). Every other verb
# exits 3.
mkdir -p "$WORK/mods" "$WORK/fmt"
for m in fa fb; do
  cat > "$WORK/mods/$m.sh" <<EOF
#!/usr/bin/env bash
printf '%s %s %s\n' "$m" "\$(pwd -P)" "\$*" >> "$WORK/calls.log"
[[ "\${1:-}" == format ]] || exit 3
[[ -f "$WORK/fmt/$m.out" ]] && cat "$WORK/fmt/$m.out"
code=3
[[ -f "$WORK/fmt/$m.exit" ]] && IFS= read -r code < "$WORK/fmt/$m.exit"
exit "\${code:-3}"
EOF
  chmod +x "$WORK/mods/$m.sh"
done
FA="$WORK/mods/fa.sh" FB="$WORK/mods/fb.sh"
fmt() {  # fmt <name> <exit> [<lines of output>]: what the stub does next
  printf '%s\n' "$2" > "$WORK/fmt/$1.exit"
  if (( $# > 2 )); then printf '%s\n' "${@:3}" > "$WORK/fmt/$1.out"; else rm -f "$WORK/fmt/$1.out"; fi
}

# mkkit <name> [<FORMATTERS entry>...]: a copy of <mock>'s kit/ under $WORK/kits/<name>, pinned (MOCK picks the mock).
MOCK=web
mkkit() {
  local d="$WORK/kits/$1" e; shift
  mkdir -p "$d"; cp -r "$CORE/tests/mocks/$MOCK/kit" "$d/"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$MOCK/kit/adapter.conf" > "$d/kit/adapter.conf"
  for e in "$@"; do printf 'FORMATTERS=%s\n' "$e" >> "$d/kit/adapter.conf"; done
  printf '%s\n' "$d/kit/adapter.conf"
}
K_NONE=$(mkkit none) || exit 2
K_A=$(mkkit a "$FA") || exit 2
K_AB=$(mkkit ab "$FA" "$FB") || exit 2

# ---- The web repo, and a repo the kit isn't on --------------------------------------------------------------------
ROOT="$WORK/webrepo"; new_git "$ROOT"
mkdir -p "$ROOT/.kit" "$ROOT/src" "$ROOT/vendor/lib"
printf 'BASE_BRANCH=main\nVENDORED_PATHS=vendor/lib/\n' > "$ROOT/.kit/mock.conf"
printf 'export const a = 1;\n' > "$ROOT/src/app.ts"
printf 'module.exports = 1;\n' > "$ROOT/vendor/lib/v.js"
git -C "$ROOT" add -A; git -C "$ROOT" commit -qm enable
PLAIN="$WORK/plain"; new_git "$PLAIN"; mkdir -p "$PLAIN/src"; printf 'export const b = 2;\n' > "$PLAIN/src/app.ts"

# ---- Driving the hook ----------------------------------------------------------------------------------------------
A=$K_A hrc=0 calls=""
# payload <tool> <file> [cwd]: the PostToolUse payload Claude Code sends after an edit.
payload() {
  jq -n --arg t "$1" --arg f "$2" --arg cwd "${3:-$ROOT}" '
    {session_id: "test", transcript_path: "", cwd: $cwd, hook_event_name: "PostToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
                  elif $t == "MultiEdit" then {file_path: $f, edits: [{old_string: "1", new_string: "2"}]}
                  else {file_path: $f, old_string: "1", new_string: "2"} end),
     tool_response: {filePath: $f, success: true}}'
}
# hook <tool> <file> [cwd]: run the hook from cwd; stderr in $out, exit in $hrc, the module log in $calls.
hook() {
  local cwd=${3:-$ROOT} p
  p=$(payload "$1" "$2" "$cwd") || exit 2
  rm -f "$WORK/calls.log"
  ( cd "$cwd" && printf '%s' "$p" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")
  calls=""; [[ -f "$WORK/calls.log" ]] && calls=$(<"$WORK/calls.log")
  if (( SHOW )); then printf '\n$ hook %s %s\nexit %s\n%s\ncalls:\n%s\n' "$1" "$2" "$hrc" "$out" "$calls"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
called() {  # called <label> <expected module names, space-separated, in order; "" for none>
  local got; got=$(awk '{ print $1 }' <<<"$calls" | paste -sd' ' -)
  eq "$1" "$got" "$2"
}

# ---- Blocked ---------------------------------------------------------------------------------------------------
probs=(); for i in $(seq 1 40); do probs+=("$(printf 'problem-%02d src/app.ts:%d synthetic rule' "$i" "$i")"); done
A=$K_A; fmt fa 1 "${probs[@]}"
hook Edit "$ROOT/src/app.ts"
hcode "problems left after auto-fix block (exit 2)" 2
hasf "the message names the file relative to the root" "Lint errors remain in src/app.ts after auto-fix"
has "with the formatter's first line" 'problem-01 src/app\.ts:1 '
has "and its thirtieth" 'problem-30 src/app\.ts:30 '
hasnt "but not its thirty-first" 'problem-31'
eq "at most 30 lines of the formatter's output" "$(grep -cE 'problem-[0-9]{2}' <<<"$out")" 30
called "the one entry was asked" "fa"
cw=$(awk 'NR == 1 { print $2 }' <<<"$calls")
eq "the module runs with its cwd at the root" "$cw" "$ROOT"
eq "it is asked to format" "$(awk 'NR == 1 { print $3 }' <<<"$calls")" "format"
args=$(awk 'NR == 1 { $1 = ""; $2 = ""; $3 = ""; sub(/^ +/, ""); print }' <<<"$calls")
if [[ "$args" == "src/app.ts" || "$args" == "$ROOT/src/app.ts" ]]; then ok
else out="args: $args"; bad "the module is given the edited file"; fi

fmt fa 1 "problem-01 src/app.ts:1 synthetic rule"
hook Write "$ROOT/src/app.ts"
hcode "Write: problems left block too" 2
hasf "Write: the same message" "Lint errors remain in src/app.ts after auto-fix"
hook MultiEdit "$ROOT/src/app.ts"
hcode "MultiEdit: problems left block too" 2

for n in 2 5; do
  fmt fa "$n" "synthetic noise"
  hook Edit "$ROOT/src/app.ts"
  hcode "a broken formatter (exit $n) blocks" 2
  has "it names the entry and the exit ($n)" "formatter [^ ]*fa(\\.sh)? failed \\(exit $n\\)"
  hasnt "and isn't reported as lint errors ($n)" 'Lint errors remain'
done

# ---- Allowed ---------------------------------------------------------------------------------------------------
fmt fa 0
hook Edit "$ROOT/src/app.ts"
hcode "clean (0) allows" 0
hasnt "clean: no lint message" 'Lint errors remain'
called "clean: fa was asked" "fa"

fmt fa 3
hook Edit "$ROOT/src/app.ts"
hcode "not claimed (3), no entry left, allows" 0
eq "not claimed: nothing on stderr" "$out" ""
called "not claimed: fa was asked" "fa"

A=$K_NONE; fmt fa 1 "problem-01 src/app.ts:1 synthetic rule"
hook Edit "$ROOT/src/app.ts"
hcode "FORMATTERS empty allows" 0
called "FORMATTERS empty: no module runs" ""

A=$K_A; fmt fa 1 "problem-01 src/app.ts:1 synthetic rule"
hook Edit "$PLAIN/src/app.ts" "$PLAIN"
hcode "a file outside a kit-enabled root allows" 0
called "not kit-enabled: no module runs" ""
hook Edit "$PLAIN/src/app.ts" "$ROOT"
hcode "and so it does with the payload's cwd in a kit-enabled root" 0
called "not kit-enabled, cwd elsewhere: no module runs" ""

hook Edit "$ROOT/vendor/lib/v.js"
hcode "a path inside VENDORED_PATHS allows" 0
called "vendored: no module runs" ""

hook Edit "$ROOT/src/gone.ts"
hcode "a file that isn't there allows" 0
called "missing file: no module runs" ""
hook Edit "$ROOT/newdir/gone.ts"
hcode "nor in a directory that isn't there" 0
called "missing directory: no module runs" ""

# ---- Entries in order ------------------------------------------------------------------------------------------
A=$K_AB
fmt fa 3; fmt fb 0
hook Edit "$ROOT/src/app.ts"
hcode "3 then 0 allows" 0
called "3 asks the next entry, in order" "fa fb"

fmt fa 0; fmt fb 1 "problem-01 src/app.ts:1 synthetic rule"
hook Edit "$ROOT/src/app.ts"
hcode "0 stops at the first entry and allows" 0
called "0: the second entry isn't asked" "fa"

fmt fa 3; fmt fb 1 "problem-01 src/app.ts:1 from fb"
hook Edit "$ROOT/src/app.ts"
hcode "3 then 1 blocks" 2
hasf "with the second entry's problems" "problem-01 src/app.ts:1 from fb"
hasf "and the message" "Lint errors remain in src/app.ts after auto-fix"
called "3 then 1: both asked, in order" "fa fb"

fmt fa 1 "problem-01 src/app.ts:1 from fa"; fmt fb 0
hook Edit "$ROOT/src/app.ts"
hcode "1 at the first entry blocks" 2
called "1: the second entry isn't asked" "fa"

fmt fa 3; fmt fb 3
hook Edit "$ROOT/src/app.ts"
hcode "neither claims it: allows" 0
called "neither claims it: both asked" "fa fb"

fmt fa 3; fmt fb 7
hook Edit "$ROOT/src/app.ts"
hcode "a broken second entry blocks" 2
has "naming the second entry" "formatter [^ ]*fb(\\.sh)? failed \\(exit 7\\)"

# ---- R38: adapter keys through ka_val only ---------------------------------------------------------------------
if [[ -f "$HOOK" ]]; then
  code_lines=$(grep -nvE '^[[:space:]]*#' "$HOOK")
  out=$(grep -E 'ka_get|ka_list' <<<"$code_lines")
  eq "R38: the hook never calls ka_get or ka_list" "$out" ""
  out=$(grep -E '\$\([[:space:]]*ka_|< <\([[:space:]]*ka_|`[[:space:]]*ka_' <<<"$code_lines")
  eq "R38: no adapter read inside \$( ), < <( ) or backticks" "$out" ""
  out=$(grep -E '\$\([^)]*FORMATTERS' <<<"$code_lines")
  eq "R38: no \$( ) around the FORMATTERS key" "$out" ""
  out=$code_lines; has "R38: FORMATTERS is read with ka_val" 'ka_val[[:space:]]+[A-Za-z_][A-Za-z0-9_]*[[:space:]]+FORMATTERS'
else
  out="$HOOK"; bad "R38: the hook exists to be read"
fi

# ---- The registry entry ----------------------------------------------------------------------------------------
J="$CORE/hooks/kit-hooks.json"
want_entry='{"id": "format-and-lint", "event": "PostToolUse", "matcher": "Edit|Write|MultiEdit", "script": "hooks/kit-format-and-lint.sh", "timeout": 120, "needs": ["FORMATTERS"]}'
got=$(jq -S -c '[.hooks[] | select(.id == "format-and-lint")]' "$J" 2>&1)
eq "kit-hooks.json has the format-and-lint entry, exactly" "$got" "$(jq -S -c '[.]' <<<"$want_entry")"
eq "one entry runs the format hook" "$(jq '[.hooks[] | select(.script == "hooks/kit-format-and-lint.sh")] | length' "$J" 2>&1)" 1
eq "the registry is still schema 1" "$(jq -r '.schema' "$J" 2>&1)" 1

# ---- kit-info health on the workspace mock ---------------------------------------------------------------------
printf '#!/usr/bin/env bash\necho "ws-verify ${1:-quick}: OK (2 repos)"\n' > "$WORK/bin/ws-verify"; chmod +x "$WORK/bin/ws-verify"
MOCK=workspace
WK_NONE=$(mkkit ws-none) || exit 2
WK_A=$(mkkit ws-a "$FA") || exit 2
WS="$WORK/ws"; mkdir -p "$WS/.wskit" "$WS/src"
printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WS/src/$p"; printf 'test -f README.md\n' > "$WS/src/$p/build.sh"
  printf '.claude/worktrees/\n' > "$WS/src/$p/.git/info/exclude"
  git -C "$WS/src/$p" add -A; git -C "$WS/src/$p" commit -qm build
done
cd "$WS" || exit 2
GATE_LINE="WARN hooks the Stop gate is off: VERIFY_STAMP isn't set, so the gate isn't registered (hooks/kit-require-verify.sh)"

KIT_ADAPTER=$WK_NONE run kit-info health
code "workspace, FORMATTERS unset: health still passes" 0
hasnt "workspace, FORMATTERS unset: no FAIL" '^FAIL'
eq "the Stop gate's WARN line is unchanged, byte for byte, and once" "$(grep -cxF -- "$GATE_LINE" <<<"$out")" 1
eq "only the gate's line says the Stop gate is off" "$(grep -c 'the Stop gate is off' <<<"$out")" 1
fline=$(grep -E '^WARN hooks .*FORMATTERS' <<<"$out")
if [[ -n "$fline" ]]; then ok; else bad "a WARN hooks line names FORMATTERS when it isn't set"; fi
out_all=$out; out=$fline
hasnt "the format hook's WARN doesn't call itself the Stop gate" 'Stop gate'
has "it says the format hook is off" 'off'
has "and names the format hook's script" 'kit-format-and-lint\.sh'
out=$out_all

KIT_ADAPTER=$WK_A run kit-info health
code "workspace, FORMATTERS set: health still passes" 0
hasnt "workspace, FORMATTERS set: no FAIL" '^FAIL'
eq "FORMATTERS set: the Stop gate's line is still there, unchanged" "$(grep -cxF -- "$GATE_LINE" <<<"$out")" 1
hasnt "FORMATTERS set: no WARN that the format hook is off" '^WARN hooks .*(FORMATTERS|kit-format-and-lint)'

cd "$WORK" || exit 2
finish
