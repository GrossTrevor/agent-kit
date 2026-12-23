#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, jq programs and the literal $HOME/ form
# shellcheck disable=SC2088  # a literal ~/ is synthetic data: settings entries keep it
# core-install T6 (R21, R24, R26, R27 [PROPERTY], R28, R29's settings half): templates/settings.json (the core's base
# layer), lib/install/settings.sh and lib/install/settings.jq, the installer's settings layers and the merge with the
# user's ~/.claude/settings.json (design.md, "Settings layers", "The merge"; Authorization: a kit can only add). Every
# case runs under tests/lib.sh's throwaway HOME, never the real one, with stubs first on PATH for uname and bwrap: the
# real bwrap is never run. Synthetic data only. Needs no git history.
#
# The contract (S4b's installer, T11 and T12, calls these as written here):
#   Sourcing lib/install/settings.sh sources lib/install/hooks.sh (and so common.sh), found next to it whatever the
#   cwd, and otherwise defines functions only; it prints nothing. It doesn't source lib/adapter.sh: the caller has,
#   with KIT_ADAPTER set to the kit's adapter.conf. lib/install/settings.jq sits next to it. Both functions work under
#   set -euo pipefail, write no file, and refuse with ki_die (exit 1, stdout empty, one line on stderr naming the
#   reason and the file it's about), so call them in $(...) or a child, and write their output yourself (T12: back up,
#   then a temp file and mv).
#
#   The union lists, in both functions: permissions.allow, permissions.deny, permissions.ask,
#   sandbox.filesystem.allowWrite, sandbox.excludedCommands, sandbox.network.allowedDomains. Each comes out as the
#   union of the inputs' entries with no duplicates (its order is the implementation's, but fixed: the same inputs give
#   the same bytes). Every other key takes the later (newer) value, objects merged key by key, so a key only the older
#   side has is kept.
#
#   ki_settings_layers <core_dir> <kit_dir> <install_home> <fail_if_unavailable>
#     The new settings, from the three layers of R21, combined in order: <core_dir>/templates/settings.json (the base),
#     then the kit's INSTALL_SETTINGS file (read through ka_val, @KIT@ resolved; empty means no kit layer), then the
#     generated layer:
#       permissions.deny: "Edit(<install_home in ~/ form>/**)" and "Edit(~/.config/<KIT_NAME>/**)" (ki_tilde, so the
#         same strings as the web kit's today);
#       hooks: the .hooks of `ki_hooks_json <core_dir> <kit_dir> <install_home> <INSTALL_HOOKS>` (INSTALL_HOOKS
#         through ka_val), kept as it is, group for group;
#       sandbox.failIfUnavailable: <fail_if_unavailable>, the word true or false (ki_sandbox_fail_closed's answer,
#         computed by the caller in its own shell so its warning is kept), as a JSON boolean.
#     <kit_dir> is the directory holding kit/; <install_home> is absolute or ~/ (ki_expand'ed, a trailing / dropped).
#     stdout, exit 0: one JSON object. The kit's lists add to the base's and never replace them; hooks and
#     failIfUnavailable come from the generated layer only. It doesn't print ki_hooks_json's "skipped": the installer
#     calls ki_hooks_json itself for its summary.
#     Refused (exit 1) when: the argument count isn't 4; <fail_if_unavailable> isn't true or false; <install_home>
#     isn't absolute or ~/; the adapter isn't loaded; the base or the kit layer is missing, unreadable, empty, not
#     JSON, not one JSON object, or holds a permissions or sandbox section that isn't an object, or a union list that
#     isn't a list; and for the kit layer (R24) when it has a top-level hooks key (even {}) or sets sandbox.enabled to
#     false; and whenever ki_hooks_json refuses (its line passed through). stderr names the kit layer's path when it's
#     the kit layer that's refused.
#
#   ki_settings_merge <user_settings> <layers_file> <install_home>
#     The settings the installer writes (R26): <layers_file> (a file holding ki_settings_layers' output) merged over
#     <user_settings> (the path of ~/.claude/settings.json; a missing file is {}, a fresh install, and the result is
#     then the layers, entries for entries). INSTALL_SETTINGS_REMOVE is read through ka_get, one `dotted.path|entry` an
#     item. stdout, exit 0: one JSON object, where
#       - each union list is the user's entries plus the layers', minus each INSTALL_SETTINGS_REMOVE entry, which is
#         removed from the list its path names and no other;
#       - the user's sandbox.enabled false is kept (true or absent comes out true);
#       - for each event, the hook groups are the layers' groups (the core's, then the kit's, as given), then the
#         user's groups that aren't ours, in the user's order, de-duplicated with the first kept. A group is ours when
#         it has at least one command and every command starts with <install_home>/ (absolute) or $HOME/<install_home
#         under HOME>/ (the literal $HOME/ form). A sibling directory (<install_home>-x/) isn't ours; a group that also
#         runs a command elsewhere isn't ours. An event only the user has is kept;
#       - any other key takes the layers' value; keys only the user has are kept.
#     Merging its own output again, with the same layers, prints the same bytes (R29).
#     Refused (exit 1) when: the argument count isn't 3; <install_home> isn't absolute or ~/; the adapter isn't
#     loaded; <layers_file> is missing or can't be merged (as for the base above); <user_settings> exists (or is a
#     dangling link) and is unreadable, empty, not JSON, not one JSON object, has a permissions or sandbox section
#     that isn't an object, a union list that isn't a list, or hooks that aren't an object of lists (R28); an
#     INSTALL_SETTINGS_REMOVE item has no bar, an empty or malformed dotted path, or an empty entry (stderr names
#     INSTALL_SETTINGS_REMOVE). On every refusal the user's file is left byte-identical and nothing is added beside it.
#
# The cases:
#   - sourcing: from another directory, prints nothing, defines both functions and hooks.sh's and common.sh's;
#   - the base is design's, exactly (jq -S);
#   - R21: the web mock's layers: the lists are base ∪ kit ∪ generated exactly, no duplicates, the Edit denies in ~/
#     form, hooks equal ki_hooks_json's, failIfUnavailable as given and as a boolean, ~/ INSTALL_HOME the same bytes,
#     twice the same bytes; a kit layer that empties deny or sets failIfUnavailable can't win; the workspace mock (no
#     kit layer, skipped hooks);
#   - R24: kit layers that aren't JSON (broken, empty, an array, two values), a missing file, sandbox.enabled false,
#     hooks ({} and with a group), a deny that isn't a list: refused, nothing on stdout, the path on stderr; enabled
#     true accepted; a bad failIfUnavailable word and no adapter refused;
#   - R26: a rich user file merged: unions, the removal from its path only, sandbox.enabled false kept, ours dropped in
#     absolute and $HOME/ form, mixed and sibling groups kept, the exact per-event order and de-duplication, a user-only
#     event kept, other keys; true or absent enabled; a missing file gives the layers; a second removal item; a
#     malformed one refused; the user's file and its directory unchanged; ~/ INSTALL_HOME the same bytes;
#   - R28: broken user files (not JSON, empty, an array, two values, a string deny, hooks not an object, a dangling
#     link): refused and byte-identical, nothing added beside them; a broken layers file refused;
#   - idempotence: merging the result again gives the same bytes;
#   - [PROPERTY] R27 over seeded user settings (random rules, sandbox entries, enabled, hook groups, some under
#     INSTALL_HOME in both forms, siblings, mixed, duplicates): every user entry survives except the two allowed
#     removals, nothing is invented, no duplicates, the hooks are exactly the layers' then the user's others, and a
#     second merge gives the same bytes.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset INSTALL_HOME INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_HOOKS
LIB="$CORE/lib/install/settings.sh"
HLIB="$CORE/lib/install/hooks.sh"
WEB="$CORE/tests/mocks/web" WS="$CORE/tests/mocks/workspace"
WEB_A="$WEB/kit/adapter.conf" WS_A="$WS/kit/adapter.conf" WEB_L="$WEB/kit/settings.json"
IH="$HOME/.local/share/mock-web-kit"          # the web mock's default INSTALL_HOME (KIT_NAME=mock-web-kit)
HF='$HOME/.local/share/mock-web-kit/'         # the same, in the literal $HOME/ form old installers wrote
WSH="$HOME/.local/share/mock-workspace-home"
ERR="$WORK/stderr" OUTF="$WORK/stdout" err=""
SEED=2718   # fixed: the same generated cases every run
[[ -f "$WEB_A" && -f "$WEB_L" && -f "$WS_A" && -f "$HLIB" ]] || { out="missing fixtures"; bad "both mocks and hooks.sh exist"; finish; exit 1; }
mkdir -p "$WORK/scratch" "$WORK/in" "$WORK/kits" "$HOME/.claude"
# uname and bwrap stubs: nothing here may run the real bwrap.
printf '#!/bin/sh\necho Linux\n' > "$WORK/bin/uname"
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/uname" "$WORK/bin/bwrap"

# call <function> <adapter.conf, or - for none> <args...>: the function in a child bash under set -euo pipefail, run
# from a scratch directory. stdout goes to OUTF (and out), stderr to err; rc is the exit status.
call() {
  local fn=$1 a=$2; shift 2
  (cd "$WORK/scratch" && KIT_ADAPTER="$a" "$BASH" -c 'set -euo pipefail
    if [[ $3 != - ]]; then . "$1/lib/adapter.sh"; fi
    . "$2"; fn=$4; shift 4; "$fn" "$@"' _ "$CORE" "$LIB" "$a" "$fn" "$@") >"$OUTF" 2>"$ERR"; rc=$?
  out=$(cat "$OUTF"); err=$(cat "$ERR")
  return 0
}
# refused <label> <ERE>: the last call exited 1, printed nothing on stdout, and said why on stderr.
refused() {
  local o=$out
  code "$1: exits 1" 1
  eq "$1: prints nothing on stdout" "$o" ""
  out=$err; has "$1: says why on stderr" "$2"
}
# jt <label> <jq filter>: the filter is true of the JSON in J. Bound: $ih, $hf, $b (the base), $k (the web mock's
# layer), $l (LAYF), $u (USRF), and the helpers in PRE.
BASEF="$WORK/base.json" LAYF="$WORK/layers.json" USRF="$WORK/user.json"
printf '{}\n' > "$LAYF"; printf '{}\n' > "$USRF"
PRE='def lists: [["permissions","allow"],["permissions","deny"],["permissions","ask"],
       ["sandbox","filesystem","allowWrite"],["sandbox","excludedCommands"],["sandbox","network","allowedDomains"]];
  def g($p): getpath($p) // [];
  def sub(a; b): (b // []) as $bb | all((a // [])[]; . as $x | any($bb[]; . == $x));
  def same(a; b): sub(a; b) and sub(b; a);
  def nodup: all(lists[] as $p | g($p); length == (unique | length));
  def ours: [.hooks[]?.command] as $c | ($c | length) > 0 and all($c[]; startswith($ih + "/") or startswith($hf));
  def firsts: reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);
'
J=""
jt() {
  if jq -e --arg ih "$IH" --arg hf "$HF" --slurpfile b "$BASEF" --slurpfile k "$WEB_L" --slurpfile l "$LAYF" \
    --slurpfile u "$USRF" "$PRE $2" >/dev/null 2>&1 <<<"$J"; then ok; else out=$J; bad "$1"; fi
}
norm() { jq -S . <<<"$1" 2>/dev/null; }
# mkkit <name> <layer file, or -> [adapter lines...]: a copy of the web mock's kit/ in $WORK/kits/<name> (the kit
# directory), its INSTALL_SETTINGS pointing at a copy of <layer file>, with the lines appended to its adapter.conf.
mkkit() {
  local d="$WORK/kits/$1" src=$2 l; shift 2
  mkdir -p "$d"; cp -R "$WEB/kit" "$d/kit"
  if [[ $src != - ]]; then cp "$src" "$d/kit/layer.json"; printf 'INSTALL_SETTINGS=@KIT@/kit/layer.json\n' >> "$d/kit/adapter.conf"; fi
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}

# design.md, "Settings layers": the core's base, as the design gives it.
cat > "$BASEF" <<'EOF'
{
  "permissions": {
    "allow": ["Bash(agent-verify *)", "Read(**/.agent/logs/**)"],
    "deny":  ["Read(**/.env)", "Read(**/.env.local)", "Read(**/.env.*.local)", "Read(**/.env.development)",
              "Read(**/.env.production)", "Read(**/.env.staging)", "Read(~/.ssh/**)", "Edit(~/.claude/settings.json)",
              "Bash(git push --force *)", "Bash(git push -f *)", "Bash(git reset --hard origin*)"],
    "ask":   ["Bash(git push *)", "Bash(gh pr create *)", "Bash(gh pr merge *)"]
  },
  "sandbox": { "enabled": true },
  "worktree": { "baseRef": "head" }
}
EOF

# --- sourcing ---
run "$BASH" -c 'cd "$1" || exit 9; . "$2/lib/adapter.sh"; . "$3" || exit 8
  for f in ki_settings_layers ki_settings_merge ki_hooks_json ki_sandbox_fail_closed ki_expand ki_tilde ki_die; do
    declare -F "$f" >/dev/null || echo "missing $f"; done' _ "$WORK/scratch" "$CORE" "$LIB"
code "sourcing settings.sh from another directory works" 0
eq "sourcing prints nothing and defines both functions, hooks.sh's and common.sh's" "$out" ""
if [[ -f "$CORE/lib/install/settings.jq" ]]; then ok; else out="no lib/install/settings.jq"; bad "settings.jq sits next to settings.sh"; fi

# --- the base (design.md, "Settings layers") ---
eq "templates/settings.json is design's base, exactly" "$(jq -S . "$CORE/templates/settings.json" 2>&1)" "$(jq -S . "$BASEF")"

# --- R21: the web mock's three layers ---
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH" true
code "web layers: exit 0" 0
eq "web layers: nothing on stderr" "$err" ""
J=$out; web=$out; cp "$OUTF" "$WORK/web-layers.1"; cp "$OUTF" "$LAYF"
jt "web layers: one JSON object" 'type == "object"'
GEN='["Edit(~/.local/share/mock-web-kit/**)", "Edit(~/.config/mock-web-kit/**)"]'
jt "allow is the base's and the kit's, exactly" 'same(.permissions.allow; $b[0].permissions.allow + $k[0].permissions.allow)'
jt "deny is the base's, the kit's and the two generated Edit denies, exactly" \
  "same(.permissions.deny; \$b[0].permissions.deny + \$k[0].permissions.deny + $GEN)"
jt "ask is the base's and the kit's, exactly" 'same(.permissions.ask; $b[0].permissions.ask + $k[0].permissions.ask)'
jt "every base deny is still there (a kit can only add)" 'sub($b[0].permissions.deny; .permissions.deny)'
jt "the kit's sandbox lists are there: excludedCommands and network.allowedDomains, exactly" \
  'same(g(["sandbox","excludedCommands"]); $k[0].sandbox.excludedCommands)
   and same(g(["sandbox","network","allowedDomains"]); $k[0].sandbox.network.allowedDomains)'
jt "no list holds a duplicate" 'nodup'
jt "the Edit denies are in ~/ form, never the absolute HOME" \
  "sub($GEN; .permissions.deny) and all(.permissions.deny[]; contains(\$ih) | not)"
jt "sandbox.enabled is true and failIfUnavailable is the boolean true" '.sandbox.enabled == true and .sandbox.failIfUnavailable == true'
jt "worktree.baseRef is the base's head" '.worktree.baseRef == "head"'
out=$(cd "$WORK/scratch" && KIT_ADAPTER="$WEB_A" "$BASH" -c 'set -euo pipefail; . "$1/lib/adapter.sh"; . "$2"
  ki_hooks_json "$1" "$3" "$4" "$5"' _ "$CORE" "$HLIB" "$WEB" "$IH" "$WEB/kit/hooks.json" 2>&1) || out="ki_hooks_json failed: $out"
eq "hooks are exactly ki_hooks_json's .hooks (the core's, then the kit's mw-hook)" \
  "$(jq -S '.hooks' <<<"$web" 2>/dev/null)" "$(jq -S '.hooks' <<<"$out" 2>/dev/null)"
J=$web
jt "the kit's mw-hook is registered last in PreToolUse, with its absolute path" \
  '.hooks.PreToolUse[-1].hooks[0].command == $ih + "/kit/hooks/mw-hook.sh"'
jt "the generated layer's keys are the only ones beyond the base's and the kit's" \
  '(keys - (($b[0] | keys) + ($k[0] | keys) + ["hooks"]) | unique) == []
   and ((.sandbox | keys) - ["enabled", "excludedCommands", "network", "failIfUnavailable"]) == []'
# shellcheck disable=SC2088  # the ~/ form is the input
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "~/.local/share/mock-web-kit" true
eq "INSTALL_HOME in ~/ form: the same bytes" "$out" "$web"
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH/" true
eq "INSTALL_HOME with a trailing /: the same bytes" "$out" "$web"
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH" true
if cmp -s "$OUTF" "$WORK/web-layers.1"; then ok; else bad "the layers twice: the same bytes"; fi
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH" false
code "failIfUnavailable false: exit 0" 0
J=$out
jt "failIfUnavailable false comes out as the boolean false, and nothing else changes" \
  '.sandbox.failIfUnavailable == false and (.sandbox.failIfUnavailable = true) == $l[0]'
for w in yes TRUE 1 ""; do
  call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH" "$w"
  refused "failIfUnavailable '$w'" '.'
done
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "$IH"
refused "three arguments" '.'
call ki_settings_layers - "$CORE" "$WEB" "$IH" true
refused "no adapter loaded" 'adapter'
call ki_settings_layers "$WEB_A" "$CORE" "$WEB" "rel/home" true
refused "a relative INSTALL_HOME" 'rel/home'

# A kit layer can't remove the base's rules, and can't set failIfUnavailable: the generated layer's always wins.
printf '%s\n' '{"permissions": {"allow": ["Bash(kitx *)"], "deny": [], "ask": [], "defaultMode": "auto"},
  "sandbox": {"enabled": true, "failIfUnavailable": false, "filesystem": {"allowWrite": ["~/kitx-out"]}},
  "worktree": {"baseRef": "kit-ref"}, "kitKey": {"a": 1}}' > "$WORK/in/kitx.json"
mkkit kitx "$WORK/in/kitx.json"
call ki_settings_layers "$WORK/kits/kitx/kit/adapter.conf" "$CORE" "$WORK/kits/kitx" "$IH" true
code "a kit layer with empty lists and its own failIfUnavailable: exit 0 (sandbox.enabled true is fine)" 0
J=$out
jt "empty kit lists replace nothing: every base allow, deny and ask is still there" \
  'sub($b[0].permissions.allow; .permissions.allow) and sub($b[0].permissions.deny; .permissions.deny)
   and sub($b[0].permissions.ask; .permissions.ask)'
jt "the kit's allow and allowWrite are added" \
  'any(.permissions.allow[]; . == "Bash(kitx *)") and .sandbox.filesystem.allowWrite == ["~/kitx-out"]'
jt "the kit's failIfUnavailable false loses to the generated true" '.sandbox.failIfUnavailable == true'
jt "other keys take the later layer's value: defaultMode auto, baseRef kit-ref, kitKey kept" \
  '.permissions.defaultMode == "auto" and .worktree.baseRef == "kit-ref" and .kitKey == {a: 1}'
printf '%s\n' '{"sandbox": {"failIfUnavailable": true}}' > "$WORK/in/kity.json"
mkkit kity "$WORK/in/kity.json"
call ki_settings_layers "$WORK/kits/kity/kit/adapter.conf" "$CORE" "$WORK/kits/kity" "$IH" false
J=$out
jt "the kit's failIfUnavailable true loses to the generated false" '.sandbox.failIfUnavailable == false'

# The workspace mock: no INSTALL_SETTINGS, its own INSTALL_HOME, two stop gates and format-and-lint skipped.
# shellcheck disable=SC2088  # the ~/ form is the input
call ki_settings_layers "$WS_A" "$CORE" "$WS" "~/.local/share/mock-workspace-home" true
code "workspace layers (no kit layer): exit 0" 0
J=$out; ws=$out
jt "workspace: the lists are the base's and the two Edit denies, exactly" \
  'same(.permissions.allow; $b[0].permissions.allow) and same(.permissions.ask; $b[0].permissions.ask)
   and same(.permissions.deny; $b[0].permissions.deny + ["Edit(~/.local/share/mock-workspace-home/**)", "Edit(~/.config/mock-workspace-kit/**)"])'
out=$(cd "$WORK/scratch" && KIT_ADAPTER="$WS_A" "$BASH" -c 'set -euo pipefail; . "$1/lib/adapter.sh"; . "$2"
  ki_hooks_json "$1" "$3" "$4"' _ "$CORE" "$HLIB" "$WS" "$WSH" 2>&1) || out="ki_hooks_json failed: $out"
eq "workspace: hooks are ki_hooks_json's, the skipped entries left out" \
  "$(jq -S '.hooks' <<<"$ws" 2>/dev/null)" "$(jq -S '.hooks' <<<"$out" 2>/dev/null)"
J=$ws
jt "workspace: no stop gate registered" '[.hooks[][].hooks[].command | select(endswith("kit-require-verify.sh"))] == []'

# --- R24: kit layers that are refused ---
printf '{"permissions": {"allow": [\n' > "$WORK/in/broken.json"
: > "$WORK/in/empty.json"
printf '[{"permissions": {}}]\n' > "$WORK/in/array.json"
printf '{}\n{}\n' > "$WORK/in/two.json"
printf '{"sandbox": {"enabled": false, "excludedCommands": ["x"]}}\n' > "$WORK/in/disabled.json"
printf '{"hooks": {}}\n' > "$WORK/in/hooks-empty.json"
printf '%s\n' '{"permissions": {"allow": ["Bash(x *)"]}, "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "/opt/kit/h.sh"}]}]}}' > "$WORK/in/hooks.json"
printf '{"permissions": {"deny": "Bash(x *)"}}\n' > "$WORK/in/deny-string.json"
printf '{"sandbox": "on"}\n' > "$WORK/in/sandbox-string.json"
for c in broken empty array two disabled hooks-empty hooks deny-string sandbox-string; do
  mkkit "bad-$c" "$WORK/in/$c.json"
  call ki_settings_layers "$WORK/kits/bad-$c/kit/adapter.conf" "$CORE" "$WORK/kits/bad-$c" "$IH" true
  refused "kit layer $c" "bad-$c/kit/layer\\.json"
done
mkkit bad-missing - 'INSTALL_SETTINGS=@KIT@/kit/no-such-layer.json'
call ki_settings_layers "$WORK/kits/bad-missing/kit/adapter.conf" "$CORE" "$WORK/kits/bad-missing" "$IH" true
refused "a kit layer that doesn't exist" 'no-such-layer\.json'

# --- R26: the merge with a user's settings ---
# The user's file: rules overlapping the layers', the removal entry (and the same text in another list, which stays),
# sandbox.enabled false, keys of their own, and hook groups of every kind.
USER="$HOME/.claude/settings.json"
jq -n --arg ih "$IH" --arg hf "$HF" '
  def grp($m; $cs): (if $m == null then {} else {matcher: $m} end) + {hooks: [$cs[] | {type: "command", command: .}]};
  {model: "mock-model", env: {MOCK_A: "1"},
   permissions: {allow: ["Bash(user-tool *)", "Bash(agent-verify *)", "mock-old-cli"], deny: ["Read(~/private/**)"],
                 ask: ["Bash(user-ask *)", "Bash(user-ask *)"], defaultMode: "default"},
   sandbox: {enabled: false, excludedCommands: ["mock-old-cli", "user-cli", "mock-old-cli-2", "mockcli"],
             network: {allowedDomains: ["user.mock.invalid"]}, filesystem: {allowWrite: ["~/scratch"]}},
   worktree: {baseRef: "main"},
   hooks: {
     PreToolUse: [grp("Bash"; ["/opt/user/pre.sh"]),
                  grp("Bash"; [$ih + "/hooks/old-guard.sh"]),
                  grp(null; [$hf + "hooks/old.sh"]),
                  grp(null; [$ih + "/a.sh", "/opt/user/b.sh"]),
                  grp(null; [$ih + "-old/x.sh"]),
                  grp("Bash"; ["/opt/user/pre.sh"]),
                  (grp("Edit"; ["/opt/user/edit.sh"]) | .hooks[0].timeout = 5)],
     Notification: [grp(null; ["/opt/user/notify.sh"])],
     Stop: [grp(null; [$ih + "/hooks/old-stop.sh", $hf + "hooks/old-stop2.sh"])]}}' > "$USER" || exit 2
cp "$USER" "$USRF"; cp "$USER" "$WORK/user.orig"
before=$(ls -lA --time-style=+%s "$HOME/.claude")
call ki_settings_merge "$WEB_A" "$USER" "$LAYF" "$IH"
code "merge: exit 0" 0
eq "merge: nothing on stderr" "$err" ""
J=$out; merged=$out; cp "$OUTF" "$WORK/merged.1"
jt "merge: one JSON object" 'type == "object"'
jt "allow, deny and ask are the user's and the layers', exactly" \
  '. as $r | all(["allow","deny","ask"][]; . as $x | same($r.permissions[$x]; $u[0].permissions[$x] + $l[0].permissions[$x]))'
jt "every one of the layers' denies is there" 'sub($l[0].permissions.deny; .permissions.deny)'
jt "the INSTALL_SETTINGS_REMOVE entry is gone from excludedCommands, the rest of both kept" \
  'same(.sandbox.excludedCommands; ($u[0].sandbox.excludedCommands + $l[0].sandbox.excludedCommands) - ["mock-old-cli"])'
jt "the same text in another list (permissions.allow) is kept" 'any(.permissions.allow[]; . == "mock-old-cli")'
jt "allowedDomains and allowWrite are unions" \
  'same(.sandbox.network.allowedDomains; $u[0].sandbox.network.allowedDomains + $l[0].sandbox.network.allowedDomains)
   and same(.sandbox.filesystem.allowWrite; $u[0].sandbox.filesystem.allowWrite)'
jt "no list holds a duplicate (the user's doubled ask is one)" 'nodup'
jt "the user's sandbox.enabled false is kept" '.sandbox.enabled == false'
jt "failIfUnavailable is the layers'" '.sandbox.failIfUnavailable == $l[0].sandbox.failIfUnavailable'
jt "other keys take the layers' value (baseRef head); the user's own keys stay" \
  '.worktree.baseRef == "head" and .model == "mock-model" and .env == {MOCK_A: "1"} and .permissions.defaultMode == "default"'
jt "PreToolUse: the layers' groups, then the user's others in order, the duplicate once; ours dropped in both forms" \
  '.hooks.PreToolUse == $l[0].hooks.PreToolUse + [$u[0].hooks.PreToolUse[0, 3, 4, 6]]'
jt "Stop: the layers' groups only, the user's group under INSTALL_HOME (both forms) dropped" '.hooks.Stop == $l[0].hooks.Stop'
jt "Notification: the layers' group, then the user's, kept" '.hooks.Notification == $l[0].hooks.Notification + $u[0].hooks.Notification'
jt "every other event is the layers' group for group" \
  '. as $r | all($l[0].hooks | keys[] | select(. != "PreToolUse" and . != "Stop" and . != "Notification"); . as $e | $r.hooks[$e] == $l[0].hooks[$e])
   and ((.hooks | keys) == (($l[0].hooks | keys) + ["Notification"] | unique))'
if cmp -s "$USER" "$WORK/user.orig"; then ok; else bad "the merge leaves the user's file byte-identical"; fi
eq "the merge adds and removes nothing beside the user's file" "$(ls -lA --time-style=+%s "$HOME/.claude")" "$before"
cp "$OUTF" "$WORK/again.json"
call ki_settings_merge "$WEB_A" "$WORK/again.json" "$LAYF" "$IH"
code "merging the result again: exit 0" 0
if cmp -s "$OUTF" "$WORK/merged.1"; then ok; else out=$(diff "$WORK/merged.1" "$OUTF"); bad "merging the result again gives the same bytes"; fi
# shellcheck disable=SC2088  # the ~/ form is the input
call ki_settings_merge "$WEB_A" "$USER" "$LAYF" "~/.local/share/mock-web-kit"
eq "merge with INSTALL_HOME in ~/ form: the same bytes" "$out" "$merged"

# sandbox.enabled true or absent comes out true.
printf '{"sandbox": {"enabled": true}}\n' > "$WORK/in/u-true.json"
call ki_settings_merge "$WEB_A" "$WORK/in/u-true.json" "$LAYF" "$IH"
J=$out; jt "the user's sandbox.enabled true: true" '.sandbox.enabled == true'
printf '{"model": "x"}\n' > "$WORK/in/u-none.json"
call ki_settings_merge "$WEB_A" "$WORK/in/u-none.json" "$LAYF" "$IH"
J=$out; jt "no sandbox.enabled in the user's: true" '.sandbox.enabled == true and .model == "x"'
# A fresh install: no settings.json.
call ki_settings_merge "$WEB_A" "$HOME/.claude/no-such-settings.json" "$LAYF" "$IH"
code "no user settings: exit 0" 0
eq "no user settings: the layers, entry for entry" "$(norm "$out")" "$(norm "$(cat "$LAYF")")"
if [[ ! -e "$HOME/.claude/no-such-settings.json" ]]; then ok; else bad "no user settings: the merge doesn't create the file"; fi

# A second removal item, on another list; a malformed item is refused.
mkkit rm2 - 'INSTALL_SETTINGS_REMOVE=permissions.allow|Bash(user-tool *)'
call ki_settings_merge "$WORK/kits/rm2/kit/adapter.conf" "$USER" "$LAYF" "$IH"
code "two INSTALL_SETTINGS_REMOVE items: exit 0" 0
J=$out
jt "both items are removed, each from its own list" \
  '(any(.permissions.allow[]; . == "Bash(user-tool *)") | not) and (any(.sandbox.excludedCommands[]; . == "mock-old-cli") | not)
   and any(.permissions.allow[]; . == "mock-old-cli")'
for item in 'nobar' '|mock-x' 'sandbox..excludedCommands|x' 'sandbox.excludedCommands|'; do
  rm -rf "$WORK/kits/rmbad"; mkkit rmbad - "INSTALL_SETTINGS_REMOVE=$item"
  call ki_settings_merge "$WORK/kits/rmbad/kit/adapter.conf" "$USER" "$LAYF" "$IH"
  refused "INSTALL_SETTINGS_REMOVE item '$item'" 'INSTALL_SETTINGS_REMOVE'
done
call ki_settings_merge - "$USER" "$LAYF" "$IH"
refused "merge with no adapter loaded" 'adapter'
call ki_settings_merge "$WEB_A" "$USER" "$LAYF"
refused "merge with two arguments" '.'

# --- R28: a broken settings.json is refused and left as it was ---
printf '{"permissions": {"allow": ["Bash(x *)"]\n' > "$WORK/in/u-broken.json"
: > "$WORK/in/u-empty.json"
printf '["Bash(x *)"]\n' > "$WORK/in/u-array.json"
printf '{}\n{"model": "y"}\n' > "$WORK/in/u-two.json"
printf '{"permissions": {"deny": "Read(~/private/**)"}}\n' > "$WORK/in/u-deny-string.json"
printf '{"hooks": ["x"]}\n' > "$WORK/in/u-hooks-list.json"
printf '{"hooks": {"Stop": {"hooks": []}}}\n' > "$WORK/in/u-hooks-event.json"
printf '{"sandbox": ["x"]}\n' > "$WORK/in/u-sandbox-list.json"
for c in u-broken u-empty u-array u-two u-deny-string u-hooks-list u-hooks-event u-sandbox-list; do
  d="$WORK/r28/$c"; mkdir -p "$d"; cp "$WORK/in/$c.json" "$d/settings.json"; cp "$d/settings.json" "$WORK/r28-$c.orig"
  before=$(ls -lA --time-style=+%s "$d")
  call ki_settings_merge "$WEB_A" "$d/settings.json" "$LAYF" "$IH"
  refused "user settings $c" "r28/$c/settings\\.json"
  if cmp -s "$d/settings.json" "$WORK/r28-$c.orig"; then ok; else bad "user settings $c: left byte-identical"; fi
  eq "user settings $c: nothing added beside it" "$(ls -lA --time-style=+%s "$d")" "$before"
done
mkdir -p "$WORK/r28/dangling"; ln -s "$WORK/r28/dangling/gone.json" "$WORK/r28/dangling/settings.json"
call ki_settings_merge "$WEB_A" "$WORK/r28/dangling/settings.json" "$LAYF" "$IH"
refused "user settings that are a dangling link" 'dangling/settings\.json'
cp "$WORK/in/broken.json" "$WORK/in/layers-broken.json"
call ki_settings_merge "$WEB_A" "$USER" "$WORK/in/layers-broken.json" "$IH"
refused "a broken layers file" 'layers-broken\.json'
call ki_settings_merge "$WEB_A" "$USER" "$WORK/in/no-such-layers.json" "$IH"
refused "a missing layers file" 'no-such-layers\.json'
if cmp -s "$USER" "$WORK/user.orig"; then ok; else bad "the refusals leave the user's settings.json byte-identical"; fi

# --- [PROPERTY] R27 and R29: seeded user settings ---
# Each case is a TSV the generator below turns into a user's settings: P <dotted list> <entry>, E <true|false>, and
# G <event> <matcher or -> <commands, comma-separated>. Commands are users' own, ours (absolute or $HOME/ form),
# a sibling of INSTALL_HOME, or a mix.
PERM=("Bash(user-N *)" "Read(~/uN/**)" "Bash(agent-verify *)" "Read(~/.ssh/**)" "Bash(mockdeploy *)" "mock-old-cli")
LISTS=(permissions.allow permissions.deny permissions.ask sandbox.excludedCommands sandbox.network.allowedDomains sandbox.filesystem.allowWrite)
EVENTS=(PreToolUse PostToolUse Stop Notification SessionStart)
MATCH=(- - Bash "Edit|Write")
cmd() {  # cmd: one random hook command
  case $((RANDOM % 6)) in
    0|1) printf '/opt/u%d/h%d.sh' $((RANDOM % 4)) $((RANDOM % 3)) ;;
    2) printf '%s/old/h%d.sh' "$IH" $((RANDOM % 3)) ;;
    3) printf '%sh%d.sh --x' "$HF" $((RANDOM % 3)) ;;
    4) printf '%s-x/h%d.sh' "$IH" $((RANDOM % 2)) ;;
    5) printf '%s/core/hooks/kit-guard-bash.sh' "$IH" ;;
  esac
}
entry() {  # entry <list>: one random entry for that list
  case $1 in
    permissions.*) p=${PERM[RANDOM % ${#PERM[@]}]}; printf '%s' "${p//N/$((RANDOM % 5))}" ;;
    sandbox.excludedCommands) case $((RANDOM % 4)) in 0) printf 'mock-old-cli' ;; 1) printf 'mockcli' ;; *) printf 'ucli-%d' $((RANDOM % 5)) ;; esac ;;
    sandbox.network.*) case $((RANDOM % 3)) in 0) printf 'registry.mock.invalid' ;; *) printf 'u%d.mock.invalid' $((RANDOM % 5)) ;; esac ;;
    *) printf '~/uw%d' $((RANDOM % 5)) ;;
  esac
}
GENJQ='reduce (inputs | select(length > 0) | split("\t")) as $l ({};
  if $l[0] == "P" then ($l[1] | split(".")) as $p | setpath($p; (getpath($p) // []) + [$l[2]])
  elif $l[0] == "E" then .sandbox.enabled = ($l[1] == "true")
  elif $l[0] == "G" then .hooks[$l[1]] += [(if $l[2] == "-" then {} else {matcher: $l[2]} end)
                         + {hooks: ($l[3] | split(",") | map({type: "command", command: .}))}]
  else . end)'
CHECK='def pe($s): lists[] as $p | ($s | g($p))[] | {p: $p, e: .};
  def removed: .p == ["sandbox","excludedCommands"] and .e == "mock-old-cli";
  . as $r | $u[0] as $o | $l[0] as $n
  | all(pe($o); removed or (. as $x | any($r | g($x.p) | .[]; . == $x.e)))
  and all(pe($n); removed or (. as $x | any($r | g($x.p) | .[]; . == $x.e)))
  and all(pe($r); . as $x | any(($o | g($x.p)) + ($n | g($x.p)) | .[]; . == $x.e))
  and (any($r | g(["sandbox","excludedCommands"]) | .[]; . == "mock-old-cli") | not)
  and nodup
  and ($r.sandbox.enabled == (if $o.sandbox.enabled == false then false else true end))
  and sub(($r.hooks // {}) | keys; (($o.hooks // {}) | keys) + ($n.hooks | keys))
  and all((($o.hooks // {}) | keys[]), ($n.hooks | keys[]); . as $e
      | ($r.hooks[$e] // []) == ((($n.hooks[$e] // []) + (($o.hooks[$e] // []) | map(select(ours | not)))) | firsts))
  and all(($o.hooks // {}) | to_entries[]; .key as $e
      | all(.value[]; ours or (. as $x | any(($r.hooks[$e] // [])[]; . == $x))))'
if [[ $(jq -r 'type' "$LAYF" 2>/dev/null) == object && -n $(jq -r '.hooks.PreToolUse // empty' "$LAYF" 2>/dev/null) ]]; then
  RANDOM=$SEED
  N=60 pfail=0 drops=0 rms=0
  mkdir -p "$WORK/prop"
  for ((i = 0; i < N; i++)); do
    tsv=""
    for li in "${LISTS[@]}"; do
      for ((j = RANDOM % 5; j > 0; j--)); do tsv+="P"$'\t'"$li"$'\t'"$(entry "$li")"$'\n'; done
    done
    case $((RANDOM % 3)) in 0) tsv+="E"$'\t'"false"$'\n' ;; 1) tsv+="E"$'\t'"true"$'\n' ;; esac
    for ((j = RANDOM % 7; j > 0; j--)); do
      cs=$(cmd); (( RANDOM % 3 == 0 )) && cs+=",$(cmd)"
      tsv+="G"$'\t'"${EVENTS[RANDOM % ${#EVENTS[@]}]}"$'\t'"${MATCH[RANDOM % ${#MATCH[@]}]}"$'\t'"$cs"$'\n'
    done
    printf '%s' "$tsv" | jq -nR "$GENJQ" > "$WORK/prop/settings.json" || exit 2
    cp "$WORK/prop/settings.json" "$USRF"
    call ki_settings_merge "$WEB_A" "$WORK/prop/settings.json" "$LAYF" "$IH"
    if (( rc != 0 )); then pfail=$((pfail + 1)); out="case $i: exit $rc: $err"$'\n'"$(cat "$USRF")"; bad "R27 case $i: the merge succeeds"; continue; fi
    cp "$OUTF" "$WORK/prop/r1.json"; J=$out
    if jq -e --arg ih "$IH" --arg hf "$HF" --slurpfile l "$LAYF" --slurpfile u "$USRF" "$PRE $CHECK" >/dev/null 2>&1 <<<"$J"; then :
    else pfail=$((pfail + 1)); out="user: $(jq -c . "$USRF")"$'\n'"result: $(jq -c . <<<"$J")"; bad "R27 case $i: every user entry survives but the two allowed removals"; fi
    # Count what the seeds exercised, so a generator that stopped producing drops or removals shows.
    n=$(jq --arg ih "$IH" --arg hf "$HF" "$PRE"' [.hooks[]?[] | select(ours)] | length' "$USRF" 2>/dev/null) || n=0
    drops=$((drops + n))
    n=$(jq '[.sandbox.excludedCommands[]? | select(. == "mock-old-cli")] | length' "$USRF" 2>/dev/null) || n=0
    rms=$((rms + n))
    cp "$OUTF" "$WORK/prop/again.json"
    call ki_settings_merge "$WEB_A" "$WORK/prop/again.json" "$LAYF" "$IH"
    if cmp -s "$OUTF" "$WORK/prop/r1.json"; then :
    else pfail=$((pfail + 1)); out=$(diff "$WORK/prop/r1.json" "$OUTF" | head -n 20); bad "R29 case $i: merging the result again gives the same bytes"; fi
  done
  eq "R27/R29: all $N seeded cases hold" "$pfail" 0
  if (( drops > 0 && rms > 0 )); then ok; else out="ours groups $drops, removals $rms"; bad "the seeds exercise both allowed removals"; fi
else
  out=$(cat "$LAYF"); bad "R27 property: needs the web mock's layers (ki_settings_layers failed above)"
fi

finish
