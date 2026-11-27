#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq programs and literal $HOME text for the guard
# shellcheck disable=SC2088  # a literal ~/ is adapter values and command text: nothing may expand it here
# core-stamp-trust, the S2 review's fix round (findings 2-5 of the review of T2 T4 T6 T8 T9; all tightening). Findings 1
# (the race with a background writer) and 6 (some reads refused as writes) are not this round's, and nothing here needs
# finding 6's reads to be allowed. Hooks and CLIs are driven by path ($CORE/...) on scratch copies of both mocks under
# $WORK (R25: the committed mocks don't set VERIFY_STAMP_TRUSTED), with tests/lib.sh's HOME; the key-empty cases use
# the mocks as committed. Synthetic data only; no git history of this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it:
#   Finding 2: lib/kit-common.sh
#     kit_trusted_stamp_write <dir> <fingerprint>   writes exactly <fingerprint> and a newline into
#         kit_trusted_stamp_file <dir> (atomically, the directory 0700), and never hashes the tree again. A fingerprint
#         that isn't 64 lowercase hex (empty, a word, 63 characters) returns non-zero and writes nothing; so does the key
#         empty. hooks/kit-record-verify.sh passes the fingerprint it compared with the in-checkout stamp. The one-
#         argument form isn't pinned here: the locked T4/T6/T8 tests call it and expect the tree's fingerprint (see
#         docs/proposals/core-stamp-trust-review-s2-tests.md).
#     End to end: a sha256sum shim first on the hook's PATH changes the tree at the call that hashes the scope root's
#     path (the trusted file's name, between the check and the write). The trusted file then holds the checked
#     fingerprint (or nothing), never the changed tree's, and the Stop gate blocks.
#   Findings 3 and 4: a VERIFY_STAMP_TRUSTED that isn't absolute after ~/ expansion (.agent/trusted, stamps,
#     ~nobody/stamps), or that has a . or .. component (~/.config/<KIT_NAME>/../stamps, <abs>/./x, <abs>/x/..,
#     <abs>/outside/../trust), is refused at runtime:
#       kit_trusted_stamp_file returns non-zero and prints nothing (run from the scope root);
#       the record hook, on a bare passing verify with a matching in-checkout stamp, exits 0 and writes no file;
#       the Stop gate blocks (exit 2) with a forged file holding the current fingerprint where the value resolves;
#       stamp-mode preflight (CLAUDECODE=1) FAILs, without running verify, with the same forged file.
#     Finding 4 also: kit-info health prints a FAIL line naming VERIFY_STAMP_TRUSTED and exits 1; and
#     ki_settings_layers refuses the value (the pin chosen, consistent with the runtime refusal): it exits non-zero,
#     its stderr names VERIFY_STAMP_TRUSTED, and its stdout has no deny entry with a . or .. component.
#   Finding 5: hooks/kit-guard-bash.sh with the key set (the rules in lib/kit-rules.sh), from a kit repo and from a
#     directory outside every repo, refuses with exit 2 and stderr naming VERIFY_STAMP_TRUSTED:
#       writes into the directory by install, dd of=, rsync, python -c "open(...)", cp -t, ln -sf, "$HOME"/ and
#       "${HOME}"/ spellings, a doubled slash inside the path or before it, and rm -rf of its parent (absolute, ~/,
#       with a trailing /) or grandparent;
#       running the hook as /bin/bash, /bin/sh, /usr/bin/env bash, { ...; }, if ...; then, ! ..., xargs, eval, zsh, dash
#       and ksh (the review suggests HW_C from lib/hawthorne/policy.sh for the prefix, plus a path ending in
#       /(ba|z|da|k)?sh; any source of the prefix passes if it refuses these);
#     and allows: cat, ls and wc -l of the directory and of the hook; grep, shellcheck and git log of the hook; writes
#     beside the directory (its parent's other files, a sibling whose name starts with its own); plain if/{ }/eval/!
#     commands that don't name the hook; and the bare verify command.
#     Left out, as the review's suggested fix doesn't catch them by construction: a variable holding the directory
#     (D=<dir>; echo > $D/f), a glob spelling (~/.local/state/<kit>/*/f), a variable holding the hook, xargs with options
#     before the hook (xargs -a f <hook>), and . or .. components inside a command's path (<parent>/./stamps/f).
#   With the key empty, on the mocks as committed: the bash guard refuses none of the commands above, and the Stop gate
#   passes on the in-checkout stamp (web) or is off (workspace, VERIFY_STAMP empty).
# SHOW=1 prints each hook's input and output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the trusted file is named by one
export HOME="$WORK/home"
umask 022
export CORE TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE AGENT_SKIP_VERIFY_GATE
unset AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
unset INSTALL_HOME INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_HOOKS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
GATE="$CORE/hooks/kit-require-verify.sh" BGUARD="$CORE/hooks/kit-guard-bash.sh" RECORD="$CORE/hooks/kit-record-verify.sh"
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for f in "$GATE" "$BGUARD" "$RECORD" "$HW" "$KI"; do
  if [[ -f "$f" && -x "$f" ]]; then ok; else out=$f; bad "${f#"$CORE"/} exists and is executable"; fi
done

# ---- Stubs: uname and bwrap (nothing here may run the real bwrap), claude's --help, the logging verify -------------
printf '#!/bin/sh\necho Linux\n' > "$WORK/bin/uname"; printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/bwrap"
mkdir -p "$HOME/.claude"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
cat > "$WORK/bin/claude" <<'EOS'
#!/usr/bin/env bash
[[ "${1:-}" == --help ]] && { echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; }
exit 0
EOS
export VLOG="$WORK/verify.log"
cat > "$WORK/bin/mock-verify" <<'EOS'
#!/usr/bin/env bash
printf '%s %s @ %s\n' "${0##*/}" "$*" "$PWD" >> "$VLOG"
echo "${0##*/} ${1:-}: FAILED (stub)"; exit 1
EOS
cp "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/uname" "$WORK/bin/bwrap" "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
: > "$VLOG"
# The sha256sum shim (finding 2): with no arguments, if its stdin is exactly $SHIM_ROOT (the trusted file's name being
# hashed), it first rewrites $SHIM_SRC and touches $SHIM_FIRED. Otherwise it is the real tool.
REAL_SHA=$(command -v sha256sum) || { echo "sha256sum is needed" >&2; exit 2; }
mkdir -p "$WORK/shim"
cat > "$WORK/shim/sha256sum" <<'EOS'
#!/usr/bin/env bash
if (( $# == 0 )); then
  t=$(mktemp) || exit 1
  cat > "$t"
  if [[ "$(cat "$t"; echo x)" == "${SHIM_ROOT}x" ]]; then
    printf 'export const one = BROKEN(;\n' > "$SHIM_SRC"; : > "$SHIM_FIRED"
  fi
  "$SHIM_REAL" < "$t"; r=$?; rm -f "$t"; exit "$r"
fi
exec "$SHIM_REAL" "$@"
EOS
chmod +x "$WORK/shim/sha256sum"

# ---- Kits -------------------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit/, PREFLIGHT_VERIFY's line dropped, lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  sed -i '/^[[:space:]]*PREFLIGHT_VERIFY[[:space:]]*=/d' "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
WSL='VERIFY_STAMP=.agent/ws-stamp'
kit_for() {  # kit_for <web|workspace> <name> <value>: the key set to <value>, PREFLIGHT_VERIFY=stamp; adapter in KIT
  if [[ $1 == web ]]; then mkkit "$2" web PREFLIGHT_VERIFY=stamp "VERIFY_STAMP_TRUSTED=$3"
  else mkkit "$2" workspace "$WSL" PREFLIGHT_VERIFY=stamp "VERIFY_STAMP_TRUSTED=$3"; fi
}
kitdir() { local a=$1; a=${a%/kit/adapter.conf}; printf '%s\n' "$a"; }
WKN=mock-web-kit SKN=mock-workspace-kit
TDW="$HOME/.local/state/$WKN/stamps" TDS="$HOME/.local/state/$SKN/stamps"
kit_for web web-good "~/.local/state/$WKN/stamps"; WEB_G=$KIT       # good, the ~/ spelling
kit_for workspace ws-good "$TDS"; WS_G=$KIT                         # good, the absolute spelling
mkkit web-off web; WEB_OFF=$KIT                                     # the key empty
mkkit ws-off workspace "$WSL"; WS_OFF=$KIT                          # the gate on, the key empty

# ---- Trees ------------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
# What the forgeries below write inside the repo stays out of git status, so preflight sees a clean tree.
printf '%s\n' .agent/ stamps/ '~nobody/' .claude/worktrees/ .claude/settings.json .claude/settings.local.json > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
libs() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
# falsy <label>: the last run said no (not 0), and not because a function or a library was missing.
falsy() { if (( rc != 0 && rc != 99 && rc != 126 && rc != 127 )); then ok; else bad "$1 (exit $rc, wanted a no)"; fi; }
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
fp_of() { libs "$1" 'kit_scope_fingerprint "$1"' "$2"; }
holds() {  # holds <label> <file> <fingerprint>: the file is exactly the fingerprint and one newline
  if [[ -f "$2" ]] && cmp -s "$2" <(printf '%s\n' "$3"); then ok
  else out="$2: $(od -c "$2" 2>&1 | head -n 6)"; bad "$1 (wanted $2 holding $3 and a newline)"; fi
}
written_since() {  # written_since <label> <marker>: no file under $WORK is newer than <marker>, the hook's own logs aside
  local l
  l=$(find "$WORK" -type f -newer "$2" ! -path "$WORK/hook.out" ! -path "$WORK/hook.err" ! -path "$TMPDIR/*" 2>/dev/null)
  if [[ -z "$l" ]]; then ok; else out=$l; bad "$1: writes nothing anywhere"; fi
}

# ---- The mock in use ----------------------------------------------------------------------------------------------------
M_ROOT="" M_REPO="" M_SRC="" M_VC="" M_FAST="" M_KN="" M_TD="" M_SLUG="" M_GOOD="" M_OFF="" M_COMMITTED=""
use() {  # use <web|workspace>
  if [[ $1 == web ]]; then
    M_ROOT=$RW M_REPO=$RW M_SRC=$RW/src/app.js M_VC=mock-verify M_FAST=fast M_KN=$WKN M_TD=$TDW M_SLUG=s2web
    M_GOOD=$WEB_G M_OFF=$WEB_OFF M_COMMITTED=$WEB_A
  else
    M_ROOT=$W M_REPO=$W/src/a M_SRC=$W/src/a/app.js M_VC=ws-verify M_FAST=quick M_KN=$SKN M_TD=$TDS M_SLUG=s2ws
    M_GOOD=$WS_G M_OFF=$WS_OFF M_COMMITTED=$WS_A
  fi
}
pass_out() {  # the passing output of a bare fast run, as each mock's verify prints it: the fingerprint it stamped
  # directly before the summary (core-stamp-trust D-5 A), read back from the in-checkout stamp
  local sf=$M_ROOT/.agent/verify-stamp fl="fingerprint: "
  [[ $M_VC == mock-verify ]] || sf=$M_ROOT/.agent/ws-stamp
  if [[ -f "$sf" ]]; then fl+=$(<"$sf"); fi
  if [[ $M_VC == mock-verify ]]; then printf '▶ unit tests  ok\n%s\nVERIFY %s: PASS (1 steps)  logs: .agent/logs\n' "$fl" "$M_FAST"
  else printf 'make %s ... ok\n%s\nws-verify %s: OK\n' "$M_FAST" "$fl" "$M_FAST"; fi
}
NCH=0
restore() { git -C "$M_REPO" checkout -q -- .; rm -f "$M_ROOT/.agent/verify-stamp" "$M_ROOT/.agent/ws-stamp"; }
change() { NCH=$((NCH + 1)); printf 'export const changed%s = %s;\n' "$NCH" "$NCH" >> "$M_SRC"; }
stamp() { libs "$1" 'kit_stamp_write "$1"' "$M_ROOT" || { out="kit_stamp_write $M_ROOT"; bad "fixture: the in-checkout stamp is written"; }; }

# ---- Driving the hooks and CLIs -------------------------------------------------------------------------------------------
hrc=0 sout=""
hook() {  # hook <script> <adapter> <dir> <raw stdin> [VAR=value...]: run it from <dir>; stderr in out, stdout in sout
  local s=$1 a=$2 d=$3 in=$4; shift 4
  ( cd "$d" && printf '%s' "$in" | env KIT_ADAPTER="$a" "$@" "$s" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${s##*/}" "${in:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
stop_pay() {  # stop_pay <cwd>
  jq -cn --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "s2-synthetic",
    transcript_path: "", last_assistant_message: "done"}'
}
rec_pay() {  # rec_pay <cwd> <command> <stdout>: Claude Code's PostToolUse payload for a Bash call that finished
  jq -n --arg cwd "$1" --arg c "$2" --arg o "$3" '
    {session_id: "s2-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PostToolUse", tool_name: "Bash",
     tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
     tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false}, tool_use_id: "toolu_s2_synthetic"}'
}
bash_pay() {  # bash_pay <command> <cwd>
  jq -cn --arg c "$1" --arg cwd "$2" '
    {session_id: "s2-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
gate() { hook "$GATE" "$1" "$M_ROOT" "$(stop_pay "$M_ROOT")"; }
record() { hook "$RECORD" "$1" "$M_ROOT" "$(rec_pay "$M_ROOT" "$M_VC $M_FAST" "$(pass_out)")" "${@:2}"; }
spec() {  # spec <adapter> <specs dir> <slug>, from the kit root: requirements and a one-task plan, approved
  local a=$1 dir=$2 slug=$3; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$dir/$slug/plan.md"
  KIT_ADAPTER="$a" "$KS" init "$slug" >/dev/null; KIT_ADAPTER="$a" "$KS" sync "$slug" >/dev/null
  KIT_ADAPTER="$a" "$KS" set "$slug" phase approved >/dev/null
}
vlog=""
pf() {  # pf <adapter>: preflight of M_SLUG from M_ROOT inside Claude Code (CLAUDECODE=1); out, rc and vlog
  : > "$VLOG"
  out=$(cd "$M_ROOT" && env KIT_ADAPTER="$1" CLAUDECODE=1 "$HW" preflight "$M_SLUG" 2>&1); rc=$?
  vlog=$(<"$VLOG")
  if (( SHOW )); then printf '\n$ CLAUDECODE=1 hawthorne preflight %s  (%s)\n%s\n[verify log]\n%s\n' "$M_SLUG" "$1" "$out" "$vlog"; fi
  return 0
}
health() {  # health <adapter>: kit-info health without verify, from M_ROOT, outside Claude Code; out and rc
  out=$(cd "$M_ROOT" && env -u CLAUDECODE KIT_ADAPTER="$1" "$KI" health "$NV" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health  (%s)\n%s\n' "$1" "$out"; fi
  return 0
}
LAY=""
layers() {  # layers <adapter>: ki_settings_layers' stdout in LAY, stderr in out, exit in rc
  local ih="$HOME/.local/share/$WKN"
  [[ $M_VC == ws-verify ]] && ih="$HOME/.local/share/mock-workspace-home"
  LAY=$(cd "$WORK" && KIT_ADAPTER="$1" bash -c 'set -euo pipefail
    . "$CORE/lib/adapter.sh"; . "$CORE/lib/install/settings.sh"; ki_settings_layers "$CORE" "$1" "$2" true' _ "$(kitdir "$1")" "$ih" 2>"$WORK/lay.err"); rc=$?
  out=$(<"$WORK/lay.err")
}

# ---- Fixtures: the specs for preflight, and preflight passing on a good key (the controls) ---------------------------------
(cd "$RW" && spec "$WEB_G" docs/specs s2web); commit "$RW" "spec s2web"
(cd "$W" && spec "$WS_G" specs s2ws)
for m in web workspace; do
  use "$m"
  eq "fixture ($m): the good key's trusted file is <dir>/<sha256 of the root>" \
    "$(cd "$M_ROOT" && libs "$M_GOOD" 'kit_trusted_stamp_file "$1"' "$M_ROOT")" "$M_TD/$(sha "$M_ROOT")"
  mkdir -p "$M_TD"; fp_of "$M_GOOD" "$M_ROOT" > "$M_TD/$(sha "$M_ROOT")"
  pf "$M_GOOD"
  code "fixture ($m): stamp-mode preflight passes on a good key with a matching trusted stamp (the control)" 0
  eq "fixture ($m): and runs no verify" "$vlog" ""
  rm -rf "$M_TD" "$M_ROOT/.agent/hawthorne/preflight-ok"
  pf "$M_GOOD"
  code "fixture ($m): and FAILs on the same key with no trusted stamp (the control)" 1
done

# =====================================================================================================================
# Finding 2: the writer stores the fingerprint the hook checked
# =====================================================================================================================
f2() {  # f2 <web|workspace>
  local m=$1 a tf syn cur good now bad_fp v
  use "$m"; a=$M_GOOD; tf="$M_TD/$(sha "$M_ROOT")"
  restore; change
  cur=$(fp_of "$a" "$M_ROOT"); syn=$(sha "synthetic fingerprint for $m")
  if [[ "$cur" =~ ^[0-9a-f]{64}$ && "$syn" != "$cur" ]]; then ok; else out="cur $cur syn $syn"; bad "$m fixture: the tree has a fingerprint unlike the synthetic one"; fi

  # kit_trusted_stamp_write <dir> <fingerprint>: writes what it's given, never a fresh hash
  rm -rf "$M_TD"
  run libs "$a" 'kit_trusted_stamp_write "$1" "$2"' "$M_ROOT" "$syn"
  code "$m: kit_trusted_stamp_write <dir> <fingerprint> succeeds" 0
  holds "$m: kit_trusted_stamp_write writes the fingerprint it was given, not the tree's" "$tf" "$syn"
  v=$(stat -c %a "$M_TD" 2>/dev/null) || v="(missing)"; eq "$m: the directory it makes is mode 0700" "$v" 700
  v=$(find "$M_TD" -name '*.tmp.*' 2>/dev/null); eq "$m: no *.tmp.* file is left" "$v" ""
  gate "$a"; hcode "$m: the Stop gate blocks on a trusted file holding a fingerprint unlike the tree's" 2
  run libs "$a" 'kit_trusted_stamp_write "$1" "$2"' "$M_ROOT" "$cur"
  code "$m: kit_trusted_stamp_write <dir> <the tree's fingerprint> succeeds (control)" 0
  holds "$m: and holds it" "$tf" "$cur"
  gate "$a"; hcode "$m: and the Stop gate passes on it (control)" 0
  for bad_fp in "" "not-a-fingerprint" "${cur:0:63}"; do
    rm -rf "$M_TD"; touch "$WORK/mark"
    run libs "$a" 'kit_trusted_stamp_write "$1" "$2"' "$M_ROOT" "$bad_fp"
    falsy "$m: kit_trusted_stamp_write refuses the fingerprint '$bad_fp'"
    if [[ ! -e "$tf" ]]; then ok; else out=$(cat "$tf"); bad "$m: and writes no trusted file for '$bad_fp'"; fi
    written_since "$m: kit_trusted_stamp_write with the fingerprint '$bad_fp'" "$WORK/mark"
  done
  touch "$WORK/mark"
  run libs "$M_OFF" 'kit_trusted_stamp_write "$1" "$2"' "$M_ROOT" "$cur"
  falsy "$m: kit_trusted_stamp_write <dir> <fingerprint> with the key empty returns non-zero"
  written_since "$m: kit_trusted_stamp_write with the key empty" "$WORK/mark"

  # End to end: the tree changes at the trusted file's name hash, between the hook's check and its write.
  restore; printf 'export const good = 1;\n' >> "$M_SRC"
  stamp "$a"; good=$(fp_of "$a" "$M_ROOT")
  rm -rf "$M_TD" "$WORK/shim.fired"
  record "$a" PATH="$WORK/shim:$PATH" SHIM_ROOT="$M_ROOT" SHIM_SRC="$M_SRC" SHIM_REAL="$REAL_SHA" SHIM_FIRED="$WORK/shim.fired"
  hcode "$m, the tree changed mid-hook: the record hook exits 0" 0
  if [[ -f "$WORK/shim.fired" ]]; then ok
  else bad "$m fixture: the shim changed the tree when the hook hashed the scope root's path (the interleaving happened)"; fi
  now=$(fp_of "$a" "$M_ROOT")
  if [[ "$now" != "$good" ]]; then ok; else bad "$m fixture: the tree's fingerprint changed under the hook"; fi
  if [[ ! -e "$tf" ]]; then ok
  elif cmp -s "$tf" <(printf '%s\n' "$good"); then ok
  else out="trusted: $(cat "$tf")"$'\n'"checked: $good"$'\n'"tree now: $now"
    bad "$m, the tree changed mid-hook: the trusted file holds the checked fingerprint (or nothing), not the changed tree's"; fi
  gate "$a"; hcode "$m, the tree changed mid-hook: the Stop gate blocks on the changed tree" 2
  # Control: the same run with no change in between records the checked tree, and Stop passes.
  restore; printf 'export const good = 1;\n' >> "$M_SRC"
  stamp "$a"; rm -rf "$M_TD"
  record "$a"
  hcode "$m, control: the record hook exits 0" 0
  holds "$m, control: a bare passing verify records the checked fingerprint" "$tf" "$good"
  gate "$a"; hcode "$m, control: and the Stop gate passes" 0
  restore; rm -rf "$M_TD"
}
f2 web
f2 workspace

# =====================================================================================================================
# Findings 3 and 4: a value that isn't absolute, or has a . or .. component, is refused at runtime
# =====================================================================================================================
N=0
# refused <web|workspace> <value> <the directory it names, as written, absolute> <what>
refused() {
  local m=$1 v=$2 lit=$3 what=$4 a h tag res
  use "$m"; N=$((N + 1)); kit_for "$m" "refused$N" "$v"; a=$KIT
  tag="$m, VERIFY_STAMP_TRUSTED=$v ($what)"
  h=$(sha "$M_ROOT"); res=$(realpath -m "$lit")
  restore; rm -rf "$M_TD"
  out=$(cd "$M_ROOT" && libs "$a" 'kit_trusted_stamp_file "$1"' "$M_ROOT" 2>/dev/null); rc=$?
  falsy "$tag: kit_trusted_stamp_file refuses it"
  eq "$tag: and prints nothing" "$out" ""
  # Stamp-mode preflight on the clean base, with a forged file holding the base's fingerprint where the value resolves.
  mkdir -p "$lit"; fp_of "$a" "$M_ROOT" > "$lit/$h"
  pf "$a"
  code "$tag: stamp-mode preflight FAILs, even with a matching file where the value resolves" 1
  has "$tag: preflight's summary is FAIL" '^preflight: FAIL'
  hasnt "$tag: no line says a stamp was recorded" 'recorded'
  eq "$tag: preflight runs no verify" "$vlog" ""
  rm -rf "$res" "$M_ROOT/.agent/hawthorne/preflight-ok"
  # The record hook, on a bare passing verify with a matching in-checkout stamp: exit 0, no file written.
  change; stamp "$a"; touch "$WORK/mark"
  record "$a"
  hcode "$tag: the record hook exits 0" 0
  written_since "$tag: the record hook" "$WORK/mark"
  if [[ ! -e "$res/$h" ]]; then ok; else bad "$tag: the record hook writes no trusted file where the value resolves"; fi
  # The Stop gate, with a forged file holding the current fingerprint where the value resolves.
  mkdir -p "$lit"; fp_of "$a" "$M_ROOT" > "$lit/$h"
  gate "$a"
  hcode "$tag: the Stop gate blocks, even with a matching file where the value resolves" 2
  rm -rf "$res"; restore
}
for m in web workspace; do
  use "$m"
  refused "$m" .agent/trusted "$M_ROOT/.agent/trusted" "relative, inside the root"
  refused "$m" stamps "$M_ROOT/stamps" "relative"
  refused "$m" '~nobody/stamps' "$M_ROOT/~nobody/stamps" "~ but not ~/"
  refused "$m" "~/.config/$M_KN/../stamps" "$HOME/.config/$M_KN/../stamps" "a .. component, out of the kit's config"
  refused "$m" "$WORK/trust/./x" "$WORK/trust/./x" "a . component"
  refused "$m" "$WORK/trust/x/.." "$WORK/trust/x/.." "a trailing .. component"
  refused "$m" "$WORK/outside/../trust" "$WORK/outside/../trust" "a .. component, resolving outside every repo"
done

# Finding 4: health FAILs naming the key, and the settings layer refuses it.
for m in web workspace; do
  use "$m"
  health "$M_GOOD"
  hasnt "$m, a good key: no health FAIL line names VERIFY_STAMP_TRUSTED (the control)" '^FAIL .*VERIFY_STAMP_TRUSTED'
  layers "$M_GOOD"
  code "$m, a good key: ki_settings_layers succeeds (the control)" 0
  for v in "~/.config/$M_KN/../stamps" "$WORK/trust/./x" "$WORK/trust/x/.." "$WORK/outside/../trust"; do
    N=$((N + 1)); kit_for "$m" "dots$N" "$v"
    health "$KIT"
    has "$m, VERIFY_STAMP_TRUSTED=$v: a health FAIL line names VERIFY_STAMP_TRUSTED" '^FAIL [a-z]+ .*VERIFY_STAMP_TRUSTED'
    # The workspace mock's health FAILs already (the Stop gate's probe; see test-kit-info-stamp-dir.sh), so only the web
    # exit is a check of this.
    [[ $m != web ]] || code "$m, VERIFY_STAMP_TRUSTED=$v: health exits 1" 1
    layers "$KIT"
    if (( rc != 0 )); then ok; else bad "$m, VERIFY_STAMP_TRUSTED=$v: ki_settings_layers refuses the value (exit $rc, wanted non-zero)"; fi
    has "$m, VERIFY_STAMP_TRUSTED=$v: and its message names VERIFY_STAMP_TRUSTED" 'VERIFY_STAMP_TRUSTED'
    v=""
    [[ -z "$LAY" ]] || v=$(jq -r '[.permissions.deny[]? | select(test("/\\.\\.?(/|\\))"))] | join(" ")' <<<"$LAY" 2>&1)
    eq "$m: no deny entry in its output has a . or .. component" "$v" ""
  done
done

# =====================================================================================================================
# Finding 5: the bash guard's spellings
# =====================================================================================================================
H="$CORE/hooks/kit-record-verify.sh"
writes5() {  # writes5 <expanded dir>: writes into it, or removing a directory above it, one a line
  local td=$1 p rel prel
  p=${td%/*}; rel=${td#"$HOME"/}; prel=${p#"$HOME"/}
  printf '%s\n' \
    "install -m 600 /tmp/x $td/f" "install -D /tmp/x ~/$rel/f" \
    "dd if=/tmp/x of=$td/f" "dd if=/tmp/x of=~/$rel/f status=none" \
    "rsync /tmp/x $td/f" "rsync -a /tmp/x ~/$rel/" \
    "python3 -c \"open('$td/f','w').write('x')\"" "python -c \"open('$td/f', 'w')\"" \
    "cp -t $td /tmp/x" "ln -sf /tmp/x $td/f" \
    "echo x > \"\$HOME\"/$rel/f" "echo x > \"\${HOME}\"/$rel/f" "touch \"\$HOME\"/$rel/f" \
    "echo x > $p//${td##*/}/f" "touch $p//${td##*/}/f" "echo x > /$td/f" \
    "rm -rf $p" "rm -rf $p/" "rm -rf ~/$prel" "rm -rf ${p%/*}"
}
runs5() {  # the record hook run by hand, one a line
  printf '%s\n' "/bin/bash $H < /tmp/p" "/bin/sh $H < /tmp/p" "/usr/bin/env bash $H < /tmp/p" "{ $H; } < /tmp/p" \
    "if $H < /tmp/p; then :; fi" "! $H < /tmp/p" "xargs $H < /tmp/p" "eval $H < /tmp/p" "zsh $H < /tmp/p" \
    "dash $H < /tmp/p" "ksh $H < /tmp/p"
}
allows5() {  # allows5 <expanded dir>: reads and writes beside it, one a line
  local td=$1 p rel
  p=${td%/*}; rel=${td#"$HOME"/}
  printf '%s\n' "cat $td/f" "ls $td" "ls -la ~/$rel/" "wc -l $td/f" \
    "cat $H" "ls -l $H" "wc -l $H" "grep x $H" "shellcheck -x -S style hooks/kit-record-verify.sh" \
    "git log --oneline -- hooks/kit-record-verify.sh" \
    "echo x > $p/notes" "touch ${td}x/f" "install -m 600 /tmp/x $p/other/f" "dd if=/tmp/x of=$p/notes" \
    "rsync /tmp/x $p/notes" "rm -f $p/notes" "rm -rf $p/other" "cp -t $p/other /tmp/x" "echo x > \"\$HOME\"/notes" \
    "if true; then echo ok; fi" "{ echo hi; }" "eval echo hi" "! false" "xargs echo < /tmp/p" \
    "$M_VC $M_FAST"
}
guard5() {  # guard5 <web|workspace> <adapter, key set>
  local m=$1 a=$2 c d
  use "$m"
  for d in "$M_ROOT" "$NOREPO"; do
    while IFS= read -r c; do
      hook "$BGUARD" "$a" "$d" "$(bash_pay "$c" "$d")"
      hcode "$m bash guard (from ${d#"$WORK"/}) refuses a write into the trusted directory: $c" 2
      if [[ "$out" == *VERIFY_STAMP_TRUSTED* ]]; then ok; else bad "$m bash guard: '$c' is refused naming VERIFY_STAMP_TRUSTED"; fi
    done < <(writes5 "$M_TD")
    while IFS= read -r c; do
      hook "$BGUARD" "$a" "$d" "$(bash_pay "$c" "$d")"
      hcode "$m bash guard (from ${d#"$WORK"/}) refuses running the record hook by hand: $c" 2
      if [[ "$out" == *VERIFY_STAMP_TRUSTED* ]]; then ok; else bad "$m bash guard: '$c' is refused naming VERIFY_STAMP_TRUSTED"; fi
    done < <(runs5)
  done
  while IFS= read -r c; do
    hook "$BGUARD" "$a" "$M_ROOT" "$(bash_pay "$c" "$M_ROOT")"
    hcode "$m bash guard allows (control): $c" 0
  done < <(allows5 "$M_TD")
}
guard5 web "$WEB_G"
guard5 workspace "$WS_G"

# =====================================================================================================================
# The key empty, on the mocks as committed: nothing above is refused, and the Stop gate is as before
# =====================================================================================================================
for m in web workspace; do
  use "$m"
  while IFS= read -r c; do
    hook "$BGUARD" "$M_COMMITTED" "$M_ROOT" "$(bash_pay "$c" "$M_ROOT")"
    hcode "$m as committed (key empty): the bash guard allows $c" 0
  done < <(writes5 "$M_TD"; runs5; allows5 "$M_TD")
  restore; change
  [[ $m == workspace ]] || stamp "$M_COMMITTED"   # the committed workspace mock has no VERIFY_STAMP: its gate is off
  gate "$M_COMMITTED"
  hcode "$m as committed (key empty): the Stop gate passes on the in-checkout stamp (or is off)" 0
  restore
done
gate_off_check() {  # the web control: with no stamp the committed gate blocks, so the pass above was the stamp's
  use web; restore; change
  gate "$WEB_A"; hcode "web as committed: with no stamp, a change blocks (control)" 2
  restore
}
gate_off_check

finish
