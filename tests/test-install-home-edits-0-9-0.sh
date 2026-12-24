#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is what the summary holds
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-fixes T2 (B-139; R6 to R11): local edits under INSTALL_HOME are saved before an install replaces them.
# End to end on both mocks: the installer of a scratch kit (tests/install-fixtures.sh), under a throwaway HOME, with
# stubs first on PATH and no network. Synthetic data only; needs no git history.
#
# The contract (IH is INSTALL_HOME, CFG is ~/.config/<KIT_NAME>/, SAVED is CFG/pending/install-home/):
#   R6: CFG/install-home.sha256, mode 600, holds "<64 hex>  <path relative to IH>" for every regular file and symlink
#     under IH, rules/*.md included, sorted by path under LC_ALL=C. A symlink's hash is of its target's name.
#   R7: a file that differs from its line, or has none, is saved as SAVED/<rel>, with SAVED/<rel>.diff (diff -u, the
#     old copy against the new) where the new IH has that regular file, and is listed under "Replaced (local edits
#     saved):". A symlink is saved as a symlink and never followed. Nobody but the owner can read what's saved.
#   R8: no manifest: the section's one item says it couldn't check, and the install goes on.
#   R9: a comparison or save that fails exits 1 with everything under HOME as it was. And a failure after the swap
#     never loses an edit: the bytes stay under HOME or in a path the error names, and the next install that works
#     leaves them in a place one of the two runs' output names. How it does that is the installer's business.
#   R11: with no local edit, a second install changes no file under HOME, the settings backups aside.
#
# An install takes about 6 s, so ten groups (five a mock) run side by side, each with its own kit, HOME, TMPDIR and
# WORK. A group that ends without writing its totals counts as a failure.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT T2_FAIL T2_HIT T2_RC
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }

HEAD_SAVED='Replaced (local edits saved):'
NO_RECORD="Couldn't check INSTALL_HOME for local edits: no record of the last install"

# ---- stubs that fail one call -----------------------------------------------------------------------------------------
# $FAILD/<tool>/<tool> fails when its arguments end in $T2_FAIL, and says so in $T2_HIT; else it's the real tool.
FAILD=$WORK/fail
failing() {  # failing <tool>
  local real d=$FAILD/$1
  real=$(command -v "$1") || return 1
  mkdir -p "$d"
  # shellcheck disable=SC2016  # the stub's own expansions
  printf '#!/usr/bin/env bash\nif [[ -n ${T2_FAIL:-} && "$*" == *"$T2_FAIL" ]]; then\n  echo hit >> "$T2_HIT"\n  echo "%s: a stub failure" >&2\n  exit "${T2_RC:-1}"\nfi\nexec %q "$@"\n' "$1" "$real" > "$d/$1"
  chmod 755 "$d/$1"
}
for t in ln mkdir mktemp diff; do failing "$t" || { out=""; bad "the failing $t stub is written"; }; done

# A PATH of links to every command on PATH but diff.
NODIFF=$WORK/nodiff-bin
mkdir -p "$NODIFF"
IFS=: read -r -a pdirs <<<"$PATH"
for pd in "${pdirs[@]}"; do
  [[ -n $pd && -d $pd ]] || continue
  while IFS= read -r -d '' f; do
    n=${f##*/}
    [[ $n != diff && -x $f && ! -d $f ]] || continue
    [[ -e $NODIFF/$n || -L $NODIFF/$n ]] || ln -s -- "$f" "$NODIFF/$n"
  done < <(find -H "$pd" -mindepth 1 -maxdepth 1 -print0)
done
env PATH="$NODIFF" bash -c 'command -v diff' >/dev/null 2>&1 && { out=""; bad "the PATH without diff holds none"; } || ok
env PATH="$NODIFF" bash -c 'command -v cp && command -v jq' >/dev/null 2>&1 && ok || { out=""; bad "the PATH without diff holds the other tools"; }

# ---- helpers, each used inside a group --------------------------------------------------------------------------------
G="" K="" NAME="" IH="" CFG="" SAVED="" MAN="" L=""
begin() {  # begin <group> <mock>: this subshell's own WORK, TMPDIR, kit and HOME, then a fresh install
  G=$WORK/g/$1-$2 WORK=$WORK/g/$1-$2
  IF_TMP=$G/tmp IF_CWD=$G/cwd K=$G/kit L="$2 $1"
  mkdir -p "$G"
  if_kit "$K" "$2" || { out=""; bad "$L: the scratch kit is built"; return 1; }
  printf 'a synthetic file the next version changes\n' > "$K/kit/changes.txt"
  printf 'a synthetic file the next version drops\n' > "$K/kit/dropped.txt"
  printf 'a synthetic file the user deletes\n' > "$K/kit/name with space.txt"
  ln -s adapter.sh "$K/kit/link-same"
  ln -s adapter.sh "$K/kit/link-moved"
  if_home h
  if [[ $2 == web ]]; then NAME=mock-web-kit IH=$HOME/.local/share/mock-web-kit
  else NAME=mock-workspace-kit IH=$HOME/.local/share/mock-workspace-home; fi
  CFG=$HOME/.config/$NAME SAVED=$HOME/.config/$NAME/pending/install-home MAN=$HOME/.config/$NAME/install-home.sha256
  if_install "$K"
  code "$L: the fresh install, exit 0" 0
  [[ -f $IH/kit/adapter.sh ]] && ok || bad "$L: the fresh install is in place"
}
snap() { rm -rf "$G/snap"; cp -a -- "$HOME" "$G/snap" || { out=""; bad "$L: the prepared HOME is kept"; }; }
restore() { chmod -R u+rwX -- "$HOME" 2>/dev/null; rm -rf "$HOME"; cp -a -- "$G/snap" "$HOME" || { out=""; bad "$L: the prepared HOME is restored"; }; }
same() {  # same <label> <before> <after>
  if [[ "$2" == "$3" ]]; then ok; else out=$(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3") | head -n 20); bad "$1"; fi
}
sec() {  # sec <heading>: the items of the section whose heading line starts with <heading>
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
heads() {
  local h
  h=$(grep -E '^(Installed|Kept|Replaced|Pruned|Skipped hooks|Warnings)' <<<"$IF_OUT" | sed -E 's/^(Installed|Kept|Pruned|Skipped hooks|Warnings).*/\1/')
  eq "$1: the summary's sections in order, the new one after Kept" "$h" \
    $'Installed\nKept\n'"$HEAD_SAVED"$'\nPruned\nSkipped hooks\nWarnings'
}
state() { if_files "$HOME" | grep -vE '^\.claude/settings\.json\.[^ ]+ ' || true; }
tree() { find "$HOME" -type d -printf '%P/ %m\n' 2>/dev/null | LC_ALL=C sort; if_files "$HOME" 2>/dev/null; }  # all of HOME
saved_is() {  # saved_is <label> [<rel>...]: SAVED holds exactly these
  local label=$1 want="" got
  shift
  if (( $# )); then want=$(printf '%s\n' "$@" | LC_ALL=C sort); fi
  got=$(find "$SAVED" -mindepth 1 ! -type d -printf '%P\n' 2>/dev/null | LC_ALL=C sort)
  same "$label: pending/install-home/ holds exactly the edited files' copies and diffs" "$want" "$got"
}
tidy() {  # tidy <label> [pending]: nothing left in TMPDIR, next to IH or in CFG
  local label=$1 got want=$'allow-commands\ndeny-commands\ninstall-home.sha256\ninstalled.sha256'
  [[ -z ${2:-} ]] || want+=$'\n'$2
  eq "$label: nothing left in TMPDIR" "$(if_tmp_left)" ""
  got=$(find "$(dirname -- "$IH")" -mindepth 1 -maxdepth 1 -printf '%f\n')
  eq "$label: no staging directory next to INSTALL_HOME" "$got" "${IH##*/}"
  got=$(find "$CFG" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort)
  eq "$label: the config directory holds only what it should" "$got" "$want"
}
man_ok() {  # man_ok <label>: the manifest is what R6 says of the IH there now
  local label=$1 want got rel n
  if [[ ! -f $MAN || -L $MAN ]]; then out=$(ls -la -- "$CFG" 2>&1); bad "$label: install-home.sha256 is a regular file"; return; fi
  ok
  eq "$label: the manifest's mode" "$(stat -c %a -- "$MAN")" 600
  want=$(find "$IH" \( -type f -o -type l \) -printf '%P\n' | LC_ALL=C sort)
  same "$label: the manifest lists every file and symlink, sorted by path" "$want" "$(cut -c 67- -- "$MAN")"
  n=$(grep -cvE '^[0-9a-f]{64}  [^/]' -- "$MAN")
  eq "$label: every line is <64 hex>, two spaces, a relative path" "$n" 0
  want=$(cd "$IH" && find . -type f -printf '%P\0' | LC_ALL=C sort -z | xargs -0 sha256sum)
  got=$(grep -vE '^.{66}kit/link-(same|moved)$' -- "$MAN")
  same "$label: every regular file's line is sha256sum's" "$want" "$got"
  for rel in kit/link-same kit/link-moved; do
    # The plan hashes the text symlink:<target>, and doesn't say whether a newline ends it.
    n=$(grep -F -- "  $rel" "$MAN")
    if [[ ${n%% *} == "$(printf 'symlink:adapter.sh' | sha256sum | cut -c 1-64)" || ${n%% *} == "$(echo symlink:adapter.sh | sha256sum | cut -c 1-64)" ]]; then ok
    else out=$n; bad "$label: $rel's line hashes its target's name, not the file it points at"; fi
  done
}
listed() {  # listed <label> <rel> <diff|copy>: its one item, naming the saved copy, and the diff where there's one
  local label=$1 rel=$2 kind=$3 line pre="~/${IH#"$HOME"/}/$2: replaced; your copy" at="~/${SAVED#"$HOME"/}/$2"
  line=$(sec "$HEAD_SAVED" | grep -F -- "~/${IH#"$HOME"/}/$rel: ")
  if [[ $kind == copy ]]; then eq "$label: $rel's item" "$line" "$pre: $at"
  elif [[ $line == "$pre and a diff: $at"*.diff && $line != *$'\n'* ]]; then ok
  else out="got: $line"$'\n'"wanted: $pre and a diff: $at….diff"; bad "$label: $rel's item"; fi
}
private() {  # private <label>: directories 700, no group or other bit on a file
  local got
  got=$(find "$CFG/pending" -type d ! -perm 700 -printf '%m %P\n' 2>&1; find "$CFG/pending" -type f -perm /077 -printf '%m %P\n' 2>&1)
  eq "$1: what's saved is private" "$got" ""
}
# holds <file with the bytes> <path>...: some regular file at or under one of the paths has exactly those bytes
holds() {
  local want=$1 p f
  shift
  for p in "$@"; do
    [[ -e $p ]] || continue
    while IFS= read -r -d '' f; do cmp -s -- "$want" "$f" && return 0; done < <(find -H "$p" -type f -print0 2>/dev/null)
  done
  return 1
}
named() {  # named <text>: each path the text names, ~ expanded, but not HOME or / themselves
  local w
  grep -oE '(~|/)[^[:space:]:;,()]*' <<<"$1" | while IFS= read -r w; do
    w=${w%.}; w=${w%/}
    [[ $w != '~'* ]] || w=$HOME${w#'~'}
    [[ -z $w || $w == "$HOME" ]] || printf '%s\n' "$w" "${w%.diff}"  # an item may name only the diff, next to the copy
  done
}
saved_copy() {  # saved_copy <label> <rel> <file with the bytes>
  if [[ ! -L $SAVED/$2 ]] && cmp -s -- "$3" "$SAVED/$2"; then ok
  else out=$(ls -la -- "$SAVED/$2" 2>&1); bad "$1: $2's saved copy is the user's, byte for byte"; fi
}

# ---- the groups -------------------------------------------------------------------------------------------------------
# main: R6, R7, R8, R11.
g_main() {
  local l m1 s1 w1 want
  begin main "$1" || return
  l="$L, fresh"
  heads "$l"
  eq "$l: nothing replaced, and no word of a missing record" "$(sec "$HEAD_SAVED")" none
  man_ok "$l"
  tidy "$l"
  m1=$(cat -- "$MAN" 2>&1) s1=$(state) w1=$(sec Warnings)

  l="$L, nothing edited"
  if_install "$K"
  code "$l: exit 0" 0
  same "$l: every file and link under HOME as before (R11)" "$s1" "$(state)"
  same "$l: the manifest is unchanged" "$m1" "$(cat -- "$MAN" 2>&1)"
  heads "$l"
  eq "$l: nothing replaced" "$(sec "$HEAD_SAVED")" none
  same "$l: no new warning" "$w1" "$(sec Warnings)"
  [[ ! -e $CFG/pending ]] && ok || bad "$l: no pending directory"
  tidy "$l"
  snap

  # The kit moves on in the same install: only the user's edits may be saved, not what the kit changed or dropped.
  l="$L, edited"
  printf 'changed by the next version\n' > "$K/kit/changes.txt"
  rm -f -- "$K/kit/dropped.txt" "$IH/kit/name with space.txt"
  printf '# a kit line the next version adds\n' >> "$K/kit/adapter.sh"
  printf '# a synthetic credential check only this machine has\n' >> "$IH/kit/adapter.sh"
  printf 'a synthetic local note\n' > "$IH/kit/local-note.md"
  printf 'a synthetic local rule\n' >> "$IH/rules/CORE-RULES.md"
  mkdir -p "$G/mine"
  cp -- "$IH/kit/adapter.sh" "$G/mine/adapter.sh"
  cp -- "$IH/kit/local-note.md" "$G/mine/local-note.md"
  cp -- "$IH/rules/CORE-RULES.md" "$G/mine/CORE-RULES.md"
  if_install "$K"
  code "$l: exit 0" 0
  saved_copy "$l" kit/adapter.sh "$G/mine/adapter.sh"
  saved_copy "$l" kit/local-note.md "$G/mine/local-note.md"
  saved_copy "$l" rules/CORE-RULES.md "$G/mine/CORE-RULES.md"
  saved_is "$l" kit/adapter.sh kit/adapter.sh.diff kit/local-note.md rules/CORE-RULES.md
  want=$(diff -u -- "$G/mine/adapter.sh" "$K/kit/adapter.sh" | tail -n +3)
  same "$l: the diff is diff -u of yours against the new copy" "$want" "$(tail -n +3 -- "$SAVED/kit/adapter.sh.diff" 2>&1)"
  heads "$l"
  listed "$l" kit/adapter.sh diff
  listed "$l" kit/local-note.md copy
  listed "$l" rules/CORE-RULES.md copy
  eq "$l: three items" "$(sec "$HEAD_SAVED" | wc -l)" 3
  same "$l: no new warning" "$w1" "$(sec Warnings)"
  same "$l: the new INSTALL_HOME holds the kit's files" "$(if_files "$K")" "$(if_files "$IH" | grep -v '^rules/')"
  man_ok "$l"
  private "$l"
  tidy "$l" pending

  l="$L, after the edits"
  if_install "$K"
  code "$l: exit 0" 0
  eq "$l: nothing replaced" "$(sec "$HEAD_SAVED")" none
  [[ ! -e $CFG/pending ]] && ok || bad "$l: pending is replaced whole, so it's gone"

  l="$L, no manifest"
  rm -f -- "$MAN"
  printf '# a synthetic edit\n' >> "$IH/kit/adapter.sh"
  if_install "$K"
  code "$l: exit 0" 0
  heads "$l"
  eq "$l: the one item says it couldn't check (R8)" "$(sec "$HEAD_SAVED")" "$NO_RECORD"
  same "$l: that isn't a warning" "$w1" "$(sec Warnings)"
  man_ok "$l: recorded for the next time"
}

# refuse: R9's failures before the swap.
refused() {  # refused <label> <what the error names> [<VAR=value>...]: exit 1, and all of HOME as it was
  local l=$1 want=$2 before
  shift 2
  before=$(tree)
  if_install_with "$@" -- "$K"
  code "$l: exit 1" 1
  out=$IF_ERR; has "$l: the error names it" "$want"
  same "$l: INSTALL_HOME and the rest of HOME are as they were" "$before" "$(tree)"
  eq "$l: nothing left in TMPDIR" "$(if_tmp_left)" ""
}
g_refuse() {
  local l before nl=$'kit/a\nb.txt'
  begin refuse "$1" || return
  [[ -f $MAN ]] && ok || { out=""; bad "$L: a manifest to compare with"; }
  printf '# a synthetic edit\n' >> "$IH/kit/adapter.sh"
  cp -- "$IH/kit/adapter.sh" "$G/mine"
  snap

  chmod 000 "$IH/kit/adapter.sh"
  refused "$L, an unreadable edited file" 'step [0-9]'
  restore; mkdir "$IH/kit/locked"; printf 'synthetic\n' > "$IH/kit/locked/note"; chmod 000 "$IH/kit/locked"
  refused "$L, a directory it can't list" 'step [0-9]'
  restore; chmod 555 "$CFG"
  refused "$L, a read-only config directory" 'step [0-9]'
  restore; : > "$G/hit"
  refused "$L, diff fails" 'step [0-9]' PATH="$FAILD/diff:$PATH" T2_FAIL=/kit/adapter.sh T2_RC=2 T2_HIT="$G/hit"
  [[ -s $G/hit ]] && ok || bad "$L, diff fails: the stub was called"
  restore; printf 'synthetic\n' > "$IH/$nl"
  refused "$L, a newline in an old file's name" 'step [0-9]|newline'
  restore; printf 'synthetic\n' > "$K/$nl"
  refused "$L, a newline in a kit file's name" 'step [0-9]|newline'
  rm -f -- "$K/$nl"

  # A manifest it can't use refuses in the check phase, so not even a time moves.
  for l in directory dangling unreadable; do
    restore; rm -f -- "$MAN"
    case $l in
      directory) mkdir "$MAN" ;;
      dangling) ln -s "$HOME/gone" "$MAN" ;;
      unreadable) printf 'synthetic\n' > "$MAN"; chmod 000 "$MAN" ;;
    esac
    before=$(if_snap "$HOME")
    if_install "$K"
    code "$L, the manifest is $l: exit 1" 1
    out=$IF_ERR; has "$L, the manifest is $l: the error names it" 'install-home\.sha256'
    same "$L, the manifest is $l: nothing under HOME is touched" "$before" "$(if_snap "$HOME")"
    eq "$L, the manifest is $l: nothing left in TMPDIR" "$(if_tmp_left)" ""
  done

  l="$L, the same edit with nothing in the way"
  restore
  if_install_with PATH="$FAILD/diff:$PATH" -- "$K"
  code "$l: exit 0" 0
  saved_copy "$l" kit/adapter.sh "$G/mine"
  tidy "$l" pending
}

# links: symlinks, no diff on PATH, a damaged manifest, a name that is another's diff.
g_links() {
  local l rel want got ag o=$WORK/g/links-$1/outside
  begin links "$1" || return
  l="$L, symlinks"
  mkdir -p "$o/dir"
  printf 'synthetic-outside-text\n' | tee "$o/read.txt" "$o/dir/file.txt" > "$o/unreadable.txt"
  chmod 000 "$o/unreadable.txt"
  ln -s "$o/unreadable.txt" "$IH/kit/to-unreadable"
  ln -s "$o/dir" "$IH/kit/to-dir"
  ln -s "$o/gone" "$IH/kit/to-gone"
  ln -sfn adapter.conf "$IH/kit/link-moved"
  ln -sfn "$o/unreadable.txt" "$IH/kit/changes.txt"
  ln -sfn "$o/read.txt" "$IH/kit/dropped.txt"
  if_install "$K"
  code "$l: exit 0, so the unreadable target was never read" 0
  for rel in "to-unreadable $o/unreadable.txt" "to-dir $o/dir" "to-gone $o/gone" "link-moved adapter.conf" \
    "changes.txt $o/unreadable.txt" "dropped.txt $o/read.txt"; do
    eq "$l: ${rel%% *} is saved as a link" "$(readlink -- "$SAVED/kit/${rel%% *}")" "${rel#* }"
    got=$(sec "$HEAD_SAVED" | grep -cF -- "/kit/${rel%% *}: replaced; ")
    eq "$l: ${rel%% *} is listed once" "$got" 1
  done
  got=$(find "$SAVED" ! -type d ! -name '*.diff' -printf '%f\n' 2>/dev/null | LC_ALL=C sort | tr '\n' ' ')
  eq "$l: the untouched link isn't saved, nor anything else" "$got" "changes.txt dropped.txt link-moved to-dir to-gone to-unreadable "
  got=$(grep -rlF synthetic-outside-text "$CFG" 2>/dev/null)
  eq "$l: nothing a link points at is copied" "$got" ""
  eq "$l: the kit's own link is back" "$(readlink -- "$IH/kit/link-moved")" adapter.sh
  man_ok "$l"
  private "$l"

  l="$L, no diff on PATH"
  printf '# a synthetic edit\n' >> "$IH/kit/adapter.sh"
  printf '# a synthetic edit\n' >> "$IH/kit/changes.txt"
  cp -- "$IH/kit/adapter.sh" "$G/mine"
  ag=$(find "$HOME/.claude/agents" -name '*.md' -print | LC_ALL=C sort | head -n 1)
  printf '# a synthetic edit\n' >> "$ag"
  if_install_with PATH="$NODIFF" -- "$K"
  code "$l: exit 0" 0
  saved_copy "$l" kit/adapter.sh "$G/mine"
  saved_is "$l" kit/adapter.sh kit/changes.txt
  listed "$l" kit/adapter.sh copy
  eq "$l: one warning about diff, for the kept agent and the replaced files" "$(sec Warnings | grep -c "diff isn't on PATH")" 1
  tidy "$l" pending

  l="$L, a damaged manifest"
  printf '# a synthetic edit\n' >> "$IH/kit/adapter.sh"
  printf 'a synthetic diff the user made\n' > "$IH/kit/adapter.sh.diff"
  cp -- "$IH/kit/adapter.sh" "$G/mine"; cp -- "$IH/kit/adapter.sh.diff" "$G/mine.diff"
  want=$(awk '/  kit\/changes\.txt$/ { $0 = substr($0, 2) } { print } END { print "not a manifest line" }' "$MAN" 2>/dev/null)
  printf '%s\n' "$want" > "$MAN"
  if_install "$K"
  code "$l: exit 0" 0
  out=$(sec Warnings); has "$l: a warning names the manifest" 'install-home\.sha256'
  [[ -f $SAVED/kit/changes.txt ]] && ok || { out=$(find "$SAVED" 2>&1); bad "$l: a file whose line is damaged counts as not listed, so it's saved"; }
  holds "$G/mine" "$SAVED" && ok || { out=$(find "$SAVED" 2>&1); bad "$l: the edited file is saved"; }
  holds "$G/mine.diff" "$SAVED" && ok || { out=$(find "$SAVED" 2>&1); bad "$l: a user's file named like its diff isn't overwritten by it"; }
  man_ok "$l"
}

# late: an install that fails after the check phase keeps the edit, and so does the next one that works (R9).
late() {  # late <case> <tool> <the failing call's last argument> [<rel edited before the retry>]
  local l="$L, $1" tool=$2 at=$3 again=${4:-} man0 err1
  local -a places=()
  restore
  man0=$(cat -- "$MAN" 2>&1)
  : > "$G/hit"
  if_install_with PATH="$FAILD/$tool:$PATH" T2_FAIL="$at" T2_HIT="$G/hit" -- "$K"
  code "$l: exit 1" 1
  [[ -s $G/hit ]] && ok || bad "$l: the failure is the one meant"
  err1=$IF_ERR
  mapfile -t places < <(named "$err1")
  holds "$G/mine" "$HOME" ${places[@]+"${places[@]}"} && ok || bad "$l: the edit's bytes are still under HOME, or where the error says"
  [[ -f $MAN ]] && ok || bad "$l: the recorded manifest is still there"
  same "$l: the recorded manifest is as it was" "$man0" "$(cat -- "$MAN" 2>&1)"

  if [[ -n $again ]]; then
    printf '# a second synthetic edit\n' >> "$IH/$again"
    cp -- "$IH/$again" "$G/mine2"
  fi
  if_install "$K"
  code "$l, then an install that works: exit 0" 0
  mapfile -t places < <(named "$err1"$'\n'"$out")
  holds "$G/mine" ${places[@]+"${places[@]}"} && ok || bad "$l, then an install that works: the edit is where one of the two runs said"
  if [[ -n $again ]]; then
    holds "$G/mine2" ${places[@]+"${places[@]}"} && ok || bad "$l, then an install that works: the edit made in between is saved too"
  fi
  man_ok "$l, then an install that works"
}
late_begin() {  # late_begin <group> <mock>: an install with one edit and one link to make, then the control
  begin "$1" "$2" || return
  printf '# a synthetic credential check only this machine has\n' >> "$IH/kit/adapter.sh"
  cp -- "$IH/kit/adapter.sh" "$G/mine"
  rm -f -- "$HOME/.local/bin/agent-verify"
  snap
}
g_late1() {
  late_begin late1 "$1" || return
  if_install_with PATH="$FAILD/ln:$FAILD/mkdir:$FAILD/mktemp:$PATH" -- "$K"
  code "$L, control, no call fails: exit 0" 0
  saved_copy "$L, control" kit/adapter.sh "$G/mine"
  late "the links fail" ln "$HOME/.local/bin/agent-verify"
  late "the rules fail" mkdir "$IH/rules" kit/changes.txt
}
g_late2() {
  late_begin late2 "$1" || return
  late "the pending directory fails" mktemp "$CFG/pending.new.XXXXXX" kit/adapter.sh
  late "the settings fail" mktemp "$HOME/.claude/.settings.json.XXXXXX"
}

# ---- run them ---------------------------------------------------------------------------------------------------------
mkdir -p "$WORK/g" "$WORK/res"
group() {  # group <group> <mock>: always started in the background, so its totals and its WORK are its own
  local res=$WORK/res/$1-$2
  pass=0 fail=0
  "g_$1" "$2"
  printf '%d %d done\n' "$pass" "$fail" > "$res"
}
declare -a GN=() GP=()
for m in web workspace; do
  for g in main refuse links late1 late2; do
    group "$g" "$m" > "$WORK/res/$g-$m.log" 2>&1 &
    GN+=("$g-$m") GP+=("$!")
  done
done
for i in "${!GN[@]}"; do
  wait "${GP[i]}"; grc=$?
  cat -- "$WORK/res/${GN[i]}.log"
  gp="" gf="" gd=""
  read -r gp gf gd < "$WORK/res/${GN[i]}" 2>/dev/null
  if (( grc == 0 )) && [[ $gd == "done" && $gp =~ ^[0-9]+$ && $gf =~ ^[0-9]+$ ]] && (( gp + gf > 0 )); then
    pass=$((pass + gp)) fail=$((fail + gf))
  else out="exit $grc, totals: $gp $gf $gd"; bad "the group ${GN[i]} ran to its end"; fi
done
chmod -R u+rwX -- "$WORK/g" 2>/dev/null
finish
