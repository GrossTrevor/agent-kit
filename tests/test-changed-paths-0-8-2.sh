#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and 0.8.1's own text: nothing may expand here
# Changed paths, read exactly: kit_changed_source and the Stop gate (core-0-8-2 T4, K-21, B-135: R18, R19, R22, R23,
# R24; design.md "K-21"). Both mocks: a web repo, and a workspace of two repos whose files are listed as <repo>/<path>.
#   - R18: names with a space, quote, apostrophe, backslash, tab, newline, accent, " -> " or leading dash, untracked,
#     modified, staged, deleted (staged or not) and committed, are the files' real names, with a newline printed as \n,
#     in a UTF-8 locale and in C. The names include a non-ASCII byte that isn't UTF-8 (a text tool in a UTF-8 locale can
#     drop such a line) and -n, -e and -E (a shell's echo eats them). Excludes and the "not a regular file" filter apply
#     to the real name.
#   - R19: a rename lists both paths, staged, committed, modified after, or seen only in the work tree (git's " R"); a
#     copy lists only the new one.
#   - R22, for this reader: git failing in either read, before or after it printed something, gives exit 1 with git's
#     error shown, and the Stop gate refuses, also on a clean tree, where an empty list would let the stop through.
#   - [PROPERTY] R24: generated names and states: exactly the changed files. Two files of one repo never print the same
#     line (a real newline and a literal \n both print \n), which no list could tell apart.
#   - [PROPERTY] R23: for plain names and no rename, kit_changed_source's output, the Stop gate's exit and message, and
#     `agent-verify diff`'s output and report are 0.8.1's. The 0.8.1 side is a copy of this core with 0.8.1's
#     kc_repo_changed and diff_collect (their text is below) put back; the test stops if that doesn't take. A later
#     release that changes the report on purpose changes this case with it.
# SEED=<n> reruns the properties with another seed; the seed is printed. Synthetic data only, under $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP EXTRA_FAST_CMD DIFF_CMD \
  RISK_PATHS VENDORED_PATHS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE KIT_DIR CORE_HOME \
  AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR
cd "$WORK" || exit 2
SEED=${SEED:-20261216}
echo "# seed $SEED"

# This script compares bytes; only the code under test runs in another locale (LOC).
locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^(C|en_US)\.utf-?8$' <<<"$locales" || true)
export LC_ALL=C
LOCS=(C)
if [[ -n "$UTF" ]]; then LOCS+=("$UTF"); else echo "# no UTF-8 locale here: the UTF-8 cases are NOT RUN"; fi
LOC=${UTF:-C}

for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits: each mock without its verify lists, with a stamp, so the Stop gate is on in both ----------------------------
mkkit() {  # mkkit <mock>: prints its adapter.conf
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$1/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP)=' "$CORE/tests/mocks/$1/kit/adapter.conf" > "$d/adapter.conf" || return 2
  printf 'VERIFY_STAMP=.agent/verify-stamp\n' >> "$d/adapter.conf"
  printf '%s\n' "$d/adapter.conf"
}
K_WEB=$(mkkit web) || exit 2
K_WS=$(mkkit workspace) || exit 2

# ---- Trees ---------------------------------------------------------------------------------------------------------------
export GIT_LITERAL_PATHSPECS=1  # generated names are never patterns
UNIQ=0
put() {  # put <repo> <path>: one line no other file has, so git sees no rename unless a case makes one
  local f="$1/$2"
  [[ "$2" != */* ]] || mkdir -p -- "${f%/*}" || exit 2
  UNIQ=$((UNIQ + 1)); printf 'synthetic line %d\n' "$UNIQ" > "$f" || exit 2
}
mv_to() {  # mv_to <repo> <old> <new>: a staged rename
  [[ "$3" != */* ]] || mkdir -p -- "$1/${3%/*}" || exit 2
  git -C "$1" mv -- "$2" "$3" || exit 2
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}" --allow-empty || exit 2; }
mk() {  # mk <web|workspace> <name>: a checkout the mock is on in. Sets TOP, A, REPOS and PFX (each repo's path prefix)
  TOP="$WORK/trees/$1-$2"
  if [[ "$1" == web ]]; then
    A=$K_WEB; REPOS=("$TOP"); PFX=("")
    new_git "$TOP"; mkdir -p "$TOP/.kit"; printf 'SPECS_DIR=docs/specs\n' > "$TOP/.kit/mock.conf"
    commit_all "$TOP" marker
  else
    A=$K_WS; REPOS=("$TOP/src/a" "$TOP/src/b"); PFX=(src/a/ src/b/)
    mkdir -p "$TOP/.wskit"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf"
    new_git "$TOP/src/a"; new_git "$TOP/src/b"
  fi
}
branch() {  # what the repos hold becomes the base; the rest of the case is on feat
  local r
  for r in "${REPOS[@]}"; do commit_all "$r" base; git -C "$r" checkout -q -b feat || exit 2; done
}

# ---- Running the code under test -----------------------------------------------------------------------------------------
GPATH=$PATH err=""
chg() {  # chg <core> <kit_changed_source args...>: stdout in $out, stderr in $err, $rc; as the hook loads the libraries
  local c=$1; shift
  KIT_ADAPTER="$A" LC_ALL="$LOC" PATH="$GPATH" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    shift; kit_changed_source "$@"' _ "$c" "$@" >"$WORK/chg.out" 2>"$WORK/chg.err"; rc=$?
  out=$(<"$WORK/chg.out"); err=$(<"$WORK/chg.err")
  if (( SHOW )); then printf '\n$ kit_changed_source %s (%s)\n%s\n%s\n' "$*" "$LOC" "$out" "$err"; fi
}
gate() {  # gate <core> <dir>: the Stop hook there; stderr in $out, $rc
  local p
  p=$(jq -n --arg cwd "$2" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "t", last_assistant_message: "x"}')
  (cd "$2" && KIT_ADAPTER="$A" LC_ALL="$LOC" PATH="$GPATH" "$1/hooks/kit-require-verify.sh" <<<"$p" >"$WORK/gate.out" 2>"$WORK/gate.err"); rc=$?
  out=$(<"$WORK/gate.err")
  if (( SHOW )); then printf '\n$ Stop in %s (%s): exit %s\n%s\n' "$2" "$LOC" "$rc" "$out"; fi
}
rend() { local n; for n in "$@"; do printf '%s\n' "${n//$'\n'/\\n}"; done; }  # as the list prints a name
list_is() {  # list_is <case> <wanted path...>: $out holds exactly those, each once, in any order
  local name=$1 w g; shift
  w=$( (( $# == 0 )) || rend "$@" | sort); g=$([[ -z "$out" ]] || sort <<<"$out")
  if [[ "$w" == "$g" ]]; then ok; return; fi
  out=$(echo "missing:"; comm -23 <(echo "$w") <(echo "$g"); echo "unexpected:"; comm -13 <(echo "$w") <(echo "$g"))
  bad "$name"
}
only() {  # only <text> <prefix>: ONLY is the lines that start with the prefix
  local l; ONLY=""
  while IFS= read -r l; do [[ "$l" != "$2"* ]] || ONLY+=$l$'\n'; done <<<"$1"
  ONLY=${ONLY%$'\n'}
}
line_in() { if [[ $'\n'"$2"$'\n' == *$'\n'"$3"$'\n'* ]]; then ok; else out="wanted the line: $3"$'\n'"in:"$'\n'"$2"; bad "$1"; fi; }

# ==== R18: special names in every state, both mocks, both locales =========================================================
ACC=$'\xc3\xa9'      # e acute, UTF-8
NAMES=('plain.js' 'one two.js' 'two  spaces.js' ' lead.js' 'trail ' 'a"b.js' '"all"' "ap'os.js" 'back\slash.js'
  'literal\new.js' $'ta\tb.js' $'new\nline.js' $'end\n' "${ACC}t${ACC}.js" 'a -> b.js' '->' '-dash.js')
LATIN=$'caf\xe9.js'  # the same letter in Latin-1: not valid UTF-8, and some file systems refuse it
if (printf 'x\n' > "$WORK/$LATIN") 2>/dev/null; then NAMES+=("$LATIN")
else echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; LATIN=""; fi
TOPS=('-n' '-e' '-E' '-> x' ' top' 'M  x' '?? y')  # at the root: what echo, or a parser of git's status, could eat

for m in web workspace; do
  mk "$m" names; R=${REPOS[0]}; P=${PFX[0]}
  for n in "${NAMES[@]}"; do for d in mod del rmd keep; do put "$R" "$d/$n"; done; done
  branch
  for n in "${NAMES[@]}"; do put "$R" "com/$n"; done
  commit_all "$R" "on feat"
  for n in "${NAMES[@]}"; do
    put "$R" "mod/$n"; put "$R" "stg/$n"; put "$R" "unt/$n"; rm -- "$R/del/$n" || exit 2
  done
  git -C "$R" add -- stg && git -C "$R" rm -rq -- rmd || exit 2
  for n in "${TOPS[@]}"; do put "$R" "$n"; done
  all=()
  for d in mod del rmd com stg unt; do for n in "${NAMES[@]}"; do all+=("$P$d/$n"); done; done
  for n in "${TOPS[@]}"; do all+=("$P$n"); done
  if [[ "$m" == workspace ]]; then put "${REPOS[1]}" "x/b ${ACC}.js"; all+=("${PFX[1]}x/b ${ACC}.js"); fi
  for LOC in "${LOCS[@]}"; do
    chg "$CORE" "$TOP"; code "R18 $m, $LOC: kit_changed_source succeeds" 0
    got=$out
    for s in 'mod modified' 'del deleted' 'rmd deleted and staged' 'com committed' 'stg staged' 'unt untracked'; do
      d=${s%% *}; w=(); for n in "${NAMES[@]}"; do w+=("$P$d/$n"); done
      only "$got" "$P$d/"; out=$ONLY; list_is "R18 $m, $LOC: ${s#* } files, by their real names" "${w[@]}"
    done
    for n in "${TOPS[@]}"; do line_in "R18 $m, $LOC: a file at the root named '$n'" "$got" "$P$n"; done
    out=$got; list_is "R18 $m, $LOC: the whole list, with no unchanged file and nothing made up" "${all[@]}"
  done
done

# Given one workspace repo and its <cfgroot>, the same names, unprefixed
chg "$CORE" "$TOP/src/b" "$TOP"; list_is "R18 one repo of a workspace: real names, unprefixed" "x/b ${ACC}.js"

# Excludes and the regular-file filter look at the real name (design "K-21")
for m in web workspace; do
  mk "$m" filters; R=${REPOS[0]}; P=${PFX[0]}
  put "$R" 'src/x\ny/kept.js'  # a tracked directory whose name is what the next file's name prints as
  branch
  put "$R" $'src/x\ny'
  put "$R" "docs/${ACC}.txt"; put "$R" 'my notes.md'; put "$R" ".agent/${ACC}"
  ln -s /dev/null "$R/src/one mask"; ln -s /dev/null "$R/src/${ACC}mask"; ln -s /dev/null "$R/src/ma"$'\n'"sk"
  chg "$CORE" "$TOP"
  list_is "R18 $m: excluded and non-regular paths stay out whatever their name; a newline is escaped after that filter" "$P"$'src/x\ny'
done

# ==== R19: renames and copies ==============================================================================================
for m in web workspace; do
  mk "$m" renames; R=${REPOS[0]}; P=${PFX[0]}
  for n in "m/st ${ACC}.js" m/plain.js m/rm.js m/ita.js m/com.js "m/com ${ACC}.js" m/out.js docs/in.txt a/first.js z/last.js; do put "$R" "$n"; done
  branch
  mv_to "$R" m/com.js n/com.js; mv_to "$R" "m/com ${ACC}.js" "n/com -> ${ACC}.js"
  commit_all "$R" "renames"
  mv_to "$R" "m/st ${ACC}.js" "n/st -> ${ACC}.js"; mv_to "$R" m/plain.js n/plain.js
  mv_to "$R" m/rm.js n/rm.js; printf 'and a change\n' >> "$R/n/rm.js"
  mv "$R/m/ita.js" "$R/n/ita.js"; git -C "$R" add -N -- n/ita.js || exit 2
  mv_to "$R" m/out.js docs/out.txt; mv_to "$R" docs/in.txt n/in.js
  put "$R" a/first.js; put "$R" z/last.js  # records before and after the renames: none may shift
  st=$(git -C "$R" status --porcelain | cut -c1-2)
  case "$st" in *'R '*RM* | *RM*'R '*) ok ;; *) out=$st; bad "R19 $m: the fixture has staged renames, one modified since (precondition)" ;; esac
  case "$st" in *' R'*) ok ;; *) out=$st; bad "R19 $m: the fixture has a rename git sees only in the work tree (precondition)" ;; esac
  chg "$CORE" "$TOP"; code "R19 $m: kit_changed_source succeeds" 0
  got=$out
  for c in "staged, special names|m/st ${ACC}.js|n/st -> ${ACC}.js" 'staged|m/plain.js|n/plain.js' 'staged, then modified|m/rm.js|n/rm.js' \
    'in the work tree only|m/ita.js|n/ita.js' 'committed|m/com.js|n/com.js' "committed, special names|m/com ${ACC}.js|n/com -> ${ACC}.js"; do
    IFS='|' read -r what old new <<<"$c"
    line_in "R19 $m: a rename ($what) lists the old path" "$got" "$P$old"
    line_in "R19 $m: a rename ($what) lists the new path" "$got" "$P$new"
  done
  line_in "R19 $m: a source file renamed to an excluded path is still listed, by its old path" "$got" "${P}m/out.js"
  w=(); for n in "m/st ${ACC}.js" "n/st -> ${ACC}.js" m/plain.js n/plain.js m/rm.js n/rm.js m/ita.js n/ita.js m/com.js n/com.js \
    "m/com ${ACC}.js" "n/com -> ${ACC}.js" m/out.js n/in.js a/first.js z/last.js; do w+=("$P$n"); done
  out=$got; list_is "R19 $m: the whole list, both paths of each rename and nothing else" "${w[@]}"

  mk "$m" copies; R=${REPOS[0]}; P=${PFX[0]}
  printf 'one\ntwo\nthree\nfour\nfive\nsix\nseven\n' > "$R/from.js"; put "$R" z.js
  branch; git -C "$R" config status.renames copies
  cp "$R/from.js" "$R/copy ${ACC}.js"; printf 'eight\n' >> "$R/from.js"; git -C "$R" add -A || exit 2
  put "$R" z.js
  st=$(git -C "$R" status --porcelain)
  if [[ "$st" == *$'\n'C* || "$st" == C* ]]; then ok; else out=$st; bad "R19 $m: the fixture has a copy record (precondition)"; fi
  chg "$CORE" "$TOP"; list_is "R19 $m: a staged copy, its changed source and a later file" "${P}from.js" "${P}copy ${ACC}.js" "${P}z.js"
done

# git lists a copy's source only when it changed too, so a stub gives the record alone: the old file isn't a change.
REAL_GIT=$(command -v git) || exit 2
mkdir -p "$WORK/copygit"
cat > "$WORK/copygit/git" <<EOF
#!/usr/bin/env bash
st=0 z=0
for a in "\$@"; do case "\$a" in status) st=1 ;; -z) z=1 ;; esac; done
(( st )) || exec "$REAL_GIT" "\$@"
if (( z )); then printf 'C  new one.js\\0old.js\\0 M z.js\\0'; else printf 'C  old.js -> "new one.js"\\n M z.js\\n'; fi
EOF
chmod +x "$WORK/copygit/git"
mk web copy-stub; for n in old.js 'new one.js' z.js; do put "$TOP" "$n"; done; branch
GPATH="$WORK/copygit:$PATH"; chg "$CORE" "$TOP"; GPATH=$PATH
list_is "R19: a copy record lists only the new path" 'new one.js' z.js

# ==== The Stop gate's decision on such names ===============================================================================
for m in web workspace; do
  mk "$m" gate-rename; put "${REPOS[0]}" src/a.js; branch
  gate "$CORE" "$TOP"; code "gate $m: a clean branch passes (precondition)" 0
  mv_to "${REPOS[0]}" src/a.js docs/a.txt
  gate "$CORE" "$TOP"; code "R19 gate $m: source renamed to an excluded path blocks the stop" 2
  line_in "R19 gate $m: and the message names the old path" "$out" "  - ${PFX[0]}src/a.js"
  commit_all "${REPOS[0]}"
  gate "$CORE" "$TOP"; code "R19 gate $m: the same rename, committed, blocks too" 2
done
for n in '-n' $'new\nline.js' ${LATIN:+"$LATIN"}; do
  for LOC in "${LOCS[@]}"; do
    rend "$n" > "$WORK/shown"; shown=$(<"$WORK/shown")
    mk web "gate-$LOC-$UNIQ"; branch; put "$TOP" "$n"
    gate "$CORE" "$TOP"; code "R18 gate, $LOC: one new file named '$shown' blocks the stop" 2
    line_in "R18 gate, $LOC: and the message names '$shown'" "$out" "  - $shown"
  done
done
mk web gate-docs; branch; put "$TOP" "docs/${ACC}.txt"; put "$TOP" 'my notes.md'
gate "$CORE" "$TOP"; code "R18 gate: only excluded paths changed, with special names: the stop passes" 0

# ==== R22 for this reader: git failing in either read ======================================================================
# The stub fails one git command (GITFAIL: status or diff), in one repo only with GITFAIL_REPO (git's -C, else the
# cwd), before any output, or after git's whole output and part of another record (GITPART=1).
mkdir -p "$WORK/failgit"
cat > "$WORK/failgit/git" <<EOF
#!/usr/bin/env bash
a=("\$@"); i=0; d=\$PWD
while (( i < \${#a[@]} )); do
  case \${a[i]} in -C) d=\${a[i+1]}; i=\$((i + 2)) ;; -c) i=\$((i + 2)) ;; -*) i=\$((i + 1)) ;; *) break ;; esac
done
if [[ -n "\${GITFAIL:-}" && "\${a[i]:-}" == "\$GITFAIL" ]] && [[ -z "\${GITFAIL_REPO:-}" || "\$(cd "\$d" && pwd -P)" == "\$GITFAIL_REPO" ]]; then
  if [[ -n "\${GITPART:-}" ]]; then "$REAL_GIT" "\$@"; printf '?? src/par'; fi
  echo "stub-git: \$GITFAIL failed (synthetic)" >&2; exit 128
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$WORK/failgit/git"
GPATH="$WORK/failgit:$PATH"
for m in web workspace; do
  mk "$m" "fail"; put "${REPOS[0]}" src/a.js; branch
  last=$(( ${#REPOS[@]} - 1 ))
  chg "$CORE" "$TOP"; code "R22 $m: the stub alone changes nothing (control)" 0; list_is "R22 $m: a clean tree's list is empty (control)"
  gate "$CORE" "$TOP"; code "R22 $m: the gate passes the clean tree (control)" 0
  for tree in clean changed; do
    if [[ "$tree" == changed ]]; then
      for r in "${REPOS[@]}"; do put "$r" src/com.js; commit_all "$r"; put "$r" src/new.js; done
    fi
    for GITFAIL in status diff; do for GITPART in "" 1; do
      export GITFAIL GITPART GITFAIL_REPO=${REPOS[last]}
      c="R22 $m, $tree tree, git $GITFAIL fails ${GITPART:+after printing}${GITPART:-at once}"; c=${c%1}
      chg "$CORE" "$TOP"; code "$c: kit_changed_source returns 1" 1
      out=$err; has "$c: git's error is shown" "stub-git: $GITFAIL failed"
      gate "$CORE" "$TOP"; code "$c: the Stop gate refuses" 2
      has "$c: because it couldn't list the changed source" "couldn't list the changed source"
      has "$c: and the gate shows git's error" "stub-git: $GITFAIL failed"
    done; done
    unset GITFAIL GITPART GITFAIL_REPO
  done
done
GPATH=$PATH

# ==== [PROPERTY] R24: generated names and states ===========================================================================
PIECES=(a b xy ' ' '  ' '"' "'" $'\\' '\n' '\t' $'\t' $'\n' "$ACC" '->' ' -> ' - -n)
[[ -z "$LATIN" ]] || PIECES+=($'\xe9')
KINDS=(untracked modified staged deleted committed keep staged-mod staged-del com-mod com-del mv-staged mv-committed mv-plain both)
declare -A USED
new_path() {  # new_path <repo number>: NP is a path no other file of that repo prints as. No subshell: RANDOM stays seeded
  local i k g d r
  while :; do
    d=""; NP=""
    for g in 1 2; do
      (( g == 2 || RANDOM % 5 < 2 )) || continue
      r=""; k=$((1 + RANDOM % 4))
      for (( i = 0; i < k; i++ )); do r+=${PIECES[RANDOM % ${#PIECES[@]}]}; done
      if (( g == 1 )); then d="$r.d/"; else NP="$d$r"; (( RANDOM % 2 )) || NP+=.js; fi
    done
    r="$1:${NP//$'\n'/\\n}"
    [[ -z "${USED["$r"]+x}" ]] || continue
    USED["$r"]=1; return 0
  done
}
r24() {  # r24 <mock> <tree>
  local i k n r p kind path=() to=() ri=() want=()
  mk "$1" "r24-$2"; USED=()
  n=$((14 + RANDOM % 6))
  for (( i = 0; i < n; i++ )); do
    ri[i]=$((RANDOM % ${#REPOS[@]})); new_path "${ri[i]}"; path[i]=$NP; to[i]=""
    kind=${KINDS[i % ${#KINDS[@]}]}
    if [[ "$kind" == mv-* ]]; then new_path "${ri[i]}"; to[i]=$NP; fi
    case $kind in untracked | staged | committed | both) ;; *) put "${REPOS[ri[i]]}" "${path[i]}" ;; esac
  done
  branch
  for k in committed local; do
    for (( i = 0; i < n; i++ )); do
      r=${REPOS[ri[i]]}; p=${path[i]}; kind=${KINDS[i % ${#KINDS[@]}]}
      case "$k:$kind" in
        committed:committed | committed:com-mod | *:both | local:untracked | local:modified) put "$r" "$p" ;;
        committed:com-del | local:deleted) rm -- "$r/$p" || exit 2 ;;
        committed:mv-committed | local:mv-staged) mv_to "$r" "$p" "${to[i]}" ;;
        local:staged | local:staged-mod) put "$r" "$p"; git -C "$r" add -- "$p" || exit 2 ;;
        local:staged-del) git -C "$r" rm -q -- "$p" || exit 2 ;;
        local:mv-plain) [[ "${to[i]}" != */* ]] || mkdir -p -- "$r/${to[i]%/*}"; mv -- "$r/$p" "$r/${to[i]}" || exit 2 ;;
        *) continue ;;
      esac
      [[ "$k:$kind" != committed:both ]] || continue  # changed again below: listed once
      want+=("${PFX[ri[i]]}$p"); [[ -z "${to[i]}" ]] || want+=("${PFX[ri[i]]}${to[i]}")
    done
    if [[ "$k" == committed ]]; then for r in "${REPOS[@]}"; do commit_all "$r" "on feat"; done; fi
  done
  LOC=${LOCS[$2 % ${#LOCS[@]}]}
  chg "$CORE" "$TOP"; code "R24 $1 tree $2 (seed $SEED, $LOC): succeeds" 0
  list_is "R24 $1 tree $2 (seed $SEED, $LOC): exactly the changed files" "${want[@]}"
}
for m in web workspace; do
  RANDOM=$SEED
  for (( t = 1; t <= 12; t++ )); do r24 "$m" "$t"; done
done
LOC=${UTF:-C}

# ==== [PROPERTY] R23: plain names and no rename: 0.8.1's output, byte for byte =============================================
OLD="$WORK/core-0-8-1"
mkdir -p "$OLD" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$OLD/" || exit 2
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$OLD/"
cat > "$WORK/old-kc.sh" <<'OLDTEXT'
kc_repo_changed() {  # kc_repo_changed <repo> <cfgroot>
  local root=$1 cfg=$2 base branch ex f st df=
  ka_val ex FINGERPRINT_EXCLUDE
  branch=$(git -C "$root" symbolic-ref --short -q HEAD || echo DETACHED)
  base=$(base_ref "$root" "$cfg")
  st=$(git -C "$root" status --porcelain --untracked-files=all) || return 1
  if [[ -n "$base" && "$branch" != "$(base_branch "$root" "$cfg")" ]]; then
    df=$(git -C "$root" diff --name-only "$base"...HEAD) || return 1
  fi
  { awk '{print $NF}' <<<"$st"; [[ -z "$df" ]] || printf '%s\n' "$df"; } | { grep -Ev "$ex" || true; } | sort -u \
    | while IFS= read -r f; do [[ -e "$root/$f" && ! -f "$root/$f" ]] || echo "$f"; done
}
OLDTEXT
cat > "$WORK/old-diff.sh" <<'OLDTEXT'
diff_collect() {  # one repo's (or checkout's) change facts, set in mode_diff's locals; ROOT and the cwd are that checkout
  local f lab e mod name stacks cfg=$ROOT
  # a linked worktree, or a repo in a workspace, takes its base from the workspace root's config
  if kit_scope "$ROOT"; then cfg=$KS_CFG; fi
  base=$(base_ref "$ROOT" "$cfg"); mb=$(kit_merge_base "$ROOT" "$cfg" || true)
  files=""; n_files=0; n_risk=0; attn=""; deps=""; removed=""; unt=""; hooks=""; pkgs=""; applied=0; msec=""
  files=$( { git status --porcelain --untracked-files=all | awk '{print $NF}'
             [[ -n "$mb" ]] && git diff --name-only "$mb"...HEAD; } \
           | grep -v '^\.agent/' | { grep -Ev "$KIT_CACHE_EXCLUDE" || true; } | sort -u)
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    n_files=$((n_files + 1))
    if lab=$(risk_label "$f"); then attn+="- **$lab**: \`$f\`"$'\n'; n_risk=$((n_risk + 1)); fi
    if kit_vendored "$ROOT" "$f"; then
      attn+="- **vendored code** (belongs upstream): \`$f\`"$'\n'; n_risk=$((n_risk + 1))
    fi
  done <<<"$files"

  # Each applied module: its targets for the affected packages, and its dependency changes since the merge-base.
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    mod=$(av_module_path "$e") || fail_now "at \"stack module $e\""
    name=${mod##*/}; name=${name%.sh}
    if [[ ! -f "$mod" || ! -x "$mod" ]]; then
      printf 'stack module %s: %s is missing or not executable\n' "$name" "$mod"
      fail_now "at \"stack module $name\""
    fi
    AV_STATE_DIR="$ROOT/.agent/verify/$name"
    mkdir -p "$AV_STATE_DIR" "$LOGDIR" || fail_now "at \"stack module $name\""
    AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" detect
    [[ "$AV_RC" == 1 ]] && continue
    av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
    applied=$((applied + 1))
    av_targets "$mod" "$name" "$e" "$LOGDIR/stack-$name.targets"
    pkgs+=$(awk -F'\t' 'NF { printf "- `%s` — %s\n", $1, $2 }' "$LOGDIR/stack-$name.targets")$'\n'
    [[ -n "$mb" ]] || continue
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" deps-diff "$mb"
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name deps-diff" "$AV_ERR" "$name deps-diff exited $AV_RC"
    [[ "$AV_RC" != 0 ]] || deps+=$(awk -F'\t' '
      $2=="added"   {printf "- `%s`: added **%s** %s\n", $1, $3, $5}
      $2=="removed" {printf "- `%s`: removed **%s** (was %s)\n", $1, $3, $4}
      $2=="changed" {printf "- `%s`: **%s** %s → %s\n", $1, $3, $4, $5}
      $2=="new-package" {printf "- `%s`: new workspace package **%s**\n", $1, $3}' "$AV_OUT")$'\n'
    # the module's own Needs attention lines and section (design §3); exit 3: nothing
    av_attention_call "$mod" "$name" "$mb"
    while IFS= read -r f; do
      [[ -z "$f" ]] || { attn+="- **$name**: $f"$'\n'; n_risk=$((n_risk + 1)); }
    done <<<"$AV_ATT_LINES"
    [[ -z "$AV_ATT_SECT" ]] || msec+="$AV_ATT_SECT"$'\n'
  done <<<"$stacks"
  deps=${deps%$'\n'}; [[ "$deps" != *[![:space:]]* ]] && deps=""

  removed=$( { git diff --name-only --diff-filter=D "${mb:-HEAD}" -- .
               [[ -n "$mb" ]] && git diff --name-only --diff-filter=D "$mb"...HEAD -- .; } | sort -u \
    | while IFS= read -r f; do [[ -n "$f" ]] && kit_protected_test "$ROOT" "$f" && echo "- \`$f\`"; done)
  [[ -n "$removed" ]] && n_risk=$((n_risk + 1))
  [[ -n "$deps" ]] && n_risk=$((n_risk + 1))

  if (( n_files )); then
    unt=$(diff_untested)
    [[ "$unt" == *unknown* ]] || n_risk=$((n_risk + $(diff_lines "$unt")))
  fi
  hooks=$(diff_hooks)
  n_risk=$((n_risk + $(diff_lines "$hooks")))

  level=NONE; (( n_files )) && level=LOW; (( n_risk )) && level=RISK
  return 0
}
OLDTEXT
put_back() {  # put_back <lib file> <function> <old text file>: 0.8.1's definition goes last, so it's the one that runs
  local n want got
  n=$(grep -cF -- "$2() {" "$OLD/$1" || true)
  [[ "$n" == 1 ]] || { echo "not ok - lib file $1 defines $2 $n times, wanted once: 0.8.1's text can't be put back"; exit 2; }
  { printf '\n'; cat "$3"; } >> "$OLD/$1" || exit 2
  want=$(bash -c '. "$1" && declare -f "$2"' _ "$3" "$2"); got=$(bash -c '. "$1" && declare -f "$2"' _ "$OLD/$1" "$2")
  [[ -n "$want" && "$got" == "$want" ]] || { echo "not ok - $1 in the copy doesn't run 0.8.1's $2"; exit 2; }
}
put_back lib/kit-common.sh kc_repo_changed "$WORK/old-kc.sh"
put_back lib/verify/diff.sh diff_collect "$WORK/old-diff.sh"
mk web old-control; branch; put "$TOP" 'src/one two.js'
chg "$OLD" "$TOP"; eq "R23: the copy reads paths as 0.8.1 did (control)" "$out" 'two.js"'

av() {  # av <core>: agent-verify diff in $TOP; its output in $out with the report's text after it, $rc
  local c=$1 rep="$TOP/.agent/change-report.md"
  rm -f "$rep"
  (cd "$TOP" && KIT_ADAPTER="$A" LC_ALL="$LOC" "$c/bin/agent-verify" diff </dev/null >"$WORK/av.out" 2>&1); rc=$?
  out="$(<"$WORK/av.out")"$'\n'"== report =="$'\n'"$(cat "$rep" 2>&1)"$'\n'"== exit $rc =="
}
DIRS=(src migrations/v1 lib docs tests api/v1.2 node_modules/x a_b-c.d .agent "")
ENDS=(.js .ts .md .test.js _x.txt -y)
PKINDS=(untracked modified staged deleted committed com-mod com-del keep both)
seen=""
r23() {  # r23 <mock> <tree>: 1 has no change, 2 is stamped after its changes, 4 is LOW and 5 RISK whatever the seed
  local i n=0 d p r kind k path=() ri=() kinds=() a b
  mk "$1" "r23-$2"
  (( $2 == 1 )) || n=$((3 + RANDOM % 9))
  for (( i = 0; i < n; i++ )); do
    ri[i]=$((RANDOM % ${#REPOS[@]})); d=${DIRS[RANDOM % ${#DIRS[@]}]}
    path[i]="${d:+$d/}f$i${ENDS[RANDOM % ${#ENDS[@]}]}"; kinds[i]=${PKINDS[RANDOM % ${#PKINDS[@]}]}
    (( $2 != 4 )) || path[i]="src/f$i.js"
    if (( i == 0 )); then
      case $2 in 4) kinds[0]=untracked ;; 5) path[0]=migrations/v1/f0.ts kinds[0]=untracked ;; esac
    fi
    case ${kinds[i]} in untracked | staged | committed | both) ;; *) put "${REPOS[ri[i]]}" "${path[i]}" ;; esac
  done
  branch
  for k in committed local; do
    for (( i = 0; i < n; i++ )); do
      r=${REPOS[ri[i]]}; p=${path[i]}; kind=${kinds[i]}
      case "$k:$kind" in
        committed:committed | committed:com-mod | *:both | local:untracked | local:modified) put "$r" "$p" ;;
        committed:com-del | local:deleted) rm -- "$r/$p" || exit 2 ;;
        local:staged) put "$r" "$p"; git -C "$r" add -f -- "$p" || exit 2 ;;
      esac
    done
    if [[ "$k" == committed ]]; then for r in "${REPOS[@]}"; do commit_all "$r" "on feat"; done; fi
  done
  if (( $2 % 3 == 0 )); then  # paths that aren't regular files: in the report, not in the changed source
    new_git "${REPOS[0]}/nested"; ln -s /dev/null "${REPOS[0]}/masked"
  fi
  c="R23 $1 tree $2 (seed $SEED)"
  chg "$CORE" "$TOP"; a="$out|$err|$rc"; chg "$OLD" "$TOP"; b="$out|$err|$rc"
  eq "$c: kit_changed_source is 0.8.1's" "$a" "$b"
  av "$CORE"; a=$out; seen+=" $(sed -n 's/^CHANGE REPORT: \([A-Z]*\).*/\1/p' <<<"$a")"; av "$OLD"; b=$out
  eq "$c: the change report and its counts are 0.8.1's" "$a" "$b"
  if (( $2 == 2 )); then
    KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" && kit_stamp_write "$2"' _ "$CORE" "$TOP"; rc=$?
    code "$c: stamped (precondition)" 0
  fi
  gate "$CORE" "$TOP"; a="exit $rc: $out"; seen+=" gate$rc"; gate "$OLD" "$TOP"; b="exit $rc: $out"
  eq "$c: the Stop gate decides and says what 0.8.1's does" "$a" "$b"
}
for m in web workspace; do
  RANDOM=$SEED
  for (( t = 1; t <= 8; t++ )); do r23 "$m" "$t"; done
done
for w in NONE LOW RISK gate0 gate2; do
  if [[ "$seen " == *" $w "* ]]; then ok; else out="seen:$seen"; bad "R23: the generated trees include one that gives $w (seed $SEED)"; fi
done

finish
