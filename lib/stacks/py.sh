#!/usr/bin/env bash
# The py stack module: Python projects (every pyproject.toml directory), their checks, and unmanaged Python code.
# Called as `py.sh <verb> [args]` by the driver (ADAPTER.md "Stack modules and slots"); this file serves the verbs
# detect, packages, affected and plan fast|full. Exit 3 for any other verb (plan e2e too: there is no Python e2e).
# The choices are the web kit's (lib/vlib/py.sh), kept exactly.
set -uo pipefail

ROOT=${AV_ROOT:-$PWD}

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

changed_under() {  # changed_under <dir> <changed text>: any changed file below <dir>/
  awk -v p="$1/" 'index($0, p) == 1 { f = 1 } END { exit !f }' <<<"$2"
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
  local d why l pre n=0 changed s; local -a seen=()
  changed=$(py_changed)
  if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then
    while IFS=$'\t' read -r d why; do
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

verb=${1:-}
[[ $# -eq 0 ]] || shift
case $verb in
  detect)
    n=$(py_projects | sed '/^$/d' | wc -l | tr -d ' ')
    (( n )) || exit 1
    printf '%s Python project%s\n' "$n" "$( (( n == 1 )) || echo s)" ;;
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
  *) exit 3 ;;
esac
