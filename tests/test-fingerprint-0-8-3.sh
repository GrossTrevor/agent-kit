#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, stub bodies and patterns: nothing may expand here
# The fingerprint covers every file or isn't printed, and a pattern that leaves out everything is refused (core-0-8-3 T1,
# K-22, K-23, B-141, B-142). Every case runs on a web repo and on a workspace of two repos (src/a, src/b), each with a
# copy of its mock kit, through kit_changed_source, the two fingerprint functions, the stamp functions, the Stop hook
# and agent-verify.
#   - R1, R2: a FINGERPRINT_EXCLUDE that matches the empty string, or isn't a valid ERE, fails the change list whenever
#     anything changed, with no path printed and the reason on stderr; the Stop hook refuses, naming the key and
#     kit-info health. A pattern that starts with - is a pattern, not an option.
#   - R4: with nothing changed the Stop hook passes whatever the pattern is.
#   - R5: names that aren't valid UTF-8, names with a control byte after such a byte, and root-level names that start
#     with -, tracked and untracked: an edit gives a new fingerprint, in C, with LC_ALL a UTF-8 locale, and with LANG
#     alone.
#   - R6: the functions print one line of 64 hex digits and exit 0, or print nothing and fail: a refused pattern, a
#     corrupt index, git or grep failing, in either repo of a workspace. A last path that isn't a regular file, or
#     can't be read, is no failure.
#   - R7a, R7b: with no fingerprint no stamp is written, none matches, and agent-verify fast and full FAIL.
#   - [PROPERTY] R8: generated names: an edit to any changed file moves the fingerprint, and it is the same in C and UTF-8.
#   - [PROPERTY] R9: for ordinary names and patterns the value is 0.8.2's, whose formula is written out below. Left out:
#     root-level names that start with - (0.8.2's value is the fault), and patterns that count characters (a bare dot, a
#     bracket) over non-ASCII names: 0.8.2 gave those one value per locale, so R8 and R9 can't both hold.
#   - [PROPERTY] R10: generated patterns that match the empty string never let a changed checkout past the Stop hook.
# SEED=<n> reruns the properties with another seed; the seed is printed. SHOW=1 prints each command's output.
# Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" GIT_LITERAL_PATHSPECS=1 CORE
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN
cd "$WORK" || exit 2
SEED=${SEED:-20261217}
echo "# seed $SEED"
bail() { echo "test-fingerprint-0-8-3: $*" >&2; exit 2; }

# This script compares bytes; only the code under test runs in another locale (LOC).
locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^(C|en_US)\.utf-?8$' <<<"$locales" || true)
export LC_ALL=C
LOCS=(C) ALL_LOCS=(C)
if [[ -n "$UTF" ]]; then LOCS+=("$UTF"); ALL_LOCS+=("$UTF" "LANG=$UTF")
else echo "# no UTF-8 locale here: the UTF-8 cases are NOT RUN"; fi
LOC=C
LENV=()
locenv() {  # LENV: env's arguments for $LOC. LANG=<x> sets LANG alone, as a desktop session does
  if [[ "$LOC" == LANG=* ]]; then LENV=(-u LC_ALL "$LOC"); else LENV=("LC_ALL=$LOC"); fi
}
ACC=$'\xc3\xa9'   # e acute, UTF-8
INV=$'\xff'       # a byte no UTF-8 text holds
# A cut-off UTF-8 character, then two control bytes: in a UTF-8 locale bash's own read drops one of them (B-145). Not
# every invalid byte does it: after \xff, or with one control byte, read keeps the name whole.
CUT=$'\xe9\x01\x01'
if ! (printf 'x\n' > "$WORK/a$INV.ts") 2>/dev/null; then
  echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; INV="" CUT=""
fi
NOINPUT=$(sha256sum < /dev/null | cut -d' ' -f1)  # what 0.8.2 stamped when its file list was lost
HEX64='^[0-9a-f]{64}$'

for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits ----------------------------------------------------------------------------------------------------------------
TRUST="$WORK/trusted"
for m in web workspace; do
  mkdir -p "$WORK/kits/$m/kit"; cp -R "$CORE/tests/mocks/$m/kit/." "$WORK/kits/$m/kit/" || bail "can't copy the $m kit"
done
kit() {  # kit <pattern> [trusted]: A, the adapter of $M's kit with that FINGERPRINT_EXCLUDE (- keeps the default) and a stamp
  A="$WORK/kits/$M/kit/adapter.conf"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/$M/kit/adapter.conf" > "$A" || bail "can't write the $M adapter"
  printf 'VERIFY_STAMP=.agent/verify-stamp\n' >> "$A"
  [[ "$1" == - ]] || printf 'FINGERPRINT_EXCLUDE=%s\n' "$1" >> "$A"
  [[ -z "${2:-}" ]] || printf 'VERIFY_STAMP_TRUSTED=%s\n' "$TRUST" >> "$A"
}

# ---- Trees ---------------------------------------------------------------------------------------------------------------
M="" A="" TOP="" REPOS=() PFX=() UNIQ=0
put() {  # put <repo> <path>: content no other file has, and new each time
  local f="$1/$2"
  [[ "$2" != */* ]] || mkdir -p -- "${f%/*}" || bail "mkdir for $2"
  UNIQ=$((UNIQ + 1)); printf 'synthetic line %d\n' "$UNIQ" > "$f" || bail "write $2"
}
commit_all() { if ! { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}" --allow-empty; }; then bail "commit in $1"; fi; }
mk() {  # mk <web|workspace> <name>: a checkout on the base, with nothing changed. Sets M, TOP, REPOS, PFX
  local r
  M=$1 TOP="$WORK/trees/$1-$2"
  if [[ "$M" == web ]]; then
    REPOS=("$TOP") PFX=("")
    new_git "$TOP"; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=main\n' > "$TOP/.kit/mock.conf"
  else
    REPOS=("$TOP/src/a" "$TOP/src/b") PFX=(src/a/ src/b/)
    mkdir -p "$TOP/.wskit"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf"
    new_git "$TOP/src/a"; new_git "$TOP/src/b"
  fi
  for r in "${REPOS[@]}"; do printf '/.agent/\n' >> "$r/.git/info/exclude"; put "$r" base.ts; commit_all "$r" base; done
  kit -
}
feat() { local r; for r in "${REPOS[@]}"; do commit_all "$r" base; git -C "$r" checkout -q -b feat || bail "branch"; done; }
put_stamp() { mkdir -p "$TOP/.agent"; printf '%s' "$1" > "$TOP/.agent/verify-stamp"; }
no_stamp() { rm -f "$TOP/.agent/verify-stamp"; }

# ---- Running the code under test ---------------------------------------------------------------------------------------------
GPATH=$PATH OPTS='set -uo pipefail' err=""
lib() {  # lib <function> <args...>: as a hook loads the libraries; stdout in $out and $WORK/o, stderr in $err, exit in $rc
  locenv
  env "${LENV[@]}" KIT_ADAPTER="$A" PATH="$GPATH" bash -c "$OPTS"'
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    declare -F "$2" >/dev/null || exit 98
    shift; "$@"' _ "$CORE" "$@" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o") err=$(<"$WORK/e")
  if (( SHOW )); then printf '\n$ %s (%s): exit %s\n%s\n%s\n' "$*" "$LOC" "$rc" "$out" "$err"; fi
  (( rc != 98 && rc != 99 )) || bail "$1 isn't there"
}
gate() {  # gate [<background_tasks JSON>] [<VAR=value>]: the Stop hook at $TOP; stderr in $out, exit in $rc
  local p
  p=$(jq -n --arg cwd "$TOP" --argjson t "${1:-[]}" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: $t}') || bail "jq"
  locenv
  ( cd "$TOP" && env "${LENV[@]}" KIT_ADAPTER="$A" PATH="$GPATH" ${2:+"$2"} "$CORE/hooks/kit-require-verify.sh" <<<"$p" >/dev/null 2>"$WORK/e" ); rc=$?
  out=$(<"$WORK/e")
  if (( SHOW )); then printf '\n$ Stop in %s (%s): exit %s\n%s\n' "$TOP" "$LOC" "$rc" "$out"; fi
}
av() {  # av <mode>: agent-verify at $TOP; output in $out, exit in $rc
  out=$(cd "$TOP" && KIT_ADAPTER="$A" PATH="$GPATH" "$CORE/bin/agent-verify" "$1" </dev/null 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ agent-verify %s in %s: exit %s\n%s\n' "$1" "$TOP" "$rc" "$out"; fi
}
fp() {  # fp: FP is $TOP's fingerprint, or "none (exit N)"
  lib kit_fingerprint "$TOP"; FP=$out
  [[ "$rc" == 0 && "$FP" =~ $HEX64 ]] || FP="none (exit $rc)"
}
moved() {  # moved <case> <before> <after>: two fingerprints, and not the same one
  out="before: $2"$'\n'"after:  $3"
  if [[ "$2" =~ $HEX64 && "$3" =~ $HEX64 && "$2" != "$3" ]]; then ok; else bad "$1"; fi
}
silent() { if [[ ! -s "$WORK/o" ]]; then ok; else out="stdout: $out"; bad "$1: nothing on stdout"; fi; }
no_fp() {  # no_fp <case> [<dir>]: neither function has a fingerprint; with <dir>, kit_scope_fingerprint there only
  local f fs=(kit_fingerprint kit_scope_fingerprint)
  [[ -z "${2:-}" ]] || fs=(kit_scope_fingerprint)
  for f in "${fs[@]}"; do
    lib "$f" "${2:-$TOP}"
    if (( rc != 0 )); then ok; else bad "$1: $f fails (exit 0)"; fi
    silent "$1: $f"
  done
}
absent() { if [[ ! -e "$2" ]]; then ok; else out=$(head -n 3 "$2"); bad "$1: no stamp"; fi; }
REASON_EMPTY='matches the empty string'
REASON_BAD="(isn't|is not|not) (a )?valid|invalid"

# 0.8.2's fingerprint, written out: the value R9 keeps. It runs in the caller's locale, as 0.8.2 did.
cat > "$WORK/old-fp.sh" <<'EOF'
#!/usr/bin/env bash
# old-fp.sh <web|workspace> <top> <pattern>
set -uo pipefail
ex=$3
regular() { local f; while IFS= read -r -d '' f; do [[ -f "$f" ]] && printf '%s\0' "$f"; done; }
lines() { git ls-files -co --exclude-standard -z | { grep -zEv "$ex" || true; } | regular | xargs -0 -r sha256sum 2>/dev/null; }
if [[ "$1" == web ]]; then
  cd "$2" || exit 2
  lines | sha256sum | cut -d' ' -f1
else
  for r in src/a src/b; do ( cd "$2/$r" || exit 2; lines | sed "s|  |  $r/|" ); done | sha256sum | cut -d' ' -f1
fi
EOF
DEFAULT_EX='^(\.agent/|docs/|\.claude/worktrees/)|\.md$'
old_fp() { locenv; OLD=$(env "${LENV[@]}" bash "$WORK/old-fp.sh" "$M" "$TOP" "$1" 2>/dev/null); [[ "$OLD" =~ $HEX64 ]] || bail "0.8.2's formula printed $OLD"; }

# ==== R1, R2, R4: patterns that leave out everything, or aren't patterns ======================================================
EMPTIES=('' 'x|' '|x' '(x|)' 'x||y' 'x*' 'x?' 'a{0}' '^' '$' '.*' '[[:space:]]*$' '^$')
for p in "${EMPTIES[@]}"; do
  printf '\n' | grep -Eq -e "$p" || bail "'$p' doesn't match the empty string"
done
RUNNING='[{"id": "t1", "type": "subagent", "status": "running"}]'
for m in web workspace; do
  mk "$m" clean
  for p in "${EMPTIES[@]}" '('; do
    l="$m, pattern '$p', nothing changed"; kit "$p"
    lib kit_changed_source "$TOP"; code "R4 $l: the list succeeds" 0; silent "R4 $l"
    no_stamp; gate; code "R4 $l, no stamp: the stop passes" 0
    put_stamp "$NOINPUT"$'\n'; gate; code "R4 $l, with a stamp: the stop passes" 0
  done

  # the change sits in the last repo only, so in the workspace the first repo's "nothing changed" must not settle it
  mk "$m" changed; R=${REPOS[-1]}; P=${PFX[-1]}; put "$R" plain.ts
  kit -; lib kit_changed_source "$TOP"; eq "R1 $m, control: the default pattern lists the change" "$out" "${P}plain.ts"
  for p in "${EMPTIES[@]}" '('; do
    l="$m, pattern '$p'"; kit "$p"; why=$REASON_EMPTY; [[ "$p" != '(' ]] || why=$REASON_BAD
    lib kit_changed_source "$TOP"; code "R1 $l: the list fails" 1; silent "R1 $l"
    out=$err; has "R1 $l: stderr says which fault it is" "$why"
    gate; code "R2 $l: the stop is refused" 2
    has "R2 $l: the message names the key" 'FINGERPRINT_EXCLUDE'; has "R2 $l: and kit-info health" 'kit-info health'
  done
  out=$err; hasnt "R1 $m, pattern '(': it isn't called a match of the empty string" "$REASON_EMPTY"
  kit 'zzpat[0-9]|'; lib kit_changed_source "$TOP"; out=$err
  has "R1 $m: the reason is given" "$REASON_EMPTY"; hasnt "R1 $m: it holds no pattern and no file name" 'zzpat|plain\.ts'
  for p in 'x|' '('; do  # R2's exemptions
    kit "$p"
    gate "$RUNNING"; code "R2 $m, pattern '$p': a running subagent still exempts" 0
    gate '[]' AGENT_SKIP_VERIFY_GATE=1; code "R2 $m, pattern '$p': the escape hatch still works" 0
  done

  mk "$m" docs-only; put "${REPOS[-1]}" docs/guide.ts
  kit 'x|'; lib kit_changed_source "$TOP"; code "R1 $m, a change only under docs/: the list fails" 1
  gate; code "R2 $m, a change only under docs/: the stop is refused" 2
  kit -; gate; code "R2 $m, a change only under docs/, the default pattern: the stop passes (control)" 0

  # ^$ leaves out nothing in 0.8.2, so a true stamp let the stop through
  mk "$m" anchors; put "${REPOS[-1]}" plain.ts; old_fp '^$'; put_stamp "$OLD"$'\n'
  kit '^$'; gate; code "R10 $m, pattern '^\$' with the stamp 0.8.2 wrote: the stop is refused" 2

  # a pattern that starts with - is a pattern
  for p in -e. --help -V; do
    mk "$m" "dashpat$p"; R=${REPOS[-1]}; P=${PFX[-1]}; put "$R" plain.ts; kit "$p"
    lib kit_changed_source "$TOP"; code "R1 $m, pattern '$p': usable" 0; eq "R1 $m, pattern '$p': the list holds the change" "$out" "${P}plain.ts"
    gate; code "R2 $m, pattern '$p': unverified work blocks the stop" 2
    fp; f0=$FP; put "$R" plain.ts; fp; moved "R5 $m, pattern '$p': editing plain.ts" "$f0" "$FP"
  done
done

# ==== R5: every name, every locale ============================================================================================
for m in web workspace; do
  mk "$m" names; R=${REPOS[-1]}
  names=(plain.ts "caf$ACC.ts" $'a.md\nb.ts' $'x\ndocs/y.ts' 'src/-dash.ts')
  [[ -z "$INV" ]] || names+=("a$INV.ts" "b$INV"$'\x01'".ts" "c$INV/d.ts" "d$CUT.ts")
  for n in "${names[@]}"; do put "$R" "t/$n"; done
  feat
  for n in "${names[@]}"; do put "$R" "u/$n"; put "$R" "t/$n"; done
  put "$R" docs/out.ts; ln -s /dev/null "$R/masked"
  for LOC in "${ALL_LOCS[@]}"; do
    fp; f0=$FP
    for d in u t; do for n in "${names[@]}"; do
      put "$R" "$d/$n"; fp; printf -v q '%q' "$n"
      moved "R5 $m, $LOC: editing the $([[ $d == u ]] && echo untracked || echo tracked) file $q" "$f0" "$FP"; f0=$FP
    done; done
    put "$R" docs/out.ts; fp; eq "R5 $m, $LOC: editing an excluded file changes nothing" "$FP" "$f0"
  done
  LOC=C

  for n in -e.ts -c --help - --; do
    mk "$m" "root$n"; R=${REPOS[-1]}; put "$R" plain.ts; put "$R" "$n"
    for LOC in "${LOCS[@]}"; do
      fp; f0=$FP; put "$R" "$n"; fp; moved "R5 $m, $LOC: editing a root-level file named $n" "$f0" "$FP"
      f0=$FP; put "$R" plain.ts; fp; moved "R5 $m, $LOC: editing plain.ts next to a file named $n" "$f0" "$FP"
    done
    LOC=C
  done

  # what it is for: a stamp, then an edit, then the Stop hook
  for n in -e.ts ${INV:+"a$INV.ts"}; do for LOC in "${LOCS[@]}"; do
    printf -v q '%q' "$n"
    mk "$m" "stamp-$UNIQ"; R=${REPOS[-1]}; put "$R" plain.ts; put "$R" "$n"
    lib kit_stamp_write "$TOP"; code "R5 $m, $LOC, $q: the stamp is written" 0
    gate; code "R5 $m, $LOC, $q: the stamped tree passes" 0
    put "$R" "$n"; gate; code "R5 $m, $LOC, $q: editing it after the verify blocks the stop" 2
  done; done
  LOC=C
done

# ==== R6: all the files, or no fingerprint =======================================================================================
REAL_GREP=$(command -v grep) || bail "no grep"
REAL_GIT=$(command -v git) || bail "no git"
export REAL_GREP REAL_GIT STUB_LOG="$WORK/stub.log"
mkdir -p "$WORK/stubs"
# grep given -z exits 2 when its input holds the text STUB_HIT, with STUB_MODE=late after printing its output. It looks
# at the input, not at the directory, so it doesn't matter where the core runs it.
cat > "$WORK/stubs/grep" <<'EOF'
#!/usr/bin/env bash
z=0
for a in "$@"; do case "$a" in -e) break ;; --null-data) z=1 ;; --*) ;; -*z*) z=1 ;; esac; done
[[ "$z" == 1 && -n "${STUB_HIT:-}" ]] || exec "$REAL_GREP" "$@"
t=$(mktemp) || exit 2
cat > "$t"
if "$REAL_GREP" -zqF -e "$STUB_HIT" "$t"; then
  echo grep >> "$STUB_LOG"; [[ "${STUB_MODE:-}" != late ]] || "$REAL_GREP" "$@" < "$t"; rm -f "$t"; exit 2
fi
"$REAL_GREP" "$@" < "$t"; r=$?; rm -f "$t"; exit "$r"
EOF
# git ls-files prints everything, then fails, in the repo that holds the file STUB_GIT
cat > "$WORK/stubs/git" <<'EOF'
#!/usr/bin/env bash
ls=0; for a in "$@"; do [[ "$a" != ls-files ]] || ls=1; done
[[ "$ls" == 1 && -n "${STUB_GIT:-}" ]] || exec "$REAL_GIT" "$@"
"$REAL_GIT" "$@"; r=$?
if "$REAL_GIT" "$@" 2>/dev/null | "$REAL_GREP" -zqxF -e "$STUB_GIT"; then echo git >> "$STUB_LOG"; exit 128; fi
exit "$r"
EOF
chmod +x "$WORK/stubs/grep" "$WORK/stubs/git"
asked() { if [[ -s "$STUB_LOG" ]]; then ok; else out="(no call)"; bad "$1: the stub was asked"; fi; : > "$STUB_LOG"; }
: > "$STUB_LOG"

for m in web workspace; do
  mk "$m" faults; feat
  for i in "${!REPOS[@]}"; do put "${REPOS[i]}" "only-$i.ts"; done
  fp; good=$FP; old_fp "$DEFAULT_EX"; eq "R6 $m, control: a good tree's fingerprint" "$good" "$OLD"
  for p in "${EMPTIES[@]}" '('; do kit "$p"; no_fp "R6 $m, pattern '$p'"; done
  kit -
  GPATH="$WORK/stubs:$PATH"
  fp; eq "R6 $m, control: the stubs alone change nothing" "$FP" "$good"
  for (( i = ${#REPOS[@]} - 1; i >= 0; i-- )); do  # in the workspace: the second repo only, then the first only
    w=$m; [[ "$m" == web ]] || w="$m, ${PFX[i]%/} only"
    for STUB_MODE in silent late; do
      export STUB_MODE STUB_HIT="only-$i.ts"
      no_fp "R6 $w, grep fails ($STUB_MODE)"; asked "R6 $w, grep fails ($STUB_MODE)"; unset STUB_HIT
    done
    export STUB_GIT="only-$i.ts"
    no_fp "R6 $w, git ls-files fails after printing"; asked "R6 $w, git ls-files fails"; unset STUB_GIT
    idx="${REPOS[i]}/.git/index"; cp -p "$idx" "$WORK/index.bak"; printf 'not an index\n' > "$idx"
    git -C "${REPOS[i]}" ls-files >/dev/null 2>&1 && bail "git reads the corrupt index"
    no_fp "R6 $w, a corrupt index"
    OPTS='set -u'; no_fp "R6 $w, a corrupt index, in a caller without pipefail"; OPTS='set -uo pipefail'
    cp -p "$WORK/index.bak" "$idx"
  done
  GPATH=$PATH
  fp; eq "R6 $m, control: the repaired tree has its fingerprint back" "$FP" "$good"

  # The good side: one line, exit 0, whatever the last path listed is. git lists tracked files last, in byte order.
  mk "$m" last-link; R=${REPOS[-1]}; ln -s /dev/null "$R/zzz-link"; feat; put "$R" plain.ts
  last=$(git -C "$R" ls-files -co --exclude-standard | tail -n 1); eq "R6 $m: the link is the last path listed (precondition)" "$last" zzz-link
  good_side() {  # good_side <case> <pattern>: both functions print 0.8.2's value, as one line, and exit 0
    local f; old_fp "$2"
    for f in kit_fingerprint kit_scope_fingerprint; do
      lib "$f" "$TOP"; code "$1: $f exits 0" 0
      if cmp -s "$WORK/o" <(printf '%s\n' "$OLD"); then ok; else bad "$1: $f prints one line, the hash"; fi
    done
  }
  good_side "R6 $m, the last path is a link to /dev/null" "$DEFAULT_EX"
  kit '\.'; good_side "R6 $m, every path excluded by a pattern that doesn't match the empty string" '\.'
  if (( EUID == 0 )); then echo "# running as root, who can read any file: the mode-000 cases are NOT RUN"
  else
    mk "$m" last-unreadable; R=${REPOS[-1]}; put "$R" zzz.ts; feat; put "$R" plain.ts; chmod 000 "$R/zzz.ts"
    good_side "R6 $m, the last path can't be read" "$DEFAULT_EX"
    chmod 644 "$R/zzz.ts"
  fi
done
# a linked worktree of a workspace repo is a checkout of its own, with its own index
mk workspace wt; git -C "${REPOS[0]}" worktree add -q -b t1 "$WORK/trees/wt-a" || bail "worktree"
put "$WORK/trees/wt-a" new.ts
lib kit_scope_fingerprint "$WORK/trees/wt-a"; code "R6 a workspace repo's worktree, control: exit 0" 0; has "R6 a workspace repo's worktree, control: a hash" "$HEX64"
kit 'x|'; no_fp "R6 a workspace repo's worktree, pattern 'x|'" "$WORK/trees/wt-a"
kit -; printf 'not an index\n' > "${REPOS[0]}/.git/worktrees/wt-a/index"; no_fp "R6 a workspace repo's worktree, a corrupt index" "$WORK/trees/wt-a"
# the caller's shell is left as it was
LOC=${UTF:-C}; locenv; mk web shell
out=$(env "${LENV[@]}" KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
  s() { printf "%s %s %s\n" "$-" "$SHELLOPTS" "${LC_ALL-unset}"; }
  a=$(s); kit_fingerprint "$2" >/dev/null; kit_scope_fingerprint "$2" >/dev/null; b=$(s); [[ "$a" == "$b" ]] && echo same' _ "$CORE" "$TOP" 2>&1)
eq "R6: the caller's locale and shell options don't change" "$out" same
LOC=C

# ==== R7a: no fingerprint, no stamp ================================================================================================
for m in web workspace; do
  mk "$m" stamps; put "${REPOS[-1]}" plain.ts
  kit - trusted
  lib kit_stamp_write "$TOP"; code "R7a $m, control: the stamp is written" 0
  lib kit_trusted_stamp_write "$TOP"; code "R7a $m, control: the trusted stamp is written" 0
  lib kit_trusted_stamp_file "$TOP"; tf=$out; if [[ -f "$tf" ]]; then ok; else bad "R7a $m, control: it is at kit_trusted_stamp_file"; fi
  idx="${REPOS[-1]}/.git/index"; cp -p "$idx" "$WORK/index.bak"
  for c in 'x|' '(' index; do
    l="R7a $m, pattern '$c'"; pat=$c
    if [[ "$c" == index ]]; then l="R7a $m, a corrupt index"; pat=-; printf 'not an index\n' > "$idx"; fi
    no_stamp; rm -rf "$TRUST"
    kit "$pat"; lib kit_stamp_write "$TOP"; code "$l: kit_stamp_write fails" 1; absent "$l" "$TOP/.agent/verify-stamp"
    kit "$pat" trusted; lib kit_trusted_stamp_write "$TOP"; code "$l: kit_trusted_stamp_write fails" 1; absent "$l, trusted" "$tf"
    mkdir -p "$TRUST"
    for s in "$NOINPUT"$'\n' ''; do
      w="the hash of no input"; [[ -n "$s" ]] || w="an empty file"
      put_stamp "$s"; kit "$pat"; lib kit_stamp_ok "$TOP"; code "$l: a stamp holding $w doesn't match" 1
      no_stamp; printf '%s' "$s" > "$tf"; kit "$pat" trusted; lib kit_stamp_ok "$TOP"; code "$l: a trusted stamp holding $w doesn't match" 1
    done
  done
  cp -p "$WORK/index.bak" "$idx"
done

# ==== R7b: agent-verify ============================================================================================================
printf '#!/usr/bin/env bash\n[[ "${1:-}" != --version ]] || echo 1.99.0\nexit 0\n' > "$WORK/bin/semgrep"
printf '#!/usr/bin/env bash\ncase "${1:-}" in version|--version) echo 8.19.0 ;; esac\nexit 0\n' > "$WORK/bin/gitleaks"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
av_fails() {  # av_fails <case> <mode> [<where>]: FAIL, exit 1, and no stamp
  rm -rf "$TOP/.agent"; av "$2"
  code "$1: agent-verify $2 exits 1" 1; has "$1: agent-verify $2 FAILs" "VERIFY $2: FAIL${3:+.*$3}"; hasnt "$1: and prints no PASS" ': PASS'
  absent "$1" "$TOP/.agent/verify-stamp"
}
av_passes() {  # av_passes <case> <mode>: the control
  rm -rf "$TOP/.agent"; av "$2"; code "$1: agent-verify $2 exits 0 (control)" 0; has "$1: agent-verify $2 PASSes (control)" "VERIFY $2: PASS"
  if [[ -s "$TOP/.agent/verify-stamp" ]]; then ok; else bad "$1: the stamp is written (control)"; fi
}
for m in web workspace; do
  mk "$m" av-clean; av_passes "R7b $m, clean" fast
  for p in 'x|' '('; do kit "$p"; av_fails "R7b $m, pattern '$p', clean" fast; done
  if [[ "$m" == web ]]; then kit -; av_passes "R7b $m, clean" full; kit 'x|'; av_fails "R7b $m, pattern 'x|', clean" full; fi
  mk "$m" av-changed; put "${REPOS[-1]}" plain.ts; av_passes "R7b $m, changed" fast
  kit 'x|'; av_fails "R7b $m, pattern 'x|', changed" fast
  kit '('; av_fails "R7b $m, pattern '(', changed" fast 'changed files'
  kit -; printf 'not an index\n' > "${REPOS[-1]}/.git/index"; av_fails "R7b $m, a corrupt index" fast 'changed files'
done

# ==== The properties =================================================================================================================
RANDOM=$SEED
declare -A USED
join_pieces() {  # join_pieces <piece...>: JP, one to three of them. No subshell: RANDOM stays seeded
  local i k=$((1 + RANDOM % 3)); local -a ps=("$@")
  JP=""; for (( i = 0; i < k; i++ )); do JP+=${ps[RANDOM % ${#ps[@]}]}; done
}
fresh() {  # fresh <repo number> <path>: 0 when no other path of that repo prints as this one does (a real newline prints as \n)
  local k="$1:${2//$'\n'/\\n}"
  [[ -z "${USED["$k"]+x}" ]] || return 1
  USED["$k"]=1
}

# [PROPERTY] R8. Each tree has one name of every kind, then random pieces around it.
P8=(a b xy ' ' '"' "'" $'\\' '\n' $'\t' $'\n' "$ACC" '-' ${INV:+"$INV"} $'\x01')
KINDS=(' ' '"' "'" $'\\' $'\t' $'\n' "$ACC" '-' '--' ${INV:+"$INV" "$INV"$'\x01' "$CUT"})
cases=0
for m in web workspace; do for t in 1 2 3; do
  mk "$m" "r8-$t"; USED=(); NS=() RI=()
  for k in "${KINDS[@]}"; do
    r=$((RANDOM % ${#REPOS[@]}))
    while :; do
      join_pieces "${P8[@]}"; n="$k$JP"
      # a leading dash must lead at the root; any other kind may sit anywhere, below a directory too
      if [[ "$k" != -* ]]; then
        join_pieces "${P8[@]}"; (( RANDOM % 2 )) && n="$JP$n"
        join_pieces "${P8[@]}"; (( RANDOM % 3 )) || n="$JP.d/$n"
      fi
      (( RANDOM % 2 )) && n+=.ts
      fresh "$r" "$n" && break
    done
    NS+=("$n") RI+=("$r")
  done
  for i in "${!NS[@]}"; do (( i % 2 )) || put "${REPOS[RI[i]]}" "${NS[i]}"; done
  feat
  for i in "${!NS[@]}"; do put "${REPOS[RI[i]]}" "${NS[i]}"; done
  # in C: a UTF-8 locale can lose a control byte from the printed list (B-145), so the edits go by the generated names
  LOC=C; lib kit_changed_source "$TOP"; got=$(sort <<<"$out")
  want=$(for i in "${!NS[@]}"; do printf '%s%s\n' "${PFX[RI[i]]}" "${NS[i]//$'\n'/\\n}"; done | sort)
  eq "R8 $m, tree $t: kit_changed_source lists every generated name (precondition)" "$got" "$want"
  declare -A prev=() missed=()
  differ=""
  for LOC in "${LOCS[@]}"; do fp; prev[$LOC]=$FP; missed[$LOC]=""; done
  for i in "${!NS[@]}"; do
    put "${REPOS[RI[i]]}" "${NS[i]}"; cases=$((cases + 1)); printf -v q '%q' "${PFX[RI[i]]}${NS[i]}"
    for LOC in "${LOCS[@]}"; do
      fp; [[ "$FP" =~ $HEX64 && "$FP" != "${prev[$LOC]}" ]] || missed[$LOC]+="$q"$'\n'
      prev[$LOC]=$FP
    done
    [[ -z "$UTF" || "${prev[C]}" == "${prev[$UTF]}" ]] || differ+="after editing $q"$'\n'
  done
  for LOC in "${LOCS[@]}"; do
    out="seed $SEED; missed:"$'\n'"${missed[$LOC]}"
    if [[ -z "${missed[$LOC]}" ]]; then ok; else bad "R8 $m, tree $t, $LOC: every edit moves the fingerprint"; fi
  done
  if [[ -n "$UTF" ]]; then
    out="seed $SEED"$'\n'"$differ"; if [[ -z "$differ" ]]; then ok; else bad "R8 $m, tree $t: one fingerprint in both locales"; fi
  fi
done; done
LOC=C
if (( cases > 0 )); then ok; else out=""; bad "R8 ran no case"; fi
echo "# R8: $cases edits in ${#LOCS[@]} locale(s)"

# [PROPERTY] R9. Even trees: ASCII names and any pattern. Odd trees: accents too, and patterns that don't count characters.
ASCII9=(a b c 1 22 snap ' ' '"' "'" $'\\' $'\t' $'\n' - .log .md .gen.ts)
DIRS9=('' '' '' docs/ lib/ src/ 'deep/a b/')
LIT9=('^docs/' '\.md$' '^(lib|src)/' '\.gen\.ts$' '^\.agent/' snap '(^|/)-' 'b+c' '^.*\.log$' "^\\.claude/worktrees/")
CNT9=('^..\.ts$' '^[^a]+\.ts$' '[[:digit:]]{2}' '^[[:alpha:]]+/..?$' '[b-c]\.')
cases=0 real=0
for m in web workspace; do for t in 1 2 3 4 5 6; do
  mk "$m" "r9-$t"; USED=()
  names=("${ASCII9[@]}") pats=("${LIT9[@]}" "${CNT9[@]}")
  if (( t % 2 )); then names+=("$ACC" "$ACC$ACC" "$ACC"); pats=("${LIT9[@]}"); fi
  for (( i = 0; i < 12; i++ )); do
    r=$((RANDOM % ${#REPOS[@]}))
    while :; do
      join_pieces "${names[@]}"; n="${DIRS9[RANDOM % ${#DIRS9[@]}]}$JP"; (( RANDOM % 2 )) && n+=.ts
      [[ "$n" != -* ]] || n="z$n"
      fresh "$r" "$n" && break
    done
    put "${REPOS[r]}" "$n"
    (( i != 5 )) || feat
  done
  ex=${pats[RANDOM % ${#pats[@]}]}
  for (( k = RANDOM % 3; k > 0; k-- )); do ex+="|${pats[RANDOM % ${#pats[@]}]}"; done
  (( t != 1 )) || ex=$DEFAULT_EX
  if [[ "$ex" == -* ]] || printf '\n' | grep -Eq -e "$ex"; then bail "R9's generator made the pattern $ex"; fi
  kit "$ex"
  for LOC in "${LOCS[@]}"; do
    old_fp "$ex"; lib kit_fingerprint "$TOP"; cases=$((cases + 1)); [[ "$OLD" == "$NOINPUT" ]] || real=$((real + 1))
    eq "R9 $m, tree $t, $LOC, pattern '$ex' (seed $SEED): 0.8.2's fingerprint" "$out" "$OLD"
    put_stamp "$OLD"$'\n'; gate; code "R9 $m, tree $t, $LOC, pattern '$ex' (seed $SEED): a stamp 0.8.2 wrote stays good" 0
  done
done; done
LOC=C
if (( cases > 0 && real > cases / 2 )); then ok; else out="$cases cases, $real with files"; bad "R9 ran enough cases"; fi
echo "# R9: $cases comparisons"

# [PROPERTY] R10. Fragments put into each shape that also matches the empty string.
FR10=('^docs/' '\.md$' src '-x' 'x+' '^\.agent/' 'a{2}' '^(lib|gen)/' '[0-9]')
cases=0
for m in web workspace; do
  mk "$m" r10; feat; for r in "${REPOS[@]}"; do put "$r" plain.ts; put "$r" docs/n.ts; done
  for shape in 0 1 2 3 4 5 6 7 8 9 10 11; do
    x=${FR10[RANDOM % ${#FR10[@]}]} y=${FR10[RANDOM % ${#FR10[@]}]}
    case $shape in
      0) ex="$x|" ;; 1) ex="|$x" ;; 2) ex="($x|$y|)" ;; 3) ex="$x||$y" ;; 4) ex="($x)*" ;; 5) ex="($x)?" ;;
      6) ex="($x){0,2}" ;; 7) ex="^($x)?\$" ;; 8) ex="$y|($x)*" ;; 9) ex="$x|[[:space:]]*\$" ;; 10) ex="$x|^\$" ;; 11) ex="-x|" ;;
    esac
    printf '\n' | grep -Eq -e "$ex" || bail "R10's generator made '$ex', which doesn't match the empty string"
    kit "$ex"; old_fp "$ex"
    for s in none noinput old; do
      case $s in none) no_stamp ;; noinput) put_stamp "$NOINPUT"$'\n' ;; old) put_stamp "$OLD"$'\n' ;; esac
      gate; cases=$((cases + 1)); code "R10 $m, pattern '$ex' (seed $SEED), stamp: $s: the stop is refused" 2
    done
  done
done
if (( cases > 0 )); then ok; else out=""; bad "R10 ran no case"; fi
echo "# R10: $cases stops"

finish
