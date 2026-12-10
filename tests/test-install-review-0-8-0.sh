#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is an adapter value and what stderr names: the installer expands it
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-8-0-install, the first review's fix round (findings F1, F2, F4, F5; R3, R4, R6, R11): regression cases for the
# installer. End to end: every run is the installer of a scratch kit built from a mock by if_kit, the key's lines passed
# as its arguments (tests/install-fixtures.sh), under a throwaway HOME (if_home), with stubs first on PATH and no
# network. The real HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no git history, and measures
# no time. The umask is 022 throughout, so a mode the installer doesn't set itself would show group and other bits.
#
# The contract:
#   F1 (R4: "for a block item, a target that isn't a readable regular file once its link is resolved (as for
#     CLAUDE.md)"): a block item whose target is a dangling symlink whose parent directory is missing
#     (~/xf01-link -> ~/xf01-nodir/RULES.md) is refused in the check phase: exit 1, the item named on stderr, nothing
#     written in HOME or the kit (if_snap before and after, mtimes included), TMPDIR empty. Both mocks.
#   F2 (R4, and the installer's "every check runs before the first write"): refused the same way, the item named:
#     - a target that is a strict ancestor of another item's target, in either order, with block and header items
#       (~/xa01| with ~/xa01/RULES.md|; ~/xb01| with ~/xb01/RULES.md|<header>; ~/xc01|<header> with ~/xc01/R.md|;
#       ~/xd01/R.md| listed before ~/xd01|);
#     - on a fresh HOME, a target equal to, or an ancestor of, a directory the installer creates or writes into:
#       ~/.claude, ~/.config and ~/.config/<KIT_NAME>, INSTALL_HOME and its parents, INSTALL_BIN, and (web: the
#       Codex file is ~/.codex/AGENTS.md) ~/.codex. Where an equal case is already refused today, it stays a
#       regression case.
#   F4 (R3: "the header's bytes, one blank line, then the Codex block's body"): a header with no final newline gives
#     the header's bytes, a newline, one blank line, then the body; a header ending in a newline gives the header's
#     bytes, one newline, then the body, exactly as before the fix. Both mocks.
#   F5 (R6's pending copies; the design's "Security and privacy"): after an install that keeps a file the user made
#     mode 600 (an agent on both mocks, a header item on web), ~/.config/<KIT_NAME>/pending is mode 700, and the kept
#     file's pending copy and its .diff have no group or other bits (stat -c %a). The same after a third install.
#   No regressions: the web mock's own item and a valid header item install (exit 0); targets that share a string
#     prefix with another target or an installer directory but aren't its ancestor (~/xs01| with ~/xs01x/R.md|,
#     ~/.loc|, ~/.cod|, ~/.conf|) install; a second install with nothing changed leaves every file and link under HOME
#     byte-identical (if_files, the settings backups aside; R11), kept files and pending copies included.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT CORE_HOME INSTALL_EXTRA_RULES
umask 022
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

if [[ -n "${IF_INSTALLER:-}" ]]; then [[ -f "$IF_INSTALLER" ]] && ok || { out="IF_INSTALLER=$IF_INSTALLER"; bad "IF_INSTALLER is a file"; }
elif [[ -x "$CORE/tools/kit-install.sh" ]]; then ok
else out="$CORE/tools/kit-install.sh"; bad "tools/kit-install.sh exists and is executable"; fi

# ---- helpers ---------------------------------------------------------------------------------------------------------
HDR_EOL=$'# Third tool rules (a synthetic header)\nRead by a synthetic tool before the shared rules.\n'
HDR_NOEOL='# Third tool rules (a synthetic header, no final newline)'
NAME="" IH="" PEND="" K="" nk=0
# kit <mock> [<INSTALL_EXTRA_RULES value>...]: a fresh scratch kit in K, built by if_kit with one key line per value,
# holding two header files: kit/h.md (ends in a newline) and kit/h-noeol.md (doesn't)
kit() {
  local m=$1 v
  local -a lines=()
  shift
  for v in "$@"; do lines+=("INSTALL_EXTRA_RULES=$v"); done
  nk=$((nk + 1)); K=$WORK/kits/$nk-$m
  rm -rf "$K"
  if_kit "$K" "$m" ${lines[@]+"${lines[@]}"} || { out=""; bad "$K: the scratch kit is built"; return 1; }
  printf '%s' "$HDR_EOL" > "$K/kit/h.md"
  printf '%s' "$HDR_NOEOL" > "$K/kit/h-noeol.md"
}
use() {  # use <home name> <web|workspace>: a fresh, empty HOME; sets the kit's paths under it
  if_home "$1"
  if [[ $2 == web ]]; then NAME=mock-web-kit IH="$HOME/.local/share/mock-web-kit"
  else NAME=mock-workspace-kit IH="$HOME/.local/share/mock-workspace-home"; fi
  PEND="$HOME/.config/$NAME/pending"
}
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
# state: every file and link under HOME, the settings backups aside (R11)
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
tmp_empty() { local left; left=$(if_tmp_left); if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: nothing left in TMPDIR"; fi; }
names() {  # names <label> <fixed string>...: stderr holds at least one of the strings
  local label=$1 s
  local -a pat=()
  shift
  for s in "$@"; do pat+=(-e "$s"); done
  if grep -qF "${pat[@]}" <<<"$IF_ERR"; then ok
  else out="wanted one of: $*"$'\n'"stderr: $IF_ERR"; bad "$label"; fi
}
# refuse <label> <named> <named2|-> : run the installer of K under HOME, which must refuse in the check phase: exit 1,
# <named> (or <named2>) on stderr as a fixed string, nothing written in HOME or the kit, TMPDIR empty
refuse() {
  local label=$1 n1=$2 n2=$3 before after
  local -a nm=("$n1")
  [[ $n2 == - ]] || nm+=("$n2")
  before=$(if_snap "$HOME" "$K")
  if_install "$K"
  code "$label: exit 1" 1
  names "$label: names the item on stderr" "${nm[@]}"
  after=$(if_snap "$HOME" "$K")
  same "$label: writes nothing in HOME or the kit (refused before the first write)" "$before" "$after"
  [[ ! -e $HOME/.claude/settings.json ]] && ok || { out=""; bad "$label: settings.json not written"; }
  tmp_empty "$label"
}
installs() {  # installs <label>: the installer of K exits 0
  if_install "$K"
  code "$1: exit 0" 0
  (( rc == 0 )) || { out=$IF_ERR; bad "$1: stderr"; }
}
nogo() {  # nogo <label> <file>: <file> is a regular file with no group or other permission bits
  local m
  if [[ -f $2 && ! -L $2 ]]; then
    m=$(stat -c %a -- "$2") || { out=""; bad "$1: stat"; return; }
    if (( (8#$m & 8#077) == 0 )); then ok; else out="mode $m: $2"; bad "$1"; fi
  else out="no file $2"; bad "$1"; fi
}
mode_is() {  # mode_is <label> <path> <mode>
  local m
  m=$(stat -c %a -- "$2" 2>/dev/null) || m="absent"
  eq "$1" "$m" "$3"
}
# body <out> [<rules path>...]: the Codex block's body B, from the installed copy under IH (ki_block_body is locked)
body() {
  local o=$1 kp
  shift
  kp=$(cd -P -- "$K" && pwd -P) || return 1
  env -u CORE_HOME -u KIT_ADAPTER bash -c '. "$1/lib/install/rules.sh" || exit 9
    ih=$2 kit=$3; shift 3; ki_block_body codex "$ih/core" "$kit" "$ih" "$@"' _ "$CORE" "$IH" "$kp" "$@" > "$o"
}
files_eq() {  # files_eq <label> <wanted file> <got file>
  if [[ -f $3 && ! -L $3 ]] && cmp -s -- "$2" "$3"; then ok
  else out=$( { diff -- "$2" "$3" 2>&1; printf -- '--- first lines of the placed file:\n'; head -n 3 -- "$3" 2>&1; } | head -n 24)
    bad "$1"; fi
}

# ---- F1: a block item over a dangling link whose parent is missing ----------------------------------------------------
for M in web workspace; do
  kit "$M" "~/xf01-link|" || continue
  use "f1-$M" "$M"
  ln -s -- "$HOME/xf01-nodir/RULES.md" "$HOME/xf01-link"
  refuse "F1 $M: a block item over a dangling link with a missing parent" "~/xf01-link|" -
  [[ ! -e $HOME/xf01-nodir ]] && ok || { out=""; bad "F1 $M: the link's missing parent isn't made"; }
done

# ---- F2: a target that is a strict ancestor of another item's target --------------------------------------------------
for M in web workspace; do
  kit "$M" "~/xa01|" "~/xa01/RULES.md|" || continue
  use "f2a-$M" "$M"
  refuse "F2 $M: ~/xa01| with ~/xa01/RULES.md| (two block items)" "~/xa01|" "~/xa01/RULES.md|"

  kit "$M" "~/xb01|" "~/xb01/RULES.md|@KIT@/kit/h.md" || continue
  use "f2b-$M" "$M"
  refuse "F2 $M: ~/xb01| with ~/xb01/RULES.md|<header>" "~/xb01|" "~/xb01/RULES.md|"
done

kit web "~/xc01|@KIT@/kit/h.md" "~/xc01/R.md|"
use f2c web
refuse "F2 web: ~/xc01|<header> with ~/xc01/R.md|" "~/xc01|" "~/xc01/R.md|"

kit web "~/xd01/R.md|" "~/xd01|"
use f2d web
refuse "F2 web: ~/xd01/R.md| listed before its ancestor ~/xd01|" "~/xd01|" "~/xd01/R.md|"

kit web "~/xe01/a/b/R.md|@KIT@/kit/h.md" "~/xe01|@KIT@/kit/h.md"
use f2e web
refuse "F2 web: two header items, ~/xe01| two levels above the other" "~/xe01|" "~/xe01/a/b/R.md|"

# ---- F2: a target equal to, or an ancestor of, a directory the installer creates or writes into -----------------------
for M in web workspace; do
  if [[ $M == web ]]; then ihr=.local/share/mock-web-kit; else ihr=.local/share/mock-workspace-home; fi
  kn=mock-$M-kit
  for v in "~/.claude|" "~/.config|" "~/.config/$kn|" "~/.local|" "~/.local/share|" "~/$ihr|" "~/.local/bin|"; do
    kit "$M" "$v" || continue
    use "f2dir-$nk" "$M"
    refuse "F2 $M: $v on a fresh HOME (an installer directory or its ancestor)" "$v" -
  done
  if [[ $M == web ]]; then
    kit web "~/.codex|" || continue
    use "f2dir-$nk" web
    refuse "F2 web: ~/.codex| on a fresh HOME (the Codex file's directory)" "~/.codex|" -
    kit web "~/.claude|@KIT@/kit/h.md" || continue
    use "f2dir-$nk" web
    refuse "F2 web: ~/.claude|<header> on a fresh HOME" "~/.claude|" -
  fi
done

# ---- F4: the header item's bytes, with and without a final newline ----------------------------------------------------
for M in web workspace; do
  kit "$M" "~/xh01/EOL.md|@KIT@/kit/h.md" "~/xh01/NOEOL.md|@KIT@/kit/h-noeol.md" || continue
  use "f4-$M" "$M"
  installs "F4 $M: two header items"
  if [[ $M == web ]]; then body "$WORK/B" "$(cd -P -- "$K" && pwd -P)/kit/rules.md"; else body "$WORK/B"; fi
  [[ -s $WORK/B ]] && ok || { out=""; bad "F4 $M: the Codex body is computed"; }
  { printf '%s' "$HDR_EOL"; printf '\n'; cat -- "$WORK/B"; } > "$WORK/want-eol"
  { printf '%s' "$HDR_NOEOL"; printf '\n\n'; cat -- "$WORK/B"; } > "$WORK/want-noeol"
  files_eq "F4 $M: a header ending in a newline: its bytes, one blank line, the body (as before)" "$WORK/want-eol" "$HOME/xh01/EOL.md"
  files_eq "F4 $M: a header with no final newline: its bytes, a newline, one blank line, the body" "$WORK/want-noeol" "$HOME/xh01/NOEOL.md"
  l2=$(sed -n 2p -- "$HOME/xh01/NOEOL.md" 2>/dev/null)
  eq "F4 $M: line 2 of the no-newline header's file is blank" "$l2" ""
  s1=$(state)
  installs "F4 $M: again, nothing changed"
  same "F4 $M: R11: every file and link under HOME byte-identical" "$s1" "$(state)"
done

# ---- F5: the pending tree's modes -------------------------------------------------------------------------------------
for M in web workspace; do
  if [[ $M == web ]]; then kit web "~/xm01/R.md|@KIT@/kit/h.md" || continue; else kit workspace || continue; fi
  use "f5-$M" "$M"
  installs "F5 $M: fresh"
  AG=$(find "$HOME/.claude/agents" -name '*.md' -type f 2>/dev/null | LC_ALL=C sort | head -n 1)
  [[ -n $AG ]] || { out=$(find "$HOME/.claude" 2>&1 | head); bad "F5 $M: an agent was placed"; continue; }
  printf 'a private, synthetic user note\n' >> "$AG"; chmod 600 -- "$AG"
  rels=(".claude/agents/${AG##*/}")
  if [[ $M == web ]]; then
    printf 'another private, synthetic note\n' >> "$HOME/xm01/R.md"; chmod 600 -- "$HOME/xm01/R.md"
    rels+=(xm01/R.md)
  fi
  for run in 2 3; do
    installs "F5 $M run $run"
    mode_is "F5 $M run $run: ~/.config/$NAME/pending is mode 700" "$PEND" 700
    for r in "${rels[@]}"; do
      nogo "F5 $M run $run: the pending copy of ~/$r (mode 600) isn't readable by group or others" "$PEND/$r"
      nogo "F5 $M run $run: the diff of ~/$r (mode 600) isn't readable by group or others" "$PEND/$r.diff"
      d=$(cat -- "$PEND/$r.diff" 2>/dev/null)
      grep -qF 'private, synthetic' <<<"$d" && ok || { out=$d; bad "F5 $M run $run: the diff of ~/$r quotes the edit"; }
    done
    [[ $run == 2 ]] && s2=$(state)
  done
  same "F5 $M: R11: run 3, nothing changed, leaves every file and link under HOME as run 2 did" "$s2" "$(state)"
done

# ---- no regressions ---------------------------------------------------------------------------------------------------
kit web
use nr-web web
installs "no regression web: the mock's own item"
grep -qxF -- "<!-- $NAME:begin -->" "$HOME/.mock-web-rules/RULES.md" 2>/dev/null && ok ||
  { out=$(cat -- "$HOME/.mock-web-rules/RULES.md" 2>&1 | head); bad "no regression web: the mock's item holds the kit's block"; }
s1=$(state)
installs "no regression web: again, nothing changed"
same "no regression web: R11: every file and link under HOME byte-identical" "$s1" "$(state)"

for M in web workspace; do
  kit "$M" "~/xs01|" "~/xs01x/R.md|" "~/.loc|" "~/.cod|" "~/.conf|" "~/.clau|@KIT@/kit/h.md" "~/xt01/R.md|@KIT@/kit/h.md" || continue
  use "nr-prefix-$M" "$M"
  installs "no regression $M: string prefixes that aren't ancestors, and a header item"
  for f in xs01 xs01x/R.md .loc .cod .conf; do
    grep -qxF -- "<!-- $NAME:begin -->" "$HOME/$f" 2>/dev/null && ok || { out=""; bad "no regression $M: ~/$f holds the kit's block"; }
  done
  for f in .clau xt01/R.md; do
    l1=$(head -n 1 -- "$HOME/$f" 2>/dev/null)
    eq "no regression $M: ~/$f is the header item's file (its first line is the header's)" "$l1" "${HDR_EOL%%$'\n'*}"
  done
  s1=$(state)
  installs "no regression $M: again, nothing changed"
  same "no regression $M: R11: every file and link under HOME byte-identical" "$s1" "$(state)"
done

finish
