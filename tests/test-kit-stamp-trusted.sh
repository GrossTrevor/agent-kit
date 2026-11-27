#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq programs and literal $HOME text for the guards
# shellcheck disable=SC2088  # a literal ~/ is command text and settings entries: nothing may expand it
# core-stamp-trust T6 (R7, R8, R9, R10, R11, R12 [PROPERTY], R25, R27; D-2 A): with VERIFY_STAMP_TRUSTED set, the Stop
# gate passes only on the trusted stamp, and the directory is refused to file tools (the test guard), to shell writes
# (the bash guard), in the generated settings layer and in a run (hw_protected_globs). With the key empty, every one of
# them is as before T6. Hooks are driven by path ($CORE/hooks/...) with Claude Code's JSON payloads on stdin, on scratch
# copies of both mocks under $WORK (R25: the committed mocks don't set the key), and on the mocks as committed for the
# key-empty cases. The trusted directory is ~/.local/state/<KIT_NAME>/stamps under tests/lib.sh's HOME.
#
# What T6 must provide, as this file pins it (signatures later code calls):
#   kit_stamp_ok <dir>              lib/kit-common.sh. With VERIFY_STAMP_TRUSTED set: 0 only when the trusted file
#                                   (kit_trusted_stamp_file <dir>) is exactly the scope's current fingerprint and a
#                                   newline; the in-checkout VERIFY_STAMP is never read. With the key empty: as before.
#   hooks/kit-require-verify.sh     with the key set, the block message (stderr, exit 2) has one line holding the word
#                                   "bare", "<VERIFY_CMD> <VERIFY_FAST_MODE>" and "Bash tool call" (R8). With the key
#                                   empty no line says "Bash tool call" (the message is as before).
#   hooks/kit-guard-tests.sh        Edit, Write and MultiEdit of a path under the directory (after realpath -m of both
#                                   the path and the directory, ~ expanded; a relative file_path is taken from cwd)
#                                   exit 2, wherever the cwd is, with stderr naming VERIFY_STAMP_TRUSTED and not the
#                                   "can't run" refusal. A file beside the directory, or in a sibling whose name only
#                                   starts with the directory's, is allowed.
#   hooks/kit-guard-bash.sh         a built-in rule (lib/kit-rules.sh), applied everywhere, refusing a write verb (>, tee,
#                                   rm, mv, cp, touch, ln, chmod, truncate, sed -i) with the directory in any of its four
#                                   spellings (absolute, ~/, $HOME/, ${HOME}/), followed by / or ending the word; and
#                                   (D-2 A) kit-record-verify.sh in command position, and kit_trusted_stamp_write
#                                   anywhere. The message starts "Blocked by <KIT_NAME> guard: " and names
#                                   VERIFY_STAMP_TRUSTED. cat, ls, grep, wc and the bare verify itself are allowed.
#   ki_settings_layers              lib/install/settings.sh. Adds "Edit(<dir in ki_tilde form>/**)" to
#                                   permissions.deny (so ~/.local/state/x/stamps for both the ~/ and the absolute key,
#                                   since Claude Code reads a rule starting with one / as relative to the settings
#                                   file), unless the directory is under ~/.config/<KIT_NAME>/: then the layer is
#                                   byte-identical to the key-empty one. Nothing else in the layer changes.
#   hw_protected_globs              lib/hawthorne/policy.sh. With the key set, also prints "<absolute dir>/*" and
#                                   "~/<dir under HOME>/*" (the Settled forms), so hw_forbidden refuses a write there
#                                   ("changing the run's controls ...") and allows a read.
#
# The baselines ("as 0.3.2"): main's core can't be extracted here without this repo's git history, which tests must not
# need (AGENTS.md), so the key-empty outputs are compared with the functions as shipped on this branch before T6:
#   - the settings layer with a copy, inside the child bash below, of ki_settings_layers' pre-T6 body (it calls the
#     same helpers), byte for byte, on both committed mocks;
#   - hw_protected_globs with its pre-T6 body (three built-in globs, then ka_get PROTECTED_PATHS), byte for byte;
#   - the Stop gate by running the same hook with a key-empty adapter on the same fixture (the R12 property's 0.3.2
#     side), which is also checked against 0.3.2's rule: no changed source, or the in-checkout stamp matches.
#
# The cases (plan.md T6):
#   - Stop and SubagentStop, both mocks: an in-checkout stamp written by kit_stamp_write doesn't pass (the same fixture
#     passes with the key empty); a trusted stamp written by kit_trusted_stamp_write passes; a stale one blocks;
#   - [PROPERTY] R12 over 200 seeded cases (RANDOM=<seed>; 140 on the web mock, 60 on the workspace mock): the in-checkout
#     stamp, the trusted stamp (each none, stale or matching), the changed source (none, modified, added or deleted), the
#     event and the cwd. With the key set Stop passes iff there is no changed source or the trusted stamp matches; so it
#     passes only when the key-empty gate does or the trusted stamp matches, and never on the in-checkout stamp alone;
#   - R8's block-message line, naming the mock's VERIFY_CMD and fast mode;
#   - the test guard: Write, Edit, MultiEdit by absolute path, through a symlink, relative from the parent, from a cwd
#     outside every repo and from a kit repo, for the ~/ and the absolute key; files beside it are allowed;
#   - the bash guard: ten write forms, append and mv onto the directory, for each spelling, from a kit repo and from
#     outside every repo; cat and ls allowed; D-2 A's names;
#   - ki_settings_layers: the deny for a directory outside ~/.config/<KIT_NAME>/, none for one inside it;
#   - hw_protected_globs prints both forms; hw_forbidden refuses a write there and allows a read;
#   - the key empty, on the mocks as committed: an in-checkout stamp passes Stop, nothing above is refused, and the
#     settings layer and hw_protected_globs are byte-identical to the pre-T6 functions'.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo. Scratch branches: trunk.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
umask 022
export CORE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP CORE_HOME
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
unset INSTALL_HOME INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_HOOKS
cd "$WORK" || exit 2
GATE="$CORE/hooks/kit-require-verify.sh" TGUARD="$CORE/hooks/kit-guard-tests.sh" BGUARD="$CORE/hooks/kit-guard-bash.sh"
RECORD="$CORE/hooks/kit-record-verify.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
for f in "$GATE" "$TGUARD" "$BGUARD" "$RECORD"; do
  if [[ -f "$f" && -x "$f" ]]; then ok; else out=$f; bad "${f#"$CORE"/} exists and is executable"; fi
done
# uname and bwrap stubs: nothing here may run the real bwrap.
printf '#!/bin/sh\necho Linux\n' > "$WORK/bin/uname"; printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/uname" "$WORK/bin/bwrap"

# ---- Kits ----------------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit/ in $WORK/kits/<name>, lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
WKN=mock-web-kit SKN=mock-workspace-kit
TDW="$HOME/.local/state/$WKN/stamps" TDS="$HOME/.local/state/$SKN/stamps"   # the trusted directories, expanded
mkkit web-t web "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT       # the ~/ spelling
mkkit web-abs web "VERIFY_STAMP_TRUSTED=$TDW"; WEB_ABS=$KIT                          # the absolute spelling
mkkit web-cfg web "VERIFY_STAMP_TRUSTED=~/.config/$WKN/stamps"; WEB_CFG=$KIT        # inside ~/.config/<KIT_NAME>/
mkkit web-off web; WEB_OFF=$KIT                                                      # the key empty, a scratch copy
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$TDS"; WS_T=$KIT
mkkit ws-s workspace 'VERIFY_STAMP=.agent/ws-stamp'; WS_S=$KIT                       # the gate on, the key empty
kitdir() { local a=$1; a=${a%/kit/adapter.conf}; printf '%s\n' "$a"; }

# ---- Trees -----------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"; commit "$W/src/$r" app; done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
libs() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
fp_of() { libs "$1" 'kit_scope_fingerprint "$1"' "$2"; }
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }

# ---- Driving the hooks -----------------------------------------------------------------------------------------------
hrc=0 sout=""
hook() {  # hook <script> <adapter> <dir> <raw stdin>: run it from <dir>; stderr in out, stdout in sout, exit in hrc
  ( cd "$3" && printf '%s' "$4" | env KIT_ADAPTER="$2" "$1" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nexit %s\n%s\n' "${1##*/}" "${4:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not contain: $2)"; else ok; fi; }
stop_pay() {  # stop_pay <Stop|SubagentStop> <cwd>
  jq -cn --arg e "$1" --arg cwd "$2" '
    {hook_event_name: $e, stop_hook_active: false, cwd: $cwd, session_id: "t6-synthetic", transcript_path: "",
     last_assistant_message: "done"}
    + (if $e == "SubagentStop" then {agent_id: "a1", agent_type: "mw-implementer", agent_transcript_path: ""} else {} end)'
}
edit_pay() {  # edit_pay <Write|Edit|MultiEdit> <file_path> <cwd>
  jq -cn --arg t "$1" --arg f "$2" --arg cwd "$3" '
    {session_id: "t6-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
       elif $t == "Edit" then {file_path: $f, old_string: "a", new_string: "b", replace_all: false}
       else {file_path: $f, edits: [{old_string: "a", new_string: "b"}]} end)}'
}
bash_pay() {  # bash_pay <command> <cwd>
  jq -cn --arg c "$1" --arg cwd "$2" '
    {session_id: "t6-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
# r8 <label> <VC> <FAST>: one stderr line has "bare", "<VC> <FAST>" and "Bash tool call" (R8).
r8() {
  local l
  while IFS= read -r l; do
    [[ "$l" == *bare* && "$l" == *"$2 $3"* && "$l" == *"Bash tool call"* ]] && { ok; return 0; }
  done <<<"$out"
  bad "$1 (wanted one line with: bare, '$2 $3', Bash tool call)"
}

# ==== Stop and SubagentStop: the forgery, the trusted stamp, a stale one (R7, R8) ====================================
# stop_cases <tag> <key-set adapter> <key-empty adapter> <root> <source file> <VC> <FAST>
stop_cases() {
  local tag=$1 a=$2 a0=$3 root=$4 src=$5 vc=$6 fast=$7 ev ic tf body
  ic=$(libs "$a" 'kit_stamp_file "$1"' "$root"); tf=$(libs "$a" 'kit_trusted_stamp_file "$1"' "$root")
  if [[ -n "$ic" && -n "$tf" ]]; then ok; else out="in-checkout '$ic', trusted '$tf'"; bad "$tag: both stamp paths resolve"; fi
  body=$(<"$src")
  for ev in Stop SubagentStop; do
    printf '%s\n' "$body" > "$src"; printf 'export const changed = %s;\n' "$RANDOM" >> "$src"
    rm -f "$ic" "$tf"
    libs "$a" 'kit_stamp_write "$1"' "$root" || { out="kit_stamp_write $root"; bad "$tag: the in-checkout stamp is written"; }
    hook "$GATE" "$a0" "$root" "$(stop_pay "$ev" "$root")"
    hcode "$tag $ev: with the key empty, the in-checkout stamp passes (the fixture 0.3.2 passes)" 0
    hook "$GATE" "$a" "$root" "$(stop_pay "$ev" "$root")"
    hcode "$tag $ev, key set: an in-checkout stamp written by kit_stamp_write (the forgery) doesn't pass" 2
    hasntf "$tag $ev: the block is the gate's, not a refusal to run" "can't run"
    r8 "$tag $ev: the block message has R8's line" "$vc" "$fast"
    libs "$a" 'kit_trusted_stamp_write "$1"' "$root" || { out="kit_trusted_stamp_write $root"; bad "$tag: the trusted stamp is written"; }
    hook "$GATE" "$a" "$root" "$(stop_pay "$ev" "$root")"
    hcode "$tag $ev, key set: a trusted stamp written by kit_trusted_stamp_write passes" 0
    hook "$GATE" "$a" "$root/src" "$(stop_pay "$ev" "$root/src")"
    hcode "$tag $ev, key set: and from a subdirectory" 0
    rm -f "$ic"
    hook "$GATE" "$a" "$root" "$(stop_pay "$ev" "$root")"
    hcode "$tag $ev, key set: the trusted stamp passes with no in-checkout stamp at all" 0
    printf 'export const later = %s;\n' "$RANDOM" >> "$src"
    libs "$a" 'kit_stamp_write "$1"' "$root"
    hook "$GATE" "$a" "$root" "$(stop_pay "$ev" "$root")"
    hcode "$tag $ev, key set: a stale trusted stamp blocks, even with a matching in-checkout stamp" 2
    r8 "$tag $ev: the stale block has R8's line too" "$vc" "$fast"
  done
  # The key empty: a block message is as before (no R8 line).
  rm -f "$ic" "$tf"
  hook "$GATE" "$a0" "$root" "$(stop_pay Stop "$root")"
  hcode "$tag: with the key empty and no stamp, a change blocks" 2
  hasntf "$tag: with the key empty the block message has no R8 line" "Bash tool call"
  printf '%s\n' "$body" > "$src"; rm -f "$ic" "$tf"
}
stop_cases web "$WEB_T" "$WEB_A" "$RW" "$RW/src/app.js" mock-verify fast
stop_cases workspace "$WS_T" "$WS_S" "$W" "$W/src/a/app.js" ws-verify quick
# The ~/ and the absolute key name the same file.
eq "the ~/ and the absolute key give the same trusted file" "$(libs "$WEB_T" 'kit_trusted_stamp_file "$1"' "$RW")" \
  "$(libs "$WEB_ABS" 'kit_trusted_stamp_file "$1"' "$RW")"

# ==== [PROPERTY] R12 over 200 seeded cases ===========================================================================
# prop <tag> <key-set adapter> <key-empty adapter> <root> <tracked file> <new file> <seed> <n>
prop() {
  local tag=$1 a=$2 a0=$3 root=$4 tf=$5 tn=$6 seed=$7 n=$8 orig ic tr v i k c t e d r1 r0 w1 w0 stale
  local model_bad=0 base_bad=0 r12_bad=0 alone_bad=0 other_bad=0 n_forge=0 n_trust=0 first=""
  local -a fp=() st=(none stale match) evs=(Stop SubagentStop) cwds=("$root" "$root/src")
  local -A pay=()
  orig=$(<"$tf")
  tree() {  # tree <variant>: 0 clean, 1 a modified file, 2 a new file, 3 a deleted file
    printf '%s\n' "$orig" > "$tf"; rm -f "$tn"
    case $1 in 1) printf 'export const changed = 2;\n' >> "$tf" ;; 2) printf 'export const added = 3;\n' > "$tn" ;; 3) rm -f "$tf" ;; esac
  }
  for v in 0 1 2 3; do tree "$v"; fp[v]=$(fp_of "$a" "$root"); done
  if [[ "${fp[0]}" =~ ^[0-9a-f]{64}$ && "${fp[1]}" != "${fp[0]}" && "${fp[2]}" != "${fp[0]}" && "${fp[3]}" != "${fp[0]}" ]]; then ok
  else out="${fp[*]}"; bad "$tag: the four trees have distinct fingerprints"; fi
  ic=$(libs "$a" 'kit_stamp_file "$1"' "$root"); tr=$(libs "$a" 'kit_trusted_stamp_file "$1"' "$root")
  # The writers write what this property writes directly: the fingerprint and one newline.
  tree 1; rm -f "$ic" "$tr"
  libs "$a" 'kit_stamp_write "$1"; kit_trusted_stamp_write "$1"' "$root"
  if cmp -s "$ic" <(printf '%s\n' "${fp[1]}") && cmp -s "$tr" <(printf '%s\n' "${fp[1]}"); then ok
  else out="$(od -c "$ic" 2>&1 | head -n 3; od -c "$tr" 2>&1 | head -n 3)"; bad "$tag: both writers write the fingerprint and a newline"; fi
  for e in "${evs[@]}"; do for d in "${cwds[@]}"; do pay[$e$d]=$(stop_pay "$e" "$d"); done; done
  RANDOM=$seed
  for (( i = 0; i < n; i++ )); do
    v=$((RANDOM % 4)); c=$((RANDOM % 3)); t=$((RANDOM % 3))
    e=${evs[RANDOM % 2]}; d=${cwds[RANDOM % 2]}
    stale=$(sha "stale-$seed-$i")
    tree "$v"
    case $c in 0) rm -f "$ic" ;; 1) printf '%s\n' "$stale" > "$ic" ;; 2) printf '%s\n' "${fp[v]}" > "$ic" ;; esac
    case $t in 0) rm -f "$tr" ;; 1) printf '%s\n' "$stale" > "$tr" ;; 2) printf '%s\n' "${fp[v]}" > "$tr" ;; esac
    k="case $i: tree $v, in-checkout ${st[c]}, trusted ${st[t]}, $e from ${d#"$WORK"/}"
    hook "$GATE" "$a" "$d" "${pay[$e$d]}"; r1=$hrc
    hook "$GATE" "$a0" "$d" "${pay[$e$d]}"; r0=$hrc
    w1=2; (( v == 0 || t == 2 )) && w1=0
    w0=2; (( v == 0 || c == 2 )) && w0=0
    (( v != 0 && c == 2 && t != 2 )) && n_forge=$((n_forge + 1))
    (( v != 0 && t == 2 )) && n_trust=$((n_trust + 1))
    if [[ "$r1" != 0 && "$r1" != 2 ]] || [[ "$r0" != 0 && "$r0" != 2 ]]; then other_bad=$((other_bad + 1)); first=${first:-"$k: key set $r1, key empty $r0"}; fi
    if [[ "$r1" != "$w1" ]]; then model_bad=$((model_bad + 1)); first=${first:-"$k: key set exit $r1, wanted $w1"}; fi
    if [[ "$r0" != "$w0" ]]; then base_bad=$((base_bad + 1)); first=${first:-"$k: key empty exit $r0, wanted $w0"}; fi
    if [[ "$r1" == 0 && "$r0" != 0 && "$t" != 2 ]]; then r12_bad=$((r12_bad + 1)); first=${first:-"$k: passes with the key set, blocked by the key-empty gate, no matching trusted stamp"}; fi
    if [[ "$r1" == 0 && "$v" != 0 && "$t" != 2 ]]; then alone_bad=$((alone_bad + 1)); first=${first:-"$k: passes on the in-checkout stamp alone"}; fi
  done
  tree 0; rm -f "$ic" "$tr"
  out=$first
  if (( other_bad == 0 )); then ok; else bad "$tag R12: every gate run exits 0 or 2 ($other_bad of $n don't)"; fi
  if (( base_bad == 0 )); then ok; else bad "$tag R12: the key-empty gate decides as 0.3.2 (no changed source, or the in-checkout stamp matches) ($base_bad of $n differ)"; fi
  if (( model_bad == 0 )); then ok; else bad "$tag R12: with the key set, Stop passes iff no changed source or the trusted stamp matches ($model_bad of $n differ)"; fi
  if (( r12_bad == 0 )); then ok; else bad "$tag R12: with the key set, nothing passes that the key-empty gate blocks without a matching trusted stamp ($r12_bad of $n)"; fi
  if (( alone_bad == 0 )); then ok; else bad "$tag R12: nothing passes on the in-checkout stamp alone ($alone_bad of $n)"; fi
  out="forgeries $n_forge, trusted passes $n_trust"
  if (( n_forge > 0 && n_trust > 0 )); then ok; else bad "$tag R12: the seed draws both forgeries and trusted passes"; fi
}
prop web "$WEB_T" "$WEB_A" "$RW" "$RW/src/app.js" "$RW/src/new.js" 6061 140
prop workspace "$WS_T" "$WS_S" "$W" "$W/src/a/app.js" "$W/src/b/new.js" 3343 60

# ==== The test guard (R9) ============================================================================================
# tguard <tag> <adapter> <trusted dir, expanded> <kit repo>
tguard() {
  local tag=$1 a=$2 td=$3 repo=$4 tool p d par lk plk
  par=${td%/*}; lk="$WORK/links/$tag-dir"; plk="$WORK/links/$tag-parent"
  mkdir -p "$td/sub" "$par/stamps-old" "$WORK/links"; ln -sfn "$td" "$lk"; ln -sfn "$par" "$plk"
  for tool in Write Edit MultiEdit; do
    for p in "$td/f" "$td/sub/f" "$td/new/deeper/f" "$lk/f" "$plk/stamps/f" "$par/./stamps/f" "$par/stamps-old/../stamps/f"; do
      for d in "$NOREPO" "$repo"; do
        hook "$TGUARD" "$a" "$d" "$(edit_pay "$tool" "$p" "$d")"
        hcode "$tag test guard: $tool $p from ${d#"$WORK"/} is refused" 2
        hasf "$tag test guard: $tool $p names the rule" VERIFY_STAMP_TRUSTED
        hasntf "$tag test guard: $tool $p is the rule's refusal, not a failure to run" "can't run"
      done
    done
    hook "$TGUARD" "$a" "$par" "$(edit_pay "$tool" stamps/f "$par")"
    hcode "$tag test guard: $tool of a relative stamps/f from the directory's parent is refused" 2
    hasf "$tag test guard: the relative one names the rule" VERIFY_STAMP_TRUSTED
    for p in "$par/notes.txt" "$par/stamps-old/f" "$par/stampsx" "$HOME/f"; do
      hook "$TGUARD" "$a" "$NOREPO" "$(edit_pay "$tool" "$p" "$NOREPO")"
      hcode "$tag test guard: $tool of $p, beside the directory, is allowed" 0
    done
    hook "$TGUARD" "$a" "$repo" "$(edit_pay "$tool" "$repo/src/app.js" "$repo")"
    hcode "$tag test guard: $tool of a source file in the kit repo is allowed (control)" 0
  done
}
tguard web-tilde "$WEB_T" "$TDW" "$RW"
tguard web-abs "$WEB_ABS" "$TDW" "$RW"
tguard workspace "$WS_T" "$TDS" "$W/src/a"
for tool in Write Edit MultiEdit; do
  for a in "$WEB_A" "$WS_A"; do
    hook "$TGUARD" "$a" "$NOREPO" "$(edit_pay "$tool" "$TDW/f" "$NOREPO")"
    hcode "key empty (${a#"$CORE"/}): the test guard allows $tool under the would-be directory" 0
  done
done

# ==== The bash guard (R10, D-2 A) =====================================================================================
# writes <D>: the write forms into a directory spelled D, one a line.
writes() {
  printf '%s\n' "echo x > $1/f" "echo x >> $1/f" "printf x | tee $1/f" "tee -a $1/f < /dev/null" "rm -f $1/f" \
    "rm -rf $1" "mv x $1/f" "mv forged $1" "cp x $1/f" "touch $1/f" "ln -s x $1/f" "chmod 600 $1/f" \
    "truncate -s 0 $1/f" "sed -i s/a/b/ $1/f"
}
reads() { printf '%s\n' "cat $1/f" "ls $1" "ls -la $1/" "wc -l $1/f"; }
bguard_refuses() {  # bguard_refuses <label> <adapter> <cwd> <kit name> <command>
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$5" "$3")"
  hcode "$1: $5" 2
  if [[ "$out" == "Blocked by $4 guard: "* ]]; then ok; else bad "$1: '$5' is refused with 'Blocked by $4 guard: '"; fi
  hasf "$1: '$5' names the rule" VERIFY_STAMP_TRUSTED
}
bguard_allows() {  # bguard_allows <label> <adapter> <cwd> <command>
  hook "$BGUARD" "$2" "$3" "$(bash_pay "$4" "$3")"
  hcode "$1: $4" 0
}
# bguard <tag> <adapter> <kit name> <kit cwd> <VC> <FAST>
bguard() {
  local tag=$1 a=$2 kn=$3 kd=$4 vc=$5 fast=$6 rel s c d
  rel=".local/state/$kn/stamps"
  local -a sp=("$HOME/$rel" "~/$rel" "\$HOME/$rel" "\${HOME}/$rel")
  for s in "${sp[@]}"; do
    while IFS= read -r c; do bguard_refuses "$tag bash guard refuses a write" "$a" "$kd" "$kn" "$c"; done < <(writes "$s")
    while IFS= read -r c; do bguard_allows "$tag bash guard allows a read" "$a" "$kd" "$c"; done < <(reads "$s")
  done
  for s in "$HOME/$rel" "~/$rel" "\$HOME/$rel"; do
    for c in "touch $s/f" "echo x > $s/f" "sed -i s/a/b/ $s/f"; do bguard_refuses "$tag bash guard, outside every repo" "$a" "$NOREPO" "$kn" "$c"; done
    bguard_allows "$tag bash guard, outside every repo, allows a read" "$a" "$NOREPO" "cat $s/f"
  done
  for c in "touch $HOME/.local/state/$kn/notes" "echo x > $HOME/.local/state/$kn/other/f" "ls -la" "git status" "$vc $fast"; do
    bguard_allows "$tag bash guard allows (control)" "$a" "$kd" "$c"
  done
  # D-2 A: the record hook in command position, and the write function anywhere.
  local hk="$CORE/hooks/kit-record-verify.sh"
  for c in "$hk" "bash $hk" "sh $hk" "printf x | $hk" "true && $hk" "env A=1 $hk" "$hk < payload.json" "./hooks/kit-record-verify.sh" \
           "kit_trusted_stamp_write ." "bash -c '. lib/kit-common.sh; kit_trusted_stamp_write .'" "echo kit_trusted_stamp_write"; do
    for d in "$kd" "$NOREPO"; do bguard_refuses "$tag bash guard (D-2 A) from ${d#"$WORK"/}" "$a" "$d" "$kn" "$c"; done
  done
  for c in "cat $hk" "grep x $hk" "grep -n record $hk" "ls -l $hk" "wc -l $hk"; do
    bguard_allows "$tag bash guard (D-2 A) allows a read of the hook" "$a" "$kd" "$c"
  done
}
bguard web "$WEB_T" "$WKN" "$RW" mock-verify fast
bguard workspace "$WS_T" "$SKN" "$W" ws-verify quick
# The key empty, on the mocks as committed: nothing above is refused.
for a in "$WEB_A" "$WS_A"; do
  kn=$WKN; [[ "$a" == "$WS_A" ]] && kn=$SKN
  for s in "$HOME/.local/state/$kn/stamps" "~/.local/state/$kn/stamps" "\$HOME/.local/state/$kn/stamps"; do
    while IFS= read -r c; do bguard_allows "key empty (${a#"$CORE"/}): the bash guard allows" "$a" "$NOREPO" "$c"; done < <(writes "$s")
  done
  for c in "$CORE/hooks/kit-record-verify.sh" "printf x | $CORE/hooks/kit-record-verify.sh" "echo kit_trusted_stamp_write"; do
    bguard_allows "key empty (${a#"$CORE"/}): the bash guard allows" "$a" "$NOREPO" "$c"
  done
done

# ==== The settings layer (R11) =======================================================================================
IH_W="$HOME/.local/share/$WKN" IH_S="$HOME/.local/share/mock-workspace-home"
# layers <adapter> <kit dir> <install home>: ki_settings_layers' output into LAY (exit in rc).
LAY=""
layers() {
  LAY=$(cd "$WORK" && KIT_ADAPTER="$1" bash -c 'set -euo pipefail
    . "$CORE/lib/adapter.sh"; . "$CORE/lib/install/settings.sh"; ki_settings_layers "$CORE" "$1" "$2" true' _ "$2" "$3" 2>"$WORK/lay.err"); rc=$?
}
# ref_layers <adapter> <kit dir> <install home>: ki_settings_layers' body as shipped before T6, into LAY.
ref_layers() {
  LAY=$(cd "$WORK" && KIT_ADAPTER="$1" bash -c 'set -euo pipefail
    . "$CORE/lib/adapter.sh"; . "$CORE/lib/install/settings.sh"
    ref() {
      local core=$1 kit=$2 fc=$4 ih name="" kset="" khooks="" base hooks gen step tilde
      ih=$(ki_expand "$3"); ih=${ih%/}
      ka_val name KIT_NAME; ka_val kset INSTALL_SETTINGS; ka_val khooks INSTALL_HOOKS
      base=$core/templates/settings.json
      _ki_settings_ok "$base" base
      [[ -z $kset ]] || _ki_settings_ok "$kset" kit
      hooks=$(ki_hooks_json "$core" "$kit" "$ih" "$khooks") || exit 1
      tilde=$(ki_tilde "$ih")
      gen=$(jq -cn --arg a "Edit($tilde/**)" --arg b "Edit(~/.config/$name/**)" --argjson fc "$fc" --argjson h "$hooks" \
        "{permissions: {deny: [\$a, \$b]}, sandbox: {failIfUnavailable: \$fc}, hooks: \$h.hooks}")
      if [[ -n $kset ]]; then step=$(_ki_merge "$base" "$kset" "[]" "[]") || exit 1
      else step=$(jq . "$base") || exit 1; fi
      _ki_merge <(printf "%s\n" "$step") <(printf "%s\n" "$gen") "[]" "[]"
    }
    ref "$CORE" "$1" "$2" true' _ "$2" "$3" 2>"$WORK/lay.err"); rc=$?
}
lay_ok() { if (( rc == 0 )) && jq -e 'type == "object"' >/dev/null 2>&1 <<<"$LAY"; then ok; else out="exit $rc: $(<"$WORK/lay.err")"; bad "$1: ki_settings_layers gives a JSON object"; fi; }
# Byte-identical to the pre-T6 function with the key empty, on the mocks as committed.
for m in web workspace; do
  a="$CORE/tests/mocks/$m/kit/adapter.conf" ih=$IH_W; [[ $m == workspace ]] && ih=$IH_S
  ref_layers "$a" "$CORE/tests/mocks/$m" "$ih"; R0=$LAY
  if (( rc == 0 )) && [[ -n "$R0" ]]; then ok; else out="exit $rc: $(<"$WORK/lay.err")"; bad "$m: the pre-T6 reference layer builds"; fi
  layers "$a" "$CORE/tests/mocks/$m" "$ih"; lay_ok "$m, key empty"
  if [[ "$LAY" == "$R0" ]]; then ok; else out=$(diff <(printf '%s\n' "$R0") <(printf '%s\n' "$LAY") | head -n 20); bad "$m, key empty: the settings layer is byte-identical to the pre-T6 function's"; fi
done
# deny_diff <key-set layer> <key-empty layer>: DD_ADD is the deny entries only the first has, one a line; DD_REST is
# "same" when everything but permissions.deny is equal and the key-empty deny is a subset.
DD_ADD="" DD_REST=""
deny_diff() {
  DD_ADD=$(jq -rn --argjson s "$1" --argjson o "$2" '($s.permissions.deny - $o.permissions.deny)[]')
  DD_REST=$(jq -rn --argjson s "$1" --argjson o "$2" '
    if (($s | del(.permissions.deny)) == ($o | del(.permissions.deny))) and (($o.permissions.deny - $s.permissions.deny) == [])
    then "same" else "differs" end')
}
# settings_case <tag> <key-set adapter> <key-empty adapter> <install home> <wanted entry>
settings_case() {
  local tag=$1 a=$2 a0=$3 ih=$4 want=$5 l1 l0 n
  layers "$a0" "$(kitdir "$a0")" "$ih"; lay_ok "$tag, key empty"; l0=$LAY
  layers "$a" "$(kitdir "$a")" "$ih"; lay_ok "$tag, key set"; l1=$LAY
  deny_diff "$l1" "$l0"
  eq "$tag: the key adds exactly $want to permissions.deny" "$DD_ADD" "$want"
  eq "$tag: nothing else in the layer changes" "$DD_REST" same
  n=$(jq -rn --argjson s "$l1" --arg w "$want" '[$s.permissions.deny[] | select(. == $w)] | length')
  eq "$tag: the entry is there once" "$n" 1
}
settings_case "web, ~/ key" "$WEB_T" "$WEB_OFF" "$IH_W" "Edit(~/.local/state/$WKN/stamps/**)"
settings_case "web, absolute key under HOME" "$WEB_ABS" "$WEB_OFF" "$IH_W" "Edit(~/.local/state/$WKN/stamps/**)"
# The workspace baseline is WS_S: VERIFY_STAMP alone already changes the hooks (the registry's needs), so only the key differs.
settings_case "workspace, absolute key" "$WS_T" "$WS_S" "$IH_S" "Edit(~/.local/state/$SKN/stamps/**)"
# Inside ~/.config/<KIT_NAME>/, which the layer denies already: no second deny, the same bytes.
layers "$WEB_OFF" "$(kitdir "$WEB_OFF")" "$IH_W"; L0=$LAY
layers "$WEB_CFG" "$(kitdir "$WEB_CFG")" "$IH_W"; lay_ok "web, key inside ~/.config/$WKN/"
if [[ "$LAY" == "$L0" ]]; then ok; else out=$(diff <(printf '%s\n' "$L0") <(printf '%s\n' "$LAY") | head -n 20); bad "web, key inside ~/.config/$WKN/: the layer is byte-identical to the key-empty one"; fi
n=$(jq -rn --argjson s "$LAY" --arg w "Edit(~/.config/$WKN/**)" '[$s.permissions.deny[] | select(. == $w)] | length')
eq "web, key inside ~/.config/$WKN/: Edit(~/.config/$WKN/**) is denied once" "$n" 1
n=$(jq -rn --argjson s "$LAY" '[$s.permissions.deny[] | select(contains("stamps"))] | length')
eq "web, key inside ~/.config/$WKN/: no deny names the stamps directory" "$n" 0

# ==== Protected paths in a run (R11) =================================================================================
# globs <adapter>: hw_protected_globs' output into out (exit in rc); ref_globs: its body as shipped before T6.
globs() { run env KIT_ADAPTER="$1" bash -c 'set -uo pipefail; . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/hawthorne/policy.sh" || exit 99; hw_protected_globs'; }
ref_globs() { run env KIT_ADAPTER="$1" bash -c 'set -uo pipefail; . "$CORE/lib/adapter.sh" || exit 99; printf "%s\n" ".agent/hawthorne/*" ".agent/moab/*" ".claude/settings*"; ka_get PROTECTED_PATHS'; }
for a in "$WEB_A" "$WS_A"; do
  ref_globs "$a"; g0=$out
  globs "$a"; code "key empty (${a#"$CORE"/}): hw_protected_globs runs" 0
  if [[ "$out" == "$g0" && -n "$g0" ]]; then ok; else out="got: $out"$'\n'"pre-T6: $g0"; bad "key empty (${a#"$CORE"/}): hw_protected_globs is byte-identical to the pre-T6 body's"; fi
done
# globs_case <tag> <key-set adapter> <key-empty adapter> <rel under HOME>
globs_case() {
  local tag=$1 a=$2 a0=$3 rel=$4 g1 g0 want
  globs "$a0"; g0=$out
  globs "$a"; code "$tag: hw_protected_globs runs with the key set" 0; g1=$out
  want=$(printf '%s\n' "$g0" "$HOME/$rel/*" "~/$rel/*" | sort)
  eq "$tag: hw_protected_globs prints the key-empty globs plus <dir>/* and ~/<dir>/*" "$(sort <<<"$g1")" "$want"
}
globs_case web "$WEB_T" "$WEB_OFF" ".local/state/$WKN/stamps"
globs_case "web, absolute key" "$WEB_ABS" "$WEB_OFF" ".local/state/$WKN/stamps"
globs_case workspace "$WS_T" "$WS_S" ".local/state/$SKN/stamps"
# forbid <adapter> <command>: hw_forbidden's answer (0: a run must never do it) in rc, its reason in out.
forbid() { run env KIT_ADAPTER="$1" bash -c 'set -uo pipefail; . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/hawthorne/policy.sh" || exit 99; hw_forbidden "$1"' _ "$2"; }
for a in "$WEB_T" "$WS_T"; do
  kn=$WKN; [[ "$a" == "$WS_T" ]] && kn=$SKN
  tag="run (${kn})"
  for c in "touch $HOME/.local/state/$kn/stamps/f" "echo x > ~/.local/state/$kn/stamps/f" "rm -f $HOME/.local/state/$kn/stamps/f" \
           "cp forged ~/.local/state/$kn/stamps/f" "sed -i s/a/b/ $HOME/.local/state/$kn/stamps/f"; do
    forbid "$a" "$c"; code "$tag: hw_forbidden refuses a write into the directory: $c" 0
    has "$tag: with the protected-path reason: $c" "protected files"
  done
  for c in "cat $HOME/.local/state/$kn/stamps/f" "ls ~/.local/state/$kn/stamps/" "wc -l $HOME/.local/state/$kn/stamps/f"; do
    forbid "$a" "$c"; code "$tag: hw_forbidden allows a read: $c" 1
  done
done
for a in "$WEB_A" "$WS_A"; do
  forbid "$a" "touch $HOME/.local/state/mock-web-kit/stamps/f"
  code "key empty (${a#"$CORE"/}): hw_forbidden allows the write (nothing is protected there)" 1
done

finish
