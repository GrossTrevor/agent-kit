#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and regexes
# Spec shapes (core-0-7-0-status T8, tasks.md T7, C-46/C-47: R16, R17; design §6). On a scratch repo for each mock
# (mocks/web, one repo; mocks/workspace, specs at a workspace root):
#   1. R16: a drafting spec with bugfix.md, design.md and tasks.md and no requirements.md waits on the user's approval,
#      not on "finish the spec"; the view's files.requirements is true. Controls: requirements.md still counts, and a
#      spec with neither still asks to finish the spec.
#   2. R16: --check's "requirements.md isn't there" mismatch doesn't fire for an approved spec with bugfix.md; with
#      neither file it fires and names both. Control: requirements.md alone still passes. In the workspace, --check
#      runs with a scratch copy of the mock's kit with CHECK_WORKSPACE_REPOS=on (off, it skips the phase checks).
#   3. R16: sync takes the title and the ## Milestones table from bugfix.md; with both files, requirements.md wins.
#      (Run before 2, so --check compares a synced status file.)
#   4. R17: `kit-status <slug>` and `--line` for a spec with a directory and no status file print design §6's text
#      exactly (with tasks.md: 3/7 boxes ticked; without: no tasks.md) and exit 0; `--json` still refuses (exit 2);
#      a slug with no spec at all still refuses; the screen's `Specs with no status file:` line is unchanged.
# Cases 1-4 fail until T8 lands, except the controls, --json's refusal, the unknown slug and the screen line, which
# pass before and after. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS="" CHECK_KIT=""

# The workspace mock's kit, copied, with CHECK_WORKSPACE_REPOS=on (the mock itself is never changed).
mkdir -p "$WORK/kits/ws-check"
cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-check/" || { echo "Bail out! can't copy the workspace mock" >&2; exit 2; }
WS_CHECK_KIT="$WORK/kits/ws-check/kit/adapter.conf"
kitlines=$(grep -v '^CHECK_WORKSPACE_REPOS=' "$WS_CHECK_KIT") || { echo "Bail out! can't read $WS_CHECK_KIT" >&2; exit 2; }
printf '%s\nCHECK_WORKSPACE_REPOS=on\n' "$kitlines" > "$WS_CHECK_KIT"

setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         CHECK_KIT=$KIT_ADAPTER ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs; CHECK_KIT=$WS_CHECK_KIT ;;
  esac
  cd "$ROOT" || exit 2
}
put() {  # put <slug> <file> <lines...>: write a spec file
  mkdir -p "$SPECS/$1"
  printf '%s\n' "${@:3}" > "$SPECS/$1/$2"
}
status_of() {  # status_of <slug>: the status file (the main checkout's .agent/status)
  cat "$ROOT/.agent/status/$1.json" 2>/dev/null || echo '{}'
}
jqv() {  # jqv <json> <expr>: a compact value, or (no json)
  jq -c "$2" <<<"$1" 2>/dev/null || echo "(no json)"
}
DESIGN=('# Design' '' 'Synthetic design.')
TASKS=('# Tasks' '' '- [ ] 1. reproduce the crash' '- [ ] 2. fix it')
BUGFIX=('# Bug: the widget crashes on save' '' 'Synthetic bug report.' '' '## Milestones'
        '| id | milestone | target |' '|---|---|---|' '| B1 | crash fixed | 2027-01-15 |' '| B2 | regression test | none |')
REQS=('# Requirements for the gadget' '' 'Synthetic.' '' '## Milestones'
      '| id | milestone | target |' '|---|---|---|' '| R1 | gadget ships | 2027-02-01 |')

# ---- 1-3: bugfix.md read as the requirements (R16) -----------------------------------------------------------
bugfix_cases() {  # bugfix_cases <mock>
  local v want
  setup "$1" "$1-r16"

  # 1: the next action.
  put fixdraft bugfix.md "${BUGFIX[@]}"; put fixdraft design.md "${DESIGN[@]}"; put fixdraft tasks.md "${TASKS[@]}"
  run "$KS" init fixdraft; code "$M: init fixdraft" 0
  run "$KS" fixdraft --json; code "$M: a bugfix spec's detail prints as JSON" 0; v=$out
  eq "$M: R16: a drafting bugfix spec with design.md and tasks.md waits on the user" "$(jqv "$v" .next.owner)" '"you"'
  eq "$M: R16: its next action is to read the spec and approve it" \
    "$(jqv "$v" '.next.action | startswith("read the spec and approve it")')" true
  eq "$M: R16: the view counts bugfix.md as the requirements (files.requirements)" "$(jqv "$v" .files.requirements)" true
  run "$KS" fixdraft --line; code "$M: the bugfix spec's line prints" 0
  has "$M: R16: the line's next step is the user's approval" 'next: you — read the spec and approve it'
  hasnt "$M: R16: the line doesn't ask to finish the spec" 'finish the spec'
  run "$KS" fixdraft; code "$M: the bugfix spec's detail prints" 0
  has "$M: R16: the detail's Next is the user's approval" '^Next: you — read the spec and approve it'
  hasnt "$M: R16: the detail doesn't ask to finish the spec" 'finish the spec'

  put reqdraft requirements.md "${REQS[@]}"; put reqdraft design.md "${DESIGN[@]}"; put reqdraft tasks.md "${TASKS[@]}"
  run "$KS" init reqdraft; code "$M: init reqdraft" 0
  run "$KS" reqdraft --json
  eq "$M: control: a drafting spec with requirements.md still waits on the user" "$(jqv "$out" .next.owner)" '"you"'
  put neither design.md "${DESIGN[@]}"; put neither tasks.md "${TASKS[@]}"
  run "$KS" init neither; code "$M: init neither" 0
  run "$KS" neither --json
  eq "$M: control: a drafting spec with neither file still goes to the agent" "$(jqv "$out" .next.owner)" '"agent"'
  eq "$M: control: ... to finish the spec" "$(jqv "$out" '.next.action | test("finish the spec")')" true
  eq "$M: control: ... and files.requirements isn't set" "$(jqv "$out" '.files.requirements // false')" false

  # 3: sync's title and milestones (before --check, so --check compares synced status files).
  run "$KS" sync fixdraft; code "$M: R16: sync reads a bugfix spec" 0
  eq "$M: R16: sync takes the title from bugfix.md" "$(jqv "$(status_of fixdraft)" .title)" '"Bug: the widget crashes on save"'
  want='[["B1","crash fixed","2027-01-15"],["B2","regression test",null]]'
  eq "$M: R16: sync takes ## Milestones from bugfix.md" \
    "$(jqv "$(status_of fixdraft)" '.milestones | map([.id, .name, .target])')" "$want"
  run "$KS" sync reqdraft; code "$M: control: sync reads a requirements.md spec" 0
  eq "$M: control: sync takes requirements.md's title" "$(jqv "$(status_of reqdraft)" .title)" '"Requirements for the gadget"'

  put both requirements.md "${REQS[@]}"; put both bugfix.md "${BUGFIX[@]}"
  run "$KS" init both; code "$M: init both" 0
  run "$KS" sync both; code "$M: sync a spec with both files" 0
  eq "$M: with both files, requirements.md's title wins" "$(jqv "$(status_of both)" .title)" '"Requirements for the gadget"'
  eq "$M: with both files, requirements.md's milestones win" "$(jqv "$(status_of both)" '.milestones | map(.id)')" '["R1"]'

  # 2: --check's requirements mismatch, on approved specs. The workspace mock skips the phase checks unless
  # CHECK_WORKSPACE_REPOS is on, so there --check runs with the scratch copy of its kit that turns them on.
  run "$KS" set fixdraft phase approved; code "$M: fixdraft approved" 0
  run env KIT_ADAPTER="$CHECK_KIT" "$KS" --check fixdraft
  hasnt "$M: R16: --check finds no requirements mismatch when bugfix.md is there" '^MISMATCH.*(requirements|bugfix)\.md'
  hasnt "$M: R16: --check finds no mismatch at all on the synced, approved bugfix spec" '^MISMATCH'
  code "$M: R16: --check passes an approved bugfix spec" 0
  run "$KS" set neither phase approved; code "$M: neither approved" 0
  run env KIT_ADAPTER="$CHECK_KIT" "$KS" --check neither; code "$M: --check fails an approved spec with neither file" 1
  has "$M: the mismatch names requirements.md" '^MISMATCH +neither: .*requirements\.md'
  has "$M: R16: the mismatch names bugfix.md too" '^MISMATCH +neither: .*bugfix\.md'
  run "$KS" set reqdraft phase approved; code "$M: reqdraft approved" 0
  run env KIT_ADAPTER="$CHECK_KIT" "$KS" --check reqdraft
  hasnt "$M: control: requirements.md alone is no requirements mismatch" '^MISMATCH.*(requirements|bugfix)\.md'
  code "$M: control: --check passes an approved spec with requirements.md" 0
}
bugfix_cases web
bugfix_cases workspace

# ---- 4: a spec with a directory and no status file (R17) -------------------------------------------------------
untracked_cases() {  # untracked_cases <mock>
  local want n
  setup "$1" "$1-r17"
  put tracked requirements.md "${REQS[@]}"
  run "$KS" init tracked; code "$M: init tracked" 0
  put loose requirements.md "${REQS[@]}"
  put loose tasks.md '# Tasks' '' '- [x] 1. first' '- [ ] 2. second' '- [X] 3. third' '  - [ ] 3.1 a sub-box' \
    '* [x] 4. fourth' '- [ ] 5. fifth' '- [ ] 6. sixth' '' 'Not a box: [x] in prose.'
  put bare design.md "${DESIGN[@]}"

  run "$KS" loose; code "$M: R17: the detail of an untracked spec exits 0" 0
  want=$(printf '%s\n' 'loose — no status file' 'tasks.md: 3/7 boxes ticked' \
    'Next: agent — kit-status init loose && kit-status sync loose')
  eq "$M: R17: the detail gives the tasks.md progress and the next step" "$out" "$want"
  run "$KS" loose --line; code "$M: R17: the line of an untracked spec exits 0" 0
  eq "$M: R17: the line gives the tasks.md progress and the next step" "$out" \
    'loose: no status file · 3/7 boxes ticked in tasks.md · next: agent — kit-status init loose && kit-status sync loose'

  run "$KS" bare; code "$M: R17: the detail of an untracked spec with no tasks.md exits 0" 0
  want=$(printf '%s\n' 'bare — no status file' 'no tasks.md' 'Next: agent — kit-status init bare && kit-status sync bare')
  eq "$M: R17: the detail says there's no tasks.md" "$out" "$want"
  run "$KS" bare --line; code "$M: R17: the line of an untracked spec with no tasks.md exits 0" 0
  eq "$M: R17: the line says there's no tasks.md" "$out" \
    'bare: no status file · no tasks.md · next: agent — kit-status init bare && kit-status sync bare'

  for n in loose bare; do
    run "$KS" "$n" --json; code "$M: --json still refuses an untracked spec ($n)" 2
    has "$M: --json's refusal still says there's no status file ($n)" 'no status file'
    if [[ ! -e "$ROOT/.agent/status/$n.json" ]]; then ok; else bad "$M: reading $n created no status file"; fi
  done
  run "$KS" nosuchspec; code "$M: a slug with no spec still refuses" 2
  has "$M: ... saying there's no such spec" "no spec or status called 'nosuchspec'"
  run "$KS" nosuchspec --line; code "$M: --line for a slug with no spec still refuses" 2

  run "$KS"; code "$M: the screen prints" 0
  has "$M: the screen's untracked line is unchanged" \
    '^Specs with no status file: bare loose \(start tracking one: kit-status init <slug> && kit-status sync <slug>\)$'
}
untracked_cases web
untracked_cases workspace

finish
