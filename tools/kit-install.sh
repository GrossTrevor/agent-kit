#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# kit-install — install the kit whose kit/adapter.conf sits next to this core, for the current user (core-install).
#
#   <kit>/core/tools/kit-install.sh                    check everything, then install
#   <kit>/core/tools/kit-install.sh --print-settings   print the merged ~/.claude/settings.json it would write, and
#                                                      write nothing
#   <kit>/core/tools/kit-install.sh --help             this text
#
# The kit directory is the one holding core/ and kit/; $KIT_ADAPTER is ignored. Every check runs before the first
# write, so a refusal leaves the machine as it was: root, CLAUDECODE, REQUIRED_TOOLS on PATH, KIT_NAME's shape,
# kit-info health's adapter lines, INSTALL_HOME and INSTALL_BIN, every link path, INSTALL_RULES, every
# INSTALL_EXTRA_RULES item (a malformed one is named), a dry render of the
# core's rules, agents and skills (and their destinations), the hooks, the kit's settings layer and the user's
# ~/.claude/settings.json, and ~/.config/<KIT_NAME>/pending if it exists and isn't a plain directory. Then it replaces INSTALL_HOME with a copy of the kit directory, staged in a sibling and
# swapped in, and creates ~/.config/<KIT_NAME>/ with its deny-commands and allow-commands when they're missing.
# ~/.config/<KIT_NAME>/install-home.sha256 records every file and link under INSTALL_HOME. Before the swap, each one
# that differs from it, or isn't in it, is saved to pending/install-home/ (with a diff where the new copy has the file)
# and listed under Replaced; if that fails, nothing is replaced. An install that fails after the swap leaves them in
# ~/.config/<KIT_NAME>/.install-home-edits.*, named on stderr, for the next one. It links
# every core bin/* and each INSTALL_LINKS item into INSTALL_BIN, renders the core's rules into INSTALL_HOME/rules/ with
# the installed copy's kit-info, places the agents and skills (an edited one is kept, with the kit's version and a diff
# in ~/.config/<KIT_NAME>/pending/, which each install replaces whole; one no longer installed is pruned when unedited;
# ~/.config/<KIT_NAME>/installed.sha256 records them), backs up and writes ~/.claude/settings.json,
# writes the kit's block into ~/.claude/CLAUDE.md, INSTALL_CODEX_RULES and each INSTALL_EXTRA_RULES item without a header
# (an item with one is a whole file, placed with the agents and skills, and never deleted once dropped), prints a summary (Installed, Kept, Replaced,
# Pruned, Skipped hooks, Warnings), then runs the installed copy's `kit-info tools` as a report.
# Exit: 0 installed (or printed; the tools report never changes it), 1 refused or failed (the step named), 2 usage.
set -uo pipefail

usage_exit() { printf 'kit-install: %s (see --help)\n' "$*" >&2; exit 2; }
print_settings=0
while (( $# )); do
  case $1 in
    --help) awk 'NR > 1 && /^# shellcheck/ {next} NR > 1 && /^#/ {print; next} NR > 1 {exit}' "${BASH_SOURCE[0]}"; exit 0 ;;
    --print-settings) print_settings=1; shift ;;
    *) usage_exit "unknown argument: $1" ;;
  esac
done

SELF=$(readlink -f -- "${BASH_SOURCE[0]}") || exit 1
SRC_CORE=$(cd -P -- "$(dirname -- "$SELF")/.." && pwd -P) || exit 1
SRC_KIT=$(cd -P -- "$SRC_CORE/.." && pwd -P) || exit 1
# shellcheck source=../lib/install/common.sh
. "$SRC_CORE/lib/install/common.sh"

# ---- check phase: writes nothing ----------------------------------------------------------------------------------
[[ $(id -u) != 0 ]] || ki_die "refusing to install as root: run it as the user whose setup it is"
[[ -z ${CLAUDECODE:-} ]] || ki_die "CLAUDECODE is set: run the installer from your own shell, not from a Claude Code session"
[[ -f $SRC_KIT/kit/adapter.conf ]] || ki_die "no kit/adapter.conf next to $SRC_CORE"
unset KIT_ADAPTER
# shellcheck disable=SC2034  # lib/adapter.sh reads it
CORE_HOME=$SRC_CORE
# shellcheck source=../lib/adapter.sh
. "$SRC_CORE/lib/adapter.sh"
ka_load
[[ $KIT_DIR == "$SRC_KIT" ]] || ki_die "the adapter resolves to $KIT_DIR, not $SRC_KIT"
# shellcheck source=../lib/install/settings.sh
. "$SRC_CORE/lib/install/settings.sh"
# shellcheck source=../lib/install/rules.sh
. "$SRC_CORE/lib/install/rules.sh"

for t in $(ka_get REQUIRED_TOOLS); do
  command -v "$t" >/dev/null 2>&1 || ki_die "REQUIRED_TOOLS: $t isn't on PATH"
done
NAME=""
ka_val NAME KIT_NAME
[[ $NAME =~ ^[a-z0-9][a-z0-9._-]*$ ]] ||
  ki_die "KIT_NAME '$NAME' isn't a plain name (^[a-z0-9][a-z0-9._-]*$)"
# The identity check on an earlier install reads the file as text (_ki_conf_name), so the name must be written there
# as itself, not built from another key: else the same kit's reinstall would look like another kit's.
[[ $(_ki_conf_name "$SRC_KIT/kit/adapter.conf") == "$NAME" ]] ||
  ki_die "KIT_NAME must be written in kit/adapter.conf as the plain name itself ('$NAME'), not built from another key"

health=$(cd "$SRC_KIT" && "$SRC_CORE/bin/kit-info" health --no-verify 2>&1 </dev/null) || true
fails=$(grep -E '^FAIL[[:space:]]+adapter([[:space:]]|$)' <<<"$health" || true)
[[ -z $fails ]] || ki_die "kit-info health found problems in the adapter:"$'\n'"$fails"

IH_RAW="" IB_RAW="" KHOOKS="" CDIR=""
ka_val IH_RAW INSTALL_HOME; ka_val IB_RAW INSTALL_BIN
IH=$(ki_expand "$IH_RAW"); IH=${IH%/}; IB=$(ki_expand "$IB_RAW"); IB=${IB%/}
[[ -n $IH_RAW ]] || ki_die "INSTALL_HOME is empty"
ki_safe_dir "$IH" "$IB" "$NAME" || ki_die "INSTALL_HOME $IH_RAW can't be installed into"
[[ $IB == /?* ]] || ki_die "INSTALL_BIN $IB_RAW isn't an absolute or ~/ path"
[[ ! -e $IB || -d $IB ]] || ki_die "INSTALL_BIN $IB isn't a directory"
IHR=$(_ki_resolve "$IH") || ki_die "can't resolve INSTALL_HOME $IH"
[[ $IHR != "$SRC_KIT" && $IHR != "$SRC_KIT"/* && $SRC_KIT != "$IHR"/* ]] ||
  ki_die "INSTALL_HOME $IH overlaps the kit directory $SRC_KIT: run the installer from the kit's checkout"

# The links (R8): every core bin/* and each INSTALL_LINKS item.
declare -A LINK=()
for f in "$SRC_CORE"/bin/*; do [[ -f $f ]] && LINK[${f##*/}]=core/bin/${f##*/}; done
while IFS= read -r item; do
  [[ -n $item ]] || continue
  ln_name=${item%%|*}; ln_path=${item#*|}
  [[ $item == *'|'* && $ln_name =~ ^[A-Za-z0-9._-]+$ && $ln_name != . && $ln_name != .. && $ln_path != /* && -n $ln_path ]] ||
    ki_die "INSTALL_LINKS item '$item' isn't a name, a bar, then a path in the kit"
  [[ /$ln_path/ != *//* && /$ln_path/ != */./* && /$ln_path/ != */../* ]] ||
    ki_die "INSTALL_LINKS: $ln_path has an empty, . or .. segment: it must be a plain path inside the kit"
  [[ -f $SRC_KIT/$ln_path ]] || ki_die "INSTALL_LINKS: $ln_path isn't a file in $SRC_KIT"
  ln_real=$(_ki_resolve_file "$SRC_KIT/$ln_path") || ki_die "INSTALL_LINKS: can't resolve $ln_path"
  [[ $ln_real == "$SRC_KIT"/* ]] || ki_die "INSTALL_LINKS: $ln_path resolves to $ln_real, outside the kit directory"
  [[ -z ${LINK[$ln_name]+set} ]] || ki_die "INSTALL_LINKS: $ln_name is linked twice (${LINK[$ln_name]} and $ln_path)"
  LINK[$ln_name]=$ln_path
done < <(ka_get INSTALL_LINKS)
for n in "${!LINK[@]}"; do
  p=$IB/$n
  if [[ -e $p && ! -L $p ]]; then ki_die "$p is in the way: it isn't a symlink (move it, then install again)"; fi
done

# INSTALL_RULES (R10).
mapfile -t RULES < <(ka_get INSTALL_RULES)
ki_rules_check "$SRC_CORE" "$SRC_KIT" ${RULES[@]+"${RULES[@]}"} || exit 1

# INSTALL_EXTRA_RULES (core-0-8-0-install R4): a malformed item is refused before any write.
EXTRA=()
while IFS= read -r item; do [[ -z $item ]] || EXTRA+=("$item"); done < <(ka_get INSTALL_EXTRA_RULES)
CODEX_CHECK=""
ka_val CODEX_CHECK INSTALL_CODEX_RULES
[[ -z $CODEX_CHECK ]] || CODEX_CHECK=$(ki_expand "$CODEX_CHECK")
ki_extra_rules_check "$SRC_CORE" "$SRC_KIT" "$HOME" "$IH" "$IB" "$CODEX_CHECK" "$NAME" ${EXTRA[@]+"${EXTRA[@]}"} || exit 1

# The dry render (R15, R17): every core rules file, agent and skill, into a scratch directory, and the destinations.
SCRATCH=$(mktemp -d) || ki_die "can't make a scratch directory"
STAGE="" HOLD="" SWAPPED=0
declare -a HOLDS=()
# Once a swap has begun, the saved edits may be the only copy, so they stay and are named; before it, nothing is lost.
# It reports first, so a second Ctrl-C during the removals can't silence it. EXIT also runs on INT, TERM and HUP.
cleanup() {
  local d
  if (( SWAPPED )); then
    for d in ${HOLD:+"$HOLD"} ${HOLDS[@]+"${HOLDS[@]}"}; do
      printf 'kit-install: your local edits are saved in %s; the next install that works moves them to pending\n' "$d" >&2
    done
  elif [[ -n $HOLD ]]; then rm -rf -- "$HOLD"; fi
  rm -rf -- "$SCRATCH"; [[ -z $STAGE ]] || rm -rf -- "$STAGE"
}
trap cleanup EXIT
render() {  # render <template> <out>
  mkdir -p -- "$(dirname -- "$2")" || ki_die "can't write the scratch directory"
  "$SRC_CORE/bin/kit-info" render "$1" "$2" </dev/null 2>"$SCRATCH/err" ||
    ki_die "the template $1 doesn't render: $(cat "$SCRATCH/err")"
}
dest_name() {  # dest_name <AGENT|SKILL> <name>: R15's key rule
  local key=$1_${2^^} v
  key=${key//-/_}
  if [[ -n ${KA_KIND[$key]:-} ]]; then ka_val v "$key"; else v=$2; fi
  [[ $v =~ ^[A-Za-z0-9._-]+$ && $v != . && $v != .. ]] || ki_die "$key is '$v', not a plain name"
  printf '%s\n' "$v"
}
declare -A DEST=()
claim() {  # claim <destination> <source>
  [[ -z ${DEST[$1]+set} ]] || ki_die "two sources install $1: ${DEST[$1]} and $2"
  DEST[$1]=$2
}
for f in "$SRC_CORE"/rules/*.md; do [[ -f $f ]] && render "$f" "$SCRATCH/rules/${f##*/}"; done
for f in "$SRC_CORE"/agents/*.md; do
  [[ -f $f ]] || continue
  n=$(dest_name AGENT "$(basename "$f" .md)") || exit 1
  claim "$HOME/.claude/agents/$n.md" "$f"
  render "$f" "$SCRATCH/agents/$n.md"
done
for d in "$SRC_CORE"/skills/*/; do
  d=${d%/}; [[ -d $d ]] || continue
  n=$(dest_name SKILL "${d##*/}") || exit 1
  claim "$HOME/.claude/skills/$n" "$d"
  while IFS= read -r -d '' f; do
    rel=${f#"$d"/}
    if [[ $f == *.md ]]; then render "$f" "$SCRATCH/skills/$n/$rel"
    else mkdir -p -- "$(dirname -- "$SCRATCH/skills/$n/$rel")"; cp -p -- "$f" "$SCRATCH/skills/$n/$rel" || ki_die "can't read $f"; fi
  done < <(find "$d" -type f -print0)
done
ka_val CDIR INSTALL_CLAUDE_DIR
if [[ -n $CDIR ]]; then
  [[ -d $CDIR ]] || ki_die "INSTALL_CLAUDE_DIR $CDIR isn't a directory"
  for f in "$CDIR"/agents/*.md; do [[ -f $f ]] && claim "$HOME/.claude/agents/${f##*/}" "$f"; done
  for d in "$CDIR"/skills/*/; do d=${d%/}; [[ -d $d ]] && claim "$HOME/.claude/skills/${d##*/}" "$d"; done
fi

# Hooks (R22, R23), the kit's settings layer (R24), the user's settings (R28), the merge (R3).
ka_val KHOOKS INSTALL_HOOKS
HOOKS=$(ki_hooks_json "$SRC_CORE" "$SRC_KIT" "$IH" "$KHOOKS") || exit 1
FC=""
ki_sandbox_setting FC "$HOME/.claude/settings.json"
ki_settings_layers "$SRC_CORE" "$SRC_KIT" "$IH" "$FC" > "$SCRATCH/layers.json" || exit 1
USER_SETTINGS=$HOME/.claude/settings.json
MERGED=$(ki_settings_merge "$USER_SETTINGS" "$SCRATCH/layers.json" "$IH") || exit 1
if (( print_settings )); then printf '%s\n' "$MERGED"; exit 0; fi
: "$HOOKS"

# The destinations' shapes (R2): everything the write phase could only refuse late is refused here.
# shellcheck source=../lib/install/place.sh
. "$SRC_CORE/lib/install/place.sh"
CFG=$HOME/.config/$NAME
for d in "$CFG" "$HOME/.claude" "$HOME/.claude/agents" "$HOME/.claude/skills"; do
  [[ ! -e $d || -d $d ]] || ki_die "$d isn't a directory: move it, then install again"
done
_ki_man_ok "$CFG/installed.sha256" || ki_die "the manifest $CFG/installed.sha256 isn't a readable file: move it, then install again"
HMAN=$CFG/install-home.sha256
{ [[ ! -L $HMAN ]] && _ki_man_ok "$HMAN"; } || ki_die "the manifest $HMAN isn't a readable file: move it, then install again"
# shellcheck source=../lib/install/home.sh
. "$SRC_CORE/lib/install/home.sh"
for f in "${!DEST[@]}"; do
  [[ ! -e $f ]] || { [[ -d ${DEST[$f]} && -d $f ]] || [[ ! -d ${DEST[$f]} && -f $f && -r $f ]]; } ||
    ki_die "$f is in the way (it isn't the kind of file ${DEST[$f]} is): move it, then install again"
done
[[ ( ! -e $CFG/pending && ! -L $CFG/pending ) || ( -d $CFG/pending && ! -L $CFG/pending ) ]] ||
  ki_die "$CFG/pending isn't a plain directory: move it, then install again"
HAVE_DIFF=1
command -v diff >/dev/null 2>&1 || HAVE_DIFF=0
CODEX=""
ka_val CODEX INSTALL_CODEX_RULES
[[ -z $CODEX ]] || CODEX=$(ki_expand "$CODEX")
for f in "$HOME/.claude/CLAUDE.md" "$CODEX"; do
  [[ -n $f ]] || continue
  real=$f
  if [[ -L $f ]]; then real=$(readlink -f -- "$f") || ki_die "can't resolve $f"; fi
  [[ ! -e $real || ( -f $real && -r $real ) ]] || ki_die "$f isn't a readable regular file: move it, then install again"
  [[ -d $(dirname -- "$real") || ! -e $(dirname -- "$real") ]] || ki_die "$f's directory isn't a directory"
done

# ---- write phase ------------------------------------------------------------------------------------------------------
# 1. The staged copy, then the swap (R6). The old install goes only on ki_safe_dir's answer.
step=1
parent=$(dirname -- "$IH")
mkdir -p -- "$parent" || ki_die "step $step: can't create $parent"
STAGE=$(mktemp -d "$IH.new.XXXXXX") || ki_die "step $step: can't make a staging directory next to $IH"
chmod 755 -- "$STAGE"
cp -R -- "$SRC_KIT/." "$STAGE/" || ki_die "step $step: copying $SRC_KIT failed; the earlier install is as it was"
# Local edits under INSTALL_HOME are saved before it goes. Anything that fails from here to the swap refuses.
asis="the earlier install is as it was"
HOUT=$SCRATCH/pending/install-home NO_DIFF_WARNED=0
declare -a ki_home_edits=() ki_home_items=() S_HOME=()
bad_name=$(find "$STAGE" -name $'*\n*' -print -quit) || ki_die "step $step: can't list $STAGE; $asis"
[[ -z $bad_name ]] || ki_die "step $step: a file name in $SRC_KIT holds a newline; $asis"
if [[ -e $IH ]]; then
  # A config directory that can't be searched would read as "no manifest" and "nothing held".
  mkdir -p -- "$CFG" && [[ -r $CFG && -x $CFG ]] || ki_die "step $step: can't read $CFG; $asis"
  if [[ -e $HMAN ]]; then
    ki_home_compare "$HMAN" "$IH" "$SCRATCH" "$HOUT" || ki_die "step $step: can't save the local edits under $IH; $asis"
  else S_HOME+=("Couldn't check INSTALL_HOME for local edits: no record of the last install"); fi
fi
# A second copy outside TMPDIR, for an install that dies between the swap and the pending directory.
if (( ${#ki_home_edits[@]} )); then
  { HOLD=$(mktemp -d "$CFG/.install-home-edits.XXXXXX") && cp -pR -- "$HOUT/." "$HOLD/" &&
    chmod -R go-rwx -- "$HOLD" && ki_home_have "$HOLD"; } || ki_die "step $step: can't save the local edits in $CFG; $asis"
fi
if [[ -d $CFG ]]; then
  c='[A-Za-z0-9]'
  find -H "$CFG" -mindepth 1 -maxdepth 1 -type d -user "$(id -u)" -name ".install-home-edits.$c$c$c$c$c$c" -print0 \
    > "$SCRATCH/held" || ki_die "step $step: can't list $CFG; $asis"
  while IFS= read -r -d '' d; do
    if [[ $d != "$HOLD" ]]; then
      ki_home_carry "$d" "$SCRATCH" "$HOUT" || ki_die "step $step: can't read the edits saved in $d; $asis"
      HOLDS+=("$d")
    fi
  done < "$SCRATCH/held" || ki_die "step $step: can't read the list of saved edits; $asis"
fi
ki_home_report "$STAGE" "$HOUT" "$IH" "$CFG" || ki_die "step $step: diff failed on a local edit; $asis"
S_HOME+=(${ki_home_items[@]+"${ki_home_items[@]}"})
if [[ -e $IH || -L $IH ]]; then
  ki_safe_dir "$IH" "$IB" "$NAME" || ki_die "step $step: $IH is no longer safe to replace"
  old="$STAGE.old"
  SWAPPED=1  # set before the move, so a signal in the middle of it keeps the saved edits
  mv -- "$IH" "$old" || { SWAPPED=0; ki_die "step $step: can't move the earlier install aside"; }
  if ! mv -- "$STAGE" "$IH"; then
    mv -- "$old" "$IH" && SWAPPED=0
    ki_die "step $step: can't move the new install in"
  fi
  STAGE=""
  rm -rf -- "$old"
else
  SWAPPED=1
  mv -- "$STAGE" "$IH" || ki_die "step $step: can't move the new install in"
  STAGE=""
fi

# 2. The config directory and its two policy files, only when missing.
step=2
CFG=$HOME/.config/$NAME
mkdir -p -- "$CFG" || ki_die "step $step: can't create $CFG"
[[ -e $CFG/deny-commands ]] ||
  printf '# %s deny-commands: one pattern a line; the shell guard refuses a command that matches\n' "$NAME" > "$CFG/deny-commands" ||
  ki_die "step $step: can't write $CFG/deny-commands"
[[ -e $CFG/allow-commands ]] ||
  printf '# %s allow-commands: one pattern a line; the shell guard lets a matching command through\n' "$NAME" > "$CFG/allow-commands" ||
  ki_die "step $step: can't write $CFG/allow-commands"

# shellcheck source=../lib/install/place.sh
. "$SRC_CORE/lib/install/place.sh"
# shellcheck source=../lib/install/block.sh
. "$SRC_CORE/lib/install/block.sh"
declare -a S_INST=() S_KEPT=() S_PRUNED=() S_SKIP=()
kinfo() { env -u CORE_HOME -u KIT_ADAPTER "$IH/core/bin/kit-info" "$@" </dev/null; }  # the installed copy's

# 3. The links (R8): a symlink pointing outside INSTALL_HOME is replaced with a warning.
step=3
mkdir -p -- "$IB" || ki_die "step $step: can't create $IB"
mapfile -t LNAMES < <(printf '%s\n' "${!LINK[@]}" | LC_ALL=C sort)
for n in "${LNAMES[@]}"; do
  p=$IB/$n target=$IH/${LINK[$n]}
  if [[ -e $p && ! -L $p ]]; then ki_die "step $step: $p is in the way: it isn't a symlink"; fi
  if [[ -L $p ]]; then
    cur=$(readlink -- "$p") || cur=""
    [[ $cur == "$target" ]] && continue
    [[ $cur == "$IH"/* || $cur == "$IHR"/* ]] ||
      ki_warn "$(ki_tilde "$p") pointed outside $(ki_tilde "$IH") (at $cur): replaced it"
  fi
  ln -sfn -- "$target" "$p" || ki_die "step $step: can't link $p"
done
S_INST+=("$(ki_tilde "$IB"): ${#LNAMES[@]} links (${LNAMES[*]})")
case ":$PATH:" in
  *":$IB:"* | *":$IB/:"*) ;;
  *) ki_warn "$(ki_tilde "$IB") isn't on PATH: add it, so the kit's commands are found" ;;
esac

# 4. The core's rules, rendered with the installed copy's kit-info, so @KIT@ is the installed path (R9).
step=4
mkdir -p -- "$IH/rules" || ki_die "step $step: can't create $IH/rules"
for f in "$IH"/core/rules/*.md; do
  [[ -f $f ]] || continue
  kinfo render "$f" "$IH/rules/${f##*/}" 2>"$SCRATCH/err" || ki_die "step $step: rendering $f failed: $(cat "$SCRATCH/err")"
done
S_INST+=("$(ki_tilde "$IH") (the kit, its rules rendered into rules/)")
# After the rules, the last write under INSTALL_HOME, or each later install would take them for edits.
ki_home_sums "$IH" "$SCRATCH/home-new" || ki_die "step $step: can't record $IH"
tmp=$(mktemp "$CFG/.install-home.sha256.XXXXXX") || ki_die "step $step: can't write $CFG"
if ! cat -- "$SCRATCH/home-new" > "$tmp" || ! mv -f -- "$tmp" "$HMAN"; then
  rm -f -- "$tmp"
  ki_die "step $step: can't write $HMAN"
fi

# 5. Agents and skills (R15, R16), placed through the manifest (R18, R19), then the prune (R20).
step=5
OUT=$SCRATCH/out PLACED=$SCRATCH/placed MAN=$CFG/installed.sha256
: > "$PLACED" || ki_die "step $step: can't write the scratch directory"
# The Codex block's body, built once: the Codex block (step 7), each block item and each header item hold the same
# body, even when INSTALL_CODEX_RULES is empty. It is written only under $SCRATCH.
ki_block_body codex "$IH/core" "$SRC_KIT" "$IH" ${RULES[@]+"${RULES[@]}"} > "$SCRATCH/codex-body" ||
  ki_die "step $step: can't build the Codex block"
declare -A XTARGETS=()
place() {  # place <src> <dest>
  local r
  OUT_SRC=$1
  r=$(ki_place "$MAN" "$PLACED" "$1" "$2") || ki_die "step $step: can't place $2"
  case $r in
    new\ * | updated\ *) S_INST+=("$(ki_tilde "${r#* }") (${r%% *})") ;;
    kept\ *) pend_keep "${r#* }" ;;
  esac
}
pend_keep() {  # pend_keep <dest>: the kit's version and a diff under $SCRATCH/pending, then the Kept item
  local dest=$1 rel prel pc t='~' rc
  rel=${dest#"$HOME"/} prel=$rel
  # pending/install-home/ holds the saved edits. Adding .kit to every name of this shape keeps any two apart.
  [[ ! $rel =~ ^(install-home(\.kit)*)(/.*)?$ ]] || prel=${BASH_REMATCH[1]}.kit${BASH_REMATCH[3]}
  pc=$SCRATCH/pending/$prel
  mkdir -p -- "$(dirname -- "$pc")" || ki_die "step $step: can't write the scratch directory"
  cp -p -- "$OUT_SRC" "$pc" || ki_die "step $step: can't copy the kit's version of $dest"
  if [[ -f $dest ]]; then
    if (( HAVE_DIFF )); then
      diff -u --label "$t/$rel (yours)" --label "$t/$rel (the kit's)" -- "$dest" "$pc" > "$pc.diff"
      rc=$?
      if (( rc > 1 )); then
        rm -f -- "$pc.diff"
        ki_warn "diff failed on $(ki_tilde "$dest"): no diff for it, only the kit's version in $(ki_tilde "$CFG/pending/$prel")"
      fi
    elif (( ! NO_DIFF_WARNED )); then
      NO_DIFF_WARNED=1
      ki_warn "diff isn't on PATH: $(ki_tilde "$CFG/pending") holds the kit's versions of the kept files, with no diffs"
    fi
  fi
  if [[ -f $pc.diff ]]; then
    S_KEPT+=("$(ki_tilde "$dest"): edited, so not overwritten; the kit's version and a diff: $(ki_tilde "$CFG/pending/$prel").diff")
  else
    S_KEPT+=("$(ki_tilde "$dest"): edited, so not overwritten; the kit's version: $(ki_tilde "$CFG/pending/$prel")")
  fi
}
for f in "$IH"/core/agents/*.md; do
  [[ -f $f ]] || continue
  n=$(dest_name AGENT "$(basename "$f" .md)") || exit 1
  mkdir -p -- "$OUT/agents" || ki_die "step $step: can't write the scratch directory"
  kinfo render "$f" "$OUT/agents/$n.md" 2>"$SCRATCH/err" || ki_die "step $step: rendering $f failed: $(cat "$SCRATCH/err")"
  place "$OUT/agents/$n.md" "$HOME/.claude/agents/$n.md"
done
for d in "$IH"/core/skills/*/; do
  d=${d%/}; [[ -d $d ]] || continue
  n=$(dest_name SKILL "${d##*/}") || exit 1
  while IFS= read -r -d '' f; do
    rel=${f#"$d"/} o=$OUT/skills/$n/${f#"$d"/}
    mkdir -p -- "$(dirname -- "$o")" || ki_die "step $step: can't write the scratch directory"
    if [[ $f == *.md ]]; then
      kinfo render "$f" "$o" 2>"$SCRATCH/err" || ki_die "step $step: rendering $f failed: $(cat "$SCRATCH/err")"
    else cp -p -- "$f" "$o" || ki_die "step $step: can't read $f"; fi
    place "$o" "$HOME/.claude/skills/$n/$rel"
  done < <(find "$d" -type f -print0 | LC_ALL=C sort -z)
done
if [[ -n $CDIR ]]; then
  for f in "$CDIR"/agents/*.md; do [[ -f $f ]] && place "$f" "$HOME/.claude/agents/${f##*/}"; done
  for d in "$CDIR"/skills/*/; do
    d=${d%/}; [[ -d $d ]] || continue
    while IFS= read -r -d '' f; do place "$f" "$HOME/.claude/skills/${d##*/}/${f#"$d"/}"; done < <(find "$d" -type f -print0 | LC_ALL=C sort -z)
  done
fi
# The header items of INSTALL_EXTRA_RULES (R3): the header's bytes, one blank line, then the Codex block's body.
n=0
for item in ${EXTRA[@]+"${EXTRA[@]}"}; do
  [[ -n ${item#*'|'} ]] || continue
  n=$((n + 1))
  mkdir -p -- "$OUT/extra" || ki_die "step $step: can't write the scratch directory"
  hdr=${item#*'|'} nl=$'\n'
  if [[ -s $hdr ]] && (( $(tail -c 1 -- "$hdr" | wc -l) == 0 )); then nl=$'\n\n'; fi
  { cat -- "$hdr" && printf '%s' "$nl" && cat -- "$SCRATCH/codex-body"; } > "$OUT/extra/$n" ||
    ki_die "step $step: can't build the file for ${item%%'|'*} from ${item#*'|'}"
  XT=$(ki_expand "${item%%'|'*}")
  XTARGETS[$XT]=1
  place "$OUT/extra/$n" "$XT"
done
# A header item no longer listed is never deleted (R5): the manifest records what was placed, and a path in it that is
# neither under ~/.claude/agents or ~/.claude/skills nor placed now was one. It stays in the manifest and under Kept.
if [[ -f $MAN ]]; then
  while IFS= read -r l || [[ -n $l ]]; do
    [[ $l =~ ^[0-9a-f]{64}\ /. ]] || continue
    p=${l#* }
    case $p in "$HOME/.claude/agents/"* | "$HOME/.claude/skills/"*) continue ;; esac
    [[ -z ${XTARGETS[$p]+set} ]] || continue
    [[ -e $p || -L $p ]] || continue
    printf '%s\n' "$l" >> "$PLACED" || ki_die "step $step: can't write the scratch directory"
    S_KEPT+=("$(ki_tilde "$p"): no longer installed: remove it yourself")
  done < "$MAN"
fi
pr=$(ki_prune "$MAN" "$PLACED") || ki_die "step $step: the prune or the manifest $MAN failed"
while IFS= read -r l; do
  case $l in
    pruned\ *) S_PRUNED+=("$(ki_tilde "${l#* }")") ;;
    kept\ *) S_KEPT+=("$(ki_tilde "${l#* }"): no longer installed, and edited: remove it yourself") ;;
    bad\ *) ki_warn "$(ki_tilde "$MAN") has a line that isn't <sha256> <path>, kept as it is: ${l#* }" ;;
  esac
done <<<"$pr"

# The pending directory (R8): replaced whole, through a sibling and a swap; nothing kept, none left.
rm_plain() {  # rm_plain <path>: removes a path this installer made, never through a symlink
  [[ -e $1 && ! -L $1 ]] || return 0
  rm -rf -- "$1" || ki_die "step $step: can't remove $1"
}
PEND=$CFG/pending
if [[ -d $SCRATCH/pending ]]; then
  PHOLD=$(mktemp -d "$CFG/pending.new.XXXXXX") || ki_die "step $step: can't make a directory next to $PEND"
  PNEW=$PHOLD/p
  find "$SCRATCH/pending" -type d -exec chmod 700 -- {} + 2>/dev/null
  find "$SCRATCH/pending" -type f -exec chmod go-rwx -- {} + 2>/dev/null
  cp -pR -- "$SCRATCH/pending" "$PNEW" || { rm_plain "$PHOLD"; ki_die "step $step: can't write $PNEW"; }
  if ! { chmod -R go-rwx -- "$PNEW" && chmod 700 -- "$PNEW"; } 2>/dev/null; then
    rm_plain "$PHOLD"; ki_die "step $step: can't make $PNEW private"
  fi
  if [[ -e $PEND || -L $PEND ]]; then
    [[ -d $PEND && ! -L $PEND ]] || { rm_plain "$PHOLD"; ki_die "step $step: $PEND isn't a plain directory"; }
    POLD=$(mktemp -d "$CFG/pending.old.XXXXXX") || { rm_plain "$PHOLD"; ki_die "step $step: can't make a directory next to $PEND"; }
    rmdir -- "$POLD"
    mv -- "$PEND" "$POLD" || { rm_plain "$PHOLD"; ki_die "step $step: can't move $PEND aside"; }
    if ! mv -- "$PNEW" "$PEND"; then mv -- "$POLD" "$PEND"; rm_plain "$PHOLD"; ki_die "step $step: can't move $PNEW into place"; fi
    rm_plain "$POLD"
  else
    mv -- "$PNEW" "$PEND" || { rm_plain "$PHOLD"; ki_die "step $step: can't move $PNEW into place"; }
  fi
  rmdir -- "$PHOLD" || { rm_plain "$PHOLD"; ki_die "step $step: can't remove $PHOLD"; }
elif [[ -e $PEND || -L $PEND ]]; then
  [[ -d $PEND && ! -L $PEND ]] || ki_die "step $step: $PEND isn't a plain directory"
  rm_plain "$PEND"
fi

# 6. The settings: a timestamped backup of the old file, then the new one through a temp file (R26).
step=6
mkdir -p -- "$HOME/.claude" || ki_die "step $step: can't create ~/.claude"
SET=$USER_SETTINGS
if [[ -L $SET ]]; then SET=$(readlink -f -- "$USER_SETTINGS") || ki_die "step $step: can't resolve $USER_SETTINGS"; fi
bak=""
if [[ -e $SET ]]; then
  base=$SET.bak-$(date +%Y%m%d-%H%M%S) bak=$base i=1
  while [[ -e $bak || -L $bak ]]; do bak=$base.$i; i=$((i + 1)); done
  cp -p -- "$SET" "$bak" || ki_die "step $step: can't back up $SET"
fi
tmp=$(mktemp "$(dirname -- "$SET")/.settings.json.XXXXXX") || ki_die "step $step: can't write next to $SET"
[[ -z $bak ]] || chmod --reference="$bak" "$tmp" 2>/dev/null || true
if ! printf '%s\n' "$MERGED" > "$tmp" || ! mv -f -- "$tmp" "$SET"; then rm -f -- "$tmp"; ki_die "step $step: can't write $SET"; fi
regs=$(jq '[.hooks[]?[]?] | length' <<<"$HOOKS")
S_INST+=("$(ki_tilde "$USER_SETTINGS") ($regs hook groups registered${bak:+; the old one is $(ki_tilde "$bak")})")
while IFS=$'\t' read -r id miss; do
  [[ -n $id ]] && S_SKIP+=("$id: needs $miss")
done < <(jq -r '.skipped[] | [.id, (.missing | join(" "))] | @tsv' <<<"$HOOKS")

# 7. The shared-rules blocks (R11, R12): INSTALL_CODEX_RULES set empty leaves Codex alone.
step=7
ki_block_body claude "$IH/core" "$SRC_KIT" "$IH" ${RULES[@]+"${RULES[@]}"} > "$SCRATCH/claude-body" ||
  ki_die "step $step: can't build the CLAUDE.md block"
ki_put_block "$HOME/.claude/CLAUDE.md" "$NAME" "$SCRATCH/claude-body" || ki_die "step $step: can't write ~/.claude/CLAUDE.md"
S_INST+=("$(ki_tilde "$HOME/.claude/CLAUDE.md") (the $NAME block)")
CODEX=""
ka_val CODEX INSTALL_CODEX_RULES
if [[ -n $CODEX ]]; then
  CODEX=$(ki_expand "$CODEX")
  ki_put_block "$CODEX" "$NAME" "$SCRATCH/codex-body" || ki_die "step $step: can't write $CODEX"
  S_INST+=("$(ki_tilde "$CODEX") (the $NAME block)")
fi
for item in ${EXTRA[@]+"${EXTRA[@]}"}; do
  [[ -z ${item#*'|'} ]] || continue
  XT=$(ki_expand "${item%%'|'*}")
  ki_put_block "$XT" "$NAME" "$SCRATCH/codex-body" || ki_die "step $step: can't write $XT"
  S_INST+=("$(ki_tilde "$XT") (the $NAME block)")
done

# 8. The summary (R5).
step=8
section() {  # section <heading> [<item>...]
  local h=$1; shift
  printf '%s\n' "$h"
  if (( $# )); then printf '  %s\n' "$@"; else printf '  none\n'; fi
}
mapfile -t WARN < <(ki_warnings)
ki_home_have "$PEND/install-home" || ki_die "step $step: $PEND/install-home lacks a saved edit"
printf 'kit-install: installed %s into %s\n' "$NAME" "$(ki_tilde "$IH")"
section "Installed:" ${S_INST[@]+"${S_INST[@]}"}
section "Kept (edited files it didn't overwrite):" ${S_KEPT[@]+"${S_KEPT[@]}"}
# The held copies go only once the edits are in pending and listed.
if section "Replaced (local edits saved):" ${S_HOME[@]+"${S_HOME[@]}"}; then
  for d in ${HOLD:+"$HOLD"} ${HOLDS[@]+"${HOLDS[@]}"}; do rm -rf -- "$d"; done
  HOLD="" HOLDS=()
fi
section "Pruned (no longer installed):" ${S_PRUNED[@]+"${S_PRUNED[@]}"}
section "Skipped hooks (their needs aren't set):" ${S_SKIP[@]+"${S_SKIP[@]}"}
section "Warnings:" ${WARN[@]+"${WARN[@]}"}
echo

# 9. The tools report (R36): its exit never changes the installer's.
step=9
kinfo tools || true
