#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is an adapter value and what stderr names: the installer expands it
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and the chmod wrapper's body
# core-0-8-0-install, the second review round of the fix round (findings R2-T2-1, R2-T4-1 to R2-T4-4; R3, R4, R6, R11):
# regression cases for the installer. End to end: every run is the installer of a scratch kit built from a mock by
# if_kit, the key's lines passed as its arguments (tests/install-fixtures.sh), under a throwaway HOME (if_home), with
# stubs first on PATH and no network. The real HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no
# git history, and measures no time. The umask is 022 throughout, so a mode the installer doesn't set itself would show
# group and other bits.
#
# The contract:
#   R2-T2-1 (R6's pending copies; the design's "Security and privacy"): when chmod fails on the installer's scratch
#     tree (simulated by a chmod wrapper first on PATH that refuses any path under the installer's TMPDIR and passes
#     everything else to the real chmod), an install that keeps a file the user made mode 600 never finishes with a
#     group- or other-readable pending tree. Either it dies (exit 1, naming pending on stderr), or the result is still
#     private: ~/.config/<KIT_NAME>/pending mode 700, and no file under it with a group or other bit. Either way, no
#     pending* entry under ~/.config/<KIT_NAME> with a group or other bit, and no pending.new.* or pending.old.* left.
#     Both mocks.
#   R2-T4-1 (R4: "a target equal to ~/.claude/CLAUDE.md, ~/.claude/settings.json or the INSTALL_CODEX_RULES file"): a
#     block item ~/lnk| whose target is a symlink whose text ends in a slash, pointing at ~/.claude/settings.json/,
#     ~/.claude/CLAUDE.md/ (both mocks) or ~/.codex/AGENTS.md/ (web: the Codex file), on a HOME where the parent
#     directory exists and the protected file doesn't yet, is refused in the check phase: exit 1, the item named on
#     stderr, nothing written in HOME or the kit (if_snap before and after, mtimes included), TMPDIR empty.
#   R2-T4-2 (R4, and the installer's "every check runs before the first write"): a target below a file the installer
#     writes, on a fresh HOME, is refused the same way: header and block forms of ~/.claude/CLAUDE.md/x and
#     ~/.claude/settings.json/x (both mocks), and of ~/.codex/AGENTS.md/x (web).
#   R2-T4-3 (R4, the same): refused the same way on a fresh HOME: a block item over a link ~/lnk -> ~/.config/ (an
#     ancestor of ~/.config/<KIT_NAME>); ~/lnk| over a link to ~/newdir/ together with ~/newdir/R.md|<header>, in both
#     orders (an ancestor of another item's target). Both mocks.
#   R2-T4-4 (R3: "the header's bytes, one blank line, then the Codex block's body"): a header whose last byte is NUL
#     gives the header's bytes, a newline, one blank line, then the body, and stderr holds no "null byte" warning.
#     Both mocks.
#   No regressions: the web mock's own item installs; ~/.clau|<header>, ~/.cod|, ~/.conf|, ~/.loc|,
#     ~/.config/other-kit/R.md| and ~/.claude/EXTRA.md| install; a block item over a plain symlink to a readable
#     regular file under HOME installs; a second install with nothing changed leaves every file and link under HOME
#     byte-identical (if_files, the settings backups aside; R11). Both mocks.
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
HDR_EOL=$'# Fourth tool rules (a synthetic header)\nRead by a synthetic tool before the shared rules.\n'
NAME="" IH="" CFG="" PEND="" K="" nk=0
# kit <mock> [<INSTALL_EXTRA_RULES value>...]: a fresh scratch kit in K, built by if_kit with one key line per value,
# holding two header files: kit/h.md (ends in a newline) and kit/h-nul.md (its last byte is NUL)
kit() {
  local m=$1 v
  local -a lines=()
  shift
  for v in "$@"; do lines+=("INSTALL_EXTRA_RULES=$v"); done
  nk=$((nk + 1)); K=$WORK/kits/$nk-$m
  rm -rf "$K"
  if_kit "$K" "$m" ${lines[@]+"${lines[@]}"} || { out=""; bad "$K: the scratch kit is built"; return 1; }
  printf '%s' "$HDR_EOL" > "$K/kit/h.md"
  printf '# NUL title\0' > "$K/kit/h-nul.md"
}
use() {  # use <home name> <web|workspace>: a fresh, empty HOME; sets the kit's paths under it
  if_home "$1"
  if [[ $2 == web ]]; then NAME=mock-web-kit IH="$HOME/.local/share/mock-web-kit"
  else NAME=mock-workspace-kit IH="$HOME/.local/share/mock-workspace-home"; fi
  CFG="$HOME/.config/$NAME"
  PEND="$CFG/pending"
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
  else out=$( { diff -- "$2" "$3" 2>&1; printf -- '--- first bytes of the placed file:\n'; head -c 48 -- "$3" 2>&1 | od -An -c; } | head -n 24)
    bad "$1"; fi
}
marked() {  # marked <label> <file>: <file> holds the kit's begin marker on a line of its own
  grep -qxF -- "<!-- $NAME:begin -->" "$2" 2>/dev/null && ok || { out=$(head -n 5 -- "$2" 2>&1); bad "$1"; }
}

# A chmod that refuses any path under the installer's TMPDIR (a scratch filesystem that refuses chmod) and passes every
# other call to the real chmod. Each refusal is logged to FCHMOD_LOG, shown on failure.
FCHMOD_DIR=$WORK/failing-chmod
FCHMOD_LOG=$WORK/failing-chmod.log
mk_failing_chmod() {
  local real tp
  real=$(command -v chmod) || return 1
  mkdir -p "$FCHMOD_DIR" "$IF_TMP" || return 1
  tp=$(cd -P -- "$IF_TMP" && pwd -P) || return 1
  {
    printf '#!/usr/bin/env bash\n'
    printf 't1=%q t2=%q log=%q\n' "$IF_TMP" "$tp" "$FCHMOD_LOG"
    printf 'for a in "$@"; do\n'
    printf '  case $a in "$t1"/*|"$t2"/*)\n'
    printf '    printf "chmod %%s\\n" "$*" >> "$log"\n'
    printf '    printf "chmod: changing permissions of %%s: Operation not permitted\\n" "$a" >&2; exit 1 ;;\n'
    printf '  esac\n'
    printf 'done\n'
    printf 'exec %q "$@"\n' "$real"
  } > "$FCHMOD_DIR/chmod" || return 1
  "$real" 755 "$FCHMOD_DIR/chmod"
}
mk_failing_chmod || { out=""; bad "the failing chmod wrapper is written"; }

# ---- R2-T2-1: the pending tree stays private when chmod fails on the scratch tree ------------------------------------
for M in web workspace; do
  if [[ $M == web ]]; then kit web "~/xp01/R.md|@KIT@/kit/h.md" || continue; else kit workspace || continue; fi
  use "r2t2-$M" "$M"
  installs "R2-T2-1 $M: fresh"
  AG=$(find "$HOME/.claude/agents" -name '*.md' -type f 2>/dev/null | LC_ALL=C sort | head -n 1)
  [[ -n $AG ]] || { out=$(find "$HOME/.claude" 2>&1 | head); bad "R2-T2-1 $M: an agent was placed"; continue; }
  printf 'a private, synthetic user note\n' >> "$AG"; chmod 600 -- "$AG"
  if [[ $M == web ]]; then printf 'another private, synthetic note\n' >> "$HOME/xp01/R.md"; chmod 600 -- "$HOME/xp01/R.md"; fi
  : > "$FCHMOD_LOG"
  if_install_with "PATH=$FCHMOD_DIR:$PATH" -- "$K"
  flog=$(cat -- "$FCHMOD_LOG" 2>/dev/null)
  lbl="R2-T2-1 $M: chmod failing on the scratch tree"
  if [[ $rc == 0 ]]; then
    m=$(stat -c %a -- "$PEND" 2>/dev/null) || m=absent
    out="rc=$rc; refused chmods: ${flog:-none}"$'\n'"stderr: $IF_ERR"
    eq "$lbl: the install finished, so ~/.config/$NAME/pending is mode 700" "$m" 700
    open=$(find "$PEND" -type f -perm /077 -printf '%m %P\n' 2>&1)
    [[ -z $open ]] && ok || { out="files with group or other bits:"$'\n'"$open"$'\n'"refused chmods: ${flog:-none}"; bad "$lbl: the install finished, so no file under pending has a group or other bit"; }
  else
    out="stderr: $IF_ERR"
    code "$lbl: the install refused, so it exits 1" 1
    grep -qF pending <<<"$IF_ERR" && ok || bad "$lbl: the install refused, so stderr names pending"
  fi
  exposed=$(find "$CFG" -maxdepth 1 -name 'pending*' -perm /077 -printf '%m %P\n' 2>&1)
  if [[ -d $PEND ]]; then exposed+=${exposed:+$'\n'}$(find "$PEND" -type f -perm /077 -printf '%m pending/%P\n' 2>&1); fi
  [[ -z $exposed ]] && ok || { out="rc=$rc"$'\n'"$exposed"$'\n'"refused chmods: ${flog:-none}"; bad "$lbl: nothing named pending* under ~/.config/$NAME, nor any pending file, is group- or other-accessible"; }
  left=$(find "$CFG" -maxdepth 1 \( -name 'pending.new.*' -o -name 'pending.old.*' \) 2>&1)
  [[ -z $left ]] && ok || { out=$left; bad "$lbl: no pending.new.* or pending.old.* left"; }
done

# ---- R2-T4-1: a block item over a link whose text ends in a slash, to a file the installer writes ---------------------
for M in web workspace; do
  for f in settings.json CLAUDE.md; do
    kit "$M" "~/lnk|" || continue
    use "r2t4-1-$nk" "$M"
    mkdir -p "$HOME/.claude"; ln -s -- "$HOME/.claude/$f/" "$HOME/lnk"
    refuse "R2-T4-1 $M: ~/lnk| over ~/lnk -> ~/.claude/$f/ (~/.claude exists, $f doesn't)" "~/lnk" "$HOME/lnk"
  done
done
kit web "~/lnk|" && {
  use "r2t4-1-$nk" web
  mkdir -p "$HOME/.codex"; ln -s -- "$HOME/.codex/AGENTS.md/" "$HOME/lnk"
  refuse "R2-T4-1 web: ~/lnk| over ~/lnk -> ~/.codex/AGENTS.md/ (~/.codex exists, the Codex file doesn't)" "~/lnk" "$HOME/lnk"
}
kit web "~/lnk|" && {
  use "r2t4-1-$nk" web
  mkdir -p "$HOME/.claude"; ln -s -- ".claude/settings.json/" "$HOME/lnk"
  refuse "R2-T4-1 web: ~/lnk| over a relative ~/lnk -> .claude/settings.json/" "~/lnk" "$HOME/lnk"
}

# ---- R2-T4-2: a target below a file the installer writes, on a fresh HOME --------------------------------------------
for M in web workspace; do
  for t in "~/.claude/CLAUDE.md/x" "~/.claude/settings.json/x"; do
    for h in "" "@KIT@/kit/h.md"; do
      kit "$M" "$t|$h" || continue
      use "r2t4-2-$nk" "$M"
      refuse "R2-T4-2 $M: $t|${h:+<header>} on a fresh HOME" "$t" -
      [[ ! -e $HOME/.claude/CLAUDE.md && ! -e $HOME/.claude/settings.json ]] && ok ||
        { out=$(ls -la "$HOME/.claude" 2>&1); bad "R2-T4-2 $M: $t|${h:+<header>}: neither CLAUDE.md nor settings.json is made"; }
    done
  done
done
for h in "" "@KIT@/kit/h.md"; do
  kit web "~/.codex/AGENTS.md/x|$h" || continue
  use "r2t4-2-$nk" web
  refuse "R2-T4-2 web: ~/.codex/AGENTS.md/x|${h:+<header>} on a fresh HOME (below the Codex file)" "~/.codex/AGENTS.md/x" -
  [[ ! -e $HOME/.codex/AGENTS.md ]] && ok || { out=$(ls -la "$HOME/.codex" 2>&1); bad "R2-T4-2 web: the Codex file isn't made a directory"; }
done

# ---- R2-T4-3: trailing-slash links past the ancestor checks -----------------------------------------------------------
for M in web workspace; do
  kit "$M" "~/lnk|" || continue
  use "r2t4-3a-$M" "$M"
  ln -s -- "$HOME/.config/" "$HOME/lnk"
  refuse "R2-T4-3 $M: ~/lnk| over ~/lnk -> ~/.config/ on a fresh HOME" "~/lnk" "$HOME/lnk"

  kit "$M" "~/lnk|" "~/newdir/R.md|@KIT@/kit/h.md" || continue
  use "r2t4-3b-$M" "$M"
  ln -s -- "$HOME/newdir/" "$HOME/lnk"
  refuse "R2-T4-3 $M: ~/lnk| (-> ~/newdir/) listed before ~/newdir/R.md|<header>" "~/lnk" "~/newdir/R.md"

  kit "$M" "~/newdir/R.md|@KIT@/kit/h.md" "~/lnk|" || continue
  use "r2t4-3c-$M" "$M"
  ln -s -- "$HOME/newdir/" "$HOME/lnk"
  refuse "R2-T4-3 $M: ~/newdir/R.md|<header> listed before ~/lnk| (-> ~/newdir/)" "~/lnk" "~/newdir/R.md"
done

# ---- R2-T4-4: a header whose last byte is NUL -------------------------------------------------------------------------
for M in web workspace; do
  kit "$M" "~/xn01/N.md|@KIT@/kit/h-nul.md" || continue
  use "r2t4-4-$M" "$M"
  installs "R2-T4-4 $M: a header item whose header ends in NUL"
  if [[ $M == web ]]; then body "$WORK/B" "$(cd -P -- "$K" && pwd -P)/kit/rules.md"; else body "$WORK/B"; fi
  [[ -s $WORK/B ]] && ok || { out=""; bad "R2-T4-4 $M: the Codex body is computed"; }
  { cat -- "$K/kit/h-nul.md"; printf '\n\n'; cat -- "$WORK/B"; } > "$WORK/want-nul"
  files_eq "R2-T4-4 $M: the header's bytes (NUL last), a newline, one blank line, the body" "$WORK/want-nul" "$HOME/xn01/N.md"
  if grep -qiF 'null byte' <<<"$IF_ERR"; then out="stderr: $IF_ERR"; bad "R2-T4-4 $M: no 'ignored null byte' warning on stderr"; else ok; fi
done

# ---- no regressions ---------------------------------------------------------------------------------------------------
kit web
use nr-web web
installs "no regression web: the mock's own item"
marked "no regression web: the mock's item holds the kit's block" "$HOME/.mock-web-rules/RULES.md"
s1=$(state)
installs "no regression web: again, nothing changed"
same "no regression web: R11: every file and link under HOME byte-identical" "$s1" "$(state)"

for M in web workspace; do
  kit "$M" "~/.clau|@KIT@/kit/h.md" "~/.cod|" "~/.conf|" "~/.loc|" "~/.config/other-kit/R.md|" "~/.claude/EXTRA.md|" || continue
  use "nr-near-$M" "$M"
  installs "no regression $M: ~/.clau|<header>, ~/.cod|, ~/.conf|, ~/.loc|, ~/.config/other-kit/R.md|, ~/.claude/EXTRA.md|"
  for f in .cod .conf .loc .config/other-kit/R.md .claude/EXTRA.md; do
    marked "no regression $M: ~/$f holds the kit's block" "$HOME/$f"
  done
  l1=$(head -n 1 -- "$HOME/.clau" 2>/dev/null)
  eq "no regression $M: ~/.clau is the header item's file (its first line is the header's)" "$l1" "${HDR_EOL%%$'\n'*}"
  s1=$(state)
  installs "no regression $M: again, nothing changed"
  same "no regression $M: R11: every file and link under HOME byte-identical" "$s1" "$(state)"

  kit "$M" "~/lk|" || continue
  use "nr-link-$M" "$M"
  if_put "$HOME/rd/R.md" "# my own synthetic rules" "keep this line"
  ln -s -- "$HOME/rd/R.md" "$HOME/lk"
  installs "no regression $M: a block item over a plain symlink to a readable regular file under HOME"
  marked "no regression $M: the linked file holds the kit's block" "$HOME/rd/R.md"
  grep -qxF 'keep this line' "$HOME/rd/R.md" 2>/dev/null && ok || { out=$(head -n 5 -- "$HOME/rd/R.md" 2>&1); bad "no regression $M: the linked file keeps the user's lines"; }
  s1=$(state)
  installs "no regression $M: over a link, again, nothing changed"
  same "no regression $M: over a link, R11: every file and link under HOME byte-identical" "$s1" "$(state)"
done

finish
