#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is what the block and the summary hold
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-install T12 (R5, R8, R9, R11, R12, R15, R16, R18-R20 wired in, R26's backup, R29 [PROPERTY], R36): the installer's
# write steps 3-9 (design.md, "The installer's sequence"): the links, the rules rendered with the installed core's
# kit-info, the agents and skills placed and pruned through the manifest, the settings backed up and written through a
# temp file, the two blocks, the summary, then the installed copy's `kit-info tools` as a report. End to end: every run
# is the installer of a scratch kit built from a mock (tests/install-fixtures.sh), under a throwaway HOME, with stubs
# first on PATH and no network. The real HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no git
# history. tests/test-install-check.sh (T11) still holds for the check phase and write steps 1-2.
#
# The contract (IH is INSTALL_HOME, IB is INSTALL_BIN, CFG is ~/.config/<KIT_NAME>/):
#   Exit 0 after a full install, whatever the tools report says (R36). The output below is on stdout.
#   Step 3, links (R8): IB holds a symlink for every file in the installed core's bin/ (named as the file) and for each
#     INSTALL_LINKS item (name|path in the kit), each resolving to IH/core/bin/<name> or IH/<path>; nothing else is
#     added to IB. A symlink there that pointed outside IH is replaced, and the summary's Warnings name it. IB not on
#     PATH: a Warnings item naming IB and the word PATH; with IB on PATH, no Warnings item says PATH.
#   Step 4, rules (R9): IH/rules/<name>.md for every core rules/*.md, byte for byte what the installed core's
#     `kit-info render` gives for IH/core/rules/<name>.md (so a value holding @KIT@ is IH's physical path, never the
#     source kit's).
#   Step 5, agents and skills (R15, R16, R18-R20): ~/.claude/agents/ and ~/.claude/skills/ hold exactly the core's
#     agents at their R15 names, every file of each core skill at its R15 name (.md files rendered with kit-info render,
#     by the installed or the source core; other files byte for byte), and INSTALL_CLAUDE_DIR's agents/*.md and
#     skills/*/ byte for byte. CFG/installed.sha256 is "<sha256> <path>" for each of those files, sorted by path, and
#     nothing else. A placed file edited since is kept as it is, its manifest line kept, and listed under Kept. A file no
#     longer installed (its AGENT_/SKILL_ key renamed) is deleted when unedited, its skill directory too once empty, its
#     line dropped, and it is listed under Pruned; edited, it is kept, its line kept, and listed under Kept, on every
#     install until the user removes it.
#   Step 6, settings (R26): with an existing ~/.claude/settings.json, a backup next to it first: a new file
#     ~/.claude/settings.json.<suffix>, the suffix holding a timestamp (six or more digits in a row), the old bytes, and
#     an earlier run's backup is never overwritten. Then the new settings.json, equal as JSON to ki_settings_merge over
#     the user's old file (tests/install-fixtures.sh's if_settings), written to a new file renamed over it: the old
#     file's inode is never written to (a hard link to it keeps the old bytes). No backup when there was no file. Nothing
#     else is left in ~/.claude.
#   Step 7, blocks (R11, R12): ~/.claude/CLAUDE.md is the user's text, trailing blank lines trimmed to one, then
#     "<!-- <KIT_NAME>:begin -->", one "@<~ path>" line for each of IH/rules/WORKFLOW-RULES.md, each INSTALL_RULES file
#     (at IH/<its path in the kit>), IH/rules/CORE-RULES.md, then "<!-- <KIT_NAME>:end -->". INSTALL_CODEX_RULES gets
#     the same around those files' contents, one blank line between files. Set empty, no Codex file is written at all.
#   Step 8, the summary (R5): these five heading lines, at the start of a line, once each, in this order:
#       Installed...   Kept...   Pruned...   Skipped hooks...   Warnings...
#     A section's items are the lines right after its heading that start with a space or a tab; any other line ends it.
#     Installed names IH, ~/.claude/settings.json and CLAUDE.md (and the Codex file when it's written), and the new
#     agents; Kept and Pruned name the files above; Skipped hooks names each kit-hooks.json id whose needs aren't set,
#     with the key; Warnings holds every warning.
#   Step 9 (R36): then the installed copy's `kit-info tools` (its kit dir is IH): its rows after the summary, and its
#     last line, "All required tools work." or "Needs attention: <names>", is stdout's last non-empty line.
#   R29 [PROPERTY]: a second run with nothing changed leaves every file and link under HOME byte-identical (if_files),
#     the settings backups aside: on both mocks, from a fresh HOME and from one holding user files, kept edits and
#     pruned-but-edited files.
#
# The cases (six installer runs):
#   - web, run 1: a HOME with a user settings.json (a hard link to it), CLAUDE.md and Codex file (random text, random
#     trailing blank lines: T12_SEED), two links in IB pointing outside IH; a core skill with a non-.md file and a rules
#     line naming an @KIT@ value; a kit probe that prints its kit dir. Every step above, IB off PATH;
#   - web, run 2: nothing changed, IB on PATH: R29, a second backup, no warnings;
#   - web, run 3: AGENT_VERIFIER and SKILL_SPEC renamed (pruned), SKILL_SHIP renamed with its old file edited (kept),
#     a placed agent edited (kept, R18);
#   - web, run 4: nothing changed: R29 again, and both kept files listed again;
#   - workspace, run 1: no user files; no Codex file; three hooks skipped; a required tool missing, so the tools report
#     ends Needs attention, and the exit is still 0;
#   - workspace, run 2: R29, and the first backup.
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

SEED=${T12_SEED:-$RANDOM}
RANDOM=$SEED

# ---- helpers ---------------------------------------------------------------------------------------------------------
KD="" IH="" IHP="" IB="" NAME="" MAN=""
mk() {  # mk <name> <mock> [<adapter line>...]: a fresh HOME and scratch kit, both called <name>; sets KD and the paths
  local n=$1 mock=$2
  shift 2
  if_home "$n"
  KD="$WORK/kits/$n"
  rm -rf "$KD"
  if_kit "$KD" "$mock" "$@" || { out=""; bad "$n: the scratch kit is built"; }
  if [[ $mock == web ]]; then NAME=mock-web-kit IH="$HOME/.local/share/mock-web-kit"
  else NAME=mock-workspace-kit IH="$HOME/.local/share/mock-workspace-home"; fi
  IB="$HOME/.local/bin" MAN="$HOME/.config/$NAME/installed.sha256"
}
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
# sec <heading>: the items of the summary section whose heading line starts with <heading>, leading blanks taken off
sec() {
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
sec_has() {  # sec_has <label> <heading> <regex>
  out=$(sec "$2")
  if grep -qE -- "$3" <<<"$out"; then ok; else out="$2 section:"$'\n'"$out"; bad "$1 (wanted /$3/ under $2)"; fi
}
sec_hasnt() {  # sec_hasnt <label> <heading> <regex>
  out=$(sec "$2")
  if grep -qE -- "$3" <<<"$out"; then out="$2 section:"$'\n'"$out"; bad "$1 (must not match /$3/ under $2)"; else ok; fi
}
# summary <label> <verdict regex>: the five headings once each and in order, the tools rows after them, the verdict last
summary() {
  local heads last rowline warnline
  heads=$(grep -E '^(Installed|Kept|Pruned|Skipped hooks|Warnings)' <<<"$IF_OUT" | sed -E 's/^(Installed|Kept|Pruned|Skipped hooks|Warnings).*/\1/')
  eq "$1: the summary's five sections, in order" "$heads" $'Installed\nKept\nPruned\nSkipped hooks\nWarnings'
  warnline=$(grep -nE '^Warnings' <<<"$IF_OUT" | head -n1 | cut -d: -f1)
  rowline=$(grep -nE '^[[:space:]]+git[[:space:]]+ok\b' <<<"$IF_OUT" | tail -n1 | cut -d: -f1)
  if [[ -n $warnline && -n $rowline ]] && (( rowline > warnline )); then ok
  else out=$IF_OUT; bad "$1: the tools report's rows come after the summary"; fi
  last=$(grep -v '^[[:space:]]*$' <<<"$IF_OUT" | tail -n1)
  out=$last; has "$1: the tools report's verdict is the last line" "$2"
}
# backups: the settings backups in ~/.claude, one a line, sorted
backups() { find "$HOME/.claude" -maxdepth 1 -name 'settings.json.*' -printf '%f\n' 2>/dev/null | LC_ALL=C sort; }
# state: every file and link under HOME, the settings backups aside (R29)
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
# claude_entries: what ~/.claude holds besides the backups
claude_entries() { find "$HOME/.claude" -mindepth 1 -maxdepth 1 ! -name 'settings.json.*' -printf '%f\n' | LC_ALL=C sort | paste -sd' '; }
# names <kit dir>: R15's key rule over the kit's own adapter: "agents/<n>.md <dest>" and "skills/<n> <dest>" lines
names() {
  # shellcheck disable=SC2016  # a child bash body
  env -u CORE_HOME KIT_ADAPTER="$1/kit/adapter.conf" bash -c '
    CORE_HOME="$1/core"; . "$1/core/lib/adapter.sh"; ka_load
    dest() { local k=$1_${2^^} v=$2; k=${k//-/_}; if [[ -n ${KA_KIND[$k]:-} ]]; then ka_val v "$k"; fi; printf "%s\n" "$v"; }
    for f in "$1"/core/agents/*.md; do n=${f##*/}; n=${n%.md}; printf "agents/%s.md %s\n" "$n" "$(dest AGENT "$n")"; done
    for d in "$1"/core/skills/*/; do d=${d%/}; printf "skills/%s %s\n" "${d##*/}" "$(dest SKILL "${d##*/}")"; done' _ "$1"
}
ki_in() { env -u CORE_HOME -u KIT_ADAPTER "$IH/core/bin/kit-info" "$@" </dev/null 2>/dev/null; }   # the installed copy's
ki_src() { env -u CORE_HOME -u KIT_ADAPTER "$KD/core/bin/kit-info" "$@" </dev/null 2>/dev/null; }  # the source kit's
# rendered <label> <placed file> <template, relative to the core>: the placed file is the template rendered (R15)
rendered() {
  local a b
  [[ -f $2 ]] || { out="missing: $2"; bad "$1: $3 placed at ${2#"$HOME"/}"; return; }
  a=$(ki_in render "$IH/core/$3"); b=$(ki_src render "$KD/core/$3")
  if [[ $(cat "$2") == "$a" || $(cat "$2") == "$b" ]]; then ok; else out=$(diff <(printf '%s\n' "$a") "$2" | head -n 20); bad "$1: $3 rendered"; fi
}

# placed_checks <label> <mock>: step 5 on a fresh install
placed_checks() {
  local label=$1 mock=$2 src dst f rel want got n
  local -a wantl=()
  while read -r src dst; do
    if [[ $src == agents/* ]]; then
      wantl+=("agents/$dst.md")
      rendered "$label" "$HOME/.claude/agents/$dst.md" "$src"
    else
      while IFS= read -r -d '' f; do
        rel=${f#"$KD/core/$src/"}
        wantl+=("skills/$dst/$rel")
        if [[ $f == *.md ]]; then rendered "$label" "$HOME/.claude/skills/$dst/$rel" "$src/$rel"
        else cmp -s "$f" "$HOME/.claude/skills/$dst/$rel" && ok || { out="$f"; bad "$label: $src/$rel copied byte for byte"; }; fi
      done < <(find "$KD/core/$src" -type f -print0)
    fi
  done < <(names "$KD")
  if [[ $mock == web ]]; then
    for f in agents/mw-extra.md skills/mw-extra/SKILL.md; do
      wantl+=("$f")
      cmp -s "$KD/kit/claude/$f" "$HOME/.claude/$f" && ok || { out=$f; bad "$label: INSTALL_CLAUDE_DIR's $f placed as it is (R16)"; }
    done
  fi
  want=$(printf '%s\n' "${wantl[@]}" | LC_ALL=C sort)
  got=$( { find "$HOME/.claude/agents" -type f -printf 'agents/%P\n'; find "$HOME/.claude/skills" -type f -printf 'skills/%P\n'; } 2>/dev/null | LC_ALL=C sort)
  same "$label: exactly the agents and skills R15 and R16 name" "$want" "$got"
  # The manifest: each placed file and its hash, sorted by path, nothing else (R19).
  want=$( { find "$HOME/.claude/agents" "$HOME/.claude/skills" -type f -print0 2>/dev/null | xargs -0 sha256sum --; } |
    sed 's/  / /' | LC_ALL=C sort -t ' ' -k 2)
  got=$(cat "$MAN" 2>/dev/null)
  same "$label: the manifest is every placed file and its hash, sorted by path" "$want" "$got"
  n=$(grep -cvE '^[0-9a-f]{64} /' "$MAN" 2>/dev/null)
  eq "$label: every manifest line is <sha256> <path>" "${n:-0}" 0
}

# rules_checks <label>: step 4
rules_checks() {
  local f
  for f in "$IH"/core/rules/*.md; do
    if [[ -f "$IH/rules/${f##*/}" && $(cat "$IH/rules/${f##*/}") == "$(ki_in render "$f")" ]]; then ok
    else out=$(diff <(ki_in render "$f") "$IH/rules/${f##*/}" 2>&1 | head -n 20); bad "$1: rules/${f##*/} rendered by the installed core"; fi
  done
}

# links_checks <label> <names...>: step 3, IB holds exactly these links, each into IH
links_checks() {
  local label=$1 n t want got
  shift
  for n in "$@"; do
    if [[ $n == mw-guard ]]; then t="$IHP/kit/guard.sh"; else t="$IHP/core/bin/$n"; fi
    [[ -L "$IB/$n" && $(readlink -f "$IB/$n") == "$t" ]] && ok ||
      { out="$IB/$n -> $(readlink "$IB/$n" 2>&1)"; bad "$label: $n linked into the installed copy"; }
  done
  want=$(printf '%s\n' "$@" | LC_ALL=C sort)
  got=$(find "$IB" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | LC_ALL=C sort)
  same "$label: INSTALL_BIN holds exactly the links" "$want" "$got"
}

CORE_BINS=()
for f in "$CORE"/bin/*; do [[ -f $f ]] && CORE_BINS+=("${f##*/}"); done

# ---- the web mock, run 1: a fresh install over a HOME with user files -------------------------------------------------
mk web web
# A core skill with a non-.md file (copied, never rendered), and a rules line whose value holds @KIT@ (R9).
printf '#!/bin/sh\necho "{{NOT_A_KEY}} stays as it is"\n' > "$KD/core/skills/verify/helper.sh"
chmod 755 "$KD/core/skills/verify/helper.sh"
printf '\nMock settings layer: {{INSTALL_SETTINGS}}\n' >> "$KD/core/rules/WORKFLOW-RULES.md"
# A kit probe that says which copy runs it (R36: the installed copy's kit-info tools).
# shellcheck disable=SC2016  # $KIT_DIR is expanded when the probe runs
printf '%s\n' 'kit_probe_tool() { [[ "${1:-}" == mocktool ]] || return 3; echo "mocktool: probed from $KIT_DIR"; return 1; }' >> "$KD/kit/adapter.sh"
# The user's files: synthetic, random lines and trailing blank lines (seed in the failure output).
words=(alpha bravo charlie delta echo foxtrot golf hotel)
user_md=("# My notes (synthetic, seed $SEED)")
for ((i = 0; i < 1 + RANDOM % 4; i++)); do user_md+=("- ${words[RANDOM % 8]} ${words[RANDOM % 8]}"); done
blanks=$((RANDOM % 4))
if_put "$HOME/.claude/CLAUDE.md" "${user_md[@]}"
for ((i = 0; i < blanks; i++)); do printf '\n' >> "$HOME/.claude/CLAUDE.md"; done
codex_md=("# Codex notes (synthetic)" "keep ${words[RANDOM % 8]} here")
if_put "$HOME/.codex/AGENTS.md" "${codex_md[@]}" "" ""
mkdir -p "$HOME/.claude"
jq -n --arg old "$IH/hooks/old-guard.sh" '{
  permissions: {allow: ["Bash(user-tool *)"], deny: ["Read(~/user-secret/**)"]},
  sandbox: {excludedCommands: ["mock-old-cli", "usercli"]},
  model: "user-model",
  hooks: {PreToolUse: [{matcher: "Bash", hooks: [{type: "command", command: "/opt/user/user-hook.sh"}]},
                       {matcher: "Bash", hooks: [{type: "command", command: $old}]}]}}' > "$HOME/.claude/settings.json"
cp "$HOME/.claude/settings.json" "$WORK/user-settings.orig"
ln "$HOME/.claude/settings.json" "$WORK/user-settings.hardlink"
expect=$(if_settings "$KD") || { out=$expect; bad "web run 1: the expected settings are computed"; }
mkdir -p "$WORK/elsewhere" "$IB"
printf '#!/bin/sh\n' > "$WORK/elsewhere/kit-status"
ln -s "$WORK/elsewhere/kit-status" "$IB/kit-status"
ln -s "$WORK/elsewhere/gone" "$IB/moab"

if_install "$KD"
code "web run 1: exit 0" 0
IHP=$(readlink -f "$IH")
L="web run 1"
links_checks "$L" "${CORE_BINS[@]}" mw-guard
sec_has "$L: a link pointing outside the install replaced, with a warning" Warnings 'kit-status'
sec_has "$L: a dangling link outside the install replaced, with a warning" Warnings 'moab'
sec_has "$L: INSTALL_BIN off PATH warned" Warnings '(\.local/bin.*PATH|PATH.*\.local/bin)'
rules_checks "$L"
out=$(cat "$IH/rules/WORKFLOW-RULES.md" 2>&1)
has "$L: @KIT@ in the rules is the installed copy" "Mock settings layer: $IHP/kit/settings\.json"
hasnt "$L: @KIT@ in the rules isn't the source kit" "Mock settings layer: $KD"
placed_checks "$L" web
eq "$L: the web mock's keys name the destinations" \
  "$( [[ -f "$HOME/.claude/agents/mw-planner.md" && -f "$HOME/.claude/skills/mw-status/SKILL.md" && ! -e "$HOME/.claude/agents/planner.md" && ! -e "$HOME/.claude/skills/status" ]] && echo yes)" yes
# Settings (R26): the backup, the merge, the temp file.
bk=$(backups)
eq "$L: one timestamped backup next to settings.json" "$(grep -cE '^settings\.json\..*[0-9]{6}' <<<"$bk")" 1
first_bk=$(head -n1 <<<"$bk")
cmp -s "$HOME/.claude/$first_bk" "$WORK/user-settings.orig" && ok || { out=$bk; bad "$L: the backup holds the old settings"; }
eq "$L: settings.json is the merge" "$(jq -S . "$HOME/.claude/settings.json" 2>&1)" "$(jq -S . <<<"$expect" 2>&1)"
cmp -s "$WORK/user-settings.hardlink" "$WORK/user-settings.orig" && ok ||
  { out=$(cat "$WORK/user-settings.hardlink"); bad "$L: settings.json written through a new file, never in place"; }
out=$(cat "$HOME/.claude/settings.json" 2>&1)
has "$L: the user's rule kept" 'Bash\(user-tool \*\)'
has "$L: the user's hook kept" '/opt/user/user-hook\.sh'
has "$L: the core's shell guard registered from the install" "$IH/core/hooks/kit-guard-bash\.sh"
has "$L: the kit's hook registered from the install" "$IH/kit/hooks/mw-hook\.sh"
has "$L: the stop gate registered (VERIFY_STAMP is set)" "$IH/core/hooks/kit-require-verify\.sh"
hasnt "$L: the old group under INSTALL_HOME dropped" 'old-guard\.sh'
hasnt "$L: INSTALL_SETTINGS_REMOVE applied" 'mock-old-cli'
eq "$L: nothing else left in ~/.claude" "$(claude_entries)" "CLAUDE.md agents settings.json skills"
# The blocks (R11, R12).
b="<!-- $NAME:begin -->" e="<!-- $NAME:end -->"
printf '%s\n' "${user_md[@]}" "" "$b" "@~/.local/share/mock-web-kit/rules/WORKFLOW-RULES.md" \
  "@~/.local/share/mock-web-kit/kit/rules.md" "@~/.local/share/mock-web-kit/rules/CORE-RULES.md" "$e" > "$WORK/claude.want"
cmp -s "$WORK/claude.want" "$HOME/.claude/CLAUDE.md" && ok ||
  { out=$(diff "$WORK/claude.want" "$HOME/.claude/CLAUDE.md"); bad "$L: CLAUDE.md is the user's text, one blank line, the block (seed $SEED)"; }
body="$(cat "$IH/rules/WORKFLOW-RULES.md")"$'\n\n'"$(cat "$IH/kit/rules.md")"$'\n\n'"$(cat "$IH/rules/CORE-RULES.md")"
printf '%s\n' "${codex_md[@]}" "" "$b" "$body" "$e" > "$WORK/codex.want"
cmp -s "$WORK/codex.want" "$HOME/.codex/AGENTS.md" && ok ||
  { out=$(diff "$WORK/codex.want" "$HOME/.codex/AGENTS.md" | head -n 20); bad "$L: the Codex file is the user's text, one blank line, the block of contents"; }
eq "$L: nothing else in ~/.codex" "$(find "$HOME/.codex" -mindepth 1 -printf '%f\n' | paste -sd' ')" "AGENTS.md"
# The summary (R5) and the tools report (R36).
summary "$L" '^All required tools work\.$'
sec_has "$L: Installed names INSTALL_HOME" Installed '\.local/share/mock-web-kit'
sec_has "$L: Installed names settings.json" Installed 'settings\.json'
sec_has "$L: Installed names CLAUDE.md" Installed 'CLAUDE\.md'
sec_has "$L: Installed names the Codex file" Installed '\.codex/AGENTS\.md'
sec_has "$L: Installed names a new agent" Installed 'mw-planner'
sec_hasnt "$L: nothing kept" Kept 'mw-|\.md'
sec_hasnt "$L: nothing pruned" Pruned 'mw-|\.md'
sec_hasnt "$L: no hook skipped (the web mock sets their needs)" 'Skipped hooks' 'stop-gate|format-and-lint'
out=$IF_OUT
has "$L: the tools report is the installed copy's" "probed from $IHP"
hasnt "$L: the tools report isn't the source kit's" "probed from $KD"
calls=$(grep -E '^(sudo|curl|wget) ' "$IF_LOG" 2>/dev/null)
out=$calls; [[ -z "$calls" ]] && ok || bad "$L: never runs sudo, curl or wget"
s1=$(state)
man1=$(cat "$MAN" 2>/dev/null)
set1=$(cat "$HOME/.claude/settings.json" 2>/dev/null)

# ---- the web mock, run 2: nothing changed, INSTALL_BIN on PATH (R29) ---------------------------------------------------
L="web run 2"
if_install_with PATH="$IB:$PATH" -- "$KD"
code "$L: exit 0" 0
same "$L: R29: every file and link under HOME as run 1 left it (seed $SEED)" "$s1" "$(state)"
sec_hasnt "$L: INSTALL_BIN on PATH: no PATH warning" Warnings 'PATH'
sec_hasnt "$L: the links are the install's now: no link warning" Warnings 'kit-status|moab'
bk2=$(backups)
eq "$L: a second backup" "$(grep -cE '^settings\.json\..*[0-9]{6}' <<<"$bk2")" 2
cmp -s "$HOME/.claude/$first_bk" "$WORK/user-settings.orig" && ok || bad "$L: the first backup is never overwritten"
newbk=$(comm -13 <(printf '%s\n' "$bk") <(printf '%s\n' "$bk2"))
eq "$L: the new backup holds run 1's settings" "$(cat "$HOME/.claude/$newbk" 2>&1)" "$set1"
summary "$L" '^All required tools work\.$'

# ---- the web mock, run 3: renamed keys, an edited placed file ---------------------------------------------------------
L="web run 3"
printf '%s\n' 'AGENT_VERIFIER=mw-checker' 'SKILL_SPEC=mw-design' 'SKILL_SHIP=mw-deliver' >> "$KD/kit/adapter.conf"
printf 'my own edit\n' >> "$HOME/.claude/agents/mw-planner.md"
printf 'my own edit\n' >> "$HOME/.claude/skills/mw-ship/SKILL.md"
planner=$(cat "$HOME/.claude/agents/mw-planner.md") ship=$(cat "$HOME/.claude/skills/mw-ship/SKILL.md")
pl_line=$(grep -F " $HOME/.claude/agents/mw-planner.md" <<<"$man1")
sh_line=$(grep -F " $HOME/.claude/skills/mw-ship/SKILL.md" <<<"$man1")
if_install_with PATH="$IB:$PATH" -- "$KD"
code "$L: exit 0" 0
man3=$(cat "$MAN" 2>/dev/null)
# R20: the unedited renamed files pruned, the skill directory with them; the new names placed.
[[ ! -e "$HOME/.claude/agents/mw-verifier.md" ]] && ok || bad "$L: the renamed agent's old file pruned"
[[ ! -e "$HOME/.claude/skills/mw-spec" ]] && ok || bad "$L: the renamed skill's old directory removed once empty"
[[ -f "$HOME/.claude/agents/mw-checker.md" && -f "$HOME/.claude/skills/mw-design/SKILL.md" && -f "$HOME/.claude/skills/mw-deliver/SKILL.md" ]] && ok ||
  bad "$L: the new names placed"
sec_has "$L: Pruned lists the old agent" Pruned 'agents/mw-verifier\.md'
sec_has "$L: Pruned lists the old skill" Pruned 'skills/mw-spec/SKILL\.md'
out=$man3; hasnt "$L: the pruned files' manifest lines dropped" 'mw-verifier\.md|skills/mw-spec/'
# R20: the edited renamed file kept, listed, its line kept.
eq "$L: the edited old skill file kept as it is" "$(cat "$HOME/.claude/skills/mw-ship/SKILL.md" 2>&1)" "$ship"
sec_has "$L: Kept lists the edited old skill file" Kept 'skills/mw-ship/SKILL\.md'
eq "$L: the edited old skill file's manifest line kept" "$(grep -F " $HOME/.claude/skills/mw-ship/SKILL.md" <<<"$man3")" "$sh_line"
# R18: the edited placed agent kept, listed, its line kept.
eq "$L: the edited agent kept as it is" "$(cat "$HOME/.claude/agents/mw-planner.md")" "$planner"
sec_has "$L: Kept lists the edited agent" Kept 'agents/mw-planner\.md'
eq "$L: the edited agent's manifest line kept" "$(grep -F " $HOME/.claude/agents/mw-planner.md" <<<"$man3")" "$pl_line"
sec_hasnt "$L: nothing unedited is kept" Kept 'mw-checker|mw-design|mw-deliver|mw-verifier'
summary "$L" '^All required tools work\.$'
s3=$(state)

# ---- the web mock, run 4: nothing changed (R29 with kept edits) --------------------------------------------------------
L="web run 4"
if_install_with PATH="$IB:$PATH" -- "$KD"
code "$L: exit 0" 0
same "$L: R29: every file and link under HOME as run 3 left it" "$s3" "$(state)"
sec_has "$L: the edited old skill file listed again" Kept 'skills/mw-ship/SKILL\.md'
sec_has "$L: the edited agent listed again" Kept 'agents/mw-planner\.md'
sec_hasnt "$L: nothing pruned this time" Pruned 'mw-|\.md'

# ---- the workspace mock, run 1: a fresh HOME, no Codex file, skipped hooks, a missing required tool --------------------
mk ws workspace 'CHECK_TOOLS=mock-absent-tool required a synthetic tool that is never on PATH'
L="workspace run 1"
expect=$(if_settings "$KD") || { out=$expect; bad "$L: the expected settings are computed"; }
if_install "$KD"
code "$L: exit 0 though the tools report needs attention" 0
IHP=$(readlink -f "$IH")
links_checks "$L" "${CORE_BINS[@]}"
rules_checks "$L"
placed_checks "$L" workspace
eq "$L: no backup without a settings.json" "$(backups)" ""
eq "$L: settings.json is the merge" "$(jq -S . "$HOME/.claude/settings.json" 2>&1)" "$(jq -S . <<<"$expect" 2>&1)"
out=$(jq -c '.hooks | keys' "$HOME/.claude/settings.json" 2>&1)
hasnt "$L: no hook with unset needs registered" 'Stop|SubagentStop|PostToolUse'
eq "$L: nothing else left in ~/.claude" "$(claude_entries)" "CLAUDE.md agents settings.json skills"
b="<!-- $NAME:begin -->" e="<!-- $NAME:end -->"
printf '%s\n' "$b" "@~/.local/share/mock-workspace-home/rules/WORKFLOW-RULES.md" \
  "@~/.local/share/mock-workspace-home/rules/CORE-RULES.md" "$e" > "$WORK/claude.want"
cmp -s "$WORK/claude.want" "$HOME/.claude/CLAUDE.md" && ok ||
  { out=$(diff "$WORK/claude.want" "$HOME/.claude/CLAUDE.md" 2>&1); bad "$L: CLAUDE.md is the block"; }
[[ ! -e "$HOME/.codex" ]] && ok || { out=$(find "$HOME/.codex"); bad "$L: INSTALL_CODEX_RULES empty: no Codex file"; }
summary "$L" '^Needs attention: mock-absent-tool$'
sec_has "$L: Skipped hooks names the stop gate and its key" 'Skipped hooks' 'stop-gate.*VERIFY_STAMP'
sec_has "$L: Skipped hooks names the subagent gate" 'Skipped hooks' 'subagent-stop-gate'
sec_has "$L: Skipped hooks names the formatter and its key" 'Skipped hooks' 'format-and-lint.*FORMATTERS'
sec_has "$L: Installed names INSTALL_HOME" Installed '\.local/share/mock-workspace-home'
sec_hasnt "$L: Installed names no Codex file" Installed '\.codex'
sec_has "$L: INSTALL_BIN off PATH warned" Warnings '(\.local/bin.*PATH|PATH.*\.local/bin)'
wset1=$(cat "$HOME/.claude/settings.json" 2>/dev/null)
s1=$(state)

# ---- the workspace mock, run 2: nothing changed (R29), and the first backup --------------------------------------------
L="workspace run 2"
if_install "$KD"
code "$L: exit 0" 0
same "$L: R29: every file and link under HOME as run 1 left it" "$s1" "$(state)"
bk=$(backups)
eq "$L: one timestamped backup" "$(grep -cE '^settings\.json\..*[0-9]{6}' <<<"$bk")" 1
eq "$L: the backup holds run 1's settings" "$(cat "$HOME/.claude/$(head -n1 <<<"$bk")" 2>&1)" "$wset1"
[[ ! -e "$HOME/.codex" ]] && ok || bad "$L: still no Codex file"

(( fail == 0 )) || printf '# T12_SEED=%s reproduces this run\n' "$SEED"
finish
