#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks and dollar signs
# The review fixes for kit-status backlog (core-0-7-0-backlog review F1-F4), on a scratch copy of each mock's kit
# (mocks/web: one repo, docs/specs; mocks/workspace: specs at a workspace root):
#   F1 (R17): an export holds no absolute or home path after `=` or `:` (HOME=/home/..., cwd:/opt/..., --f=~/z);
#      `and/or` and a link's [link] token are as before.
#   F2 (R2, R4, R14): add refuses ` · **` in title, source, target, revisit and by, and set refuses it in a target,
#      a done place and a dropped reason: exit 2, the field named, nothing written.
#   F3 (R20): --check agrees with list: an entry whose kind and status lines are swapped, and a bare `dropped` status,
#      each give one MISMATCH backlog: line naming the entry.
#   F4 (R5): the `?` size is no glob: with a file named x in the directory add runs from, the default size works
#      and `--size x` is refused.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
unset IDENTIFIER_PATTERNS
KS="$CORE/bin/kit-status"
SEP=' · **'
M="" ROOT="" SPECS="" BL="" CONF=""

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

setup() {  # setup <mock>: a scratch copy of the mock's kit, and a kit-enabled repo (web) or workspace at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  mkdir -p "$WORK/kits/$1"
  cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  export KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; CONF="$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; CONF="$ROOT/.wskit/kit.conf"; new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
  printf 'BASE_BRANCH=main\n' > "$CONF"
}
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(%s) $ kit-status %s\n%s\nexit %s\n' "$M" "$*" "$out" "$rc"; fi; return 0; }
snap() { if [[ -f "$BL" ]]; then cksum < "$BL"; else echo 'no backlog.md'; fi; }

cases() {  # cases <mock>
  local before f field
  setup "$1"

  # ---- F1: a path after = or : in an export ------------------------------------------------------------------------
  f="$WORK/$M-paths.md"
  printf '%s\n' 'Seen with HOME=/home/alice and cwd:/opt/acme while running, flag --out=~/z too.' \
    'Either and/or S/M stay, and https://example.org/page becomes a link.' > "$f"
  ks backlog add --kind kit-issue --size S --title 'Synthetic path after a sign' --text-file "$f"
  code "$M: F1: the kit-issue add exits 0" 0
  ks backlog export
  code "$M: F1: export exits 0" 0
  hasntF "$M: F1: no home path survives" '/home/'
  hasntF "$M: F1: no absolute path after a colon survives" '/opt/'
  hasntF "$M: F1: no ~/ path survives" "~"'/z'
  hasntF "$M: F1: the user name is gone" 'alice'
  hasF "$M: F1: the path after = becomes a token" 'HOME=[path]'
  hasF "$M: F1: and/or and S/M are untouched" 'and/or S/M'
  hasF "$M: F1: a link is still a [link]" '[link]'

  # ---- F2: the line separator in a field ---------------------------------------------------------------------------
  before=$(snap)
  for field in title source target revisit by; do
    case "$field" in
      title) ks backlog add --kind idea --title "Synthetic a${SEP}b" --text hi ;;
      source) ks backlog add --kind idea --title 'Synthetic source clash' --text hi --source "x${SEP}y" ;;
      target) ks backlog add --kind idea --title 'Synthetic target clash' --text hi --target "x${SEP}y" ;;
      revisit) ks backlog add --kind idea --title 'Synthetic revisit clash' --text hi --revisit "x${SEP}y" ;;
      by) ks backlog add --kind idea --title 'Synthetic by clash' --text hi --by "lead${SEP}Filed:** x" ;;
    esac
    code "$M: F2: add with the separator in $field exits 2" 2
    hasF "$M: F2: the refusal names $field" "$field:"
    eq "$M: F2: add with the separator in $field writes nothing" "$(snap)" "$before"
  done
  ks backlog add --kind idea --title 'Synthetic clean idea' --text hi --by lead
  code "$M: F2: a clean add exits 0" 0
  ks backlog list
  hasF "$M: F2: the clean entry is listed" 'Synthetic clean idea'
  before=$(snap)
  ks backlog set B-2 target "x${SEP}y"
  code "$M: F2: set target with the separator exits 2" 2
  hasF "$M: F2: the refusal names target" 'target'
  eq "$M: F2: set target writes nothing" "$(snap)" "$before"
  ks backlog set B-2 'done' "v1${SEP}Status:** x"
  code "$M: F2: set done with the separator exits 2" 2
  eq "$M: F2: set done writes nothing" "$(snap)" "$before"
  ks backlog set B-2 dropped --reason "no${SEP}Filed:** x"
  code "$M: F2: set dropped with the separator in the reason exits 2" 2
  hasF "$M: F2: the refusal names reason" 'reason'
  eq "$M: F2: set dropped writes nothing" "$(snap)" "$before"
  ks backlog set B-2 target v1.0
  code "$M: F2: set target without it still exits 0" 0

  # ---- F3: --check agrees with list --------------------------------------------------------------------------------
  cat > "$BL" <<'EOF'
# Backlog

Work found but not done.

### B-1: Synthetic clean entry
- **Kind:** idea · **Size:** S · **Target:** none
- **Status:** open · **Filed:** 2026-12-09
- **Source:** none
- **Revisit when:** none

Body

### B-2: Synthetic swapped lines
- **Status:** open · **Filed:** 2026-12-09
- **Kind:** idea · **Size:** S · **Target:** none
- **Source:** none
- **Revisit when:** none

Body

### B-3: Synthetic bare dropped
- **Kind:** idea · **Size:** S · **Target:** none
- **Status:** dropped · **Filed:** 2026-12-09
- **Source:** none
- **Revisit when:** none

Body
EOF
  ks --check
  out=$(grep -E '^MISMATCH +backlog:' <<<"$out")
  hasF "$M: F3: the swapped entry is reported" 'B-2'
  hasF "$M: F3: the bare dropped is reported" 'B-3'
  eq "$M: F3: two problems give two lines" "$(grep -c . <<<"$out")" 2

  # ---- F4: ? is no glob --------------------------------------------------------------------------------------------
  : > "$ROOT/x"
  ks backlog add --kind idea --title 'Synthetic glob default size' --text hi
  code "$M: F4: the default size works with a file named x here" 0
  ks backlog add --kind idea --title 'Synthetic glob size x' --text hi --size x
  code "$M: F4: --size x is refused" 2
  ks backlog add --kind idea --title 'Synthetic glob size q' --text hi --size '?'
  code "$M: F4: --size ? is accepted" 0
}
cases web
cases workspace

finish
