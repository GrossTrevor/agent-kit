#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and stub bodies are literal text: nothing may expand
# The core's py stack module for fast and full (core-verify T9: R22, R13; design.md "The core's py module";
# ADAPTER.md "Stack modules and slots"). Mostly the module's verbs called directly, with AV_* set and cwd at a scratch
# git repo under $WORK, checking its plan lines and running its step commands as the driver would; then two runs of
# the core's driver by path. uv, ruff, pytest, mypy and pyright are stubs in $WORK/bin that log
# "<tool>\t<arg>|<arg>|...|\t<cwd>" to $WORK/calls.log; the uv stub's `run [options] <tool> ...` honours --directory
# and runs the tool. $WORK/nouv holds the same stubs without uv, for a PATH with no uv on it. No real Python, uv or
# linter runs and nothing reaches the network. Synthetic data only.
#
# The web kit's choices this pins (lib/vlib/py.sh, kept as R22 says):
#   - projects: every directory holding a pyproject.toml that `find . -maxdepth 4 -name pyproject.toml` finds, so
#     a/b/c/pyproject.toml (depth 4) is one and a/b/c/d/pyproject.toml (depth 5) isn't; nothing under node_modules,
#     .venv or .agent. "." is the root project;
#   - detect: exit 1 with no project and no unmanaged Python (D-9: A); else exit 0 and one line naming how many ("2 Python projects");
#   - packages: "<dir>\t<name>" per project, the dir as find gives it without "./";
#   - affected (py_targets, over AV_CHANGED): a project other than the root is affected by a changed file under
#     "<dir>/"; the root project by any changed .py file, or any pyproject.toml, uv.lock or requirements*.txt at any
#     depth. A repo with no root project has no root trigger. Lines are "<dir>\t<reason>";
#   - plan fast|full, per AV_TARGETS line in order, labelled l="py:<dir>":
#       "need\tuv" exactly once, before the first step, and only when some project is a target;
#       "step\tlint\truff (<l>)\t<dir>\t…" running `ruff check .` in <dir>;
#       with "[tool.pyright]" in its pyproject.toml "step\ttypecheck\tpyright (<l>)\t<dir>\t…" running `pyright`,
#       else with "[tool.mypy]" "step\ttypecheck\tmypy (<l>)\t<dir>\t…" running `mypy .`, else neither;
#       with a tests/ directory or a test_*.py file at the project's top "step\ttest\tpytest (<l>)\t<dir>\t…" running
#       `pytest -q -m "not e2e"`, else "untested\t<l>\tno tests/ dir or test_*.py" (the web kit's warning, word for
#       word, once the driver prints "<l> has no tests (<why>) — changes there are untested");
#       full plans the same steps as fast (the web kit's py.sh has no full-only step);
#     each tool through `uv run` when the project has a uv.lock, or a "[tool.uv" section, or uv is on PATH; else the
#     tool itself. Either way it runs in the project's directory;
#   - unmanaged code (py_unmanaged): each directory holding a tracked or untracked requirements*.txt or setup.py that no
#     project covers (with a root project, nothing is unmanaged). When a changed file is under it (or AV_ALL=1), plan
#     prints "untested\t<dir>\t<why>", <why> naming the missing pyproject.toml (the package field may read <dir> or
#     py:<dir>), and no need or step line for it. The module is driven as the driver drives it (affected over
#     AV_CHANGED, then plan over affected's lines), so the dir may reach plan as an affected target or through
#     AV_CHANGED. The driver's summary then counts it as an untested package, and its changed files under R13 too
#     only when no py target covers them ("2 packages" or "2 packages, 1 files" below; either, if consistent);
#   - any other verb exits 3; plan e2e exits 3, or 0 with no step (the web kit has no Python e2e);
#   - the web mock as committed has VERIFY_STACKS=js then VERIFY_STACKS=py (a list key: both on), and health passes
#     with a PASS line for each.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VIRTUAL_ENV UV_PROJECT_ENVIRONMENT
TAB=$'\t'
W=$(cd -P "$WORK" && pwd)
PY="$CORE/lib/stacks/py.sh"
AV="$CORE/bin/agent-verify"
CALLS="$W/calls.log"; : > "$CALLS"
UVPATH=$PATH                       # the stubs, uv among them, come first
BAREPATH="$W/nouv:/usr/bin:/bin"   # the stubs without uv, and the system's tools (no uv there: checked below)

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Stubs ---------------------------------------------------------------------------------------------------------
mkdir -p "$W/nouv"
cat > "$W/bin/uv" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")/.." && pwd -P)
me=${0##*/}
a=""; for x in "$@"; do a+="$x|"; done
printf '%s\t%s\t%s\n' "$me" "$a" "$(pwd -P)" >> "$here/calls.log"
case $me in
  uv)
    [[ "${1:-}" == run ]] || exit 0
    shift
    while (( $# )); do
      case $1 in
        --directory) cd "$2" || exit 2; shift 2 ;;
        --directory=*) cd "${1#*=}" || exit 2; shift ;;
        --) shift; break ;;
        -*) shift ;;
        *) break ;;
      esac
    done
    (( $# )) || { echo "uv stub: run without a command"; exit 2; }
    exec "$@" ;;
  ruff) echo "All checks passed!" ;;
  pytest) echo "1 passed in 0.01s" ;;
  mypy) echo "Success: no issues found in 1 source file" ;;
  pyright) echo "0 errors, 0 warnings, 0 informations" ;;
esac
exit 0
EOF
chmod +x "$W/bin/uv"
for t in ruff pytest mypy pyright; do cp -p "$W/bin/uv" "$W/bin/$t"; cp -p "$W/bin/uv" "$W/nouv/$t"; done

# ---- Repos and module calls ----------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
pyp() {  # pyp <dir> [<extra toml>]: a pyproject.toml in <dir>
  put "$1/pyproject.toml" "[project]"$'\n'"name = \"${1##*/}\""$'\n'"version = \"0.1.0\""${2:+$'\n'"$2"}
}
mkrepo() {  # mkrepo <name>: a git repo (main) with a .gitignore, committed; prints its path
  local d="$W/$1"
  new_git "$d" main >/dev/null || return 2
  put "$d/.gitignore" $'.agent/\nnode_modules/\n.venv/'
  commit "$d" || return 2
  printf '%s\n' "$d"
}
commit() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}"; }
PYPATH="" PYALL=0
pyv() {  # pyv <repo> <verb> [args]: the module there; stdout in $PO, stderr in $PE, exit in $rc
  local d=$1 mode=fast; shift
  [[ "${1:-}" == plan && -n "${2:-}" ]] && mode=$2
  mkdir -p "$d/.agent/verify/py"
  [[ -f "$W/targets" ]] || : > "$W/targets"
  [[ -f "$W/changed" ]] || : > "$W/changed"
  PO=$(cd "$d" && env PATH="${PYPATH:-$PATH}" AV_ROOT="$d" AV_MAIN="$d" AV_MODE="$mode" AV_ALL="$PYALL" \
    AV_STATE="$d/.agent/verify/py" AV_CHANGED="$W/changed" AV_TARGETS="$W/targets" CORE_HOME="$CORE" \
    KIT_DIR="$CORE/tests/mocks/web/kit" "$PY" "$@" 2>"$W/py.err" </dev/null); rc=$?
  PE=$(cat "$W/py.err")
  out="exit $rc"$'\n'"$PO"$'\n'"stderr: $PE"
  if (( SHOW )); then printf '\n$ (%s) py.sh %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
targets() { if (( $# )); then printf '%s\n' "$@" > "$W/targets"; else : > "$W/targets"; fi; }  # targets "<dir>\t<why>"...
changed() { if (( $# )); then printf '%s\n' "$@" > "$W/changed"; else : > "$W/changed"; fi; }
two_cols() {  # every non-empty line of $PO is exactly two non-empty tab-separated fields
  printf '%s\n' "$PO" | awk -F'\t' 'NF && (NF != 2 || $1 == "" || $2 == "") { b = 1 } END { exit b }'
}
col1() { printf '%s\n' "$PO" | sed '/^$/d' | cut -f1 | sort -u | paste -sd'|' -; }
psteps() {  # psteps [<dir>]: "kind:label" of the step lines (in <dir> only, when given), in order, ";"-joined
  printf '%s\n' "$PO" | awk -F'\t' -v d="${1:-}" '$1=="step" && (d=="" || $4==d) {print $2 ":" $3}' | paste -sd';' -
}
punt() { printf '%s\n' "$PO" | awk -F'\t' '$1=="untested" {print $2 "\t" $3}' | sort | paste -sd'|' -; }
nlines() { printf '%s\n' "$PO" | awk -F'\t' -v k="$1" '$1==k' | wc -l | tr -d ' '; }
stepline() { printf '%s\n' "$PO" | awk -F'\t' -v l="$1" '$1=="step" && $3==l' | head -n1; }
SO="" SRC=0 RUNPATH=""
runstep() {  # runstep <repo> <label>: runs that plan step as the driver would (bash -c in <repo>/<dir>, no AV_*)
  local line dir cmd
  line=$(stepline "$2")
  if [[ -z "$line" ]]; then SO="(no step '$2')"; SRC=99; return 0; fi
  IFS=$'\t' read -r _ _ _ dir cmd <<<"$line"
  SO=$(cd "$1/$dir" && env -u AV_ROOT -u AV_MAIN -u AV_MODE -u AV_ALL -u AV_STATE -u AV_CHANGED -u AV_TARGETS \
    PATH="${RUNPATH:-$PATH}" bash -c "$cmd" 2>&1 </dev/null); SRC=$?
  return 0
}
called() {  # called <label> <tool> <args> <cwd>: calls.log has that call
  if grep -qxF -- "$2$TAB$3$TAB$4" "$CALLS"; then ok
  else out="wanted: $2 '$3' (in $4)"$'\n'"step output: $SO"$'\n'"calls:"$'\n'"$(cat "$CALLS")"; bad "$1"; fi
}
ran() {  # ran <repo> <label> <tool> <args> <cwd>: the step ran, passed, and made that call
  : > "$CALLS"; runstep "$1" "$2"
  if [[ "$SRC" == 0 ]]; then ok; else out="exit $SRC"$'\n'"$SO"; bad "step '$2' passes when run"; fi
  called "step '$2' runs $3 $4" "$3" "$4" "$5"
}
via_uv() {  # via_uv <label> yes|no: whether the last step went through `uv run`
  local u; u=$(awk -F'\t' '$1=="uv" && $2 ~ /^run\|/' "$CALLS")
  if [[ "$2" == yes && -n "$u" ]] || [[ "$2" == no && -z "$u" ]]; then ok
  else out="calls:"$'\n'"$(cat "$CALLS")"; bad "$1"; fi
}
plan_valid() {  # plan_valid <label>: $PO passes the driver's own plan check (lib/verify/stacks.sh)
  local msg
  printf '%s\n' "$PO" > "$W/plan.check"
  # shellcheck source=../lib/verify/stacks.sh
  if msg=$(. "$CORE/lib/verify/stacks.sh" && av_plan_check "$W/plan.check" 2>&1); then ok
  else out="$msg"$'\n'"$PO"; bad "$1"; fi
}

# =================================================================================================================
# Static: the module, R18, the web mock as committed
if [[ -f "$PY" && -x "$PY" ]]; then ok; else out=""; bad "lib/stacks/py.sh exists and is executable"; fi
hits=$(grep -nE 'pyright|mypy|uv run|pytest -q' "$CORE/bin/agent-verify" "$CORE"/lib/verify/*.sh)
if [[ -z "$hits" ]]; then ok; else out=$hits; bad "R18: the driver names no pyright, mypy, uv run or pytest -q"; fi
if [[ -e /usr/bin/uv || -e /bin/uv ]]; then out=""; bad "control: no uv in /usr/bin or /bin (the bare-tool PATH)"; else ok; fi
conf=$(cat "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's VERIFY_STACKS lines are VERIFY_STACKS=js then VERIFY_STACKS=py" \
  "$(grep -E '^VERIFY_STACKS=' <<<"$conf" | paste -sd' ' -)" "VERIFY_STACKS=js VERIFY_STACKS=py"
mkdir -p "$WORK/out"
got=$(cd "$WORK/out" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-info" get VERIFY_STACKS 2>&1)
eq "web mock as committed: VERIFY_STACKS reads back js and py (both on)" "$(paste -sd' ' - <<<"$got")" "js py"
(cd "$WORK/out" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-info" health > "$W/health.out" 2>&1)
rc=$?; out=$(cat "$W/health.out")
code "web mock as committed: health exits 0" 0
hasnt "web mock as committed: no FAIL line" '^FAIL'
has "web mock as committed: a PASS line for VERIFY_STACKS entry js" '^PASS.*VERIFY_STACKS entry js: .*/lib/stacks/js\.sh'
has "web mock as committed: a PASS line for VERIFY_STACKS entry py" '^PASS.*VERIFY_STACKS entry py: .*/lib/stacks/py\.sh'

# =================================================================================================================
# detect and packages: every pyproject.toml directory to depth 4, not 5
D=$(mkrepo disc) || exit 2
pyp "$D/a"; pyp "$D/a/b/c"; pyp "$D/a/b/c/d"
pyp "$D/node_modules/pkg"; pyp "$D/.venv/x/y"; pyp "$D/.agent/x"
commit "$D"
pyv "$D" detect
code "detect: two projects: exit 0" 0
if [[ $(sed '/^$/d' <<<"$PO" | wc -l) -eq 1 && "$PO" =~ (^|[^0-9])2([^0-9]|$) && "$PO" =~ [Pp]ython ]]; then ok
else bad "detect: one line naming 2 Python projects"; fi
pyv "$D" packages
code "packages exits 0" 0
eq "packages: a (depth 2) and a/b/c (depth 4); not a/b/c/d (depth 5), node_modules, .venv or .agent" "$(col1)" "a|a/b/c"
if two_cols; then ok; else bad "packages: every line is <dir>\\t<name>"; fi

D5=$(mkrepo deep) || exit 2
pyp "$D5/w/x/y/z"; commit "$D5"
pyv "$D5" detect
code "detect: a pyproject.toml only at depth 5: exit 1 (not a project)" 1
N=$(mkrepo nopy) || exit 2
put "$N/scripts/requirements.txt" "requests==2.0"; put "$N/scripts/run.py" "print(1)"; commit "$N"
pyv "$N" detect
code "detect: no pyproject.toml (only requirements.txt), unmanaged Python (D-9: A): exit 0" 0
RT=$(mkrepo rootonly) || exit 2
pyp "$RT"; commit "$RT"
pyv "$RT" packages
eq "packages: a root pyproject.toml is the project ." "$(col1)" "."

# =================================================================================================================
# affected: py_targets, and the root project's triggers
R=$(mkrepo rootp) || exit 2
pyp "$R"; pyp "$R/svc"; commit "$R"
aff() {  # aff <changed file> <wanted dirs, |-joined>
  changed "$1"; pyv "$R" affected
  code "affected, $1 changed: exit 0" 0
  eq "affected, $1 changed" "$(col1)" "$2"
  if two_cols; then ok; else bad "affected, $1 changed: every line is <dir>\\t<reason>"; fi
}
aff README.md ""
aff tool.py "."
aff pyproject.toml "."
aff uv.lock "."
aff requirements.txt "."
aff requirements-dev.txt "."
aff docs/requirements.txt "."
aff svc/app.py ".|svc"
aff svc/data.json "svc"
aff svcx/notes.md ""
aff web/index.ts ""
S=$(mkrepo subs) || exit 2
pyp "$S/a"; pyp "$S/b"; commit "$S"
R0=$R; R=$S
aff a/x.py "a"
aff tool.py ""
aff uv.lock ""
aff requirements.txt ""
R=$R0

# =================================================================================================================
# plan fast: ruff; pyright or mypy only when configured; pytest only with tests, else untested
P=$(mkrepo plan) || exit 2
pyp "$P/p-none";    put "$P/p-none/tests/test_a.py" "def test_a(): pass"
pyp "$P/p-pyright" "[tool.pyright]"; put "$P/p-pyright/test_x.py" "def test_x(): pass"
pyp "$P/p-mypy" "[tool.mypy]"; put "$P/p-mypy/tests/test_a.py" "def test_a(): pass"
pyp "$P/p-both" $'[tool.mypy]\nstrict = true\n\n[tool.pyright]'; put "$P/p-both/tests/test_a.py" "def test_a(): pass"
pyp "$P/p-notests" "[tool.mypy]"; put "$P/p-notests/src/app.py" "X = 1"
pyp "$P/p-nested"; put "$P/p-nested/src/test_inner.py" "def test_i(): pass"
commit "$P"
changed p-none/x.py p-pyright/x.py p-mypy/x.py p-both/x.py p-notests/x.py p-nested/x.py
targets "p-none${TAB}changed" "p-pyright${TAB}changed" "p-mypy${TAB}changed" "p-both${TAB}changed" \
  "p-notests${TAB}changed" "p-nested${TAB}changed"
pyv "$P" plan fast
code "plan fast: exit 0" 0
plan_valid "plan fast: every line passes the driver's plan check"
eq "plan fast: need uv exactly once" "$(printf '%s\n' "$PO" | awk -F'\t' '$1=="need"' | paste -sd'|' -)" "need${TAB}uv"
first_need=$(printf '%s\n' "$PO" | awk -F'\t' '$1=="need" {print NR; exit}')
first_step=$(printf '%s\n' "$PO" | awk -F'\t' '$1=="step" {print NR; exit}')
if [[ -n "$first_need" && -n "$first_step" ]] && (( first_need < first_step )); then ok
else bad "plan fast: need uv comes before the first step"; fi
eq "p-none: ruff and pytest, no type checker" "$(psteps p-none)" "lint:ruff (py:p-none);test:pytest (py:p-none)"
eq "p-pyright: ruff, pyright, pytest (test_*.py at the top)" "$(psteps p-pyright)" \
  "lint:ruff (py:p-pyright);typecheck:pyright (py:p-pyright);test:pytest (py:p-pyright)"
eq "p-mypy: ruff, mypy, pytest" "$(psteps p-mypy)" "lint:ruff (py:p-mypy);typecheck:mypy (py:p-mypy);test:pytest (py:p-mypy)"
eq "p-both: pyright wins over mypy" "$(psteps p-both)" \
  "lint:ruff (py:p-both);typecheck:pyright (py:p-both);test:pytest (py:p-both)"
eq "p-notests: ruff and mypy, no pytest" "$(psteps p-notests)" "lint:ruff (py:p-notests);typecheck:mypy (py:p-notests)"
eq "p-nested: a test_*.py below the top isn't tests: ruff only" "$(psteps p-nested)" "lint:ruff (py:p-nested)"
eq "plan fast: the untested lines are the projects without tests, in the web kit's words" "$(punt)" \
  "py:p-nested${TAB}no tests/ dir or test_*.py|py:p-notests${TAB}no tests/ dir or test_*.py"
eq "plan fast: projects in AV_TARGETS order" \
  "$(printf '%s\n' "$PO" | awk -F'\t' '$1=="step" && $2=="lint" {print $4}' | paste -sd' ' -)" \
  "p-none p-pyright p-mypy p-both p-notests p-nested"
fast_steps=$(psteps)
pyv "$P" plan full
code "plan full: exit 0" 0
eq "plan full: the same steps as fast" "$(psteps)" "$fast_steps"
eq "plan full: need uv exactly once" "$(nlines need)" 1

# the commands, run as the driver runs them (uv on PATH, so through uv run)
pyv "$P" plan fast
ran "$P" "ruff (py:p-mypy)" ruff "check|.|" "$P/p-mypy"
via_uv "ruff (py:p-mypy): through uv run (uv is on PATH)" yes
ran "$P" "mypy (py:p-mypy)" mypy ".|" "$P/p-mypy"
ran "$P" "pytest (py:p-mypy)" pytest "-q|-m|not e2e|" "$P/p-mypy"
via_uv "pytest (py:p-mypy): through uv run" yes
ran "$P" "pyright (py:p-pyright)" pyright "" "$P/p-pyright"
ran "$P" "pytest (py:p-pyright)" pytest "-q|-m|not e2e|" "$P/p-pyright"

# nothing affected: no need, no step, no untested
targets; changed README.md
pyv "$P" plan fast
code "plan fast, no target: exit 0" 0
eq "plan fast, no target: no need, step or untested line" "$(nlines need)/$(nlines step)/$(nlines untested)" "0/0/0"

# =================================================================================================================
# uv run where the project uses it, the bare tool otherwise
U=$(mkrepo uvr) || exit 2
pyp "$U/plain"; put "$U/plain/test_a.py" "def test_a(): pass"
pyp "$U/locked"; put "$U/locked/uv.lock" "version = 1"; put "$U/locked/tests/test_a.py" "def test_a(): pass"
pyp "$U/tooluv" $'[tool.uv]\ndev-dependencies = []'; put "$U/tooluv/tests/test_a.py" "def test_a(): pass"
commit "$U"
targets "plain${TAB}changed" "locked${TAB}changed" "tooluv${TAB}changed"
changed plain/a.py locked/a.py tooluv/a.py
PYPATH=$BAREPATH; pyv "$U" plan fast; PYPATH=""
code "no uv on PATH: plan fast exits 0" 0
eq "no uv on PATH: still need uv once" "$(nlines need)" 1
RUNPATH=$BAREPATH
ran "$U" "ruff (py:plain)" ruff "check|.|" "$U/plain"
via_uv "no uv on PATH, no uv.lock or [tool.uv]: ruff is the bare tool" no
ran "$U" "pytest (py:plain)" pytest "-q|-m|not e2e|" "$U/plain"
via_uv "no uv on PATH, no uv.lock or [tool.uv]: pytest is the bare tool" no
RUNPATH=$UVPATH   # the same plan, run where uv exists: only the projects that use uv go through it
ran "$U" "ruff (py:plain)" ruff "check|.|" "$U/plain"
via_uv "plain project planned without uv: bare even where uv exists" no
ran "$U" "ruff (py:locked)" ruff "check|.|" "$U/locked"
via_uv "uv.lock: through uv run" yes
ran "$U" "pytest (py:locked)" pytest "-q|-m|not e2e|" "$U/locked"
via_uv "uv.lock: pytest through uv run" yes
ran "$U" "ruff (py:tooluv)" ruff "check|.|" "$U/tooluv"
via_uv "[tool.uv]: through uv run" yes
RUNPATH=""
pyv "$U" plan fast
ran "$U" "ruff (py:plain)" ruff "check|.|" "$U/plain"
via_uv "uv on PATH: a plain project goes through uv run too" yes

# =================================================================================================================
# unmanaged Python code: untested when it changed
M=$(mkrepo unm) || exit 2
pyp "$M/svc"; put "$M/svc/tests/test_a.py" "def test_a(): pass"; put "$M/svc/extra/requirements.txt" "attrs==1.0"
put "$M/scripts/requirements.txt" "requests==2.0"; put "$M/scripts/run.py" "print(1)"
put "$M/tools/setup.py" "from setuptools import setup"; put "$M/tools/x.py" "X = 1"
put "$M/misc/notes.md" "notes"
commit "$M"
unm() {  # unm <label> <wanted untested package dirs, |-joined>: $PO's untested lines (the "py:" prefix optional)
  local got why=1 line
  got=$(printf '%s\n' "$PO" | awk -F'\t' '$1=="untested" {sub(/^py:/, "", $2); print $2}' | sort | paste -sd'|' -)
  eq "$1" "$got" "$2"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    [[ "$line" =~ no\ pyproject\.toml ]] || why=0
  done < <(printf '%s\n' "$PO" | awk -F'\t' '$1=="untested" {print $3}')
  if (( why )); then ok; else bad "$1: the reason names the missing pyproject.toml"; fi
}
# Driven as the driver drives it: affected over AV_CHANGED, its lines as AV_TARGETS for plan (AV_CHANGED still set),
# so unmanaged code may reach plan either as an affected target with no pyproject.toml or through AV_CHANGED.
drive() {  # drive <repo> <changed file>...: affected, then plan fast over its targets
  local r=$1; shift
  changed "$@"; pyv "$r" affected
  printf '%s\n' "$PO" | sed '/^$/d' > "$W/targets"
  pyv "$r" plan fast
}
drive_all() {  # drive_all <repo>: --all as the driver does it: packages as targets, AV_ALL=1, nothing in AV_CHANGED
  changed; pyv "$1" packages
  printf '%s\n' "$PO" | sed '/^$/d' | awk -F'\t' '{ print $1 "\tall packages (--all)" }' > "$W/targets"
  PYALL=1; pyv "$1" plan fast; PYALL=0
}
drive "$M" scripts/run.py
code "unmanaged scripts/ changed: plan exits 0" 0
plan_valid "unmanaged: the plan passes the driver's plan check"
unm "unmanaged scripts/ changed: one untested line, for scripts" "scripts"
eq "unmanaged only: no need and no step" "$(nlines need)/$(nlines step)" "0/0"
drive "$M" tools/x.py
unm "unmanaged tools/ (setup.py) changed: untested tools" "tools"
drive "$M" misc/notes.md
unm "a directory with no Python manifest: nothing untested" ""
drive "$M" svc/extra/requirements.txt
unm "a requirements.txt inside a project isn't unmanaged" ""
eq "svc/extra changed: svc is checked" "$(psteps svc)" "lint:ruff (py:svc);test:pytest (py:svc)"
drive "$M" scripts/run.py svc/app.py
unm "scripts and svc changed: scripts untested" "scripts"
eq "scripts and svc changed: svc is checked, scripts gets no step" "$(psteps)" "lint:ruff (py:svc);test:pytest (py:svc)"
drive_all "$M"
unm "AV_ALL=1, nothing changed: every unmanaged directory is untested" "scripts|tools"
put "$M/jobs/requirements.txt" "click==8.0"; put "$M/jobs/main.py" "print(2)"   # untracked, not ignored
drive "$M" jobs/main.py
unm "an untracked requirements.txt counts too" "jobs"
MR=$(mkrepo unm-root) || exit 2
pyp "$MR"; put "$MR/tests/test_a.py" "def test_a(): pass"
put "$MR/scripts/requirements.txt" "requests==2.0"; put "$MR/scripts/run.py" "print(1)"
commit "$MR"
drive "$MR" scripts/run.py
eq "with a root project nothing is unmanaged: no untested line" "$(nlines untested)" 0
eq "the root project is labelled py:." "$(psteps .)" "lint:ruff (py:.);test:pytest (py:.)"

# =================================================================================================================
# other verbs
pyv "$P" bogus
code "an unknown verb exits 3" 3
targets "p-mypy${TAB}changed"
pyv "$P" plan e2e
if [[ "$rc" == 3 ]] || [[ "$rc" == 0 && "$(nlines step)" == 0 ]]; then ok
else bad "plan e2e: exit 3, or 0 with no step (no Python e2e)"; fi

# =================================================================================================================
# The driver end to end, VERIFY_STACKS=py
O=$(mkrepo drv) || exit 2
mkdir -p "$O/.kit"; : > "$O/.kit/mock.conf"
pyp "$O/svc" "[tool.mypy]"; put "$O/svc/app.py" "X = 1"; put "$O/svc/tests/test_app.py" "def test_x(): pass"
pyp "$O/lib2"; put "$O/lib2/mod.py" "Y = 1"
put "$O/scripts/requirements.txt" "requests==2.0"; put "$O/scripts/run.py" "print(1)"
commit "$O"
KD="$W/kits/py/kit"; mkdir -p "$KD"; cp -R "$CORE/tests/mocks/web/kit/." "$KD/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$KD/adapter.conf"
printf 'VERIFY_STACKS=py\n' >> "$KD/adapter.conf"
av() {  # av <args>: the core's driver in the drv repo; output in $out, exit in $rc
  : > "$CALLS"; SO="(a driver run)"
  out=$(cd "$O" && KIT_ADAPTER="$KD/adapter.conf" "$AV" "$@" 2>&1 </dev/null); rc=$?
  out=$(sed -E $'s/\033\\[[0-9;]*m//g' <<<"$out")   # without colour codes
  if (( SHOW )); then printf '\n$ agent-verify %s\n%s\n' "$*" "$out"; fi
  return 0
}
put "$O/svc/app.py" "X = 2"; put "$O/lib2/mod.py" "Y = 2"; put "$O/scripts/run.py" "print(2)"
av fast
code "driver, VERIFY_STACKS=py: fast passes" 0
has "driver: the summary counts lib2 and scripts as untested packages (and scripts/run.py as a file, or not)" \
  '^VERIFY fast: PASS \([0-9]+ steps; untested: 2 packages(, 1 files)?\)'
R13=0; grep -qE '^VERIFY fast: PASS .*, 1 files\)' <<<"$out" && R13=1
has "driver: ruff (py:svc) ran" 'ruff \(py:svc\)'
has "driver: mypy (py:svc) ran" 'mypy \(py:svc\)'
has "driver: pytest (py:svc) ran" 'pytest \(py:svc\)'
has "driver: ruff (py:lib2) ran" 'ruff \(py:lib2\)'
hasnt "driver: no pytest for lib2" 'pytest \(py:lib2\)'
hasnt "driver: no pyright (not configured)" 'pyright'
eq "driver: one uv works step" "$(grep -c 'uv works' <<<"$out")" 1
has "driver: lib2's warning is the web kit's" 'py:lib2 has no tests \(no tests/ dir or test_\*\.py\) — changes there are untested'
has "driver: the unmanaged warning names scripts and the missing pyproject.toml" \
  '(py:)?scripts has no tests \(.*no pyproject\.toml.*\)'
if (( R13 )); then
  has "driver, scripts/run.py counted as a file: R13 names it" "changed source files aren't checked by any stack module: scripts/run\\.py"
else
  hasnt "driver, scripts/run.py not counted as a file: no R13 warning" "aren't checked by any stack module"
fi
dout=$out
called "driver: ruff ran in svc" ruff "check|.|" "$O/svc"
called "driver: ruff ran in lib2" ruff "check|.|" "$O/lib2"
called "driver: mypy ran in svc" mypy ".|" "$O/svc"
called "driver: pytest ran in svc" pytest "-q|-m|not e2e|" "$O/svc"
via_uv "driver: through uv run (uv on PATH)" yes
U_TXT="$O/.agent/verify/untested.txt"
out=$(cat "$U_TXT" 2>&1)
has "driver: untested.txt records package py:lib2" '^package py:lib2$'
has "driver: untested.txt records the unmanaged scripts package" '^package (py:)?scripts$'
if (( R13 )); then has "driver: untested.txt records file scripts/run.py" '^file scripts/run\.py$'
else hasnt "driver: untested.txt records no file (the summary counted none)" '^file '; fi
hasnt "driver: untested.txt doesn't record svc" 'svc'
out=$dout
commit "$O"
av fast --all
code "driver, fast --all on a clean tree: passes" 0
has "driver --all: lib2 and scripts untested, no files" '^VERIFY fast: PASS \([0-9]+ steps; untested: 2 packages\)'
called "driver --all: ruff ran in svc" ruff "check|.|" "$O/svc"
called "driver --all: ruff ran in lib2" ruff "check|.|" "$O/lib2"
called "driver --all: pytest ran in svc" pytest "-q|-m|not e2e|" "$O/svc"

finish
