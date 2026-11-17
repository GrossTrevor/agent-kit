#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand
# The core's py stack module, its other verbs (core-verify T10: R22, R25, R26, R27; design.md "The core's py module"
# and "Slots"; ADAPTER.md "Stack modules and slots"): rules, scan new, scan all <tsv>, paths, tools and format. The
# verbs are called directly with cwd at a scratch git repo under $WORK (AV_* set as the driver sets them); format
# exactly as hooks/kit-format-and-lint.sh calls it (cwd the root, the path relative to it, no AV_* variables, stdin
# /dev/null). Then the driver by path for paths, and kit-info health on the web mock with FORMATTERS=py.
# Stub: ruff in $WORK/bin (ahead of any real one) logs "<subcommand>\t<flags but the last argument>\t<cwd>\t<realpath
# of its last argument>\t<--select value>" to $WORK/ruff.log. With `--output-format json` it reports, for every file
# it is given (a directory: its *.py files, minus ruff's default excludes and --extend-exclude), each line holding
# "ruff-stub: <CODE>" whose CODE starts with one of the --select entries, as ruff's JSON does (absolute filename,
# location.row, code, message "Synthetic stub finding <CODE>", and the line's text inside fix.edits), exit 0.
# Otherwise it answers from $WORK/ctl/ruff.<format|fix|check>.<out|err|exit> (fix: `check --fix`). $NORUFF is PATH
# with every ruff removed. No real ruff or uv runs, nothing reaches the network. Synthetic data only.
#
# The web kit's answers this pins (lib/vlib/common.sh ruff_new, added_lines, mode_audit's ruff pass and mode_paths;
# lib/hooks/format-and-lint.sh lines 58-61; lib/semgrep/lang/python.yml), kept exactly:
#   - rules: one line, the absolute path of lib/stacks/py/rules.yml, the web kit's python.yml byte for byte (sha256
#     below); exit 0.
#   - scan new: ruff's security rules (RUFF_SECURITY_RULES, else S102,S105,S106,S107,S301,S307,S501,S506,S602,S605)
#     over the .py lines added since the merge-base with the base branch (committed on the branch, uncommitted, and
#     every line of a new untracked file), outside VENDORED_PATHS. Only findings on added lines count: one line each,
#     "<root-relative path>:<line>: <rule> <message>", and never the line's text. Exit 0 with none, 1 with some.
#   - scan all <tsv>: the audit's ruff pass over the whole repo (excluding node_modules, .agent, dist, build, .venv)
#     with the same rules; appends "ruff\t<rule>\t<root-relative file>\t<line>" per finding to <tsv>, keeping what's
#     there; exit 0.
#   - paths: "Python projects:" then each project's dir, and "Python code agent-verify does NOT check (no
#     pyproject.toml):" then each unmanaged dir (compared trimmed: the driver indents); nothing for a repo without
#     Python; exit 0.
#   - tools: uv and ruff (whitespace-separated); exit 0.
#   - format <file>: *.py only (anything else, .pyi included: exit 3, nothing run). With ruff on PATH: `ruff format
#     --quiet <file>`, then `ruff check --fix --quiet <file>` (output and exit of both ignored), then `ruff check
#     --output-format concise <file>`, whose output (stdout and stderr) when it fails is the problems: on stdout, exit
#     1. Else exit 0 and nothing printed; no ruff on PATH: exit 0, nothing printed (skipped silently).
#   - the web mock as committed has a FORMATTERS=py line, and health passes with a PASS line for it.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VIRTUAL_ENV UV_PROJECT_ENVIRONMENT RUFF_SECURITY_RULES VENDORED_PATHS FORMATTERS BASE_BRANCH
TAB=$'\t'
W=$(cd -P "$WORK" && pwd)
PY="$CORE/lib/stacks/py.sh"
RULES="$CORE/lib/stacks/py/rules.yml"
RULES_SHA=fd43b86b2b889e3e26be4fed36523f61611076d004ad437c0477982c63a280ea
RUFF_DEFAULT="S102,S105,S106,S107,S301,S307,S501,S506,S602,S605"
AV="$CORE/bin/agent-verify"
RLOG="$W/ruff.log"; : > "$RLOG"
SECRET=synthetic-not-a-secret-7Q   # a value on flagged lines: it must never be printed

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Stub ----------------------------------------------------------------------------------------------------------
mkdir -p "$W/ctl"
sed "s|@W@|$W|g" > "$W/bin/ruff" <<'EOF'
#!/usr/bin/env bash
ctl=@W@/ctl
log=@W@/ruff.log
if [[ "${1:-}" == --version ]]; then echo "ruff 0.6.9"; exit 0; fi
(( $# )) || exit 2
sub=$1; shift
last=${*: -1}
flags="${*:1:$#-1}"
fix=0 fmt=text select="" excl=".bzr,.direnv,.eggs,.git,.git-rewrite,.hg,.mypy_cache,.nox,.pants.d,.pytype,.ruff_cache,.svn,.tox,.venv,__pypackages__,_build,buck-out,dist,node_modules,venv"
paths=()
while (( $# )); do
  case $1 in
    --fix) fix=1 ;;
    --select) select=$2; shift ;;
    --select=*) select=${1#*=} ;;
    --output-format) fmt=$2; shift ;;
    --output-format=*) fmt=${1#*=} ;;
    --extend-exclude|--exclude) excl+=",$2"; shift ;;
    --extend-exclude=*|--exclude=*) excl+=",${1#*=}" ;;
    --) shift; paths+=("$@"); break ;;
    -*) ;;
    *) paths+=("$1") ;;
  esac
  shift
done
printf '%s\t%s\t%s\t%s\t%s\n' "$sub" "$flags" "$(pwd -P)" "$(realpath -m -- "$last")" "$select" >> "$log"
if [[ "$sub" == check && "$fmt" == json ]]; then
  excluded() {  # excluded <path>: a path component is in the exclude list
    local c; local IFS=/
    for c in $1; do [[ ",$excl," == *",$c,"* ]] && return 0; done
    return 1
  }
  files=()
  for p in "${paths[@]}"; do
    if [[ -d "$p" ]]; then
      while IFS= read -r f; do excluded "${f#"$p"/}" || files+=("$f"); done < <(find "$p" -type f -name '*.py' | sort)
    elif [[ -f "$p" ]]; then files+=("$p"); fi
  done
  {
    for f in "${files[@]}"; do
      awk -v f="$(realpath -m -- "$f")" -v sel="$select" '
        match($0, /ruff-stub: [A-Z]+[0-9]+/) {
          code = substr($0, RSTART + 11, RLENGTH - 11)
          n = split(sel, s, ","); hit = 0
          for (i = 1; i <= n; i++) if (s[i] != "" && index(code, s[i]) == 1) hit = 1
          if (!hit) next
          t = $0; gsub(/\\/, "\\\\", t); gsub(/"/, "\\\"", t)
          printf "{\"cell\":null,\"code\":\"%s\",\"end_location\":{\"column\":%d,\"row\":%d},\"filename\":\"%s\",", code, length($0) + 1, NR, f
          printf "\"fix\":{\"applicability\":\"unsafe\",\"edits\":[{\"content\":\"%s\",\"end_location\":{\"column\":1,\"row\":%d},\"location\":{\"column\":1,\"row\":%d}}],\"message\":\"Remove it\"},", t, NR + 1, NR
          printf "\"location\":{\"column\":1,\"row\":%d},\"message\":\"Synthetic stub finding %s\",\"noqa_row\":%d,\"url\":\"https://docs.astral.sh/ruff/rules/\"}\n", NR, code, NR
        }' "$f"
    done
  } > "$ctl/.json.rows"
  printf '[%s]\n' "$(paste -sd, "$ctl/.json.rows")"
  rm -f "$ctl/.json.rows"
  exit 0
fi
ph=check
[[ "$sub" == format ]] && ph=format
[[ "$sub" == check && $fix == 1 ]] && ph=fix
[[ -f "$ctl/ruff.$ph.out" ]] && cat "$ctl/ruff.$ph.out"
[[ -f "$ctl/ruff.$ph.err" ]] && cat "$ctl/ruff.$ph.err" >&2
code=0; [[ -f "$ctl/ruff.$ph.exit" ]] && code=$(cat "$ctl/ruff.$ph.exit")
exit "$code"
EOF
chmod +x "$W/bin/ruff"

# PATH without any ruff: directories holding one are replaced by a copy of their links, ruff left out
NORUFF="" i=0
IFS=: read -r -a pdirs <<<"$PATH"
for d in "${pdirs[@]}"; do
  [[ -n "$d" && -d "$d" ]] || continue
  [[ "$d" == "$WORK/bin" || "$d" == "$W/bin" ]] && continue
  if [[ -e "$d/ruff" ]]; then
    i=$((i + 1)); m="$W/noruff/$i"; mkdir -p "$m"
    for e in "$d"/*; do [[ "${e##*/}" == ruff ]] || ln -s "$e" "$m/${e##*/}"; done
    d=$m
  fi
  NORUFF+="${NORUFF:+:}$d"
done

# ---- Helpers -------------------------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
add() { printf '%s\n' "$2" >> "$1"; }                               # add <file> <line>
commit() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}"; }
ctl() { put "$W/ctl/$1" "$2"; }           # ctl ruff.<phase>.<out|err|exit> <text>
ctl_reset() { rm -f "$W/ctl/"*; }

PO="" PE="" PYENV=()
pyv() {  # pyv <repo> <verb> [args]: the module there with AV_* set; stdout $PO, stderr $PE, exit $rc
  local d=$1; shift
  mkdir -p "$d/.agent/verify/py"
  [[ -f "$W/changed" ]] || : > "$W/changed"
  : > "$RLOG"
  PO=$(cd "$d" && env AV_ROOT="$d" AV_MAIN="$d" AV_MODE="${AVMODE:-full}" AV_ALL=0 AV_STATE="$d/.agent/verify/py" \
    AV_CHANGED="$W/changed" CORE_HOME="$CORE" KIT_DIR="$CORE/tests/mocks/web/kit" \
    KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" ${PYENV[@]+"${PYENV[@]}"} "$PY" "$@" 2>"$W/py.err" </dev/null)
  rc=$?
  PE=$(cat "$W/py.err")
  out="exit $rc"$'\n'"$PO"$'\n'"stderr: $PE"$'\n'"ruff calls:"$'\n'"$(cat "$RLOG")"
  if (( SHOW )); then printf '\n$ (%s) py.sh %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
fmtv() {  # fmtv <repo> <rel> [VAR=value...]: format as the hook runs it; stdout $PO, stderr $PE, exit $rc
  local d=$1 f=$2; shift 2
  : > "$RLOG"
  PO=$(cd "$d" && env "$@" "$PY" format "$f" 2>"$W/fmt.err" </dev/null); rc=$?
  PE=$(cat "$W/fmt.err")
  out="exit $rc"$'\n'"stdout: $PO"$'\n'"stderr: $PE"$'\n'"ruff calls:"$'\n'"$(cat "$RLOG")"
  if (( SHOW )); then printf '\n$ (%s) py.sh format %s\n%s\n' "$d" "$f" "$out"; fi
  return 0
}
rseq() {  # rseq <repo>: the ruff calls, "<sub> <flags> <file relative to repo>", " ; "-joined
  awk -F'\t' -v d="$1/" '
    $1 != "" {
      f = $4; if (index(f, d) == 1) f = substr(f, length(d) + 1)
      s = s (s == "" ? "" : " ; ") $1 ($2 == "" ? "" : " " $2) " " f
    }
    END { print s }' "$RLOG"
}
seq_is() { local got; got=$(rseq "$2"); eq "$1" "$got" "$3"; }
finds() { printf '%s\n' "$PO" | grep -E '^[^[:space:]]+:[0-9]+: ' | sort | paste -sd'|' -; }  # the finding lines
selects() { awk -F'\t' '$1=="check" {print $5}' "$RLOG" | sort -u | paste -sd'|' -; }
trimmed() { printf '%s\n' "$PO" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | sed '/^$/d'; }
no_secret() {  # no_secret <name>: the flagged lines' text is in neither stdout nor stderr
  if grep -qF -- "$SECRET" <<<"$PO$PE"; then bad "$1: the matched text is never printed"; else ok; fi
}

# =================================================================================================================
# Static: the moved rule pack, the web mock, health
if [[ -f "$RULES" ]]; then
  eq "lib/stacks/py/rules.yml is the web kit's python.yml, byte for byte" "$(sha256sum "$RULES" | cut -d' ' -f1)" "$RULES_SHA"
else out=""; bad "lib/stacks/py/rules.yml exists"; fi
conf=$(cat "$CORE/tests/mocks/web/kit/adapter.conf")
if grep -qxF 'FORMATTERS=py' <<<"$conf"; then ok; else out=$(grep -E '^FORMATTERS=' <<<"$conf"); bad "the web mock as committed has a FORMATTERS=py line"; fi
mkdir -p "$WORK/out"
(cd "$WORK/out" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-info" health > "$W/health.out" 2>&1)
rc=$?; out=$(cat "$W/health.out")
code "web mock as committed: health exits 0" 0
hasnt "web mock as committed: no FAIL line" '^FAIL'
has "web mock as committed: a PASS line for FORMATTERS entry py" '^PASS.*FORMATTERS entry py: .*/lib/stacks/py\.sh'
HK="$W/kits/health/kit"; mkdir -p "$HK"; cp -R "$CORE/tests/mocks/web/kit/." "$HK/"
grep -qxF 'FORMATTERS=py' "$HK/adapter.conf" || printf 'FORMATTERS=py\n' >> "$HK/adapter.conf"
(cd "$WORK/out" && KIT_ADAPTER="$HK/adapter.conf" "$CORE/bin/kit-info" health > "$W/health.out" 2>&1)
rc=$?; out=$(cat "$W/health.out")
code "web mock with FORMATTERS=py appended: health exits 0" 0
hasnt "web mock with FORMATTERS=py appended: no FAIL line" '^FAIL'
has "web mock with FORMATTERS=py appended: a PASS line for FORMATTERS entry py" '^PASS.*FORMATTERS entry py: .*/lib/stacks/py\.sh'
has "web mock with FORMATTERS=py appended: js keeps its PASS line" '^PASS.*FORMATTERS entry js: .*/lib/stacks/js\.sh'

# =================================================================================================================
# rules, tools, and a verb it doesn't have
M="$W/meta"; new_git "$M" main >/dev/null 2>&1
put "$M/pyproject.toml" '[project]
name = "meta"'
pyv "$M" rules
code "rules exits 0" 0
eq "rules prints one line" "$(printf '%s\n' "$PO" | sed '/^$/d' | wc -l | tr -d ' ')" 1
case $PO in /*) ok ;; *) bad "rules prints an absolute path" ;; esac
eq "rules names lib/stacks/py/rules.yml" "$(realpath -m -- "$PO" 2>/dev/null)" "$(realpath -m -- "$RULES")"
pyv "$M" tools
code "tools exits 0" 0
eq "tools: uv and ruff" "$(printf '%s\n' "$PO" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')" "uv ruff"
pyv "$M" no-such-verb
code "control: a verb it doesn't have exits 3" 3

# =================================================================================================================
# scan new: ruff's security rules on added lines only
S="$W/s"
new_git "$S" main >/dev/null 2>&1
put "$S/.gitignore" $'.agent/\nbuild/\n.venv/\nnode_modules/'
put "$S/.kit/mock.conf" 'VENDORED_PATHS=vendor'
put "$S/pyproject.toml" '[project]
name = "s"'
put "$S/app/old.py" "token = '$SECRET'  # ruff-stub: S105
x = 1"
put "$S/app/clean.py" 'y = 2'
put "$S/notes.txt" 'prose about ruff-stub: S105 that is not Python'
commit "$S" base
git -C "$S" checkout -q -b feat
PYENV=(VENDORED_PATHS=vendor)

: > "$W/changed"
pyv "$S" scan new
code "scan new, nothing added since the merge-base: exit 0" 0
eq "scan new, nothing added: no finding lines (the committed finding on main isn't new)" "$(finds)" ""

add "$S/app/old.py" "pw = '$SECRET'  # ruff-stub: S105"
add "$S/app/old.py" 'z = 3'
commit "$S" "feat: more"
add "$S/app/clean.py" 'exec(code)  # ruff-stub: S102'
put "$S/app/new.py" 'x = 0
subprocess.call(cmd, shell=True)  # ruff-stub: S602'
put "$S/notes2.txt" 'ruff-stub: S602 in a new text file'
put "$S/vendor/lib.py" "k = '$SECRET'  # ruff-stub: S105"
put "$S/.agent/tmp/gen.py" "g = '$SECRET'  # ruff-stub: S105"
put "$S/build/out.py" "b = '$SECRET'  # ruff-stub: S105"
put "$S/.venv/lib/site.py" "v = '$SECRET'  # ruff-stub: S105"
put "$S/node_modules/pkg/m.py" "m = '$SECRET'  # ruff-stub: S105"
printf '%s\n' app/old.py app/clean.py app/new.py notes2.txt vendor/lib.py > "$W/changed"

pyv "$S" scan new
code "scan new, findings on added lines: exit 1" 1
eq "scan new: one line per finding on an added line (committed, uncommitted, new untracked file); none elsewhere" \
  "$(finds)" \
  "app/clean.py:2: S102 Synthetic stub finding S102|app/new.py:2: S602 Synthetic stub finding S602|app/old.py:3: S105 Synthetic stub finding S105"
if grep -qE '^app/old\.py:1:' <<<"$PO"; then bad "scan new: a finding on a line main already had isn't reported"; else ok; fi
if grep -qE '^vendor/' <<<"$PO"; then bad "scan new: nothing under VENDORED_PATHS is reported"; else ok; fi
if grep -qE 'notes2?\.txt' <<<"$PO"; then bad "scan new: only .py files are scanned"; else ok; fi
no_secret "scan new"
eq "scan new: ruff runs with the default security rules" "$(selects)" "$RUFF_DEFAULT"

PYENV=(VENDORED_PATHS=vendor RUFF_SECURITY_RULES=S602)
pyv "$S" scan new
code "scan new, RUFF_SECURITY_RULES=S602: exit 1" 1
eq "scan new, RUFF_SECURITY_RULES=S602: only that rule's findings" "$(finds)" "app/new.py:2: S602 Synthetic stub finding S602"
eq "scan new, RUFF_SECURITY_RULES=S602: ruff runs with those rules" "$(selects)" "S602"
PYENV=(VENDORED_PATHS=vendor RUFF_SECURITY_RULES=S3)
pyv "$S" scan new
code "scan new, RUFF_SECURITY_RULES matching nothing added: exit 0" 0
eq "scan new, RUFF_SECURITY_RULES matching nothing added: no finding lines" "$(finds)" ""

# =================================================================================================================
# scan all <tsv>: the whole repo, appended rows
rm -rf "$S/vendor"
TSV="$W/findings.tsv"
printf 'semgrep\tsynthetic.rule\tweb/a.ts\t7\n' > "$TSV"
PYENV=()
pyv "$S" scan all "$TSV"
code "scan all exits 0" 0
eq "scan all: the rows already in the tsv are kept, first" "$(head -n1 "$TSV")" "semgrep${TAB}synthetic.rule${TAB}web/a.ts${TAB}7"
eq "scan all: one ruff row per finding in the repo (old ones too), none under node_modules, .agent, build or .venv" \
  "$(tail -n +2 "$TSV" | sort | paste -sd'|' -)" \
  "ruff${TAB}S102${TAB}app/clean.py${TAB}2|ruff${TAB}S105${TAB}app/old.py${TAB}1|ruff${TAB}S105${TAB}app/old.py${TAB}3|ruff${TAB}S602${TAB}app/new.py${TAB}2"
if grep -qF -- "$SECRET" "$TSV"; then bad "scan all: the matched text is never written"; else ok; fi
no_secret "scan all"
eq "scan all: ruff runs with the default security rules" "$(selects)" "$RUFF_DEFAULT"
printf 'semgrep\tsynthetic.rule\tweb/a.ts\t7\n' > "$TSV"
PYENV=(RUFF_SECURITY_RULES=S602)
pyv "$S" scan all "$TSV"
code "scan all, RUFF_SECURITY_RULES=S602: exit 0" 0
eq "scan all, RUFF_SECURITY_RULES=S602: only that rule's rows are appended" "$(tail -n +2 "$TSV" | paste -sd'|' -)" \
  "ruff${TAB}S602${TAB}app/new.py${TAB}2"
PYENV=()

# =================================================================================================================
# paths
P="$W/p"
new_git "$P" main >/dev/null 2>&1
put "$P/svc/api/pyproject.toml" '[project]
name = "api"'
put "$P/tools/pyproject.toml" '[project]
name = "tools"'
put "$P/scripts/requirements.txt" 'requests==2.0.0'
put "$P/scripts/run.py" 'print(1)'
commit "$P" fixture
pyv "$P" paths
code "paths exits 0" 0
eq "paths: the projects, then the Python code it doesn't check" "$(trimmed)" "Python projects:
svc/api
tools
Python code agent-verify does NOT check (no pyproject.toml):
scripts"
N="$W/nopy"
new_git "$N" main >/dev/null 2>&1
pyv "$N" paths
code "paths, no Python: exit 0" 0
eq "paths, no Python: prints nothing" "$(trimmed)" ""

# =================================================================================================================
# format: ruff format, then ruff check --fix, then what's left
F="$W/f"
new_git "$F" main >/dev/null 2>&1
put "$F/pyproject.toml" '[project]
name = "f"'
put "$F/src/a.py" 'a = 1'
put "$F/pkg/sub/b.py" 'b = 2'
ctl_reset
fmtv "$F" src/a.py
code "format, clean: exit 0" 0
eq "format, clean: prints nothing" "$PO" ""
seq_is "format: ruff format, then ruff check --fix, then ruff check (concise)" "$F" \
  "format --quiet src/a.py ; check --fix --quiet src/a.py ; check --output-format concise src/a.py"
fmtv "$F" pkg/sub/b.py
code "format, a nested file: exit 0" 0
seq_is "format: the file ruff gets is the edited file" "$F" \
  "format --quiet pkg/sub/b.py ; check --fix --quiet pkg/sub/b.py ; check --output-format concise pkg/sub/b.py"

ctl ruff.format.out "format pass noise (synthetic)"
ctl ruff.fix.out "fix pass noise (synthetic)"
ctl ruff.check.out "src/a.py:1:1: F401 synthetic unused import"
ctl ruff.check.exit 1
fmtv "$F" src/a.py
code "format, problems left: exit 1" 1
if grep -qF 'F401 synthetic unused import' <<<"$PO"; then ok; else bad "format, problems left: the problems on stdout"; fi
if grep -qF 'pass noise' <<<"$PO"; then bad "format: the format and --fix passes' output isn't reported"; else ok; fi
ctl_reset
ctl ruff.check.err "src/a.py:1:1: E999 synthetic syntax error on stderr"
ctl ruff.check.exit 1
fmtv "$F" src/a.py
code "format, problems on stderr: exit 1" 1
if grep -qF 'E999 synthetic syntax error on stderr' <<<"$PO"; then ok; else bad "format: stderr of the check counts as problems, on stdout"; fi
ctl_reset
ctl ruff.check.out "All checks passed!"
fmtv "$F" src/a.py
code "format, the check prints but passes: exit 0" 0
eq "format, the check prints but passes: prints nothing" "$PO" ""
ctl_reset
ctl ruff.format.exit 2
ctl ruff.fix.exit 1
fmtv "$F" src/a.py
code "format, ruff format and --fix fail, check clean: exit 0 (their results are ignored)" 0
ctl_reset

if PATH=$NORUFF command -v ruff >/dev/null 2>&1; then out="$NORUFF"; bad "precondition: no ruff on \$NORUFF"; fi
fmtv "$F" src/a.py PATH="$NORUFF"
code "format, no ruff on PATH: exit 0 (skipped silently)" 0
eq "format, no ruff on PATH: prints nothing" "$PO$PE" ""

for x in src/z.pyi src/z.ts notes.txt pyproject.toml Makefile src/z.sh src/z.pyc; do
  put "$F/$x" 'synthetic'
  fmtv "$F" "$x"
  code "format $x: exit 3 (not my file)" 3
  seq_is "format $x: nothing runs" "$F" ""
done

# =================================================================================================================
# The driver: paths with VERIFY_STACKS=py
KD="$W/kits/paths/kit"; mkdir -p "$KD"; cp -R "$CORE/tests/mocks/web/kit/." "$KD/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$KD/adapter.conf"
printf 'VERIFY_STACKS=py\n' >> "$KD/adapter.conf"
mkdir -p "$P/.kit"; : > "$P/.kit/mock.conf"
put "$P/.gitignore" '.agent/'
commit "$P" enable
out=$(cd "$P" && KIT_ADAPTER="$KD/adapter.conf" "$AV" paths 2>&1 </dev/null); rc=$?
out=$(sed -E $'s/\033\\[[0-9;]*m//g' <<<"$out")
if (( SHOW )); then printf '\n$ agent-verify paths\n%s\n' "$out"; fi
code "driver paths, VERIFY_STACKS=py: exits 0" 0
has "driver paths: a py section" '^py:$'
has "driver paths: the module's lines, indented" '^ +Python projects:$'
has "driver paths: a project line" '^ +svc/api$'
has "driver paths: uv joins the tool table" '^ +uv +(ok|not installed)$'
has "driver paths: ruff joins the tool table" '^ +ruff +(ok|not installed)$'

finish
