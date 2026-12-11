#!/usr/bin/env bash
# The py stack module: Python projects (every pyproject.toml directory), their checks, and unmanaged Python code.
# Called as `py.sh <verb> [args]` by the driver (ADAPTER.md "Stack modules and slots"); this file serves the verbs
# detect, packages, affected, plan fast|full, rules, scan new|all, paths, tools, format and counts. Exit 3 for any other
# verb (plan e2e too: there is no Python e2e).
# The choices are a kit's original Python flow, kept exactly.
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
ROOT=${AV_ROOT:-$PWD}
# shellcheck source=/dev/null
. "$HERE/../kit-common.sh"
RUFF_SECURITY_DEFAULT="S102,S105,S106,S107,S301,S307,S501,S506,S602,S605"

py_projects() {
  (cd "$ROOT" && find . -maxdepth 4 -name pyproject.toml -not -path '*/node_modules/*' -not -path '*/.venv/*' \
     -not -path './.agent/*' -printf '%h\n' 2>/dev/null | sed 's|^\./||' | sort)
}

# Python code without a pyproject.toml (requirements.txt / setup.py only) and under no project; empty with a root project.
py_unmanaged() {
  local projects d p; projects=$(py_projects)
  (cd "$ROOT" && git ls-files -co --exclude-standard -- 'requirements*.txt' '*/requirements*.txt' 'setup.py' '*/setup.py' 2>/dev/null) \
    | xargs -r -n1 dirname | sort -u | while read -r d; do
        for p in $projects; do [[ "$p" == . || "$d" == "$p" || "$d" == "$p"/* ]] && continue 2; done
        echo "$d"
      done
}

py_changed() { if [[ -f "${AV_CHANGED:-}" ]]; then cat "$AV_CHANGED"; fi; return 0; }

changed_under() {  # changed_under <dir> <changed text>: any changed file below <dir>/; for the root ., a changed Python file
  # (.py, requirements*.txt, setup.py) that sits under no pyproject.toml project
  local projects
  if [[ "$1" != . ]]; then awk -v p="$1/" 'index($0, p) == 1 { f = 1 } END { exit !f }' <<<"$2"; return; fi
  projects=$(py_projects)
  awk -v projects="$projects" '
    BEGIN { n = split(projects, a, "\n") }
    $0 !~ /(\.py|(^|\/)requirements[^\/]*\.txt)$/ { next }
    { for (i = 1; i <= n; i++) if (a[i] != "" && a[i] != "." && index($0, a[i] "/") == 1) next }
    { f = 1 }
    END { exit !f }' <<<"$2"
}

py_targets() {
  local projects changed p; projects=$(py_projects); [[ -n "$projects" ]] || return 0
  if [[ "${AV_ALL:-0}" == 1 ]]; then echo "$projects"; return; fi
  changed=$(py_changed)
  while read -r p; do
    [[ -n "$p" ]] || continue
    if [[ "$p" == "." ]]; then
      if grep -Eq '\.py$|(^|/)(pyproject\.toml|uv\.lock|requirements[^/]*\.txt)$' <<<"$changed"; then echo .; fi
    elif changed_under "$p" "$changed"; then echo "$p"; fi
  done <<<"$projects"
}

py_uses_uv() {  # a uv.lock, a [tool.uv] section, or uv on PATH
  [[ -f "$ROOT/$1/uv.lock" ]] || grep -q '^\[tool\.uv' "$ROOT/$1/pyproject.toml" 2>/dev/null || command -v uv >/dev/null 2>&1
}

pstep() { printf 'step\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; }  # kind label dir cmd

py_untested_unmanaged() {
  printf 'untested\t%s\tPython code but no pyproject.toml, so it is not linted or tested\n' "$1"
}

py_plan() {
  local d l pre n=0 changed s; local -a seen=()
  changed=$(py_changed)
  if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then
    while IFS=$'\t' read -r d _; do
      [[ -n "$d" ]] || continue
      if [[ ! -f "$ROOT/$d/pyproject.toml" ]]; then py_untested_unmanaged "$d"; seen+=("$d"); continue; fi
      n=$((n + 1)); l="py:$d"
      (( n == 1 )) && printf 'need\tuv\n'
      pre=""; py_uses_uv "$d" && pre="uv run --quiet "
      pstep lint "ruff ($l)" "$d" "${pre}ruff check ."
      if grep -q '^\[tool\.pyright\]' "$ROOT/$d/pyproject.toml"; then pstep typecheck "pyright ($l)" "$d" "${pre}pyright"
      elif grep -q '^\[tool\.mypy\]' "$ROOT/$d/pyproject.toml"; then pstep typecheck "mypy ($l)" "$d" "${pre}mypy ."; fi
      if [[ -d "$ROOT/$d/tests" ]] || compgen -G "$ROOT/$d/test_*.py" >/dev/null; then
        pstep test "pytest ($l)" "$d" "${pre}pytest -q -m \"not e2e\""
      else printf 'untested\t%s\tno tests/ dir or test_*.py\n' "$l"; fi
    done < "$AV_TARGETS"
  fi
  while read -r d; do
    [[ -n "$d" ]] || continue
    for s in "${seen[@]+"${seen[@]}"}"; do [[ "$s" == "$d" ]] && continue 2; done
    if [[ "${AV_ALL:-0}" == 1 ]] || changed_under "$d" "$changed"; then py_untested_unmanaged "$d"; fi
  done < <(py_unmanaged)
  return 0
}

# ---- scan: ruff's security rules (the semgrep fallback, and the audit's Python pass) -------------------------------
py_vendored() {  # py_vendored <rel>: 0 when it is a VENDORED_PATHS path or inside one (either form, D-10)
  local -a vs; read -ra vs <<<"${VENDORED_PATHS:-}"
  kit_vendored_in "$ROOT" "$1" "${AV_WS_ROOT:-${AV_CFG_ROOT:-$ROOT}}" ${vs[@]+"${vs[@]}"}
}

py_excluded() {  # py_excluded <rel>: a path scans never look into
  [[ "/$1" =~ /(node_modules|\.agent|dist|build|\.venv|__pycache__)/ ]]
}

py_base_ref() {  # the local base branch if present, else origin/<base>: BASE_BRANCH, else origin/HEAD, else main/master
  local b ref
  b=${BASE_BRANCH:-}
  if [[ -z "$b" ]]; then
    ref=$(git -C "$ROOT" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && b=${ref#origin/}
  fi
  if [[ -z "$b" ]]; then
    for ref in main master; do git -C "$ROOT" rev-parse --verify -q "$ref" >/dev/null 2>&1 && { b=$ref; break; }; done
  fi
  b=${b:-main}
  if git -C "$ROOT" rev-parse --verify -q "$b" >/dev/null 2>&1; then echo "$b"
  elif git -C "$ROOT" rev-parse --verify -q "origin/$b" >/dev/null 2>&1; then echo "origin/$b"; fi
}

py_added() {  # path<TAB>line for each .py line added since the merge-base (committed, uncommitted, untracked)
  local base mb f
  base=$(py_base_ref)
  mb=""
  [[ -n "$base" ]] && mb=$(git -C "$ROOT" merge-base "$base" HEAD 2>/dev/null)
  [[ -n "$mb" ]] || mb=$(git -C "$ROOT" rev-parse --verify -q HEAD 2>/dev/null) || mb=""
  {
    [[ -z "$mb" ]] || (cd "$ROOT" && git diff -U0 --no-color --no-ext-diff "$mb" -- '*.py')
    (cd "$ROOT" && git ls-files -o --exclude-standard -z -- '*.py') | while IFS= read -r -d '' f; do
      (cd "$ROOT" && git diff --no-index -U0 --no-color --no-ext-diff -- /dev/null "$f" 2>/dev/null)
    done
  } | awk '
    /^\+\+\+ / { f = substr($0, 5); sub(/^b\//, "", f); next }
    /^@@ / { split($3, a, ","); ln = substr(a[1], 2) + 0; next }
    /^\+/ && f != "" && f != "/dev/null" { printf "%s\t%d\n", f, ln; ln++ }'
}

py_ruff_json() {  # py_ruff_json <rules> <ruff args>...: ruff's JSON findings on stdout; 2, with ruff's message on stderr, when ruff failed
  local rules=$1 out err rc=0; shift
  err=$(mktemp "${TMPDIR:-/tmp}/av-ruff.XXXXXX") || { echo "ruff: couldn't make a temp file" >&2; return 2; }
  out=$(ruff check --isolated --no-cache --exit-zero --select "$rules" --output-format json "$@" 2>"$err") || rc=$?
  if (( rc != 0 )) || ! jq -e 'type == "array"' >/dev/null 2>&1 <<<"$out"; then
    { echo "ruff failed (exit $rc), so no Python findings can be trusted:"; head -c 2000 "$err"; [[ -s "$err" ]] || printf '%s\n' "$out" | head -c 2000; } >&2
    rm -f "$err"; return 2
  fi
  rm -f "$err"
  printf '%s\n' "$out"
}

PY_REL="(.filename | ltrimstr(\$root) | ltrimstr(\$proot))"  # jq: ruff's absolute filename, root-relative

py_scan_new() {
  local rules=${RUFF_SECURITY_RULES:-$RUFF_SECURITY_DEFAULT} added f json phys hits
  local -a files=()
  command -v ruff >/dev/null 2>&1 || { echo "ruff is not on PATH" >&2; return 3; }
  added=$(py_added); [[ -n "$added" ]] || return 0
  while IFS= read -r f; do
    [[ -f "$ROOT/$f" ]] || continue
    py_excluded "$f" && continue
    py_vendored "$f" && continue
    files+=("$f")
  done < <(cut -f1 <<<"$added" | sort -u)
  (( ${#files[@]} )) || return 0
  phys=$(cd -P "$ROOT" && pwd)
  json=$(cd "$ROOT" && py_ruff_json "$rules" -- "${files[@]}") || return 2
  hits=$(jq -r --arg root "$ROOT/" --arg proot "$phys/" ".[]? | [$PY_REL, (.location.row | tostring), .code, .message] | @tsv" <<<"$json" \
    | awk -F'\t' 'NR == FNR { a[$1 "\t" $2] = 1; next } ($1 "\t" $2) in a { printf "%s:%s: %s %s\n", $1, $2, $3, $4 }' <(printf '%s\n' "$added") -)
  [[ -n "$hits" ]] || return 0
  printf '%s\n' "$hits"
  return 1
}

py_scan_all() {  # py_scan_all <tsv>
  local rules=${RUFF_SECURITY_RULES:-$RUFF_SECURITY_DEFAULT} json phys
  [[ -n "${1:-}" ]] || return 3
  command -v ruff >/dev/null 2>&1 || { echo "ruff is not on PATH" >&2; return 3; }
  phys=$(cd -P "$ROOT" && pwd)
  json=$(cd "$ROOT" && py_ruff_json "$rules" --extend-exclude "node_modules,.agent,dist,build,.venv" .) || return 2
  while IFS=$'\t' read -r t c f r; do   # VENDORED_PATHS code is left out, as semgrep's audit leaves it out
    py_vendored "$f" || printf '%s\t%s\t%s\t%s\n' "$t" "$c" "$f" "$r" >> "$1"
  done < <(jq -r --arg root "$ROOT/" --arg proot "$phys/" ".[]? | [\"ruff\", .code, $PY_REL, (.location.row | tostring)] | @tsv" <<<"$json")
  return 0
}

py_paths() {
  local projects unmanaged
  projects=$(py_projects); unmanaged=$(py_unmanaged)
  if [[ -n "$projects" ]]; then echo "Python projects:"; printf '%s\n' "$projects"; fi
  if [[ -n "$unmanaged" ]]; then echo "Python code agent-verify does NOT check (no pyproject.toml):"; printf '%s\n' "$unmanaged"; fi
  return 0
}

py_format() {  # py_format <file>: ruff format, then ruff check --fix, then what is left
  local file=$1 out
  case $file in *.py) ;; *) return 3 ;; esac
  command -v ruff >/dev/null 2>&1 || return 0
  ruff format --quiet "$file" >/dev/null 2>&1
  ruff check --fix --quiet "$file" >/dev/null 2>&1
  out=$(ruff check --output-format concise "$file" 2>&1) && return 0
  printf '%s\n' "$out"
  return 1
}

# ---- counts <lint|typecheck> <dir>: per-file finding counts for the ratchet ------------------------------------------
# Prints <file>\t<count> (root-relative) and exits 0; 2 when ruff failed; 3 when it can't count (typecheck: pyright and
# mypy output isn't parsed here).
py_counts() {  # py_counts <lint|typecheck> <dir>
  local kind=${1:-} d=${2:-} pre out rc=0 phys
  [[ -n "$d" && -f "$ROOT/$d/pyproject.toml" && "$kind" == lint ]] || return 3
  pre=""; py_uses_uv "$d" && pre="uv run --quiet "
  phys=$(cd -P "$ROOT" && pwd)
  # shellcheck disable=SC2086  # $pre is "uv run --quiet " or empty: words on purpose
  out=$(cd "$ROOT/$d" && ${pre}ruff check --output-format json . 2>/dev/null </dev/null) || rc=$?
  (( rc == 0 || rc == 1 )) || return 2
  jq -e 'type == "array"' >/dev/null 2>&1 <<<"$out" || return 2
  jq -r --arg root "$ROOT/" --arg proot "$phys/" "[.[] | {f: $PY_REL}] | group_by(.f)[] | \"\\(.[0].f)\\t\\(length)\"" <<<"$out"
}

verb=${1:-}
[[ $# -eq 0 ]] || shift
case $verb in
  detect)
    n=$(py_projects | sed '/^$/d' | wc -l | tr -d ' ')
    um=$(py_unmanaged | tr '\n' ' '); um=${um% }
    (( n )) || [[ -n "$um" ]] || exit 1
    if (( n )); then printf '%s Python project%s\n' "$n" "$( (( n == 1 )) || echo s)"
    else printf 'Python code without a pyproject.toml: %s\n' "$um"; fi ;;
  packages)
    while read -r d; do
      [[ -n "$d" ]] || continue
      if [[ "$d" == . ]]; then printf '.\t%s\n' "$(basename "$ROOT")"; else printf '%s\t%s\n' "$d" "${d##*/}"; fi
    done < <(py_projects) ;;
  affected)
    while read -r d; do
      [[ -n "$d" ]] || continue
      if [[ "${AV_ALL:-0}" == 1 ]]; then printf '%s\tall packages (--all)\n' "$d"; else printf '%s\tchanged\n' "$d"; fi
    done < <(py_targets)
    # unmanaged code with changes rides along as a target with no pyproject.toml; plan reports it untested
    changed=$(py_changed)
    while read -r d; do
      [[ -n "$d" ]] || continue
      if [[ "${AV_ALL:-0}" != 1 ]] && changed_under "$d" "$changed"; then printf '%s\tchanged\n' "$d"; fi
    done < <(py_unmanaged) ;;
  plan)
    case ${1:-} in
      fast|full) py_plan ;;
      *) exit 3 ;;
    esac ;;
  rules) printf '%s\n' "$HERE/py/rules.yml" ;;
  scan)
    case ${1:-} in
      new) py_scan_new; exit $? ;;
      all) py_scan_all "${2:-}"; exit $? ;;
      *) exit 3 ;;
    esac ;;
  paths) py_paths ;;
  tools) echo "uv ruff" ;;
  format) [[ -n "${1:-}" ]] || exit 3; py_format "$1"; exit $? ;;
  counts) py_counts "${1:-}" "${2:-}"; exit $? ;;
  *) exit 3 ;;
esac
