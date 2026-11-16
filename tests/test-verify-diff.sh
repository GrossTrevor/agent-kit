#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # module, hook and snippet bodies are literal text: nothing may expand when they're written
# The change report (core-verify T16: R32, R17's read side, R10, R2; design.md "diff, audit, paths, formal, e2e" and
# "Interfaces": the attention seam). Every run calls a driver by path in scratch git repos under $WORK, never the bare
# name: "$CORE/bin/agent-verify", or a copy of the core in $WORK/core2 whose lib/verify/ holds one extra sourced file
# that appends two functions to AV_ATTENTION_HOOKS, the way capability-slots (S3) will. Case kits are copies of the web
# mock's kit with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped (plan.md "Pin the mock lines you depend
# on"), then given exactly the lines each case needs. Everything is synthetic; nothing reaches the network.
#
# The interface this pins ("mode_diff as today", ported from the web kit's lib/vlib/modes.sh:91-170):
#   - `agent-verify diff` exits 0, prints "CHANGE REPORT: <NONE|LOW|RISK> (<n> files, <k> needing attention)" (one or
#     more spaces before the bracket), and exactly one summary line, "VERIFY diff: report written" (R2's PASS and FAIL
#     regexes don't cover it, as in the web kit). Its output names the report's path, which is RISK_REPORT_FILE (default
#     .agent/change-report.md); with RISK_REPORT_FILE set, the default path is named nowhere and no file is written there.
#   - The report: line 1 "# Change report: <level>". Then, in this order: "## Needs attention (put these first in the
#     hand-off)" (when anything needs it), "## Affected packages" (when a stack module applies), the DIFF_CMD output (run
#     in the repo root), and "## Changed files" with one "- <path>" line per changed file (uncommitted, untracked and
#     committed since the merge-base; .agent/ and KIT_CACHE_EXCLUDE paths left out).
#   - Level: NONE with no changed files, LOW with changed files and nothing needing attention, RISK when anything
#     needs attention, including a line from an AV_ATTENTION_HOOKS function alone. A hook that prints nothing adds nothing.
#   - Needs attention, in design.md's order:
#       risk paths: "- **<label>**: `<path>`". RISK_PATHS entries (repo config, space-separated EREs, "label=ERE" with _ and
#         - in the label shown as spaces, an unlabelled one is "project risk path"), and the default rules pinned below
#         from the web kit with its RISK_NOT ("API surface" doesn't cover routes/ inside a client UI tree);
#       vendored: "- **vendored code** (belongs upstream): `<path>`" for a VENDORED_PATHS path;
#       dependencies: "### Dependency changes", one line per "deps-diff <merge-base>" row of every module whose detect
#         exited 0: "- `<dir>`: added **<dep>** <to>", "- `<dir>`: removed **<dep>** (was <from>)",
#         "- `<dir>`: **<dep>** <from> → <to>", "- `<dir>`: new workspace package **<dep>**". A module whose detect
#         exited 1 isn't asked;
#       deleted tests: "### Test files deleted", "- `<path>`" for each deleted protected test (kit_protected_test: the
#         core's built-in globs and the kit's PROTECTED_TEST_GLOBS), committed or not; other deleted files aren't listed;
#       untested (R17): with .agent/verify/untested.txt's fingerprint matching the tree, a line holding "untested: " and
#         the item for each item; when it doesn't match, the report says the untested status is unknown until `fast`
#         runs, and lists no item;
#       then every line each AV_ATTENTION_HOOKS function prints, the functions called in the array's order.
#   - Affected packages from the graph slot (av_targets): the VERIFY_GRAPHS command's rows when the module has one,
#     else the module's affected rows, each "- `<dir>` — <reason>".
#   - `finish` calls the AV_ATTENTION_HOOKS functions in `full` too: their lines, in the array's order, come before the
#     "VERIFY full: PASS" line, and full still passes.
#   - R10: diff never writes, rewrites or touches the verify stamp.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM AV_ATTENTION_HOOKS
TAB=$'\t'
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
NA='## Needs attention (put these first in the hand-off)'
HOOK_A='synthetic attention A-4471: no framework chosen'
HOOK_B='synthetic attention B-4472'

for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Test modules, the graph command and the core copy with the attention probe -------------------------------------
# rec.sh, installed under two names: answers from $AV_ROOT/.mod-<name>/ and records each deps-diff call there.
REC_SRC="$WORK/rec.sh"
cat > "$REC_SRC" <<'EOF'
#!/usr/bin/env bash
n=${0##*/}; n=${n%.sh}; d="${AV_ROOT:-.}/.mod-$n"
case ${1:-} in
  detect) [[ -f "$d/detect" ]] || exit 1; echo "synthetic $n" ;;
  deps-diff)
    printf '%s\n' "$*" >> "$d/calls"
    printf 'mode\t%s\ncwd\t%s\n' "${AV_MODE:-}" "$(pwd -P)" >> "$d/env"
    [[ -f "$d/out" ]] && cat "$d/out"
    exit 0 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$REC_SRC"
GRAPH_SRC="$WORK/graph.sh"
cat > "$GRAPH_SRC" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == affected ]] || exit 3
printf 'apps/graphed\tvia the graph slot\n'
EOF
chmod +x "$GRAPH_SRC"

CORE2="$WORK/core2"
mkdir -p "$CORE2" && cp -R "$CORE/bin" "$CORE/lib" "$CORE2/" && { [[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$CORE2/"; }
# What S3 will do: a lib/verify file that sorts after diff.sh (as e2e.sh does) appends its functions to the array.
cat > "$CORE2/lib/verify/zz-attention-probe.sh" <<'EOF'
# shellcheck shell=bash
# A test probe: two attention hooks, silent unless the repo holds .attn/on.
synth_attn_a() { [[ -f "${ROOT:-.}/.attn/on" ]] && echo "synthetic attention A-4471: no framework chosen"; return 0; }
synth_attn_b() { [[ -f "${ROOT:-.}/.attn/on" ]] && echo "synthetic attention B-4472"; return 0; }
AV_ATTENTION_HOOKS+=(synth_attn_a synth_attn_b)
EOF
AV2="$CORE2/bin/agent-verify"

# ---- Kits, repos, runs ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> [<adapter line>...]: the web mock's kit without its verify lists, plus the test modules; prints
  # its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2
  cp -p "$REC_SRC" "$d/depsrec.sh" || return 2
  cp -p "$REC_SRC" "$d/noapply.sh" || return 2
  cp -p "$GRAPH_SRC" "$d/graph.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
K_PLAIN=$(mkkit plain) || exit 2
K_DEMO=$(mkkit demo 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
K_DEPS=$(mkkit deps 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/depsrec.sh' \
  'VERIFY_STACKS=@KIT@/kit/noapply.sh') || exit 2
K_GRAPH=$(mkkit graph 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' \
  'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/graph.sh') || exit 2
K_RPT=$(mkkit rpt 'RISK_REPORT_FILE=.agent/reports/synthetic-change.md') || exit 2

put() {  # put <repo> <path> [<content>]: writes the file, making its directory
  local f="$1/$2"
  [[ "$2" != */* ]] || mkdir -p "${f%/*}"
  printf '%s\n' "${3:-synthetic $2}" > "$f"
}
mkrepo() {  # mkrepo <name> [<config line>...]: main with the repo config (and anything put since), then branch feature
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n/.mod-*/\n/.attn/\n' > "$d/.gitignore"
  git -C "$d" add -A && git -C "$d" commit -qm fixture && git -C "$d" checkout -q -b feature || return 2
  mkdir -p "$d/.demo"
  printf '%s\n' "$d"
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
avk() {  # avk <adapter.conf> <driver> <dir> <args...>: the driver in <dir>, stdin /dev/null; $out without colours, $rc
  local k=$1 drv=$2 d=$3 raw; shift 3
  raw=$(cd "$d" && KIT_ADAPTER="$k" "$drv" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s %s\n%s\n' "$d" "$drv" "$*" "$out"; fi
  return 0
}
prime() {  # prime <name> <adapter.conf> <driver> <repo>: a passing fast, so .agent/verify/untested.txt matches the tree
  [[ -f "$4/.demo/plan-fast" ]] || printf 'step\ttest\tdemo unit tests\t.\techo "demo: 1 passed"\n' > "$4/.demo/plan-fast"   # D-7: a module that ran nothing no longer covers
  avk "$2" "$3" "$4" fast
  if [[ "$rc" == 0 && -f "$4/.agent/verify/untested.txt" ]] && grep -qE '^VERIFY fast: PASS' <<<"$out"; then ok
  else bad "$1: fast passes first and records untested.txt (precondition; exit $rc)"; fi
}

# Report helpers. RPT is the report's text; SC a section's lines (heading excluded, up to the next heading of its level
# or higher).
report() {  # report <file>: RPT, empty when the file is missing
  RPT=""; [[ -f "$1" ]] && RPT=$(cat "$1")
  return 0
}
sect() {  # sect <heading line>: SC from RPT
  local lvl=${1%% *}
  SC=$(awk -v h="$1" -v n="${#lvl}" '
    found && /^#+ / { match($0, /^#+/); if (RLENGTH <= n) exit }
    found { print }
    $0 == h { found = 1 }' <<<"$RPT")
}
xin() {  # xin <name> <text> <exact line>
  if grep -qxF -- "$3" <<<"$2"; then ok; else out="wanted the line: $3"$'\n'"in:"$'\n'"$2"; bad "$1"; fi
}
xnot() {  # xnot <name> <text> <exact line>
  if grep -qxF -- "$3" <<<"$2"; then out="unwanted line: $3"$'\n'"in:"$'\n'"$2"; bad "$1"; else ok; fi
}
ere_in() {  # ere_in <name> <text> <ERE>
  if grep -qE -- "$3" <<<"$2"; then ok; else out="wanted /$3/ in:"$'\n'"$2"; bad "$1"; fi
}
ere_not() {  # ere_not <name> <text> <ERE>
  if grep -qE -- "$3" <<<"$2"; then out="unwanted /$3/ in:"$'\n'"$2"; bad "$1"; else ok; fi
}
lnf() {  # lnf <text> <fixed string>: LN, the first line number holding it, or empty
  LN=$(grep -nF -m1 -- "$2" <<<"$1" | cut -d: -f1)
}
lne() {  # lne <text> <ERE>: LN, the first line number matching it, or empty
  LN=$(grep -nE -m1 -- "$2" <<<"$1" | cut -d: -f1)
}
before() {  # before <name> <line a> <line b>: both found and a < b
  if [[ -n "$2" && -n "$3" ]] && (( $2 < $3 )); then ok; else out="line numbers: '$2' then '$3'"; bad "$1"; fi
}
cr_line() {  # cr_line <name> <level> <files ERE> <attention ERE>: the CHANGE REPORT line in $out
  has "$1" "^CHANGE REPORT: $2 +\\($3 files, $4 needing attention\\)\$"
}
summary_ok() {  # summary_ok <name>: exit 0, exactly one VERIFY line, and it is "VERIFY diff: report written"
  local n; n=$(grep -cE '^VERIFY ' <<<"$out")
  code "$1: exit 0" 0
  eq "$1: exactly one summary line" "$n" 1
  has "$1: the summary line" '^VERIFY diff: report written'
}

# ---- NONE ---------------------------------------------------------------------------------------------------------------
R=$(mkrepo none) || exit 2
put "$R" .demo/detect; printf '.\tall\n' > "$R/.demo/affected"
prime "NONE" "$K_DEMO" "$AV" "$R"
avk "$K_DEMO" "$AV" "$R" diff
summary_ok "NONE"
cr_line "NONE: nothing changed" NONE 0 0
report "$R/.agent/change-report.md"
eq "NONE: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: NONE'
has "the output names the report's path" '\.agent/change-report\.md'

# ---- LOW, and the hooks: silent adds nothing, a line alone makes it RISK ---------------------------------------------------
R=$(mkrepo low) || exit 2
put "$R" .demo/detect; printf '.\tall\n' > "$R/.demo/affected"
put "$R" lib/util.sh; commit_all "$R" "util" || exit 2
put "$R" src/plain.js
put "$R" node_modules/left/index.js
prime "LOW" "$K_DEMO" "$AV" "$R"
avk "$K_DEMO" "$AV" "$R" diff
summary_ok "LOW"
cr_line "LOW: two plain files, nothing needing attention" LOW 2 0
report "$R/.agent/change-report.md"
eq "LOW: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: LOW'
sect '## Changed files'
xin "LOW: an untracked file is a changed file" "$SC" '- src/plain.js'
xin "LOW: a committed file is a changed file" "$SC" '- lib/util.sh'
ere_not "LOW: cache paths aren't changed files" "$SC" 'node_modules'
ere_not "LOW: .agent/ isn't a changed file" "$SC" '\.agent/'
avk "$K_DEMO" "$AV2" "$R" diff
cr_line "hooks that print nothing add nothing: still LOW" LOW 2 0
mkdir -p "$R/.attn" && : > "$R/.attn/on"
avk "$K_DEMO" "$AV2" "$R" diff
summary_ok "hook only"
cr_line "a hook's line alone needs attention: RISK" RISK 2 '[1-9][0-9]*'
report "$R/.agent/change-report.md"
eq "hook only: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: RISK'
sect "$NA"
ere_in "hook only: hook A's line is under Needs attention" "$SC" "$HOOK_A"
ere_in "hook only: hook B's line is under Needs attention" "$SC" "$HOOK_B"

# ---- RISK: the default rules (pinned from the web kit), RISK_NOT, RISK_PATHS, vendored; the stamp untouched --------------
R=$(mkrepo risk 'RISK_PATHS=billing=^apps/admin/src/billing/ ^ops/ pay_flow=^pay/' 'VENDORED_PATHS=third_party') || exit 2
put "$R" third_party/lib.js; commit_all "$R" "vendored" || exit 2
git -C "$R" checkout -q main && git -C "$R" merge -q --ff-only feature && git -C "$R" checkout -q feature || exit 2
put "$R" .demo/detect; printf '.\tall\n' > "$R/.demo/affected"
# path|the line it must get under Needs attention ("" for none)
RISK_CASES=(
  'db/migrations/0001_init.sql|- **database migrations**: `db/migrations/0001_init.sql`'
  'prisma/schema.prisma|- **database migrations**: `prisma/schema.prisma`'
  'src/auth/login.ts|- **auth, sessions, permissions**: `src/auth/login.ts`'
  'src/user-session.ts|- **auth, sessions, permissions**: `src/user-session.ts`'
  'middleware.ts|- **auth, sessions, permissions**: `middleware.ts`'
  'database.rules|- **access rules**: `database.rules`'
  'src/app/api/users/route.ts|- **API surface**: `src/app/api/users/route.ts`'
  'routes/health.js|- **API surface**: `routes/health.js`'
  '.env.example|- **env and runtime config**: `.env.example`'
  'src/env.ts|- **env and runtime config**: `src/env.ts`'
  'vite.config.ts|- **env and runtime config**: `vite.config.ts`'
  '.github/workflows/ci.yml|- **CI**: `.github/workflows/ci.yml`'
  'Dockerfile|- **deploy config**: `Dockerfile`'
  'compose.yaml|- **deploy config**: `compose.yaml`'
  'Procfile|- **deploy config**: `Procfile`'
  'apps/admin/src/billing/plan.ts|- **billing**: `apps/admin/src/billing/plan.ts`'
  'ops/runbook.sh|- **project risk path**: `ops/runbook.sh`'
  'pay/flow.ts|- **pay flow**: `pay/flow.ts`'
  'third_party/lib.js|- **vendored code** (belongs upstream): `third_party/lib.js`'
  'src/components/nav/routes/index.ts|'
  'src/plain.js|'
)
n=0
for c in "${RISK_CASES[@]}"; do
  p=${c%%|*}
  if [[ "$p" == third_party/lib.js ]]; then put "$R" "$p" 'export const v = 2;'; else put "$R" "$p"; fi
  n=$((n + 1)); (( n % 2 )) || commit_all "$R" "part $n" || exit 2
done
prime "RISK" "$K_DEMO" "$AV" "$R"
printf 'synthetic-stamp-0001\n' > "$R/.agent/verify-stamp" && touch -d @1700000000 "$R/.agent/verify-stamp"
avk "$K_DEMO" "$AV" "$R" diff
summary_ok "RISK"
cr_line "RISK: 21 files, one per labelled path" RISK 21 19
report "$R/.agent/change-report.md"
eq "RISK: the report's first line" "$(head -n1 <<<"$RPT")" '# Change report: RISK'
xin "RISK: the Needs attention heading" "$RPT" "$NA"
sect "$NA"; attn=$SC
for c in "${RISK_CASES[@]}"; do
  p=${c%%|*}; want=${c#*|}
  if [[ -n "$want" ]]; then xin "risk rule for $p" "$attn" "$want"
  else ere_not "$p needs no attention" "$attn" "\`${p//./\\.}\`"; fi
done
sect '## Changed files'; changed=$SC
for c in "${RISK_CASES[@]}"; do p=${c%%|*}; xin "RISK: $p is a changed file" "$changed" "- $p"; done
eq "R10: diff leaves the stamp's content alone" "$(cat "$R/.agent/verify-stamp" 2>/dev/null)" synthetic-stamp-0001
eq "R10: diff doesn't touch the stamp" "$(stat -c %Y "$R/.agent/verify-stamp" 2>/dev/null)" 1700000000
stamps=("$R"/.agent/verify-stamp*)
eq "R10: no temporary stamp left beside it" "${#stamps[@]}" 1

# ---- Dependencies: each applied module's deps-diff ----------------------------------------------------------------------
R=$(mkrepo deps) || exit 2
MB=$(git -C "$R" rev-parse HEAD)
put "$R" packages/web/package.json '{"name":"web"}'
put "$R" .demo/detect; printf '.\tall\n' > "$R/.demo/affected"
printf '%s\n' "packages/web${TAB}added${TAB}synth-pad${TAB}${TAB}1.0.0" "packages/web${TAB}removed${TAB}synth-old${TAB}2.0.0${TAB}" \
  ".${TAB}changed${TAB}synth-lib${TAB}1.0.0${TAB}1.1.0" "packages/new${TAB}new-package${TAB}@synth/new${TAB}${TAB}" > "$R/.demo/deps-diff"
mkdir -p "$R/.mod-depsrec" "$R/.mod-noapply"
: > "$R/.mod-depsrec/detect"
printf '%s\n' "packages/api${TAB}added${TAB}synth-recorded${TAB}${TAB}3.2.1" > "$R/.mod-depsrec/out"
printf '%s\n' "packages/api${TAB}added${TAB}never-applied-9090${TAB}${TAB}9.0.0" > "$R/.mod-noapply/out"
avk "$K_DEPS" "$AV" "$R" diff
summary_ok "deps"
cr_line "deps: dependency changes need attention" RISK 1 '[1-9][0-9]*'
report "$R/.agent/change-report.md"
sect "$NA"; attn=$SC
xin "deps: the dependency heading is under Needs attention" "$attn" '### Dependency changes'
sect '### Dependency changes'
xin "deps-diff added" "$SC" '- `packages/web`: added **synth-pad** 1.0.0'
xin "deps-diff removed" "$SC" '- `packages/web`: removed **synth-old** (was 2.0.0)'
xin "deps-diff changed" "$SC" '- `.`: **synth-lib** 1.0.0 → 1.1.0'
xin "deps-diff new-package" "$SC" '- `packages/new`: new workspace package **@synth/new**'
xin "a second module's deps-diff is listed too" "$SC" '- `packages/api`: added **synth-recorded** 3.2.1'
ere_not "a module whose detect said no isn't listed" "$RPT$out" 'never-applied-9090'
eq "a module whose detect said no isn't asked deps-diff" "$([[ -e "$R/.mod-noapply/calls" ]] && echo asked || echo not-asked)" not-asked
eq "deps-diff gets the merge-base" "$(cat "$R/.mod-depsrec/calls" 2>/dev/null)" "deps-diff $MB"
ere_in "the module runs with AV_MODE=diff" "$(cat "$R/.mod-depsrec/env" 2>/dev/null)" "^mode${TAB}diff\$"
ere_in "the module runs in the repo root" "$(cat "$R/.mod-depsrec/env" 2>/dev/null)" "^cwd${TAB}$(cd "$R" && pwd -P)\$"
eq "R10: diff writes no stamp where there was none" "$([[ -e "$R/.agent/verify-stamp" ]] && echo written || echo none)" none

# ---- Deleted protected tests ----------------------------------------------------------------------------------------------
R=$(mkrepo deleted) || exit 2
for p in src/old.test.js tests/check_one.sh spec/a.mockspec src/gone.js src/keep.js; do put "$R" "$p"; done
commit_all "$R" "base files" || exit 2
git -C "$R" checkout -q main && git -C "$R" merge -q --ff-only feature && git -C "$R" checkout -q feature || exit 2
git -C "$R" rm -q src/old.test.js src/gone.js && git -C "$R" commit -qm "remove two" || exit 2
rm -f "$R/tests/check_one.sh" "$R/spec/a.mockspec"
avk "$K_PLAIN" "$AV" "$R" diff
summary_ok "deleted"
cr_line "deleted: deleted tests need attention" RISK 4 '[1-9][0-9]*'
report "$R/.agent/change-report.md"
sect "$NA"; attn=$SC
xin "deleted: the heading is under Needs attention" "$attn" '### Test files deleted'
sect '### Test files deleted'
xin "a committed deletion of a built-in-glob test" "$SC" '- `src/old.test.js`'
xin "an uncommitted deletion under tests/" "$SC" '- `tests/check_one.sh`'
xin "a deleted test matching the kit's PROTECTED_TEST_GLOBS" "$SC" '- `spec/a.mockspec`'
xnot "a deleted file that isn't a test isn't a deleted test" "$SC" '- `src/gone.js`'
sect '## Changed files'
xin "deleted: a deleted file is a changed file" "$SC" '- src/gone.js'

# ---- Untested (R17): matching and stale fingerprint; the hooks' order after it; full -----------------------------------
R=$(mkrepo untested 'SKIP=semgrep gitleaks values') || exit 2
put "$R" lib/tool.sh; commit_all "$R" "tool" || exit 2
put "$R" src/new.js
put "$R" routes/x.js
avk "$K_PLAIN" "$AV2" "$R" fast
has "untested: fast passes with untested items (precondition)" '^VERIFY fast: PASS .*untested: 3 files'
ere_in "untested: untested.txt holds the item (precondition)" "$(cat "$R/.agent/verify/untested.txt" 2>/dev/null)" 'src/new\.js'
mkdir -p "$R/.attn" && : > "$R/.attn/on"
avk "$K_PLAIN" "$AV2" "$R" diff
summary_ok "untested"
cr_line "untested: RISK" RISK 3 '[1-9][0-9]*'
report "$R/.agent/change-report.md"
sect "$NA"; attn=$SC
for p in src/new.js lib/tool.sh routes/x.js; do
  ere_in "R17: $p is listed untested (fingerprint matches)" "$attn" "untested: .*${p//./\\.}"
done
ere_not "R17: no unknown status when the fingerprint matches" "$RPT" 'unknown until'
lnf "$attn" '- **API surface**: `routes/x.js`'; l_risk=$LN
lne "$attn" 'untested: .*src/new\.js'; l_unt=$LN
lnf "$attn" "$HOOK_A"; l_a=$LN
lnf "$attn" "$HOOK_B"; l_b=$LN
before "seam order: risk paths before untested" "$l_risk" "$l_unt"
before "seam order: untested before the hooks' lines" "$l_unt" "$l_a"
before "seam order: the hooks run in the array's order" "$l_a" "$l_b"
avk "$K_PLAIN" "$AV2" "$R" full
code "full with hooks: passes" 0
lnf "$out" "$HOOK_A"; l_a=$LN
lnf "$out" "$HOOK_B"; l_b=$LN
lne "$out" '^VERIFY full: PASS'; l_v=$LN
before "full: finish prints the hooks' lines in the array's order" "$l_a" "$l_b"
before "full: the hooks' lines come before the summary line" "$l_b" "$l_v"
avk "$K_PLAIN" "$AV" "$R" full
hasnt "full without the probe: no hook lines" 'synthetic attention'
put "$R" src/new.js 'edited after fast'
avk "$K_PLAIN" "$AV" "$R" diff
summary_ok "stale"
report "$R/.agent/change-report.md"
ere_in "R17: a stale fingerprint: untested status unknown until fast runs" "$RPT" 'unknown until .?fast.? runs'
ere_not "R17: a stale fingerprint lists no untested item" "$RPT" 'untested: .*src/new\.js'

# ---- Affected packages from the graph slot, and DIFF_CMD ------------------------------------------------------------------
R=$(mkrepo pkgs 'DIFF_CMD=echo synthetic-diff-5521 && pwd') || exit 2
put "$R" packages/web/index.js
put "$R" .demo/detect; printf 'packages/web\tvia the module\n' > "$R/.demo/affected"
avk "$K_DEMO" "$AV" "$R" diff
summary_ok "pkgs"
report "$R/.agent/change-report.md"
sect '## Affected packages'
xin "affected packages: the module's affected rows" "$SC" '- `packages/web` — via the module'
lnf "$RPT" '## Affected packages'; l_ap=$LN
lnf "$RPT" 'synthetic-diff-5521'; l_dc=$LN
lnf "$RPT" "$(cd "$R" && pwd -P)"; l_pwd=$LN
lnf "$RPT" '## Changed files'; l_cf=$LN
before "DIFF_CMD's output comes after Affected packages" "$l_ap" "$l_dc"
before "DIFF_CMD's output comes before Changed files" "$l_dc" "$l_cf"
before "DIFF_CMD runs in the repo root" "$l_ap" "$l_pwd"
avk "$K_GRAPH" "$AV" "$R" diff
report "$R/.agent/change-report.md"
sect '## Affected packages'
xin "affected packages: a VERIFY_GRAPHS command wins (the graph slot)" "$SC" '- `apps/graphed` — via the graph slot'
xnot "affected packages: the module's rows give way to the graph's" "$SC" '- `packages/web` — via the module'

# ---- RISK_REPORT_FILE -----------------------------------------------------------------------------------------------------
R=$(mkrepo rpt) || exit 2
put "$R" routes/a.js
avk "$K_RPT" "$AV" "$R" diff
summary_ok "RISK_REPORT_FILE"
report "$R/.agent/reports/synthetic-change.md"
eq "RISK_REPORT_FILE: the report is written there" "$(head -n1 <<<"$RPT")" '# Change report: RISK'
eq "RISK_REPORT_FILE: nothing at the default path" "$([[ -e "$R/.agent/change-report.md" ]] && echo written || echo none)" none
has "RISK_REPORT_FILE: the output names the configured path" 'reports/synthetic-change\.md'
hasnt "RISK_REPORT_FILE: the output doesn't name the default path" 'change-report\.md'

finish
