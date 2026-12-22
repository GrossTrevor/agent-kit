#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and jq programs
# core-install T5 (R22, R23 [PROPERTY], R25): lib/install/hooks.sh, the hook registrations the installer writes into
# settings and the sandbox's fail-closed flag (design.md, "Data formats: Hooks"). Every case runs under tests/lib.sh's
# throwaway HOME, never the real one, with stubs first on PATH for uname and bwrap: the real bwrap is never run.
# Synthetic data only. Needs no git history.
#
# The contract (T6 and S4b's installer call these as written here):
#   Sourcing lib/install/hooks.sh sources lib/install/common.sh (found next to it, whatever the cwd) and otherwise
#   defines functions only; it prints nothing. It doesn't source lib/adapter.sh: the caller has, with KIT_ADAPTER set to
#   the kit's adapter.conf, before it calls ki_hooks_json. Both functions work under set -euo pipefail.
#
#   ki_hooks_json <core_dir> <kit_dir> <install_home> [<kit_hooks_file>]
#     <core_dir> is the source core (its hooks/kit-hooks.json is read; scripts are relative to <core_dir>). <kit_dir> is
#     the directory holding kit/ (INSTALL_HOOKS' scripts are relative to it). <install_home> is INSTALL_HOME, absolute
#     or ~/ (ki_expand'ed; a trailing / dropped). <kit_hooks_file> is INSTALL_HOOKS' value; absent or empty means none.
#     Both files are schema 1: {"schema": 1, "hooks": [{"id", "event", "matcher", "script", "timeout", "needs"}]}.
#     stdout, on success (exit 0, stderr empty): one JSON object with exactly two keys,
#       {"hooks":   {"<event>": [<group>, ...], ...},     the value T6 puts in the generated layer's .hooks
#        "skipped": [{"id": "<id>", "missing": ["<KEY>", ...]}, ...]}
#     A group is one entry: {"matcher": <its matcher>, "hooks": [{"type": "command", "command": <path>}]}, with no
#     "matcher" key when it's null, and "timeout": <n> in the inner object only when it isn't null. The core's
#     shell-guard and test-guard also get "onFailure": "block" in the inner object (G-4, R16; core-0-6-2 D-3 A), and
#     no other entry does. No other keys. The
#     command is <install_home>/core/<script> for the core's entries and <install_home>/<script> for the kit's,
#     absolute. Within an event the groups keep file order, the core's first, then the kit's. An event with no group
#     is absent. An entry is skipped when any of its needs reads empty through ka_val; "skipped" lists those entries
#     in the same order (core's first), each with the keys that read empty, in its needs' order. The installer's
#     summary (R5) prints them.
#     Refusal: exit 1 (it uses ki_die, so call it in $(...) or a child), stdout empty, one line on stderr naming the
#     reason and what it's about: the entry's id for an entry that has one; the file's path for a file that's missing,
#     isn't JSON or schema 1, or holds an entry with no id; the word "adapter" when it isn't loaded; the path given for
#     a bad <install_home>. Every entry of both files is checked first, whether or not its needs
#     are set, so nothing is printed when any is bad. Refused when:
#       - the adapter isn't loaded (ka_val isn't defined), <install_home> isn't absolute or ~/, or the argument count
#         isn't 3 or 4;
#       - a hooks file is missing, unreadable, not JSON, not an object, or its schema isn't the number 1, or its hooks
#         aren't an array;
#       - an entry isn't an object, or has no id;
#       - its event isn't a string from design's list: PreToolUse, PostToolUse, Stop, SubagentStop, UserPromptSubmit,
#         Notification, SessionStart, SessionEnd, PreCompact (exact case). PermissionRequest is refused (R23);
#       - its matcher is neither null nor a string;
#       - its script is absolute, has an empty, . or .. segment, or isn't an executable regular file under its base
#         (<core_dir> for the core's, <kit_dir> for the kit's);
#       - any segment of its script starts with hawthorne- (R23: hooks/hawthorne-*.sh exist only in a run's overlay;
#         a kit's file is held to the same rule);
#       - its timeout isn't null or a positive whole number (0, -1, 1.5, "120", text are refused);
#       - its needs isn't an array of strings, or names a key that isn't an adapter key (ka_val fails).
#
#   ki_sandbox_fail_closed <var>
#     Sets the caller's variable <var> to "true" or "false" (sandbox.failIfUnavailable, R25), in the caller's shell:
#     don't call it inside $(...), or its warning is lost. Prints nothing. Exit 0. When `uname -s` isn't Linux, true,
#     without running bwrap. On Linux, true when bwrap (found on PATH) runs a trivial command successfully; false, and
#     one ki_warn naming bwrap, when bwrap is missing or fails.
#
# The cases:
#   - sourcing: from another directory, prints nothing, defines both functions and common.sh's;
#   - the real hooks/kit-hooks.json and the web mock's hooks.json: one group an entry, the core's before the kit's
#     within an event, no matcher key when null, the absolute command paths into INSTALL_HOME, timeout only when not
#     null (format-and-lint's 120), the exact shape, and the whole output against a jq model of R22; ~/ expanded;
#   - needs: the workspace mock (no VERIFY_STAMP, no FORMATTERS) skips the two stop gates and format-and-lint, by id;
#     the web mock registers all five;
#   - refusals from $WORK files: another schema, not JSON, a missing script, one that isn't executable, a directory, an
#     absolute or ../ script, an event outside design's list, PermissionRequest, hooks/hawthorne-*.sh on either side,
#     timeouts 0, -1, 1.5, "120" and text, bad needs, an unknown needs key, bad entries whose needs are unset, a missing
#     core or kit file, no adapter, a relative INSTALL_HOME;
#   - [PROPERTY] R23 over seeded entries on both sides: the output never holds PermissionRequest or a hawthorne- path,
#     it refuses exactly when an entry names one, and otherwise matches the model;
#   - R25: a bwrap stub that works gives true, one that fails or a missing bwrap gives false with a warning, and off
#     Linux (a uname stub) true without running bwrap.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
LIB="$CORE/lib/install/hooks.sh"
REAL="$CORE/hooks/kit-hooks.json"
WEB="$CORE/tests/mocks/web" WS="$CORE/tests/mocks/workspace"
WEB_A="$WEB/kit/adapter.conf" WEB_H="$WEB/kit/hooks.json" WS_A="$WS/kit/adapter.conf"
IH="$HOME/.local/share/mock-hooks-home"
ERR="$WORK/stderr" err=""
SEED=5150   # fixed: the same generated cases every run
[[ -f "$REAL" && -f "$WEB_H" && -f "$WS_A" ]] || { out="missing fixtures"; bad "the real registry and both mocks exist"; finish; exit 1; }
mkdir -p "$WORK/hf" "$WORK/scratch"
EMPTY="$WORK/hf/empty.json"; printf '{"schema": 1, "hooks": []}\n' > "$EMPTY"

# hj <adapter.conf, or - for none> <args...>: ki_hooks_json in a child bash under set -euo pipefail. Sets out (stdout),
# err (stderr) and rc.
hj() {
  local a=$1; shift
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$BASH" -c 'set -euo pipefail
    if [[ $3 != - ]]; then . "$1/lib/adapter.sh"; fi
    . "$2"; shift 3; ki_hooks_json "$@"' _ "$CORE" "$LIB" "$a" "$@" 2>"$ERR"); rc=$?
  err=$(cat "$ERR" 2>/dev/null)
  return 0
}
# jt <label> <jq filter>: the filter, with $ih bound to IH, is true of the JSON in J.
J=""
jt() { if jq -e --arg ih "$IH" "$2" >/dev/null 2>&1 <<<"$J"; then ok; else out=$J; bad "$1"; fi; }
# refused <label> <ERE>: the last hj exited 1, printed nothing on stdout, and said why on stderr.
refused() {
  local o=$out
  code "$1: exits 1" 1
  eq "$1: prints nothing on stdout" "$o" ""
  out=$err; has "$1: says why on stderr" "$2"
}
norm() { jq -S . <<<"$1" 2>/dev/null; }
# model <core hooks file> <kit hooks file> <set keys, a JSON array> <install home>: R22 as jq computes it, with G-4's
# "onFailure": "block" on the core's shell-guard and test-guard only (R16, core-0-6-2 D-3 A).
model() {
  jq -cn --slurpfile c "$1" --slurpfile k "$2" --argjson set "$3" --arg ih "$4" '
    def isset($n): any($set[]; . == $n);
    def ok: all(.needs[]; isset(.));
    def grp($b; $g): (if .matcher == null then {} else {matcher: .matcher} end)
      + {hooks: [{type: "command", command: ($b + "/" + .script)}
                 + (if .timeout == null then {} else {timeout: .timeout} end)
                 + (if $g then {onFailure: "block"} else {} end)]};
    ([$c[0].hooks[] | {e: ., b: ($ih + "/core"), g: (.id == "shell-guard" or .id == "test-guard")}]
      + [$k[0].hooks[] | {e: ., b: $ih, g: false}]) as $all
    | {hooks: (reduce ($all[] | select(.e | ok)) as $x ({}; .[$x.e.event] += [$x.e | grp($x.b; $x.g)])),
       skipped: [$all[] | select(.e | ok | not) | .e | {id, missing: [.needs[] | select(isset(.) | not)]}]}'
}
# setkeys <adapter.conf> <hooks files...>: the needs keys those files name that the adapter sets, as a JSON array.
setkeys() {
  local a=$1 k v s="[]"; shift
  for k in $(jq -r '.hooks[].needs[]' "$@" | sort -u); do
    v=$(KIT_ADAPTER="$a" "$CORE/bin/kit-info" get "$k" 2>/dev/null) || v=""
    [[ -n $v ]] && s=$(jq -c --arg k "$k" '. + [$k]' <<<"$s")
  done
  printf '%s\n' "$s"
}

# --- sourcing ---
run "$BASH" -c 'cd "$1" || exit 9; . "$2/lib/adapter.sh"; . "$3" || exit 8
  for f in ki_hooks_json ki_sandbox_fail_closed ki_warn ki_warnings ki_die ki_expand; do
    declare -F "$f" >/dev/null || echo "missing $f"; done' _ "$WORK/scratch" "$CORE" "$LIB"
code "sourcing hooks.sh from another directory works" 0
eq "sourcing prints nothing and defines both functions and common.sh's" "$out" ""

# --- the real registry and the web mock (R22) ---
hj "$WEB_A" "$CORE" "$WEB" "$IH" "$WEB_H"
code "web mock: exit 0" 0
eq "web mock: nothing on stderr" "$err" ""
J=$out; web=$out
jt "web mock: one JSON object with exactly hooks and skipped" 'type == "object" and keys == ["hooks", "skipped"]'
jt "web mock: VERIFY_STAMP and FORMATTERS are set, so nothing is skipped" '.skipped == []'
G='{type: "command", command: ($ih + "/core/hooks/kit-guard-bash.sh"), onFailure: "block"}'
jt "shell-guard: one PreToolUse group, matcher Bash, the absolute core path, no timeout, onFailure block (G-4)" \
  "[.hooks.PreToolUse[] | select(.hooks[0].command == \$ih + \"/core/hooks/kit-guard-bash.sh\")] == [{matcher: \"Bash\", hooks: [$G]}]"
jt "test-guard: one PreToolUse group, matcher Edit|Write|MultiEdit, no timeout, onFailure block (G-4)" \
  '[.hooks.PreToolUse[] | select(.hooks[0].command == $ih + "/core/hooks/kit-guard-tests.sh")]
   == [{matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-guard-tests.sh"), onFailure: "block"}]}]'
jt "the core's entries keep file order: shell-guard before test-guard" \
  '.hooks.PreToolUse | map(.hooks[0].command) | index($ih + "/core/hooks/kit-guard-bash.sh") < index($ih + "/core/hooks/kit-guard-tests.sh")'
jt "stop-gate: a Stop group with no matcher key (null) and no timeout" \
  '[.hooks.Stop[] | select(.hooks[0].command == $ih + "/core/hooks/kit-require-verify.sh")]
   == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
jt "subagent-stop-gate: a SubagentStop group with no matcher key" \
  '[.hooks.SubagentStop[] | select(.hooks[0].command == $ih + "/core/hooks/kit-require-verify.sh")]
   == [{hooks: [{type: "command", command: ($ih + "/core/hooks/kit-require-verify.sh")}]}]'
jt "format-and-lint: PostToolUse, its matcher, and timeout 120 as a number" \
  '[.hooks.PostToolUse[] | select(.hooks[0].command == $ih + "/core/hooks/kit-format-and-lint.sh")]
   == [{matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", command: ($ih + "/core/hooks/kit-format-and-lint.sh"), timeout: 120}]}]'
jt "the kit's mw-hook is the last PreToolUse group, after the core's, with the kit-relative path" \
  '.hooks.PreToolUse[-1] == {matcher: "Bash", hooks: [{type: "command", command: ($ih + "/kit/hooks/mw-hook.sh")}]}'
jt "in every event no core group follows a kit group" \
  'all(.hooks[]; map(.hooks[0].command | startswith($ih + "/core/")) as $c
     | all(range(1; $c | length); $c[. - 1] or ($c[.] | not)))'
n=$(jq -s '[.[].hooks[]] | length' "$REAL" "$WEB_H")
jt "one group an entry: $n entries, $n groups" "[.hooks[][]] | length == $n"
jt "every group is matcher and hooks only, one command hook of type command, timeout the only other key, but onFailure block on the two guards (G-4)" \
  'all(.hooks[][]; (keys - ["hooks", "matcher"]) == [] and (.hooks | length) == 1
     and (.hooks[0] | .command as $c | any([$ih + "/core/hooks/kit-guard-bash.sh", $ih + "/core/hooks/kit-guard-tests.sh"][]; . == $c) as $g
       | (keys - ["command", "timeout", "type"] - (if $g then ["onFailure"] else [] end)) == []
       and (if has("onFailure") then .onFailure == "block" else true end)
       and .type == "command" and (.command | type) == "string"))'
jt "no matcher key holds null, no timeout key holds null" \
  '[.hooks[][] | select((has("matcher") and .matcher == null) or (.hooks[0] | has("timeout") and .timeout == null))] == []'
jt "an event with no group is absent" 'all(.hooks[]; length > 0)'
cmds=$(jq -r '.hooks[][].hooks[].command' <<<"$web" 2>/dev/null)
badp=""
while IFS= read -r c; do
  [[ -n $c ]] || continue
  case $c in
    "$IH"/core/*) src=$CORE/${c#"$IH"/core/} ;;
    "$IH"/*) src=$WEB/${c#"$IH"/} ;;
    *) src="" ;;
  esac
  [[ -n $src && -f $src && -x $src ]] || badp+="$c"$'\n'
done <<<"$cmds"
[[ -n $cmds ]] || badp="no commands"
out=$badp; eq "every command is absolute, inside INSTALL_HOME, and names the executable script it was given" "$badp" ""
WEB_SET=$(setkeys "$WEB_A" "$REAL" "$WEB_H")
eq "web mock: the whole output is R22's model, group for group" "$(norm "$web")" "$(norm "$(model "$REAL" "$WEB_H" "$WEB_SET" "$IH")")"
# shellcheck disable=SC2088  # the ~/ form is the input
hj "$WEB_A" "$CORE" "$WEB" "~/.local/share/mock-hooks-home" "$WEB_H"
code "INSTALL_HOME in ~/ form: exit 0" 0
eq "INSTALL_HOME in ~/ form: expanded, the same absolute paths" "$(norm "$out")" "$(norm "$web")"
hj "$WEB_A" "$CORE" "$WEB" "$IH/" "$WEB_H"
eq "INSTALL_HOME with a trailing /: the same paths" "$(norm "$out")" "$(norm "$web")"

# --- needs: the workspace mock has no VERIFY_STAMP, no FORMATTERS, no INSTALL_HOOKS ---
hj "$WS_A" "$CORE" "$WS" "$IH"
code "workspace mock: exit 0" 0
eq "workspace mock: nothing on stderr" "$err" ""
J=$out; ws=$out
jt "workspace mock: stop-gate skipped, missing VERIFY_STAMP" '[.skipped[] | select(.id == "stop-gate")] == [{id: "stop-gate", missing: ["VERIFY_STAMP"]}]'
jt "workspace mock: subagent-stop-gate skipped, missing VERIFY_STAMP" \
  '[.skipped[] | select(.id == "subagent-stop-gate")] == [{id: "subagent-stop-gate", missing: ["VERIFY_STAMP"]}]'
jt "workspace mock: format-and-lint skipped, missing FORMATTERS" \
  '[.skipped[] | select(.id == "format-and-lint")] == [{id: "format-and-lint", missing: ["FORMATTERS"]}]'
jt "workspace mock: the skipped are in file order" \
  '.skipped | map(.id) | index("stop-gate") < index("subagent-stop-gate") and index("subagent-stop-gate") < index("format-and-lint")'
jt "workspace mock: neither stop gate nor the formatter is registered" \
  '[.hooks[][].hooks[].command | select(endswith("/kit-require-verify.sh") or endswith("/kit-format-and-lint.sh"))] == []'
jt "workspace mock: the shell guard and the test guard still register" \
  '[.hooks.PreToolUse[].hooks[0].command] | index($ih + "/core/hooks/kit-guard-bash.sh") != null and index($ih + "/core/hooks/kit-guard-tests.sh") != null'
jt "workspace mock: an event with no group is absent" 'all(.hooks[]; length > 0)'
WS_SET=$(setkeys "$WS_A" "$REAL")
eq "workspace mock: the whole output is R22's model" "$(norm "$ws")" "$(norm "$(model "$REAL" "$EMPTY" "$WS_SET" "$IH")")"
hj "$WS_A" "$CORE" "$WS" "$IH" ""
eq "an empty kit hooks file argument means none" "$(norm "$out")" "$(norm "$ws")"

# --- refusals (R22, R23), from files in $WORK ---
KD="$WORK/kd"; mkdir -p "$KD"; cp -R "$WEB/kit" "$KD/kit"
printf '\nEVIDENCE_DOCUMENTED=\n' >> "$KD/kit/adapter.conf"   # pinned empty: the unset key below
KD_A="$KD/kit/adapter.conf"
mkx() { mkdir -p "${1%/*}"; printf '#!/bin/sh\nexit 0\n' > "$1"; chmod 755 "$1"; }
mkx "$KD/kit/hooks/ok.sh"; mkx "$KD/kit/hooks/hawthorne-probe.sh"; mkx "$WORK/outside.sh"
printf '#!/bin/sh\nexit 0\n' > "$KD/kit/hooks/noexec.sh"; chmod 644 "$KD/kit/hooks/noexec.sh"
# ent <id> <event> <matcher> <script> <timeout> <needs>: one entry; event, matcher, timeout and needs are JSON.
ent() { printf '{"id": "%s", "event": %s, "matcher": %s, "script": "%s", "timeout": %s, "needs": %s}' "$@"; }
GOOD=$(ent k-ok '"PreToolUse"' '"Bash"' kit/hooks/ok.sh null '[]')
# kitf <name> <entries...>: a schema-1 file holding the good entry, then the given ones. Prints its path.
kitf() {
  local f="$WORK/hf/$1.json" body=$GOOD e; shift
  for e in "$@"; do body+=", $e"; done
  printf '{"schema": 1, "hooks": [%s]}\n' "$body" > "$f"; printf '%s\n' "$f"
}
rawf() { printf '%s\n' "$2" > "$WORK/hf/$1.json"; printf '%s\n' "$WORK/hf/$1.json"; }
rk() { hj "$KD_A" "$CORE" "$KD" "$IH" "$3"; refused "$1" "$2"; }   # rk <label> <ERE> <kit file>

f=$(kitf good); hj "$KD_A" "$CORE" "$KD" "$IH" "$f"
code "control: the scratch kit's good entry is accepted" 0
J=$out; jt "control: and registered after the core's" \
  '.hooks.PreToolUse[-1] == {matcher: "Bash", hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh")}]}'
f=$(kitf t1 "$(ent k-t1 '"Notification"' null kit/hooks/ok.sh 1 '[]')"); hj "$KD_A" "$CORE" "$KD" "$IH" "$f"
code "control: timeout 1 is a positive whole number" 0
J=$out; jt "control: timeout 1 is kept as the number 1, no matcher key" \
  '[.hooks.Notification[] | select(.hooks[0].command == $ih + "/kit/hooks/ok.sh")] == [{hooks: [{type: "command", command: ($ih + "/kit/hooks/ok.sh"), timeout: 1}]}]'

rk "kit file with schema 2" 's2\.json' "$(rawf s2 "{\"schema\": 2, \"hooks\": [$GOOD]}")"
rk "kit file with schema \"1\" (a string)" 's1s\.json' "$(rawf s1s "{\"schema\": \"1\", \"hooks\": [$GOOD]}")"
rk "kit file with no schema" 's0\.json' "$(rawf s0 "{\"hooks\": [$GOOD]}")"
rk "kit file that isn't JSON" 'nj\.json' "$(rawf nj "{\"schema\": 1, \"hooks\": [$GOOD")"
rk "kit file whose hooks aren't an array" 'na\.json' "$(rawf na '{"schema": 1, "hooks": {}}')"
rk "a kit hooks file that doesn't exist" 'no-such-file\.json' "$WORK/hf/no-such-file.json"
rk "a missing script" k-bad "$(kitf ms "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks/nope.sh null '[]')")"
rk "a script that isn't executable" k-bad "$(kitf nx "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks/noexec.sh null '[]')")"
rk "a script that's a directory" k-bad "$(kitf dir "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks null '[]')")"
rk "an absolute script (an executable outside the kit)" k-bad "$(kitf abs "$(ent k-bad '"PreToolUse"' '"Bash"' /bin/sh null '[]')")"
rk "a ../ script out of the kit directory" k-bad "$(kitf up "$(ent k-bad '"PreToolUse"' '"Bash"' ../outside.sh null '[]')")"
rk "an event outside design's list" k-bad "$(kitf ev "$(ent k-bad '"BeforeTool"' null kit/hooks/ok.sh null '[]')")"
rk "an event in the wrong case" k-bad "$(kitf evc "$(ent k-bad '"pretooluse"' null kit/hooks/ok.sh null '[]')")"
rk "a null event" k-bad "$(kitf evn "$(ent k-bad null null kit/hooks/ok.sh null '[]')")"
rk "a PermissionRequest hook (R23)" PermissionRequest "$(kitf pr "$(ent k-bad '"PermissionRequest"' null kit/hooks/ok.sh null '[]')")"
rk "a kit script named hawthorne-* (R23)" hawthorne "$(kitf hk "$(ent k-bad '"PreToolUse"' '"Bash"' kit/hooks/hawthorne-probe.sh null '[]')")"
for t in 0 -1 1.5 '"120"' '"abc"' true; do
  rk "timeout $t" k-bad "$(kitf "to$t" "$(ent k-bad '"PostToolUse"' null kit/hooks/ok.sh "$t" '[]')")"
done
rk "a matcher that isn't a string" k-bad "$(kitf mt "$(ent k-bad '"PreToolUse"' 5 kit/hooks/ok.sh null '[]')")"
rk "needs that aren't a list" k-bad "$(kitf nd "$(ent k-bad '"PreToolUse"' null kit/hooks/ok.sh null '"VERIFY_STAMP"')")"
rk "needs naming a key that isn't an adapter key" k-bad "$(kitf nk "$(ent k-bad '"PreToolUse"' null kit/hooks/ok.sh null '["NOT_A_KEY"]')")"
rk "an entry with no id" 'ni\.json' "$(kitf ni '{"event": "PreToolUse", "matcher": null, "script": "kit/hooks/ok.sh", "timeout": null, "needs": []}')"
rk "a PermissionRequest hook whose needs are unset is still refused" PermissionRequest \
  "$(kitf pru "$(ent k-bad '"PermissionRequest"' null kit/hooks/ok.sh null '["EVIDENCE_DOCUMENTED"]')")"
rk "a hawthorne-* script whose needs are unset is still refused" hawthorne \
  "$(kitf hku "$(ent k-bad '"PreToolUse"' null kit/hooks/hawthorne-probe.sh null '["EVIDENCE_DOCUMENTED"]')")"
rk "a bad event whose needs are unset is still refused" k-bad \
  "$(kitf evu "$(ent k-bad '"BeforeTool"' null kit/hooks/ok.sh null '["EVIDENCE_DOCUMENTED"]')")"
rk "a missing script whose needs are unset is still refused" k-bad \
  "$(kitf msu "$(ent k-bad '"Stop"' null kit/hooks/nope.sh null '["EVIDENCE_DOCUMENTED"]')")"

# fcore <name> <entries...>: a scratch core whose hooks/kit-hooks.json holds the entries. Prints its directory.
fcore() {
  local d="$WORK/fc-$1" body="" e; shift
  mkx "$d/hooks/a.sh"; mkx "$d/hooks/hawthorne-probe.sh"
  for e in "$@"; do body+="${body:+, }$e"; done
  printf '{"schema": 1, "hooks": [%s]}\n' "$body" > "$d/hooks/kit-hooks.json"; printf '%s\n' "$d"
}
CA=$(ent c-ok '"PreToolUse"' '"Bash"' hooks/a.sh null '[]')
d=$(fcore ok "$CA"); hj "$KD_A" "$d" "$KD" "$IH"
code "control: a scratch core's good entry is accepted" 0
J=$out; jt "control: registered under INSTALL_HOME/core" \
  '.hooks == {PreToolUse: [{matcher: "Bash", hooks: [{type: "command", command: ($ih + "/core/hooks/a.sh")}]}]}'
hj "$KD_A" "$(fcore hw "$CA" "$(ent c-bad '"PreToolUse"' '"Bash"' hooks/hawthorne-probe.sh null '[]')")" "$KD" "$IH"
refused "the core's file naming hooks/hawthorne-*.sh (R23)" hawthorne
hj "$KD_A" "$(fcore pr "$CA" "$(ent c-bad '"PermissionRequest"' null hooks/a.sh null '[]')")" "$KD" "$IH"
refused "the core's file with a PermissionRequest hook (R23)" PermissionRequest
hj "$KD_A" "$(fcore ms "$CA" "$(ent c-bad '"Stop"' null hooks/missing.sh null '[]')")" "$KD" "$IH"
refused "the core's file naming a missing script" c-bad
hj "$KD_A" "$(fcore to "$CA" "$(ent c-bad '"PostToolUse"' null hooks/a.sh 0 '[]')")" "$KD" "$IH"
refused "the core's file with timeout 0" c-bad
mkdir -p "$WORK/fc-none/hooks"
hj "$KD_A" "$WORK/fc-none" "$KD" "$IH"
refused "a core with no hooks/kit-hooks.json" 'kit-hooks\.json'
hj "$KD_A" "$(fcore good "$CA")" "$KD" "$IH" "$(kitf pr2 "$(ent k-bad '"PermissionRequest"' null kit/hooks/ok.sh null '[]')")"
refused "a good core and a bad kit file: nothing printed" PermissionRequest
hj - "$CORE" "$WEB" "$IH" "$WEB_H"
refused "the adapter isn't loaded (needs can't be read)" adapter
hj "$WEB_A" "$CORE" "$WEB" "rel/home" "$WEB_H"
refused "a relative INSTALL_HOME" 'rel/home'

# --- [PROPERTY] R23 over seeded entries on both sides ---
P="$WORK/prop" N=120
RANDOM=$SEED
EVS=(PreToolUse PostToolUse Stop SubagentStop UserPromptSubmit Notification SessionStart SessionEnd PreCompact)
NEEDS=('[]' '[]' '["VERIFY_STAMP"]' '["EVIDENCE_DOCUMENTED"]' '["FORMATTERS", "VERIFY_STAMP"]' '["VERIFY_STAMP", "EVIDENCE_DOCUMENTED"]')
MATCH=(null '"Bash"' '"Edit|Write|MultiEdit"' '"mcp__.*"')
forb=0
gen() {  # gen <side> <id>: one random entry into E; sets forb when it names PermissionRequest or a hawthorne- script
  local ev sc to
  if (( RANDOM % 8 == 0 )); then ev=PermissionRequest; forb=1; else ev=${EVS[RANDOM % 9]}; fi
  if (( RANDOM % 8 == 0 )); then
    forb=1; if [[ $1 == core ]]; then sc=hooks/hawthorne-gen.sh; else sc=kit/hooks/hawthorne-gen.sh; fi
  elif [[ $1 == core ]]; then sc=hooks/g$((RANDOM % 2)).sh
  else sc=kit/hooks/k.sh; fi
  if (( RANDOM % 2 )); then to=null; else to=$((RANDOM % 600 + 1)); fi
  E=$(ent "$2" "\"$ev\"" "${MATCH[RANDOM % 4]}" "$sc" "$to" "${NEEDS[RANDOM % 6]}")
}
for ((i = 0; i < N; i++)); do
  d="$P/$i"; mkdir -p "$d/core/hooks" "$d/kd/kit/hooks"
  for s in core/hooks/g0 core/hooks/g1 core/hooks/hawthorne-gen kd/kit/hooks/k kd/kit/hooks/hawthorne-gen; do
    printf '#!/bin/sh\nexit 0\n' > "$d/$s.sh"
  done
  chmod 755 "$d"/core/hooks/*.sh "$d"/kd/kit/hooks/*.sh
  forb=0 cb="" kb=""
  nc=$((RANDOM % 4)) nk=$((RANDOM % 3))
  for ((j = 0; j < nc; j++)); do gen core "c$j"; cb+="${cb:+, }$E"; done
  for ((j = 0; j < nk; j++)); do gen kit "k$j"; kb+="${kb:+, }$E"; done
  printf '{"schema": 1, "hooks": [%s]}\n' "$cb" > "$d/core/hooks/kit-hooks.json"
  printf '{"schema": 1, "hooks": [%s]}\n' "$kb" > "$d/kit.json"
  printf '%s\n' "$forb" > "$d/forbidden"
done
(cd "$WORK/scratch" && KIT_ADAPTER="$KD_A" "$BASH" -c '. "$1/lib/adapter.sh"; . "$2" || exit 3
  for ((i = 0; i < $4; i++)); do
    o=$(set -euo pipefail; ki_hooks_json "$3/$i/core" "$3/$i/kd" "$5" "$3/$i/kit.json" 2>/dev/null); r=$?
    printf "%s\n" "$r" > "$3/$i/rc"; printf "%s\n" "$o" > "$3/$i/out"
  done' _ "$CORE" "$LIB" "$P" "$N" "$IH" >/dev/null 2>&1)
PSET=$(setkeys "$KD_A" "$EMPTY" <(printf '{"hooks": [{"needs": ["VERIFY_STAMP", "FORMATTERS", "EVIDENCE_DOCUMENTED"]}]}'))
held="" wrong="" mism="" nf=0 na=0
for ((i = 0; i < N; i++)); do
  d="$P/$i"; r=$(cat "$d/rc" 2>/dev/null) || r=none; o=$(cat "$d/out" 2>/dev/null) || o=""; fb=$(cat "$d/forbidden")
  if [[ $o == *PermissionRequest* || $o == *hawthorne-* ]]; then held+=" $i"; fi
  if (( fb )); then
    nf=$((nf + 1)); [[ $r == 1 && -z $o ]] || wrong+=" $i(rc $r)"
  else
    na=$((na + 1))
    if [[ $r != 0 ]]; then wrong+=" $i(rc $r)"
    elif [[ "$(norm "$o")" != "$(norm "$(model "$d/core/hooks/kit-hooks.json" "$d/kit.json" "$PSET" "$IH")")" ]]; then mism+=" $i"; fi
  fi
done
out="cases:$held"; eq "[PROPERTY] R23: no output ever holds PermissionRequest or a hawthorne- path ($N cases)" "$held" ""
out="cases:$wrong"; eq "[PROPERTY] R23: exit 1 and no output exactly when an entry names one; exit 0 otherwise" "$wrong" ""
out="cases:$mism"; eq "[PROPERTY] R22: every accepted case matches the model" "$mism" ""
if (( nf >= 20 && na >= 20 )); then ok; else out="forbidden $nf, allowed $na"; bad "[PROPERTY] the generator covers both sides"; fi

# --- R25: ki_sandbox_fail_closed, with stubs for uname and bwrap ---
LOG="$WORK/bwrap.log"
stub() { mkdir -p "${1%/*}"; printf '#!/bin/sh\n%s\n' "$2" > "$1"; chmod 755 "$1"; }
stub "$WORK/st-ok/uname" 'echo Linux'
stub "$WORK/st-ok/bwrap" "echo called >> '$LOG'; exit 0"
stub "$WORK/st-fail/uname" 'echo Linux'
stub "$WORK/st-fail/bwrap" "echo called >> '$LOG'; echo 'bwrap: setting up uid map: Permission denied' >&2; exit 1"
stub "$WORK/st-nob/uname" 'echo Linux'
stub "$WORK/st-mac/uname" 'echo Darwin'
stub "$WORK/st-mac/bwrap" "echo called >> '$LOG'; exit 1"
# A PATH with every command this box has except bwrap, so "missing" never depends on the box.
MIR="$WORK/mirror"; mkdir -p "$MIR"
IFS=: read -ra pdirs <<<"$PATH"
for pd in "${pdirs[@]}"; do
  [[ -d $pd && $pd != "$WORK"* ]] || continue
  ln -s "$pd"/* "$MIR"/ 2>/dev/null
done
rm -f "$MIR/bwrap"
# sb <PATH>: ki_sandbox_fail_closed in a child bash; out is "value=<v>", a --- line, then the kept warnings.
sb() {
  rm -f "$LOG"
  out=$(cd "$WORK/scratch" && PATH="$1" "$BASH" -c 'set -euo pipefail; . "$1"
    ki_sandbox_fail_closed fic; printf "value=%s\n---\n" "$fic"; ki_warnings' _ "$LIB" 2>&1); rc=$?
  called=$(cat "$LOG" 2>/dev/null)
  return 0
}
sb "$WORK/st-ok:$PATH"
code "R25: a working bwrap: exit 0" 0
eq "R25: a working bwrap gives true, prints nothing else, and warns nothing" "$out" $'value=true\n---'
out=$called; has "R25: on Linux it runs bwrap to find out" called
sb "$WORK/st-fail:$PATH"
code "R25: a failing bwrap: exit 0" 0
has "R25: a failing bwrap gives false" '^value=false$'
w=${out#*---}; out=$w; has "R25: a failing bwrap leaves a warning naming bwrap" bwrap
run env PATH="$WORK/st-nob:$MIR" "$BASH" -c 'command -v bwrap'
code "R25 setup: bwrap really is missing from the stub PATH" 1
sb "$WORK/st-nob:$MIR"
code "R25: no bwrap: exit 0" 0
has "R25: no bwrap gives false" '^value=false$'
w=${out#*---}; out=$w; has "R25: no bwrap leaves a warning naming bwrap" bwrap
sb "$WORK/st-mac:$PATH"
code "R25: off Linux: exit 0" 0
eq "R25: off Linux it's true, with no warning, even with a bwrap that fails" "$out" $'value=true\n---'
eq "R25: off Linux bwrap is never run" "$called" ""

finish
