#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-7-0-status T4's tests (tasks.md T3; R3, R4; design §2): every "edit this file" hint names REPO_CONFIG_EDIT
# when it is set and is one of REPO_CONFIG's entries, else the first REPO_CONFIG entry, as 0.6.2 does.
# On both mocks, each in scratch copies of the mock's kit/ (never the mock itself) without its E2E_FRAMEWORK and
# REPO_CONFIG_EDIT lines; the workspace mock has one REPO_CONFIG entry, so its copies append a second
# (.wskit/kit.local.conf). Three kits per mock:
#   - set:   REPO_CONFIG_EDIT=<the second entry>  -> every hint names the second entry;
#   - unset: no REPO_CONFIG_EDIT line              -> every hint names the first entry;
#   - notin: REPO_CONFIG_EDIT=<a file not in REPO_CONFIG> -> every hint names the first entry (and never that file).
# The four hints, triggered as the locked tests trigger them:
#   - a slot fix: `kit-info slots`, e2e unfilled (tests/test-slots-kit-info.sh), its line and its --json fix;
#   - the /onboard e2e brief: `kit-info slots brief e2e` (tests/test-slot-brief.sh), the line naming E2E_FRAMEWORK=;
#   - a base-branch error: `kit-info health` in a repo on a branch none of main, mainline, master and BASE_BRANCH
#     names, so the base doesn't exist (tests/test-base-branch-fallbacks.sh): "set BASE_BRANCH in <file>";
#   - a report warning: a bad IDENTIFIER_PATTERNS under `kit-status --report` (tests/test-status-report-adjacent-ids.sh):
#     "Check that value in <file>."
# And ADAPTER.md's "Approved config" paragraph holds R4's two sentences.
# Everything runs by path ($CORE/bin/kit-info, $CORE/bin/kit-status) in scratch repos under $WORK. Synthetic data only;
# needs no git history. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key a hint or a slot reads.
unset REPO_CONFIG_EDIT E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE \
  EXTRA_FAST_CMD TEST_EVIDENCE_REGEX IDENTIFIER_PATTERNS BASE_BRANCH_FALLBACKS
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK"
export KIT_STATUS_NOW=2026-12-07T08:00:00Z
cd "$WORK" || exit 2

KI="$CORE/bin/kit-info"
KST="$CORE/bin/kit-status"
NOTIN=.kit/not-a-repo-config.conf
declare -A FIRST=([web]=.kit/mock.conf [workspace]=.wskit/kit.conf)
declare -A SECOND=([web]=.agent/mock.local.conf [workspace]=.wskit/kit.local.conf)
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, only where this box lacks one, so health never depends on it.
for t in node make claude; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits and roots ---------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <mock> <variant>: $WORK/k-<mock>-<variant>/kit, a copy of the mock's kit/ for <variant>; prints adapter.conf
  local m=$1 v=$2 d="$WORK/k-$1-$2"
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/" || exit 2
  grep -vE '^(E2E_FRAMEWORK|REPO_CONFIG_EDIT)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  [[ "$m" != workspace ]] || printf 'REPO_CONFIG=%s\n' "${SECOND[$m]}" >> "$d/kit/adapter.conf"
  case "$v" in
    set) printf 'REPO_CONFIG_EDIT=%s\n' "${SECOND[$m]}" >> "$d/kit/adapter.conf" ;;
    notin) printf 'REPO_CONFIG_EDIT=%s\n' "$NOTIN" >> "$d/kit/adapter.conf" ;;
  esac
  printf '%s\n' "$d/kit/adapter.conf"
}
mkroot() {  # mkroot <mock> <dir> <branch>: a kit root at <dir> whose (only) repo is on <branch>, with both config files
  # (synthetic, empty but for a comment). Web: the repo itself, the first entry committed and .agent/ excluded.
  # Workspace: <dir> holds .wskit/ and one repo, src/a.
  local m=$1 d=$2 b=$3
  case "$m" in
    web)
      new_git "$d" "$b" >/dev/null 2>&1 || exit 2
      mkdir -p "$d/.kit" "$d/.agent" || exit 2
      printf '# synthetic\n' > "$d/.kit/mock.conf"; printf '# synthetic\n' > "$d/.agent/mock.local.conf"
      printf '.agent/\n' >> "$d/.git/info/exclude"
      git -C "$d" add .kit/mock.conf >/dev/null 2>&1 || exit 2
      git -C "$d" commit -qm "repo config" >/dev/null 2>&1 || exit 2 ;;
    workspace)
      mkdir -p "$d/.wskit" "$d/src" || exit 2
      printf '# synthetic\n' > "$d/.wskit/kit.conf"; printf '# synthetic\n' > "$d/.wskit/kit.local.conf"
      new_git "$d/src/a" "$b" >/dev/null 2>&1 || exit 2 ;;
  esac
  printf '%s\n' "$d"
}
ki() {  # ki <dir> <adapter> <args>...: kit-info by path in <dir>; stdout and stderr into out, the status into rc
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) kit-info %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
kst() {  # kst <dir> <adapter> <args>...: kit-status by path in <dir>, as ki
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KST" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) kit-status %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
names() {  # names <label> <text> <wanted file> <other file>...: <text> holds <wanted file> and none of the others
  local label=$1 text=$2 want=$3 o; shift 3
  [[ -n "$text" && "$text" == *"$want"* ]] && ok || { out="got: $text"; bad "$label: names $want"; }
  for o in "$@"; do
    [[ "$text" != *"$o"* ]] && ok || { out="got: $text"; bad "$label: doesn't name $o"; }
  done
}
first_line() {  # first_line <ERE>: the first line of $out matching <ERE>
  local l
  l=$(grep -E -m1 -- "$1" <<<"$out")
  printf '%s' "$l"
}

# ---- The four hints, for one kit ----------------------------------------------------------------------------------------
hints() {  # hints <mock> <variant> <wanted file> <other file>...
  local m=$1 v=$2 want=$3 a root base sp l fix; shift 3
  local lab="$m, REPO_CONFIG_EDIT $v"
  a=$(mkkit "$m" "$v")
  root=$(mkroot "$m" "$WORK/r-$m-$v" main)
  base=$(mkroot "$m" "$WORK/b-$m-$v" trunk)
  ki "$root" "$a" get REPO_CONFIG
  eq "$lab: the kit's REPO_CONFIG is the two entries" "$out" "${FIRST[$m]}"$'\n'"${SECOND[$m]}"

  # A slot fix: e2e unfilled, in the table and in --json's fix.
  ki "$root" "$a" slots
  code "$lab: kit-info slots exits 0" 0
  l=$(first_line '^e2e: ')
  [[ "$l" == *unfilled* ]] && ok || { out="got: $l"; bad "$lab: e2e is unfilled"; }
  names "$lab: the slots table's e2e fix" "$l" "$want" "$@"
  out=$(cd "$root" && KIT_ADAPTER="$a" "$KI" slots e2e --json 2>/dev/null); rc=$?
  fix=$(jq -r '.[] | select(.id == "e2e") | .fix' 2>/dev/null <<<"$out")
  [[ "$fix" == *E2E_FRAMEWORK=* ]] && ok || { out="fix: $fix"; bad "$lab: --json's e2e fix names E2E_FRAMEWORK="; }
  names "$lab: --json's e2e fix" "$fix" "$want" "$@"

  # The /onboard e2e brief.
  ki "$root" "$a" slots brief e2e
  code "$lab: kit-info slots brief e2e exits 0" 0
  l=$(first_line 'E2E_FRAMEWORK=')
  names "$lab: the brief's E2E_FRAMEWORK= line" "$l" "$want" "$@"

  # A base-branch error: health in a repo on trunk, where main, mainline and master don't exist.
  ki "$base" "$a" health
  l=$(first_line "FAIL +base .*base branch main doesn't exist")
  [[ -n "$l" ]] && ok || bad "$lab: health FAILs base on the missing main"
  [[ "$l" == *"set BASE_BRANCH in $want)"* ]] && ok || { out="got: $l"; bad "$lab: health says set BASE_BRANCH in $want"; }
  names "$lab: health's base-branch error" "$l" "$want" "$@"

  # A report warning: a bad IDENTIFIER_PATTERNS, set in the committed (first) config file.
  sp=docs/specs; [[ "$m" == web ]] || sp=specs
  mkdir -p "$root/$sp/hint" || exit 2
  printf '# Hint\n\nSomething small and synthetic.\n' > "$root/$sp/hint/requirements.md"
  kst "$root" "$a" init hint --title "Hint"
  code "$lab: kit-status init" 0
  printf 'IDENTIFIER_PATTERNS=tenant-(\n' >> "$root/${FIRST[$m]}"
  kst "$root" "$a" --report --no-record
  code "$lab: a bad IDENTIFIER_PATTERNS refuses the report" 2
  l=$(first_line 'Check that value in ')
  [[ "$l" == *"Check that value in $want."* ]] && ok || { out="got: $l"; bad "$lab: the report says Check that value in $want."; }
  names "$lab: the report's refusal" "$l" "$want" "$@"
}

for m in web workspace; do
  hints "$m" set "${SECOND[$m]}" "${FIRST[$m]}"
  hints "$m" unset "${FIRST[$m]}" "${SECOND[$m]}"
  hints "$m" notin "${FIRST[$m]}" "${SECOND[$m]}" "$NOTIN"
done

# ---- R4: ADAPTER.md's "Approved config" -------------------------------------------------------------------------------
# The paragraph from "**Approved config.**" to the next bold paragraph heading, as one line split into sentences.
sec=$(awk '/^\*\*Approved config\.\*\*/ {on = 1; print; next} on && /^\*\*[^*]+\.\*\*/ {exit} on' "$CORE/ADAPTER.md")
out=$sec; has "ADAPTER.md has an \"Approved config\" paragraph" 'kit_config_file'
sents=$(tr '\n' ' ' <<<"$sec" | sed -E 's/\. +/.\n/g')
s1=$(grep -E 'kit_config_file' <<<"$sents" | grep -E '(^|[^0-9])2([^0-9]|$)' | grep -E '\bmust\b' | grep -iE 'approv' | grep -iE 'way')
out=$sec
[[ -n "$s1" ]] && ok || bad "R4: a sentence says a kit whose kit_config_file can answer 2 for a file must offer a way to approve that file"
s2=$(grep -F 'REPO_CONFIG_EDIT' <<<"$sents" | grep -E 'only some|some of' | grep -iE 'approv')
[[ -n "$s2" ]] && ok || bad "R4: a sentence says a kit that approves only some of its REPO_CONFIG files sets REPO_CONFIG_EDIT to one it approves"

finish
