#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# SCAN_EXCLUDES_UNTRACKED in the scanners (core-0-8-0-verify T6: R11-R14, D-2 A; design.md §4, "Failure modes",
# "Authorization"). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch git repos under
# $WORK, with scratch kits copied from the two mocks (tests/mocks/web, tests/mocks/workspace): their VERIFY_STACKS,
# VERIFY_GRAPHS, FORMATTERS and SCAN_EXCLUDES_UNTRACKED lines dropped (no stack module applies), then given exactly the
# SCAN_EXCLUDES_UNTRACKED lines each case needs. Nothing reaches the network: semgrep and gitleaks are stubs in
# $WORK/bin that model what the real tools do with their excludes; every repo, file and marker here is synthetic.
#
# The stub semgrep (records every call's cwd and arguments in $EX_ST/sg/call-NNN.txt):
#   - targets: a directory target (full's and audit's ".") is walked as git would list it, tracked and untracked
#     files that aren't ignored; a file named explicitly (full's new untracked files, after "--") is always scanned;
#   - --exclude <p> follows gitignore's pattern syntax, as semgrep documents it, and applies to walked files only:
#     a pattern with a slash at its start or in its middle is anchored at the root (/out, gen/inner); one without
#     (out, out/) matches a path component at any depth, so --exclude out skips out/a.js AND pkg/out/t.js; a trailing
#     slash matches directories only. A tracked pkg/out/t.js next to an untracked root out/ is found only when the
#     exclude is anchored;
#   - a finding is a scanned file holding the semgrep marker; each is recorded as an absolute path in
#     $EX_ST/sg/found.txt, printed as "path:1: synthetic-rule ..." (exit 1 with --error), or with --json written to -o.
# The stub gitleaks: "git" scans nothing; "dir" walks the source's files (no .git) and reports each file holding the
# gitleaks marker whose path matches none of its config's allowlist paths (each read as a POSIX ERE, as grep -E reads
# it), as JSON to --report-path. Every git/dir call is recorded in $EX_ST/gl/ with its config's lines.
#
# Cases:
#   - R12 on the web mock: valid untracked items (a directory, a nested directory, one with a trailing slash, one that
#     doesn't exist) leave full's semgrep scan and audit's semgrep and gitleaks dir scans; tracked files at a nested
#     path whose component equals an item's name (pkg/out/t.js) and untracked files beside them are still reported;
#   - D-2 A: full's gitleaks git config allowlists none of the items, audit's dir config does, anchored at the root;
#   - R13: a tracked item is warned about once per run, naming it and the repo, and scanned; each invalid shape
#     (absolute, a .. segment, *, ?, [, a leading -, a tab) is warned about, naming it, never passed to a scanner, and
#     scanned; an empty value adds no empty exclude. A newline can't be written inside one item (the adapter's lists
#     are one item a line), so it has no case here;
#   - R11: the key in a repo's config file, or in the environment, excludes nothing (adapter-only);
#   - the workspace mock: items are relative to each repo, an item tracked in one repo is warned about there only;
#   - [PROPERTY] R14: at least 50 generated mixes of tracked, untracked, nested, missing and invalid items: full's
#     findings equal the unset run's minus those in untracked files under valid items git tracks nothing under.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES \
  VALUE_EXCLUDE AUDIT_VALUES KI_TOOL_TIMEOUT SCAN_EXCLUDES_UNTRACKED
export EX_ST="$WORK/state"
SGM=SYNTH_SG_MARK_4471   # the stub semgrep's marker
GLM=SYNTH_GL_MARK_5582   # the stub gitleaks' marker
TAB=$'\t'

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# The stub semgrep: see the test's header.
st=${EX_ST:?}
for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done
mkdir -p "$st/sg" || exit 9
n=0; for f in "$st/sg"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
call=$(printf '%s/sg/call-%03d.txt' "$st" "$((n + 1))")
cwd=$(pwd -P)
{ printf 'cwd\t%s\n' "$cwd"; for a in "$@"; do printf 'arg\t%s\n' "$a"; done; } > "$call" || exit 9
[[ "${1:-}" == scan ]] && shift
ex=(); targets=(); json=0; err=0; outf=""; prev=""; dd=0
for a in "$@"; do
  if (( dd )); then targets+=("$a"); continue; fi
  if [[ -n "$prev" ]]; then
    case "$prev" in --exclude) ex+=("$a") ;; -o|--output) outf=$a ;; esac
    prev=""; continue
  fi
  case "$a" in
    --) dd=1 ;;
    --exclude=*) ex+=("${a#--exclude=}") ;;
    --output=*) outf=${a#--output=} ;;
    --json) json=1 ;;
    --error) err=1 ;;
    --config|-c|-f|--exclude|--include|--baseline-commit|-o|--output|--timeout|-j|--jobs|--severity|--lang|-l) prev=$a ;;
    -*) ;;
    *) targets+=("$a") ;;
  esac
done
excluded() {  # excluded <path relative to the cwd>: 0 when an --exclude pattern matches it (gitignore's syntax)
  local rel=$1 p dir i last
  local -a comps
  IFS=/ read -ra comps <<<"$rel"; last=$(( ${#comps[@]} - 1 ))
  for p in ${ex[@]+"${ex[@]}"}; do
    dir=0; if [[ "$p" == */ ]]; then dir=1; p=${p%/}; fi
    [[ -n "$p" ]] || continue
    if [[ "$p" == */* ]]; then
      p=${p#/}
      # shellcheck disable=SC2053  # the pattern is a glob on purpose
      [[ "$rel" == $p/* ]] && return 0
      # shellcheck disable=SC2053
      if (( ! dir )) && [[ "$rel" == $p ]]; then return 0; fi
    else
      for i in "${!comps[@]}"; do
        if (( dir && i == last )); then continue; fi
        # shellcheck disable=SC2053
        [[ "${comps[$i]}" == $p ]] && return 0
      done
    fi
  done
  return 1
}
files=(); lst="$st/sg/list.$$"
for t in ${targets[@]+"${targets[@]}"}; do
  [[ "$t" == . ]] || t=${t#./}
  if [[ -d "$t" ]]; then
    git -C "$t" ls-files -co --exclude-standard -z > "$lst" || exit 9
    while IFS= read -r -d '' f; do
      if [[ "$t" == . ]]; then rel=$f; else rel=$t/$f; fi
      [[ -f "$rel" ]] || continue
      excluded "$rel" && continue
      files+=("$rel")
    done < "$lst"
    rm -f "$lst"
  elif [[ -f "$t" ]]; then
    files+=("$t")
  fi
done
declare -A seen=(); found=()
for f in ${files[@]+"${files[@]}"}; do
  [[ -z "${seen[$f]+x}" ]] || continue
  seen[$f]=1
  grep -q -e SYNTH_SG_MARK_4471 -- "$f" 2>/dev/null || continue
  found+=("$f")
  printf '%s/%s\n' "$cwd" "$f" >> "$st/sg/found.txt"
done
if (( json )); then
  # the paths go in on stdin, NUL-separated: jq would read a path starting with - as an option
  r=$(for f in ${found[@]+"${found[@]}"}; do printf '%s\0' "$f"; done \
    | jq -Rs '{results: [split("\u0000")[] | select(length > 0) | {check_id: "synthetic-rule", path: ., start: {line: 1}}]}') || exit 9
  if [[ -n "$outf" ]]; then printf '%s\n' "$r" > "$outf"; else printf '%s\n' "$r"; fi
  exit 0
fi
for f in ${found[@]+"${found[@]}"}; do printf '%s:1: synthetic-rule a synthetic finding\n' "$f"; done
if (( err && ${#found[@]} )); then exit 1; fi
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
# The stub gitleaks: see the test's header.
st=${EX_ST:?}
case "${1:-}" in
  version|--version|-v) echo 8.19.0; exit 0 ;;
  git|dir) ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
for a in "$@"; do [[ "$a" == --help || "$a" == -h ]] && { echo "Usage: gitleaks $1 [flags]"; exit 0; }; done
mkdir -p "$st/gl" || exit 9
n=0; for f in "$st/gl"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
call=$(printf '%s/gl/call-%03d.txt' "$st" "$((n + 1))")
sub=$1; shift
cfg=""; report=""; src=""; prev=""
for a in "$@"; do
  if [[ -n "$prev" ]]; then
    case "$prev" in --config|-c) cfg=$a ;; --report-path|-r) report=$a ;; esac
    prev=""; continue
  fi
  case "$a" in
    --config=*) cfg=${a#--config=} ;;
    --report-path=*) report=${a#--report-path=} ;;
    --config|-c|--report-path|-r|--report-format|-f|--exit-code|--log-opts|--max-target-megabytes|--log-level|-l) prev=$a ;;
    -*) ;;
    *) src=$a ;;
  esac
done
{
  printf 'cwd\t%s\n' "$(pwd -P)"; printf 'arg\t%s\n' "$sub"
  for a in "$@"; do printf 'arg\t%s\n' "$a"; done
  if [[ -n "$cfg" && -f "$cfg" ]]; then sed 's/^/cfg\t/' "$cfg"; fi
} > "$call" || exit 9
[[ "$sub" == dir ]] || exit 0
res=()
if [[ -n "$cfg" && -f "$cfg" ]]; then
  while IFS= read -r l; do
    if [[ "$l" =~ ^[[:space:]]*\'\'\'(.*)\'\'\',?[[:space:]]*$ ]]; then res+=("${BASH_REMATCH[1]}"); fi
  done < "$cfg"
fi
lst="$st/gl/list.$$"
find "${src:-.}" -type f -not -path '*/.git/*' -print0 > "$lst" || exit 9
found=()
while IFS= read -r -d '' f; do
  rel=${f#./}
  grep -q -e SYNTH_GL_MARK_5582 -- "$f" 2>/dev/null || continue
  allow=0
  for re in ${res[@]+"${res[@]}"}; do
    if grep -qE -e "$re" <<<"$rel" 2>/dev/null; then allow=1; break; fi
  done
  (( allow )) || found+=("$rel")
done < "$lst"
rm -f "$lst"
r=$(for f in ${found[@]+"${found[@]}"}; do printf '%s\0' "$f"; done \
  | jq -Rs '[split("\u0000")[] | select(length > 0) | {RuleID: "synthetic-leak", File: ., StartLine: 1}]') || exit 9
if [[ -n "$report" ]]; then printf '%s\n' "$r" > "$report"; else printf '%s\n' "$r"; fi
exit 0
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/bwrap"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits and repos ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: $WORK/kits/<name>/kit, the mock's kit without its
  # verify lists and SCAN_EXCLUDES_UNTRACKED, plus the lines given; prints the adapter.conf path
  local k="$WORK/kits/$1" m=$2 d l; shift 2
  d="$k/kit"
  rm -rf "$k"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|SCAN_EXCLUDES_UNTRACKED)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: main with the repo config committed, then branch feature checked out
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  git -C "$d" add -A && git -C "$d" commit -qm config || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf '%s\n' "$d"
}
put() {  # put <repo> <path> [both|sg|gl]: a file holding the markers (both by default)
  local r=$1 p=$2 w=${3:-both}
  mkdir -p "$(dirname "$r/$p")" || return 2
  case "$w" in
    sg) printf 'const s = "%s";\n' "$SGM" > "$r/$p" ;;
    gl) printf 'const g = "%s";\n' "$GLM" > "$r/$p" ;;
    *) printf 'const s = "%s";\nconst g = "%s";\n' "$SGM" "$GLM" > "$r/$p" ;;
  esac
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }
reset_st() { rm -rf "$EX_ST"; mkdir -p "$EX_ST/sg" "$EX_ST/gl"; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <adapter.conf> <args...>: fresh stub state, then the core's driver in <dir>; $out (no colours), $rc
  local d=$1 a=$2 raw; shift 2
  reset_st
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
rel_to() {  # rel_to <dir>: stdin's absolute paths made relative to <dir> (others kept), sorted, unique
  awk -v p="$1/" 'index($0, p) == 1 { $0 = substr($0, length(p) + 1) } { print }' | LC_ALL=C sort -u
}
sg_found() {  # SGF: the stub semgrep's findings since the last av, relative to <dir>, sorted
  SGF=$(cat "$EX_ST/sg/found.txt" 2>/dev/null | rel_to "$1")
}
all_marked() {  # all_marked <dir>: every file under <dir> holding the semgrep marker (no .git, no .agent), relative, sorted
  local t
  t=$(grep -rl --exclude-dir=.git --exclude-dir=.agent -e "$SGM" "$1" 2>/dev/null)
  [[ -z "$t" ]] || rel_to "$1" <<<"$t"
}
lines() { printf '%s\n' "$@" | LC_ALL=C sort -u; }   # lines <path>...: one a line, sorted
sg_excludes() {  # sg_excludes <cwd>: every --exclude value of the recorded semgrep calls run in <cwd>
  local f
  for f in "$EX_ST/sg"/call-*.txt; do
    [[ "$(sed -n 's/^cwd\t//p' "$f" | head -n1)" == "$1" ]] || continue
    awk -F'\t' '$1 != "arg" { next } take { print substr($0, 5); take = 0; next }
      $2 == "--exclude" { take = 1; next } $2 ~ /^--exclude=/ { v = substr($0, 5); sub(/^--exclude=/, "", v); print v }' "$f"
  done
}
gl_call() {  # GLC: the recorded gitleaks call whose subcommand is <git|dir>, run in <cwd> (the first), or empty
  local f
  GLC=""
  for f in "$EX_ST/gl"/call-*.txt; do
    [[ "$(sed -n 's/^cwd\t//p' "$f" | head -n1)" == "$2" ]] || continue
    if [[ "$(sed -n 's/^arg\t//p' "$f" | head -n1)" == "$1" ]]; then GLC=$f; return 0; fi
  done
}
gl_allowed() {  # gl_allowed <call file> <path>: 0 when an allowlist path of the call's config matches <path> (grep -E)
  local l re
  while IFS= read -r l; do
    [[ "$l" =~ ^cfg$'\t'[[:space:]]*\'\'\'(.*)\'\'\',?[[:space:]]*$ ]] || continue
    re=${BASH_REMATCH[1]}
    grep -qE -e "$re" <<<"$2" 2>/dev/null && return 0
  done < "$1"
  return 1
}
audit_rows() {  # audit_rows <dir> <tool>: the files of <tool>'s rows in <dir>'s .agent/audit/findings.tsv, sorted
  # (jq's @tsv writes a tab in a path as \t: it is read back as a tab)
  local t
  t=$(awk -F'\t' -v tool="$2" '$1 == tool { print $3 }' "$1/.agent/audit/findings.tsv" 2>/dev/null)
  t=${t//\\t/$TAB}
  [[ -z "$t" ]] || LC_ALL=C sort -u <<<"$t"
}
warn_lines() {  # warn_lines <dir> <mode>: the run's SCAN_EXCLUDES_UNTRACKED warnings (its warnings file), one a line
  local t
  t=$(cat "$1/.agent/logs/$2-warnings.txt" 2>/dev/null)
  grep -F SCAN_EXCLUDES_UNTRACKED <<<"$t"
  return 0
}
names_item() {  # names_item <text> <item>: 0 when <text> holds <item> as written, or as printf %q writes it
  local q
  printf -v q '%q' "$2"
  grep -qF -e "$2" <<<"$1" || grep -qF -e "$q" <<<"$1"
}

# ---- Preconditions -------------------------------------------------------------------------------------------------
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0
KU=$(mkkit k-unset web) || exit 2
got=$(grep -c '^SCAN_EXCLUDES_UNTRACKED=' "$KU"); eq "fixture: the unset kit has no SCAN_EXCLUDES_UNTRACKED line" "$got" 0

# =================================================================================================================
# R12 on the web mock: full's semgrep scan and audit's two scans leave valid untracked items out
KA=$(mkkit k-a web 'SCAN_EXCLUDES_UNTRACKED=out' 'SCAN_EXCLUDES_UNTRACKED=gen/inner' 'SCAN_EXCLUDES_UNTRACKED=art/' \
  'SCAN_EXCLUDES_UNTRACKED=trk' 'SCAN_EXCLUDES_UNTRACKED=ghost') || exit 2
R=$(mkrepo r-a) || exit 2
for p in src/main.js pkg/out/t.js trk/t.js gen/keep.js deep/art/t.js; do put "$R" "$p" || exit 2; done
commit_all "$R" 'tracked files' || exit 2
for p in out/a.js out/sub/b.js gen/inner/c.js art/d.js trk/u.js pkg/out/u.js other/e.js; do put "$R" "$p" || exit 2; done
ALL_A=$(lines src/main.js pkg/out/t.js trk/t.js gen/keep.js deep/art/t.js out/a.js out/sub/b.js gen/inner/c.js art/d.js \
  trk/u.js pkg/out/u.js other/e.js)
KEEP_A=$(lines src/main.js pkg/out/t.js trk/t.js gen/keep.js deep/art/t.js trk/u.js pkg/out/u.js other/e.js)
got=$(git -C "$R" ls-files -- pkg/out trk); eq "fixture: pkg/out/t.js and trk/t.js are tracked" "$got" $'pkg/out/t.js\ntrk/t.js'
got=$(git -C "$R" ls-files -- out gen/inner art ghost); eq "fixture: git tracks nothing under out, gen/inner, art, ghost" "$got" ""

av "$R" "$KU" full
sg_found "$R"; eq "unset: full's semgrep reports every marked file" "$SGF" "$ALL_A"
got=$(sg_excludes "$R"); out=$got
hasnt "unset: no --exclude names out" '^/?out/?$'

av "$R" "$KA" full
sg_found "$R"
eq "R12: full's semgrep leaves the untracked items' files out, and still reports tracked pkg/out/t.js, deep/art/t.js and untracked pkg/out/u.js" "$SGF" "$KEEP_A"
got=$(sg_excludes "$R"); out=$got
has "R12: semgrep is given an --exclude for out (the stub records its arguments)" 'out'
hasnt "R13: the tracked item trk is never an --exclude" '(^|/)trk/?$'
hasnt "no empty --exclude" '^$'
has "the built-in excludes stay (node_modules)" '^node_modules/?$'
W=$(warn_lines "$R" full)
got=$(grep -c 'trk' <<<"$W"); eq "R13: the tracked item is warned about exactly once in the run" "$got" 1
out=$W
has "R13: the warning says trk is tracked" 'trk.*tracked|tracked.*trk'
has "R13: the warning names the repo" 'r-a'
hasnt "R13: no warning about the untracked item out" '(^|[^A-Za-z0-9_-])out([^A-Za-z0-9_-]|$)'
hasnt "R13: no warning about the missing item ghost" 'ghost'
out=$(grep -E 'SCAN_EXCLUDES_UNTRACKED' <<<"$out")
has "R13: the warning is shown in full's output" 'SCAN_EXCLUDES_UNTRACKED.*trk'

av "$R" "$KA" audit
got=$(audit_rows "$R" semgrep)
eq "R12: audit's semgrep leaves the untracked items' files out (pkg/out/t.js still reported)" "$got" "$KEEP_A"
got=$(audit_rows "$R" gitleaks)
eq "R12, D-2 A: audit's gitleaks dir scan leaves the untracked items' files out (pkg/out/t.js still reported)" "$got" "$KEEP_A"
gl_call dir "$R"
if [[ -n "$GLC" ]]; then
  for p in out/a.js out/sub/b.js gen/inner/c.js art/d.js ghost/x.js; do
    if gl_allowed "$GLC" "$p"; then ok; else out=$(sed -n 's/^cfg\t//p' "$GLC"); bad "D-2 A: audit's gitleaks dir allowlist covers $p"; fi
  done
  for p in pkg/out/t.js pkg/out/u.js trk/t.js trk/u.js gen/keep.js deep/art/t.js src/main.js other/e.js out.js outx/a.js; do
    if gl_allowed "$GLC" "$p"; then out=$(sed -n 's/^cfg\t//p' "$GLC"); bad "audit's gitleaks dir allowlist is anchored and exact: it doesn't cover $p"; else ok; fi
  done
  if gl_allowed "$GLC" node_modules/x/i.js; then ok; else out=""; bad "audit's gitleaks dir allowlist keeps the built-in excludes"; fi
else
  out=$(ls "$EX_ST/gl"); bad "audit runs gitleaks dir in the repo"
fi
W=$(warn_lines "$R" audit)
got=$(grep -c 'trk' <<<"$W"); eq "R13: audit warns about the tracked item exactly once" "$got" 1

# =================================================================================================================
# D-2 A: full's gitleaks scan of the branch's commits never gets the items
RB=$(mkrepo r-b) || exit 2
for p in src/main.js pkg/out/t.js trk/t.js; do put "$RB" "$p" gl || exit 2; done
commit_all "$RB" 'tracked files' || exit 2
for p in out/a.js gen/inner/c.js art/d.js; do put "$RB" "$p" gl || exit 2; done
av "$RB" "$KA" full
gl_call git "$RB"
if [[ -n "$GLC" ]]; then
  ok
  for p in out/a.js out/sub/b.js gen/inner/c.js art/d.js ghost/x.js; do
    if gl_allowed "$GLC" "$p"; then out=$(sed -n 's/^cfg\t//p' "$GLC"); bad "D-2 A: full's gitleaks git allowlist doesn't hold $p"; else ok; fi
  done
  if gl_allowed "$GLC" node_modules/x/i.js; then ok; else out=""; bad "full's gitleaks git allowlist keeps the built-in excludes"; fi
else
  out=$(ls "$EX_ST/gl"; printf '%s\n' "$out"); bad "full runs gitleaks git over the branch's commits"
fi

# =================================================================================================================
# R13: invalid items are warned about, never passed to a scanner, and scanned
KD=$(mkkit k-d web 'SCAN_EXCLUDES_UNTRACKED=/abs-out' 'SCAN_EXCLUDES_UNTRACKED=x/../dd-out' 'SCAN_EXCLUDES_UNTRACKED=sta*-out' \
  'SCAN_EXCLUDES_UNTRACKED=qm-ou?' 'SCAN_EXCLUDES_UNTRACKED=[b]rk-out' 'SCAN_EXCLUDES_UNTRACKED=-dash-out' \
  "SCAN_EXCLUDES_UNTRACKED=tab${TAB}out" 'SCAN_EXCLUDES_UNTRACKED=""' 'SCAN_EXCLUDES_UNTRACKED=ok-out') || exit 2
got=$(grep -c "^SCAN_EXCLUDES_UNTRACKED=tab${TAB}out\$" "$KD"); eq "fixture: the tab item is one adapter line with a tab inside" "$got" 1
RD=$(mkrepo r-d) || exit 2
put "$RD" src/main.js || exit 2
commit_all "$RD" 'tracked file' || exit 2
INVALID=('/abs-out' 'x/../dd-out' 'sta*-out' 'qm-ou?' '[b]rk-out' '-dash-out' "tab${TAB}out")
DIRS=(abs-out dd-out star-out qm-out brk-out -dash-out "tab${TAB}out")
for d in "${DIRS[@]}" ok-out; do put "$RD" "$d/a.js" || exit 2; done
KEEP_D=$(lines src/main.js abs-out/a.js dd-out/a.js star-out/a.js qm-out/a.js brk-out/a.js -dash-out/a.js "tab${TAB}out/a.js")

av "$RD" "$KD" full
sg_found "$RD"
eq "R13: every invalid item is scanned (its files reported), and the valid ok-out still leaves the scan" "$SGF" "$KEEP_D"
EXV=$(sg_excludes "$RD")
W=$(warn_lines "$RD" full)
for i in "${!INVALID[@]}"; do
  it=${INVALID[$i]}
  if names_item "$W" "$it"; then ok; else out=$W; bad "R13: full warns about the invalid item '$it', naming it"; fi
done
out=$EXV
hasnt "R13: no invalid item reaches semgrep (abs-out)" 'abs-out'
hasnt "R13: no invalid item reaches semgrep (dd-out, ..)" 'dd-out|\.\.'
hasnt "R13: no invalid item reaches semgrep (sta*-out)" 'sta'
hasnt "R13: no invalid item reaches semgrep (qm-ou?)" 'qm-ou'
hasnt "R13: no invalid item reaches semgrep ([b]rk-out)" 'rk-out'
hasnt "R13: no invalid item reaches semgrep (-dash-out)" 'dash-out'
hasnt "R13: no invalid item reaches semgrep (a tab)" "$TAB"
hasnt "R13: an empty item adds no empty --exclude" '^$'
has "R13: the valid item in the same list still reaches semgrep" 'ok-out'

av "$RD" "$KD" audit
got=$(audit_rows "$RD" semgrep); eq "R13: audit's semgrep scans every invalid item" "$got" "$KEEP_D"
got=$(audit_rows "$RD" gitleaks); eq "R13: audit's gitleaks dir scan scans every invalid item" "$got" "$KEEP_D"
gl_call dir "$RD"
if [[ -n "$GLC" ]]; then
  for d in "${DIRS[@]}"; do
    if gl_allowed "$GLC" "$d/a.js"; then out=$(sed -n 's/^cfg\t//p' "$GLC"); bad "R13: audit's gitleaks allowlist doesn't cover the invalid item's $d/"; else ok; fi
  done
  if gl_allowed "$GLC" ok-out/a.js; then ok; else out=$(sed -n 's/^cfg\t//p' "$GLC"); bad "audit's gitleaks allowlist covers the valid ok-out/"; fi
else
  out=$(ls "$EX_ST/gl"); bad "audit runs gitleaks dir in r-d"
fi
W=$(warn_lines "$RD" audit)
for it in "${INVALID[@]}"; do
  if names_item "$W" "$it"; then ok; else out=$W; bad "R13: audit warns about the invalid item '$it'"; fi
done

# =================================================================================================================
# R11: adapter-only. A repo config value, or one in the environment, excludes nothing
RE=$(mkrepo r-e 'SCAN_EXCLUDES_UNTRACKED=out') || exit 2
put "$RE" src/main.js || exit 2
commit_all "$RE" 'tracked file' || exit 2
put "$RE" out/a.js || exit 2
got=$(grep -c '^SCAN_EXCLUDES_UNTRACKED=out$' "$RE/.kit/mock.conf"); eq "fixture: the repo config sets SCAN_EXCLUDES_UNTRACKED=out" "$got" 1
av "$RE" "$KU" full
sg_found "$RE"; eq "R11: a repo config SCAN_EXCLUDES_UNTRACKED excludes nothing" "$SGF" "$(lines out/a.js src/main.js)"
got=$(sg_excludes "$RE"); out=$got; hasnt "R11: the repo config's item never reaches semgrep" 'out'
reset_st
raw=$(cd "$RE" && SCAN_EXCLUDES_UNTRACKED=out KIT_ADAPTER="$KU" "$AV" full 2>&1 </dev/null); rc=$?
decolor "$raw"; out=$DC
sg_found "$RE"; eq "R11: SCAN_EXCLUDES_UNTRACKED in the environment excludes nothing" "$SGF" "$(lines out/a.js src/main.js)"
got=$(sg_excludes "$RE"); out=$got; hasnt "R11: the environment's item never reaches semgrep" 'out'
av "$RE" "$KU" audit
got=$(audit_rows "$RE" gitleaks); eq "R11: audit's gitleaks ignores the repo config's item" "$got" "$(lines out/a.js src/main.js)"

# =================================================================================================================
# The workspace mock: items are relative to each repo; tracked in one repo, untracked in another
KW=$(mkkit k-ws workspace 'SCAN_EXCLUDES_UNTRACKED=out') || exit 2
WS="$WORK/ws"
mkdir -p "$WS/.wskit" || exit 2
printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WS/src/$p" dev || exit 2
  git -C "$WS/src/$p" checkout -q -b "feature/$p" || exit 2
done
printf 'export const a = 1;\n' > "$WS/src/pkga/a.js"
commit_all "$WS/src/pkga" 'pkga' || exit 2
put "$WS/src/pkga" out/a.js || exit 2
put "$WS/src/pkgb" out/t.js || exit 2
commit_all "$WS/src/pkgb" 'pkgb' || exit 2
put "$WS/src/pkgb" out/u.js || exit 2
av "$WS" "$KW" full
sg_found "$WS"
eq "workspace: pkga's untracked out/ leaves the scan; pkgb's out/ is tracked, so both its files are reported" "$SGF" \
  "$(lines src/pkgb/out/t.js src/pkgb/out/u.js)"
got=$(sg_excludes "$WS/src/pkga"); out=$got; has "workspace: pkga's semgrep gets out as an exclude" 'out'
got=$(sg_excludes "$WS/src/pkgb"); out=$got; hasnt "workspace: pkgb's semgrep doesn't (out is tracked there)" '(^|/)out/?$'
W=$(warn_lines "$WS" full)
got=$(grep -c . <<<"$W"); eq "workspace: one SCAN_EXCLUDES_UNTRACKED warning in the run" "$got" 1
out=$W
has "workspace: the warning names pkgb" 'pkgb'
hasnt "workspace: and not pkga" 'pkga'
av "$WS" "$KW" audit
got=$(audit_rows "$WS" gitleaks); out=$got
hasnt "workspace: audit's gitleaks leaves pkga's untracked out/ out" 'pkga/out/a\.js'
has "workspace: audit's gitleaks still reports pkgb's tracked out/t.js" 'pkgb/out/t\.js'
has "workspace: audit's gitleaks still reports pkgb's untracked out/u.js" 'pkgb/out/u\.js'
got=$(audit_rows "$WS" semgrep); out=$got
hasnt "workspace: audit's semgrep leaves pkga's untracked out/ out" 'pkga/out/a\.js'
has "workspace: audit's semgrep still reports pkgb's out/t.js and out/u.js" 'pkgb/out/t\.js'

# =================================================================================================================
# [PROPERTY] R14: findings with the key set = the unset run's minus those in untracked files under valid untracked items
SEED=${SEED:-7321}
RANDOM=$SEED
CASES=${CASES:-55}
POOL=(gen out art tmpo cachex rpt snap objx stg lib2)
valid_item() {  # valid_item <item>: R13's shapes, as this test reads them
  local i=$1
  [[ -n "$i" && "$i" != /* && "$i" != -* && "$i" != *$'\t'* && "$i" != *$'\n'* ]] || return 1
  [[ "$i" != *[*?[]* ]] || return 1
  [[ "/$i/" != */../* ]] || return 1
  return 0
}
p_fail=0 p_sanity=0 p_matter=0 p_detail=""
for ((c = 1; c <= CASES; c++)); do
  R=$(mkrepo "p-$c") || exit 2
  # choose 2 to 4 distinct names
  names=(); used=" "
  ns=$((2 + RANDOM % 3))
  while (( ${#names[@]} < ns )); do
    s=${POOL[RANDOM % ${#POOL[@]}]}
    [[ "$used" == *" $s "* ]] && continue
    used+="$s "; names+=("$s")
  done
  items=(); tracked=(src/main.js); untracked=()
  for s in "${names[@]}"; do
    tracked+=("pkg/$s/t.js"); untracked+=("pkg/$s/u.js")   # a nested component with the item's name: never excluded
    k=$((RANDOM % 20))
    if (( k < 7 )); then        # U: an untracked directory
      untracked+=("$s/a.js"); (( RANDOM % 2 )) && untracked+=("$s/sub/b.js")
      if (( RANDOM % 2 )); then items+=("$s"); else items+=("$s/"); fi
    elif (( k < 10 )); then     # N: a nested untracked directory beside a tracked file
      tracked+=("$s/keep.js"); untracked+=("$s/inner/c.js"); items+=("$s/inner")
    elif (( k < 13 )); then     # T: a tracked item, with an untracked file under it too
      tracked+=("$s/t.js"); untracked+=("$s/u.js"); items+=("$s")
    elif (( k < 14 )); then     # X: an item nothing is at
      items+=("$s")
    elif (( k < 16 )); then     # F: an untracked file
      untracked+=("$s.js"); tracked+=("pkg/$s.js"); items+=("$s.js")
    else                        # I: an invalid item over an untracked directory
      case $((RANDOM % 7)) in
        0) untracked+=("$s/a.js"); items+=("/$s") ;;
        1) untracked+=("$s/a.js"); items+=("$s/../$s") ;;
        2) untracked+=("$s/a.js"); items+=("${s:0:2}*") ;;
        3) untracked+=("$s/a.js"); items+=("${s:0:${#s}-1}?") ;;
        4) untracked+=("$s/a.js"); items+=("[${s:0:1}]${s:1}") ;;
        5) untracked+=("-$s/a.js"); items+=("-$s") ;;
        6) untracked+=("$s${TAB}x/a.js"); items+=("$s${TAB}x") ;;
      esac
    fi
  done
  (( RANDOM % 4 )) || items+=("${items[0]}")   # sometimes an item twice
  for p in "${tracked[@]}"; do put "$R" "$p" sg || exit 2; done
  commit_all "$R" 'tracked files' || exit 2
  for p in "${untracked[@]}"; do put "$R" "$p" sg || exit 2; done
  # shuffle the items into a kit
  lines_k=()
  while (( ${#items[@]} )); do
    j=$((RANDOM % ${#items[@]})); lines_k+=("SCAN_EXCLUDES_UNTRACKED=${items[$j]}")
    items=("${items[@]:0:j}" "${items[@]:j+1}")
  done
  K=$(mkkit k-prop web "${lines_k[@]}") || exit 2

  av "$R" "$KU" full; sg_found "$R"; F_UNSET=$SGF
  ALL=$(all_marked "$R")
  [[ "$F_UNSET" == "$ALL" ]] || p_sanity=$((p_sanity + 1))
  # the expected findings: the unset run's, minus untracked files under a valid item git tracks nothing under
  declare -A trk=(); while IFS= read -r -d '' p; do trk[$p]=1; done < <(git -C "$R" ls-files -z; printf 'END-%s\0' "$c")
  [[ -n "${trk[END-$c]+x}" ]] || { out=""; bad "git ls-files listed the tracked files (case $c)"; }
  excl=()
  for l in "${lines_k[@]}"; do
    it=${l#SCAN_EXCLUDES_UNTRACKED=}; it=${it%/}
    valid_item "$it" || continue
    [[ -z "$(git -C "$R" ls-files -- "$it")" ]] || continue
    excl+=("$it")
  done
  want=""
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    drop=0
    if [[ -z "${trk[$f]+x}" ]]; then
      for it in ${excl[@]+"${excl[@]}"}; do
        if [[ "$f" == "$it" || "$f" == "$it"/* ]]; then drop=1; break; fi
      done
    fi
    (( drop )) || want+="$f"$'\n'
  done <<<"$F_UNSET"
  want=${want%$'\n'}
  unset trk
  [[ "$want" == "$F_UNSET" ]] || p_matter=$((p_matter + 1))

  av "$R" "$K" full; sg_found "$R"
  if [[ "$SGF" != "$want" ]]; then
    p_fail=$((p_fail + 1))
    if (( p_fail <= 3 )); then
      p_detail+="case $c (SEED=$SEED): items: $(printf '[%s] ' "${lines_k[@]#SCAN_EXCLUDES_UNTRACKED=}")"$'\n'
      p_detail+="  got:    $(tr '\n' ' ' <<<"$SGF")"$'\n'"  wanted: $(tr '\n' ' ' <<<"$want")"$'\n'
    fi
  fi
done
out="SEED=$SEED"
eq "[PROPERTY] R14 sanity: the unset run reports every marked file, in every case" "$p_sanity" 0
if (( p_matter >= CASES / 2 )); then ok; else out="cases where an item removes a finding: $p_matter of $CASES"; bad "[PROPERTY] R14 generator: at least half the cases exclude something"; fi
out=$p_detail
if (( CASES >= 50 && p_fail == 0 )); then ok
else bad "[PROPERTY] R14: in all $CASES cases, full's findings = the unset run's minus untracked files under valid untracked items ($p_fail failed)"; fi

finish
