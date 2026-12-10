#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is an adapter value and what stderr names: the installer expands it
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold the wrappers' bodies and an awk program
# core-0-8-0-install, the third review round of the fix round (findings R3-1 and R3-2; R4, R6, R9, R11): regression
# cases for the installer. End to end: every run is the installer of a scratch kit built from a mock by if_kit, the
# key's lines passed as its arguments (tests/install-fixtures.sh), under a throwaway HOME (if_home), with stubs first on
# PATH and no network. The real HOME, bwrap and semgrep are never touched. Synthetic data only. Needs no git history,
# and measures no time. The umask is 022 throughout, so a mode the installer doesn't set itself shows group and other
# bits.
#
# The contract:
#   R3-1 (R4: "a target equal to ~/.claude/CLAUDE.md, ~/.claude/settings.json or the INSTALL_CODEX_RULES file"): the
#     protected file is itself a link whose text ends in a slash (~/.claude/CLAUDE.md -> ~/shared.md/), or a chain of
#     links with a slash at either hop, or relative link text ending in a slash, so the installer would really write
#     ~/shared.md (it writes CLAUDE.md and the Codex file through readlink -f). An item naming that file, ~/shared.md|
#     (a block item) or ~/shared.md|<header> (a header item), is refused in the check phase: exit 1, the item named on
#     stderr, nothing written in HOME or the kit (if_snap before and after, mtimes included), TMPDIR empty. With and
#     without an existing ~/shared.md. Both mocks for CLAUDE.md; the web mock for its Codex file (~/.codex/AGENTS.md ->
#     ~/c.md/, item ~/c.md|). The same HOMEs without the item install (checked by hand before these cases were
#     written), so each case refuses because of the item or not at all.
#     Controls, refused today and to stay refused: the same links without the slash (E5 in the review).
#   R3-2 (R6's pending copies, the design's "Security and privacy"): with chmod failing on the installer's scratch tree
#     (a chmod wrapper first on PATH that refuses any path under the installer's TMPDIR), no moment of an install that
#     keeps a file the user made mode 600 leaves a pending copy, a diff or a pending.new.* directory under
#     ~/.config/<KIT_NAME> that group or other can reach: an entry with a group or other bit, every directory above it
#     inside its pending* tree traversable by group or other. Wrappers for cp, mv and chmod, first on PATH, run the
#     real command and then record the mode of every entry under ~/.config/<KIT_NAME> whose top-level name holds
#     "pending"; the record must show the new pending copy at least once (so the wrappers saw the copy at all). A
#     directory a fix keeps inside a private holder (mode 700) isn't reachable, so it isn't exposed. At the end: either
#     the install finished with ~/.config/<KIT_NAME>/pending mode 700, the kept copy and its diff there, and nothing
#     under it with a group or other bit; or it died (exit 1, naming pending on stderr). No pending.new.* or
#     pending.old.* left either way. Both mocks.
#   No regressions: the web mock's own item installs; a block item over a plain symlink to a readable regular file
#     installs; an item beside a CLAUDE.md that is a plain link (no slash) to another file installs; a second install
#     with nothing changed, kept files and pending copies present, leaves every file and link under HOME byte-identical
#     (if_files, the settings backups aside; R11); a kept file's pending copy and diff are private at the end. Both
#     mocks.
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
HDR=$'# Fifth tool rules (a synthetic header)\nRead by a synthetic tool before the shared rules.\n'
NAME="" CFG="" PEND="" K="" nk=0
# kit <mock> [<INSTALL_EXTRA_RULES value>...]: a fresh scratch kit in K, built by if_kit with one key line per value,
# holding the header file kit/h.md
kit() {
  local m=$1 v
  local -a lines=()
  shift
  for v in "$@"; do lines+=("INSTALL_EXTRA_RULES=$v"); done
  nk=$((nk + 1)); K=$WORK/kits/$nk-$m
  rm -rf "$K"
  if_kit "$K" "$m" ${lines[@]+"${lines[@]}"} || { out=""; bad "$K: the scratch kit is built"; return 1; }
  printf '%s' "$HDR" > "$K/kit/h.md"
}
use() {  # use <home name> <web|workspace>: a fresh, empty HOME; sets the kit's paths under it
  if_home "$1"
  if [[ $2 == web ]]; then NAME="mock-web-kit"; else NAME="mock-workspace-kit"; fi
  CFG="$HOME/.config/$NAME"
  PEND="$CFG/pending"
}
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
# state: every file and link under HOME, the settings backups aside (R11)
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
tmp_empty() { local left; left=$(if_tmp_left); if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: nothing left in TMPDIR"; fi; }
# refuse <label> <named>: run the installer of K under HOME, which must refuse in the check phase: exit 1, <named> on
# stderr as a fixed string, nothing written in HOME or the kit, TMPDIR empty
refuse() {
  local label=$1 named=$2 before after
  before=$(if_snap "$HOME" "$K")
  if_install "$K"
  out="stderr: $IF_ERR"
  code "$label: exit 1" 1
  if grep -qF -- "$named" <<<"$IF_ERR"; then ok; else out="wanted: $named"$'\n'"stderr: $IF_ERR"; bad "$label: names the item on stderr"; fi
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
marked() {  # marked <label> <file>: <file> holds the kit's begin marker on a line of its own
  grep -qxF -- "<!-- $NAME:begin -->" "$2" 2>/dev/null && ok || { out=$(head -n 5 -- "$2" 2>&1); bad "$1"; }
}
# shape <name>: makes ~/.claude/CLAUDE.md (or, for codex-*, ~/.codex/AGENTS.md) a link of that shape under HOME.
# *-file: the file at the link's end exists (a synthetic "mine" line); otherwise it doesn't.
shape() {
  local s=$1
  mkdir -p "$HOME/.claude" "$HOME/.codex"
  case $s in *-file) printf 'mine (synthetic)\n' > "$HOME/shared.md"; printf 'mine (synthetic)\n' > "$HOME/c.md" ;; esac
  case $s in
    slash | slash-file) ln -s -- "$HOME/shared.md/" "$HOME/.claude/CLAUDE.md" ;;
    rel-slash) ln -s -- "../shared.md/" "$HOME/.claude/CLAUDE.md" ;;
    chain | chain-file) ln -s -- "$HOME/shared.md" "$HOME/l2"; ln -s -- "$HOME/l2/" "$HOME/.claude/CLAUDE.md" ;;
    chain-tail | chain-tail-file) ln -s -- "$HOME/shared.md/" "$HOME/l2"; ln -s -- "$HOME/l2" "$HOME/.claude/CLAUDE.md" ;;
    codex-slash | codex-slash-file) ln -s -- "$HOME/c.md/" "$HOME/.codex/AGENTS.md" ;;
    codex-chain) ln -s -- "$HOME/c.md" "$HOME/l2"; ln -s -- "$HOME/l2/" "$HOME/.codex/AGENTS.md" ;;
    noslash | noslash-file) ln -s -- "$HOME/shared.md" "$HOME/.claude/CLAUDE.md" ;;
    chain-noslash) ln -s -- "$HOME/shared.md" "$HOME/l2"; ln -s -- "$HOME/l2" "$HOME/.claude/CLAUDE.md" ;;
    codex-noslash) ln -s -- "$HOME/c.md" "$HOME/.codex/AGENTS.md" ;;
    *) printf 'shape: no shape %s\n' "$s" >&2; return 1 ;;
  esac
}
describe() {  # describe <shape>: the link, for the case's label
  case $1 in
    slash) echo "~/.claude/CLAUDE.md -> ~/shared.md/ (no ~/shared.md)" ;;
    slash-file) echo "~/.claude/CLAUDE.md -> ~/shared.md/ (~/shared.md an existing file)" ;;
    rel-slash) echo "~/.claude/CLAUDE.md -> ../shared.md/ (relative, no ~/shared.md)" ;;
    chain) echo "~/.claude/CLAUDE.md -> ~/l2/ -> ~/shared.md (no ~/shared.md)" ;;
    chain-file) echo "~/.claude/CLAUDE.md -> ~/l2/ -> ~/shared.md (an existing file)" ;;
    chain-tail) echo "~/.claude/CLAUDE.md -> ~/l2 -> ~/shared.md/ (no ~/shared.md)" ;;
    chain-tail-file) echo "~/.claude/CLAUDE.md -> ~/l2 -> ~/shared.md/ (an existing file)" ;;
    codex-slash) echo "the Codex file ~/.codex/AGENTS.md -> ~/c.md/ (no ~/c.md)" ;;
    codex-slash-file) echo "the Codex file ~/.codex/AGENTS.md -> ~/c.md/ (~/c.md an existing file)" ;;
    codex-chain) echo "the Codex file ~/.codex/AGENTS.md -> ~/l2/ -> ~/c.md (no ~/c.md)" ;;
    noslash) echo "~/.claude/CLAUDE.md -> ~/shared.md (no slash, no ~/shared.md)" ;;
    noslash-file) echo "~/.claude/CLAUDE.md -> ~/shared.md (no slash, an existing file)" ;;
    chain-noslash) echo "~/.claude/CLAUDE.md -> ~/l2 -> ~/shared.md (no slash at either hop)" ;;
    codex-noslash) echo "the Codex file ~/.codex/AGENTS.md -> ~/c.md (no slash)" ;;
  esac
}

# ---- R3-1: the protected file behind a link whose text ends in a slash ---------------------------------------------
# case_r31 <tag> <mock> <shape> <target, as in the item>: a block item and a header item over the shape, each refused
case_r31() {
  local tag=$1 m=$2 s=$3 t=$4 h kind
  for h in "" "@KIT@/kit/h.md"; do
    kind=block; [[ -z $h ]] || kind=header
    kit "$m" "$t|$h" || continue
    use "r31-$nk" "$m"
    shape "$s" || { out=""; bad "$tag $m: the shape $s is made"; continue; }
    refuse "$tag $m: $(describe "$s"), with the $kind item $t|${h:+<header>}" "$t|"
  done
}
for M in web workspace; do
  case_r31 "R3-1 E1" "$M" slash "~/shared.md"
  case_r31 "R3-1 E1x" "$M" slash-file "~/shared.md"
  case_r31 "R3-1 E1r" "$M" rel-slash "~/shared.md"
  case_r31 "R3-1 E3" "$M" chain "~/shared.md"
  case_r31 "R3-1 E3x" "$M" chain-file "~/shared.md"
  case_r31 "R3-1 E3t" "$M" chain-tail "~/shared.md"
  case_r31 "R3-1 E3tx" "$M" chain-tail-file "~/shared.md"
done
case_r31 "R3-1 E4" web codex-slash "~/c.md"
case_r31 "R3-1 E4x" web codex-slash-file "~/c.md"
case_r31 "R3-1 E4c" web codex-chain "~/c.md"

# Controls (E5): the same links without the slash are refused today and stay refused.
for M in web workspace; do
  case_r31 "R3-1 control E5" "$M" noslash "~/shared.md"
  case_r31 "R3-1 control E5x" "$M" noslash-file "~/shared.md"
  case_r31 "R3-1 control E5c" "$M" chain-noslash "~/shared.md"
done
case_r31 "R3-1 control E5 Codex" web codex-noslash "~/c.md"

# ---- R3-2: the pending copy is private from the moment it is made ----------------------------------------------------
WRAP_DIR=$WORK/r32-wrap
WRAP_LOG=$WORK/r32-modes.log
CHMOD_LOG=$WORK/r32-chmod.log
# mk_wraps: cp, mv and chmod wrappers in WRAP_DIR for the current HOME. chmod refuses any path under the installer's
# TMPDIR (logged to CHMOD_LOG); every other call runs the real command. After it, each wrapper appends to WRAP_LOG a
# line "== <cmd> <args>", then "<mode> <type> <path under CFG>" for every entry under CFG whose top-level name holds
# "pending".
mk_wraps() {
  local real_cp real_mv real_chmod real_find tp w
  real_cp=$(command -v cp) && real_mv=$(command -v mv) && real_chmod=$(command -v chmod) && real_find=$(command -v find) ||
    return 1
  mkdir -p "$WRAP_DIR" "$IF_TMP" || return 1
  tp=$(cd -P -- "$IF_TMP" && pwd -P) || return 1
  for w in cp mv chmod; do
    {
      printf '#!/usr/bin/env bash\n'
      printf 'cfg=%q log=%q find=%q\n' "$CFG" "$WRAP_LOG" "$real_find"
      if [[ $w == chmod ]]; then
        printf 't1=%q t2=%q clog=%q\n' "$IF_TMP" "$tp" "$CHMOD_LOG"
        printf 'for a in "$@"; do\n'
        printf '  case $a in "$t1"/*|"$t2"/*)\n'
        printf '    printf "chmod %%s\\n" "$*" >> "$clog"\n'
        printf '    printf "chmod: changing permissions of %%s: Operation not permitted\\n" "$a" >&2; exit 1 ;;\n'
        printf '  esac\n'
        printf 'done\n'
      fi
      case $w in cp) printf 'real=%q\n' "$real_cp" ;; mv) printf 'real=%q\n' "$real_mv" ;; chmod) printf 'real=%q\n' "$real_chmod" ;; esac
      printf '"$real" "$@"; r=$?\n'
      printf 'if [[ -d $cfg ]]; then\n'
      printf '  { printf "== %%s %%s\\n" "%s" "$*"; "$find" "$cfg" -mindepth 1 -path "$cfg/*pending*" -printf "%%m %%y %%P\\n"; } >> "$log" 2>/dev/null\n' "$w"
      printf 'fi\n'
      printf 'exit $r\n'
    } > "$WRAP_DIR/$w" || return 1
    "$real_chmod" 755 "$WRAP_DIR/$w" || return 1
  done
}
# exposed_in <log>: stdout, one line for every recorded entry group or other could reach: it has a group or other bit,
# and every directory above it inside its pending* tree, in the same record, has a group or other execute bit
exposed_in() {
  awk '
    function oct(s,   v, i) { v = 0; for (i = 1; i <= length(s); i++) v = v * 8 + substr(s, i, 1); return v }
    function flush(   p, n, a, i, pre, reach, v) {
      for (p in mode) {
        if (oct(mode[p]) % 64 == 0) continue
        n = split(p, a, "/"); reach = 1; pre = ""
        for (i = 1; i < n; i++) {
          pre = (i == 1) ? a[1] : pre "/" a[i]
          if (pre in mode) { v = oct(mode[pre]); if (int(v / 8) % 2 == 0 && v % 2 == 0) { reach = 0; break } }
        }
        if (reach) print "after " hdr ": " mode[p] " " p
      }
      delete mode
    }
    /^== / { flush(); hdr = substr($0, 4); next }
    NF >= 3 { mode[$3] = $1 }
    END { flush() }
  ' "$1"
}
# new_seen <log>: how many recorded entries lie in a pending* tree other than pending/ itself (the new copy)
new_seen() {
  awk '!/^== / && NF >= 3 { split($3, a, "/"); if (a[1] != "pending") n++ } END { print n + 0 }' "$1"
}

for M in web workspace; do
  if [[ $M == web ]]; then kit web "~/xp01/R.md|@KIT@/kit/h.md" || continue; else kit workspace || continue; fi
  use "r32-$M" "$M"
  installs "R3-2 $M: fresh"
  AG=$(find "$HOME/.claude/agents" -name '*.md' -type f 2>/dev/null | LC_ALL=C sort | head -n 1)
  [[ -n $AG ]] || { out=$(find "$HOME/.claude" 2>&1 | head); bad "R3-2 $M: an agent was placed"; continue; }
  printf 'a private, synthetic user note\n' >> "$AG"; chmod 600 -- "$AG"
  if [[ $M == web ]]; then printf 'another private, synthetic note\n' >> "$HOME/xp01/R.md"; chmod 600 -- "$HOME/xp01/R.md"; fi
  rm -rf "$WRAP_DIR"; : > "$WRAP_LOG"; : > "$CHMOD_LOG"
  mk_wraps || { out=""; bad "R3-2 $M: the cp, mv and chmod wrappers are written"; continue; }
  if_install_with "PATH=$WRAP_DIR:$PATH" -- "$K"
  lbl="R3-2 $M: chmod failing on the scratch tree"
  clog=$(cat -- "$CHMOD_LOG" 2>/dev/null)
  [[ -n $clog ]] && ok || { out="stderr: $IF_ERR"; bad "$lbl: the chmod wrapper refused at least one chmod on the scratch tree"; }
  seen=$(new_seen "$WRAP_LOG")
  [[ $seen -gt 0 ]] && ok || { out=$(head -n 20 -- "$WRAP_LOG"); bad "$lbl: the wrappers recorded the new pending copy at least once"; }
  exposed=$(exposed_in "$WRAP_LOG")
  [[ -z $exposed ]] && ok || { out="rc=$rc; reachable by group or other:"$'\n'"$exposed"; bad "$lbl: no moment leaves a pending copy, diff or pending.new.* reachable by group or other"; }
  if [[ $rc == 0 ]]; then
    m=$(stat -c %a -- "$PEND" 2>/dev/null) || m=absent
    out="stderr: $IF_ERR"
    eq "$lbl: the install finished, so ~/.config/$NAME/pending is mode 700" "$m" 700
    rel=${AG#"$HOME"/}
    [[ -f $PEND/$rel && -f $PEND/$rel.diff ]] && ok || { out=$(find "$PEND" 2>&1 | head); bad "$lbl: the kept file's pending copy and diff are there"; }
    open=$(find "$PEND" -perm /077 -printf '%m %P\n' 2>&1)
    [[ -z $open ]] && ok || { out=$open; bad "$lbl: nothing under pending has a group or other bit"; }
  else
    out="stderr: $IF_ERR"
    code "$lbl: the install refused, so it exits 1" 1
    grep -qF pending <<<"$IF_ERR" && ok || bad "$lbl: the install refused, so stderr names pending"
  fi
  left=$(find "$CFG" -maxdepth 1 \( -name 'pending.new.*' -o -name 'pending.old.*' \) 2>&1)
  [[ -z $left ]] && ok || { out=$left; bad "$lbl: no pending.new.* or pending.old.* left"; }
done

# ---- no regressions ---------------------------------------------------------------------------------------------------
kit web
use nr-web web
installs "no regression web: the mock's own item"
marked "no regression web: the mock's item holds the kit's block" "$HOME/.mock-web-rules/RULES.md"

for M in web workspace; do
  kit "$M" "~/lk|" || continue
  use "nr-link-$M" "$M"
  if_put "$HOME/rd/R.md" "# my own synthetic rules" "keep this line"
  ln -s -- "$HOME/rd/R.md" "$HOME/lk"
  installs "no regression $M: a block item over a plain symlink to a readable regular file under HOME"
  marked "no regression $M: the linked file holds the kit's block" "$HOME/rd/R.md"
  grep -qxF 'keep this line' "$HOME/rd/R.md" 2>/dev/null && ok || { out=$(head -n 5 -- "$HOME/rd/R.md" 2>&1); bad "no regression $M: the linked file keeps the user's lines"; }

  kit "$M" "~/other.md|" || continue
  use "nr-plain-claude-link-$M" "$M"
  if_put "$HOME/shared.md" "# my own synthetic CLAUDE.md"
  mkdir -p "$HOME/.claude"; ln -s -- "$HOME/shared.md" "$HOME/.claude/CLAUDE.md"
  installs "no regression $M: ~/other.md| beside ~/.claude/CLAUDE.md -> ~/shared.md (a plain link to an existing file)"
  marked "no regression $M: ~/other.md holds the kit's block" "$HOME/other.md"
  marked "no regression $M: CLAUDE.md's file ~/shared.md holds the kit's block" "$HOME/shared.md"

  # R11 with kept files, pending copies and an item present, and the pending copy private at the end (R6)
  if [[ $M == web ]]; then kit web "~/xp02/R.md|@KIT@/kit/h.md" || continue; else kit workspace "~/xp02/R.md|@KIT@/kit/h.md" || continue; fi
  use "nr-r11-$M" "$M"
  installs "no regression $M: fresh, with a header item"
  AG=$(find "$HOME/.claude/agents" -name '*.md' -type f 2>/dev/null | LC_ALL=C sort | head -n 1)
  [[ -n $AG ]] || { out=$(find "$HOME/.claude" 2>&1 | head); bad "no regression $M: an agent was placed"; continue; }
  printf 'a private, synthetic user note\n' >> "$AG"; chmod 600 -- "$AG"
  printf 'a synthetic edit\n' >> "$HOME/xp02/R.md"
  installs "no regression $M: with an edited agent and an edited header item (both kept)"
  rel=${AG#"$HOME"/}
  [[ -f $PEND/$rel && -f $PEND/$rel.diff && -f $PEND/xp02/R.md && -f $PEND/xp02/R.md.diff ]] && ok ||
    { out=$(find "$PEND" 2>&1 | head); bad "no regression $M: the kept files' pending copies and diffs are there"; }
  m=$(stat -c %a -- "$PEND" 2>/dev/null) || m=absent
  eq "no regression $M: ~/.config/$NAME/pending is mode 700" "$m" 700
  open=$(find "$PEND" -perm /077 -printf '%m %P\n' 2>&1)
  [[ -z $open ]] && ok || { out=$open; bad "no regression $M: no pending copy or diff has a group or other bit"; }
  s1=$(state)
  installs "no regression $M: again, nothing changed"
  same "no regression $M: R11: every file and link under HOME byte-identical" "$s1" "$(state)"
done

finish
