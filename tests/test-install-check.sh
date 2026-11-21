#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~ or ~/ is an adapter value: the installer expands it
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-install T11 (R1, R2, R3, R4, R6, R7 wired in, R8's refusal, R10, R15's dry render and key rule, R17, R22-R24,
# R28 wired into the check phase): tools/kit-install.sh's header and flags, its check phase, and write steps 1-2
# (design.md, "The installer's sequence"). End to end: every run is the installer of a scratch kit built from a mock
# (tests/install-fixtures.sh), under a throwaway HOME, with stubs first on PATH (bwrap, id, uname, curl, uv, pipx,
# sudo, gitleaks, semgrep, node, make, claude), CLAUDECODE unset except where a case sets it, and no network. The real
# HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no git history.
#
# The contract (T12's write steps and its test build on it):
#   <kit>/core/tools/kit-install.sh, executable. The kit directory is the one holding core/ and kit/ (the script's own
#   ../..); it installs that kit and ignores $KIT_ADAPTER, for every step and every child it runs (R1).
#   --help: prints its header comment (the comment block that starts on line 2, as written or with "# " taken off,
#   with or without the lines that hold directives for the linter), which names --print-settings and --help, and
#   exits 0.
#   Anything else on the command line, an unknown flag or a word, exits 2 and writes nothing.
#   The check phase writes nothing (R2): no file or directory under $HOME or the kit directory is created, changed,
#   touched or removed, and nothing is left in $TMPDIR (the dry render's scratch directory is removed). Each refusal is
#   exit 1 and a message (stdout or stderr) that names the reason:
#     root (`id -u` prints 0)                          /root/ (any case)
#     CLAUDECODE set                                    /CLAUDECODE/
#     a REQUIRED_TOOLS item off PATH                    the tool's name
#     a FAIL adapter line from the kit's own health (its no-verify mode)
#                                                       /FAIL adapter/: the line passed through. A FAIL line of any
#                                                       other check (the kit's kit_health, say) doesn't refuse
#     KIT_NAME not ^[a-z0-9][a-z0-9._-]*$               /KIT_NAME/
#     an unsafe INSTALL_HOME (ki_safe_dir, R7)          /INSTALL_HOME|unsafe/
#     a link path in INSTALL_BIN holding a non-symlink (a core bin/* name or an INSTALL_LINKS name)
#                                                       the link's name. An existing symlink there is no refusal
#     a bad INSTALL_RULES item (ki_rules_check, R10)    the path's file name
#     two sources with one destination (R17)            the destination's name and both sources' paths
#     a core template that doesn't render (R15)         the template's path (from the core: agents/x.md, skills/x,
#                                                       rules/X.md). Only .md files are rendered; other files in a
#                                                       skill are copied, so a {{KEY}} in them is no refusal
#     a hooks file ki_hooks_json refuses (R22, R23)     its words: the file, the entry's id, hawthorne,
#                                                       PermissionRequest
#     a kit settings layer that's refused (R24)         its path (.../kit/settings.json)
#     a ~/.claude/settings.json that isn't a JSON object (R28)
#                                                       /settings\.json/, and the file is left as it was
#   Destinations (R15): core agents/<name>.md go to ~/.claude/agents/<value>.md and skills/<name>/ to
#   ~/.claude/skills/<value>/, where <value> is AGENT_<NAME> or SKILL_<NAME> (upper case, - as _) when that key exists
#   (its default counts) and <name> otherwise; INSTALL_CLAUDE_DIR's agents/*.md and skills/*/ keep their names.
#   --print-settings: after the whole check phase, prints the merged settings on stdout, one JSON object equal (as JSON)
#   to ki_settings_merge over ki_settings_layers for the kit (tests/install-fixtures.sh's if_settings), exits 0 and
#   writes nothing (R3).
#   An install, write step 1 (R6): INSTALL_HOME (a real directory, not a link) holds every file of the kit directory,
#   same bytes, same executable bit; an earlier install there is replaced (a file left in it is gone). The copy is
#   staged in a sibling and swapped in: when it fails (an unreadable file in the kit) the exit is an error (1-125),
#   the earlier install is exactly as it was, and no staging directory is left next to it, nor in $TMPDIR.
#   Write step 2: ~/.config/<KIT_NAME>/deny-commands and allow-commands, each made only when missing, holding a
#   one-line header (one line, starting with #). An existing one is never rewritten (bytes and mtime kept).
#   It never runs sudo, curl or wget. Until T12 an install ends after step 2 and exits 0; T12 adds steps 3-9, and every
#   assertion here still holds then.
#
# The cases:
#   - --help: the header, exit 0; --bogus, a stray word, and --print-settings with --bogus: exit 2, nothing written;
#   - refusals that write nothing (a listing of HOME and the kit before and after, and TMPDIR empty): root (an id
#     stub), CLAUDECODE set, a REQUIRED_TOOLS item off PATH, an adapter line health calls FAIL adapter, a KIT_NAME of
#     .., Bad Name and Up, six unsafe INSTALL_HOMEs (~, ~/solo, ~/.claude, outside HOME, a non-empty non-install,
#     INSTALL_BIN itself), a regular file at a core and at a kit link path, three bad INSTALL_RULES (missing, outside
#     the kit, a core rules file's name), four destination collisions, three templates that won't render (an agent, a
#     skill, a rules file), three broken hooks files (the core's not JSON, a Hawthorne script, a PermissionRequest
#     event), two bad kit settings layers (sandbox.enabled false, a hooks key), a settings.json that isn't JSON. The
#     library's other refusals are T3's, T5's, T6's and T8's own tests; these prove the wiring;
#   - not refusals: a kit_health FAIL line with a symlink at a link path; kit agents and skills at the names the web
#     mock's keys moved the core's away from (planner.md, status/) with a {{KEY}} in a skill's non-.md file;
#   - $KIT_ADAPTER pointing at another kit (one health would fail) is ignored, by --print-settings and by an install;
#   - --print-settings on both mocks, with and without a settings.json, equals the library's merge, writes nothing;
#   - a fresh install on both mocks; a second one replaces INSTALL_HOME and keeps an edited policy file;
#   - a copy that fails halfway: the earlier install whole, no staging directory, both on a reinstall and a fresh one.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

if [[ -n "${IF_INSTALLER:-}" ]]; then [[ -f "$IF_INSTALLER" ]] && ok || { out="IF_INSTALLER=$IF_INSTALLER"; bad "IF_INSTALLER is a file"; }
elif [[ -x "$CORE/tools/kit-install.sh" ]]; then ok
else out="$CORE/tools/kit-install.sh"; bad "tools/kit-install.sh exists and is executable"; fi

KD=""
mk() {  # mk <name> <mock> [<adapter line>...]: a fresh HOME and a fresh scratch kit, both called <name>; sets KD
  local n=$1; shift
  if_home "$n"
  KD="$WORK/kits/$n"
  rm -rf "$KD"
  if_kit "$KD" "$@" || { out=""; bad "$n: the scratch kit is built"; }
}
# a fresh HOME only, on an existing kit
home() { if_home "$1"; }

same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
tmp_empty() { local left; left=$(if_tmp_left); if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: nothing left in TMPDIR"; fi; }
errexit() { if (( rc >= 1 && rc <= 125 )); then ok; else bad "$1 (exit $rc, wanted an error exit, 1-125)"; fi; }

# refuses <label> <rc> <regex or ""> [<VAR=value>...] -- <kit dir> [<arg>...]: the exit, the reason named, and
# nothing written in HOME or the kit, nothing left in TMPDIR.
refuses() {
  local label=$1 want=$2 re=$3 before after d
  shift 3
  local -a envs=()
  while (( $# )) && [[ "$1" != -- ]]; do envs+=("$1"); shift; done
  shift
  d=$1
  before=$(if_snap "$HOME" "$d")
  if_install_with ${envs[@]+"${envs[@]}"} -- "$@"
  code "$label: exit $want" "$want"
  [[ -z "$re" ]] || has "$label: names the reason" "$re"
  after=$(if_snap "$HOME" "$d")
  same "$label: writes nothing in HOME or the kit" "$before" "$after"
  tmp_empty "$label"
}
# passes <label> [<VAR=value>...] -- <kit dir>: --print-settings gets through the whole check phase (exit 0)
passes() {
  local label=$1 before after d
  shift
  local -a envs=()
  while (( $# )) && [[ "$1" != -- ]]; do envs+=("$1"); shift; done
  shift
  d=$1
  before=$(if_snap "$HOME" "$d")
  if_install_with ${envs[@]+"${envs[@]}"} -- "$d" --print-settings
  code "$label: --print-settings exits 0" 0
  after=$(if_snap "$HOME" "$d")
  same "$label: writes nothing" "$before" "$after"
}

# ---- R4: --help and the flags --------------------------------------------------------------------------------------
mk base web
BASE=$KD
INST="$BASE/core/tools/kit-install.sh"
hdr="" hdrs=""
if [[ -f "$INST" ]]; then
  hdr=$(awk 'NR == 1 {next} /^#/ {print; next} {exit}' "$INST")
  hdrs=$(grep -v '^# shellcheck ' <<<"$hdr")
fi
before=$(if_snap "$HOME" "$BASE")
if_install "$BASE" --help
code "--help exits 0" 0
helped=0
for h in "$hdr" "$hdrs"; do
  [[ -n "$h" && ( "$IF_OUT" == "$h" || "$IF_OUT" == "$(sed -E 's/^# ?//' <<<"$h")" ) ]] && helped=1
done
if (( helped )); then ok
else out="stdout:"$'\n'"$IF_OUT"$'\n'"header:"$'\n'"$hdr"; bad "--help prints the header comment"; fi
out=$IF_OUT
has "--help names --print-settings" '--print-settings'
has "--help names --help" '--help'
same "--help writes nothing" "$before" "$(if_snap "$HOME" "$BASE")"
refuses "an unknown flag" 2 "" -- "$BASE" --bogus
refuses "a stray word" 2 "" -- "$BASE" install-please
refuses "--print-settings with an unknown flag" 2 "" -- "$BASE" --print-settings --bogus

# ---- R2: the refusals before anything ------------------------------------------------------------------------------
home root
refuses "root (id -u is 0)" 1 '[Rr][Oo][Oo][Tt]' IF_UID=0 -- "$BASE"
home claudecode
refuses "CLAUDECODE set" 1 'CLAUDECODE' CLAUDECODE=1 -- "$BASE"
refuses "CLAUDECODE set, with --print-settings" 1 'CLAUDECODE' CLAUDECODE=1 -- "$BASE" --print-settings
mk required web 'REQUIRED_TOOLS=mock-absent-tool'
refuses "a REQUIRED_TOOLS item off PATH" 1 'mock-absent-tool' -- "$KD"
mk failadapter web 'this line is not a key'
refuses "a FAIL adapter line" 1 'FAIL adapter' -- "$KD"
home healthfail
mkdir -p "$HOME/.local/bin"; ln -s /bin/true "$HOME/.local/bin/kit-status"
passes "a FAIL line from kit_health only, and a symlink at a link path" MOCK_HEALTH_FAIL=synthetic-trouble -- "$BASE"
mk name-dots web 'KIT_NAME=..'
refuses "KIT_NAME .." 1 'KIT_NAME' -- "$KD"
mk name-space web 'KIT_NAME="Bad Name"'
refuses "KIT_NAME Bad Name" 1 'KIT_NAME' -- "$KD"
mk name-upper web 'KIT_NAME=Up'
refuses "KIT_NAME Up" 1 'KIT_NAME' -- "$KD"

# ---- R7: INSTALL_HOME (the property is T3's; this is the wiring) ----------------------------------------------------
n=0
for ih in '~' '~/solo' '~/.claude' "$WORK/elsewhere/kit" '~/.local/share/occupied' '~/apps/bin'; do
  n=$((n + 1))
  mk "unsafe-$n" web "INSTALL_HOME=$ih" 'INSTALL_BIN=~/apps/bin'
  if_put "$HOME/.local/share/occupied/notes.txt" 'not an install'
  mkdir -p "$WORK/elsewhere"
  refuses "unsafe INSTALL_HOME $ih" 1 'INSTALL_HOME|unsafe' -- "$KD"
done

# ---- R8: a link path that isn't a symlink --------------------------------------------------------------------------
home link-kit
if_put "$HOME/.local/bin/mw-guard" 'a file of the user'"'"'s'
refuses "an INSTALL_LINKS path holding a regular file" 1 'mw-guard' -- "$BASE"
home link-core
if_put "$HOME/.local/bin/kit-info" 'a file of the user'"'"'s'
refuses "a core bin link path holding a regular file" 1 'kit-info' -- "$BASE"

# ---- R10: INSTALL_RULES ---------------------------------------------------------------------------------------------
mk rules-missing web 'INSTALL_RULES=@KIT@/kit/missing-rules.md'
refuses "INSTALL_RULES missing" 1 'missing-rules\.md' -- "$KD"
if_put "$WORK/outside-rules.md" '# rules outside the kit'
mk rules-outside web "INSTALL_RULES=$WORK/outside-rules.md"
refuses "INSTALL_RULES outside the kit" 1 'outside-rules\.md' -- "$KD"
mk rules-core-name web 'INSTALL_RULES=@KIT@/kit/CORE-RULES.md'
if_put "$KD/kit/CORE-RULES.md" '# a kit file with a core rules name'
refuses "INSTALL_RULES over a core rules file" 1 'CORE-RULES\.md' -- "$KD"

# ---- R15 and R17: the dry render's destinations ---------------------------------------------------------------------
mk collide-agent web
if_put "$KD/kit/claude/agents/mw-planner.md" '# a kit agent named like a rendered one'
refuses "a kit agent at AGENT_PLANNER's destination" 1 'mw-planner' -- "$KD"
has "the agent collision names the core template" 'agents/planner\.md'
has "the agent collision names the kit's file" 'claude/agents/mw-planner\.md'
mk collide-skill web
if_put "$KD/kit/claude/skills/mw-status/SKILL.md" '# a kit skill named like a rendered one'
refuses "a kit skill at SKILL_STATUS's destination" 1 'mw-status' -- "$KD"
has "the skill collision names the core skill" 'skills/status'
has "the skill collision names the kit's skill" 'claude/skills/mw-status'
mk collide-nokey web
if_put "$KD/kit/claude/skills/decide/SKILL.md" '# a kit skill named like a core skill with no key'
refuses "a kit skill named like a core skill with no key (it keeps its name)" 1 'decide' -- "$KD"
has "the no-key collision names the kit's skill" 'claude/skills/decide'
mk collide-core web 'SKILL_SPEC=mw-ship'
refuses "two core skills given one name" 1 'mw-ship' -- "$KD"
has "the core collision names skills/spec" 'skills/spec'
has "the core collision names skills/ship" 'skills/ship'
mk moved-away web
if_put "$KD/kit/claude/agents/planner.md" '# free: AGENT_PLANNER moved the core planner to mw-planner'
if_put "$KD/kit/claude/skills/status/SKILL.md" '# free: SKILL_STATUS moved the core status skill to mw-status'
if_put "$KD/core/skills/ship/notes.txt" 'copied as it is: {{NOPE_UNKNOWN_KEY}}'
passes "kit files at names the keys moved the core's away from, and a {{KEY}} in a skill's non-.md file" -- "$KD"

# ---- R15: a template that doesn't render ----------------------------------------------------------------------------
mk render-agent web
printf '%s\n' '{{NOPE_UNKNOWN_KEY}}' >> "$KD/core/agents/planner.md"
refuses "an agent template with an unknown key" 1 'agents/planner\.md' -- "$KD"
mk render-skill web
printf '%s\n' '{{NOPE_UNKNOWN_KEY}}' >> "$KD/core/skills/ship/SKILL.md"
refuses "a skill template with an unknown key" 1 'skills/ship' -- "$KD"
mk render-rules web
printf '%s\n' '{{NOPE_UNKNOWN_KEY}}' >> "$KD/core/rules/WORKFLOW-RULES.md"
refuses "a rules file with an unknown key" 1 'WORKFLOW-RULES\.md' -- "$KD"

# ---- R22, R23: the hooks files --------------------------------------------------------------------------------------
mk hooks-core web
printf '{ broken\n' > "$KD/core/hooks/kit-hooks.json"
refuses "a core kit-hooks.json that isn't JSON" 1 'kit-hooks\.json' -- "$KD"
kit_hooks() {  # kit_hooks <entry JSON>: the scratch kit's INSTALL_HOOKS file, one entry
  printf '{"schema": 1, "hooks": [%s]}\n' "$1" > "$KD/kit/hooks.json"
}
mk hooks-hawthorne web
if_put "$KD/kit/hooks/hawthorne-mock.sh" '#!/usr/bin/env bash' 'exit 0'
chmod 755 "$KD/kit/hooks/hawthorne-mock.sh"
kit_hooks '{"id": "mw-sneaky", "event": "PreToolUse", "matcher": "Bash", "script": "kit/hooks/hawthorne-mock.sh", "timeout": null, "needs": []}'
refuses "a kit hook naming a Hawthorne script" 1 '[Hh]awthorne' -- "$KD"
mk hooks-permission web
kit_hooks '{"id": "mw-hook", "event": "PermissionRequest", "matcher": null, "script": "kit/hooks/mw-hook.sh", "timeout": null, "needs": []}'
refuses "a kit PermissionRequest hook" 1 'PermissionRequest' -- "$KD"

# ---- R24: the kit's settings layer (the other refusals are T6's) ----------------------------------------------------
n=0
for layer in '{"sandbox": {"enabled": false}}' '{"hooks": {}}'; do
  n=$((n + 1))
  mk "layer-$n" web
  printf '%s\n' "$layer" > "$KD/kit/settings.json"
  refuses "a bad kit settings layer: $layer" 1 'kit/settings\.json' -- "$KD"
done

# ---- R28: a broken ~/.claude/settings.json --------------------------------------------------------------------------
user='{"permissions": '
home user-broken
if_put "$HOME/.claude/settings.json" "$user"
touch -d @1700000000 "$HOME/.claude/settings.json"
refuses "a settings.json that isn't valid JSON" 1 'settings\.json' -- "$BASE"
eq "the broken settings.json kept" "$(cat "$HOME/.claude/settings.json")" "$user"

# ---- R3: --print-settings -------------------------------------------------------------------------------------------
norm() { jq -S . <<<"$1" 2>/dev/null; }
home print-web
OLDIH="$HOME/.local/share/mock-web-kit"
if_put "$HOME/.claude/settings.json" "$(jq -n --arg old "$OLDIH/core/hooks/old-guard.sh" '{
  permissions: {allow: ["Bash(user-tool *)"]},
  hooks: {PreToolUse: [{matcher: "Bash", hooks: [{type: "command", command: "/opt/user-hook.sh"}]},
                       {matcher: "Bash", hooks: [{type: "command", command: $old}]}]},
  model: "user-choice"}')"
want=$(if_settings "$BASE") || { out=$want; bad "setup: the library merges the web mock's settings"; }
before=$(if_snap "$HOME" "$BASE")
if_install "$BASE" --print-settings
code "--print-settings (web, a settings.json): exit 0" 0
if jq -e 'type == "object"' >/dev/null 2>&1 <<<"$IF_OUT"; then ok; else out=$IF_OUT; bad "--print-settings (web): stdout is one JSON object"; fi
eq "--print-settings (web) equals ki_settings_merge's" "$(norm "$IF_OUT")" "$(norm "$want")"
out=$IF_OUT
has "--print-settings (web) keeps the user's rule" 'Bash\(user-tool \*\)'
has "--print-settings (web) has the kit's layer" 'Bash\(mock-verify \*\)'
hasnt "--print-settings (web) drops the old group under INSTALL_HOME" 'old-guard\.sh'
same "--print-settings (web) writes nothing" "$before" "$(if_snap "$HOME" "$BASE")"
tmp_empty "--print-settings (web)"
mk print-ws workspace
want=$(if_settings "$KD") || { out=$want; bad "setup: the library merges the workspace mock's settings"; }
before=$(if_snap "$HOME" "$KD")
if_install "$KD" --print-settings
code "--print-settings (workspace, no settings.json): exit 0" 0
eq "--print-settings (workspace) equals ki_settings_merge's" "$(norm "$IF_OUT")" "$(norm "$want")"
out=$IF_OUT
has "--print-settings (workspace) is the workspace kit's" 'Edit\(~/\.config/mock-workspace-kit/\*\*\)'
same "--print-settings (workspace) writes nothing" "$before" "$(if_snap "$HOME" "$KD")"
tmp_empty "--print-settings (workspace)"

# ---- R1: $KIT_ADAPTER is ignored ------------------------------------------------------------------------------------
OTHER="$WORK/kits/other"
if_kit "$OTHER" workspace 'this line is not a key' || { out=""; bad "setup: the other kit"; }
home adapter-print
want=$(if_settings "$BASE")
before=$(if_snap "$HOME" "$BASE")
if_install_with KIT_ADAPTER="$OTHER/kit/adapter.conf" -- "$BASE" --print-settings
code "KIT_ADAPTER elsewhere: --print-settings exits 0" 0
eq "KIT_ADAPTER elsewhere: the settings are this kit's" "$(norm "$IF_OUT")" "$(norm "$want")"
out=$IF_OUT
has "KIT_ADAPTER elsewhere: this kit's config dir" 'Edit\(~/\.config/mock-web-kit/\*\*\)'
hasnt "KIT_ADAPTER elsewhere: nothing of the other kit" 'mock-workspace'
same "KIT_ADAPTER elsewhere: --print-settings writes nothing" "$before" "$(if_snap "$HOME" "$BASE")"
# (The web mock's fresh install below runs with KIT_ADAPTER pointing at the other kit too.)

# ---- R6 and write step 2: a fresh install, then a second -------------------------------------------------------------
subset() {  # subset <label> <kit dir> <install dir>: every file of the kit, same bytes and exec bit, in the install
  local missing
  missing=$(comm -23 <(if_files "$2") <(if_files "$3"))
  if [[ -n "$(if_files "$2")" && -z "$missing" ]]; then ok; else out=$(head -n 20 <<<"$missing"); bad "$1: a copy of the kit directory"; fi
}
policy() {  # policy <label> <file>: one line, a header starting with #
  if [[ -f "$2" && $(wc -l < "$2") == 1 && $(head -c 1 "$2") == '#' ]]; then ok
  else out=$(cat "$2" 2>&1); bad "$1: $2 holds a one-line header"; fi
}
siblings() {  # siblings <label> <dir> <want, one a line>: the entries of <dir>
  eq "$1: no staging directory next to it" "$(find "$2" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | LC_ALL=C sort)" "$3"
}
for mock in web workspace; do
  mk "fresh-$mock" "$mock"
  if [[ $mock == web ]]; then name="mock-web-kit" ihn="mock-web-kit"; else name="mock-workspace-kit" ihn="mock-workspace-home"; fi
  IH="$HOME/.local/share/$ihn" CFG="$HOME/.config/$name"
  if_put "$HOME/.local/share/other-app/keep.txt" 'not the kit'
  other=$(if_snap "$HOME/.local/share/other-app")
  if [[ $mock == web ]]; then
    if_install_with KIT_ADAPTER="$OTHER/kit/adapter.conf" -- "$KD"
    code "fresh install (web, KIT_ADAPTER elsewhere): exit 0" 0
    [[ ! -e "$HOME/.local/share/mock-workspace-home" && ! -e "$HOME/.config/mock-workspace-kit" ]] && ok ||
      bad "fresh install (web, KIT_ADAPTER elsewhere): nothing of the other kit's installed"
  else
    if_install "$KD"
    code "fresh install ($mock): exit 0" 0
  fi
  [[ -d "$IH" && ! -L "$IH" ]] && ok || bad "fresh install ($mock): INSTALL_HOME is a directory"
  subset "fresh install ($mock)" "$KD" "$IH"
  policy "fresh install ($mock)" "$CFG/deny-commands"
  policy "fresh install ($mock)" "$CFG/allow-commands"
  siblings "fresh install ($mock)" "$HOME/.local/share" "$ihn"$'\n'"other-app"
  same "fresh install ($mock): a sibling directory untouched" "$other" "$(if_snap "$HOME/.local/share/other-app")"
  tmp_empty "fresh install ($mock)"
  calls=$(grep -E '^(sudo|curl|wget) ' "$IF_LOG" 2>/dev/null)
  out=$calls; [[ -z "$calls" ]] && ok || bad "fresh install ($mock): never runs sudo, curl or wget"
  # The second run: the edited policy file kept as it is, the missing one made again, the earlier install replaced.
  printf '%s\n' 'mock-user-pattern one' >> "$CFG/deny-commands"
  touch -d @1700000000 "$CFG/deny-commands"
  deny=$(cat "$CFG/deny-commands")
  rm -f "$CFG/allow-commands"
  printf 'left by hand\n' > "$IH/stale-from-earlier"
  if_install "$KD"
  code "second install ($mock): exit 0" 0
  eq "second install ($mock): the edited deny-commands kept" "$(cat "$CFG/deny-commands")" "$deny"
  eq "second install ($mock): the edited deny-commands not rewritten" "$(stat -c %Y "$CFG/deny-commands")" 1700000000
  policy "second install ($mock): the missing one made again" "$CFG/allow-commands"
  [[ ! -e "$IH/stale-from-earlier" ]] && ok || bad "second install ($mock): the earlier install replaced"
  subset "second install ($mock)" "$KD" "$IH"
  siblings "second install ($mock)" "$HOME/.local/share" "$ihn"$'\n'"other-app"
  tmp_empty "second install ($mock)"
done

# ---- R6: a copy that fails halfway, over the workspace mock's install the loop left ----------------------------------
printf 'from the earlier install\n' > "$IH/marker-of-earlier"
inst=$(if_files "$IH")
printf 'unreadable\n' > "$KD/kit/zz-unreadable.txt"
chmod 000 "$KD/kit/zz-unreadable.txt"
if [[ -r "$KD/kit/zz-unreadable.txt" ]]; then out="running as root?"; bad "copy failure setup: the file is unreadable"; fi
if_install "$KD"
errexit "a copy that fails: an error exit"
same "a copy that fails: the earlier install whole" "$inst" "$(if_files "$IH")"
siblings "a copy that fails" "$HOME/.local/share" "mock-workspace-home"$'\n'"other-app"
tmp_empty "a copy that fails"
home copyfail-fresh
IH="$HOME/.local/share/mock-workspace-home"
if_install "$KD"
errexit "a fresh copy that fails: an error exit"
[[ ! -e "$IH" ]] && ok || bad "a fresh copy that fails: no INSTALL_HOME"
siblings "a fresh copy that fails" "$HOME/.local/share" ""
tmp_empty "a fresh copy that fails"
chmod 644 "$KD/kit/zz-unreadable.txt"

finish
