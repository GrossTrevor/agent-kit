#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, stub bodies and Markdown backticks
# core-0-8-2, the findings of review round 2 (K-19, K-20; R8, R15; D-3, D-5). Round 1's are in test-core-0-8-2-review-r1.sh.
# - G1: git's repository variables in the environment (an absolute GIT_DIR, as git sets it for a hook in a linked
#   worktree, and the others) never make git_holds call unmerged work held, and asking still writes nothing: not in the
#   repo, not in the file GIT_CONFIG names, not in $TMPDIR. A true squash is still held. End to end: `hawthorne init`.
# - G2: a true squash is held with safe.bareRepository=explicit in the user's config.
# - G3: the place check for a rebase (D-5) doesn't see the repo's own merge settings either.
# - G4: the morning report names the verdict the review has now, not the one the spec finished on before.
# On the web mock. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-16T09:00:00Z
unset GIT_CONFIG_GLOBAL   # git config --global must write this test's own HOME, never a caller's file
unset HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR XDG_CONFIG_HOME
unset GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_CONFIG GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_TRACE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME AGENT_ISOLATION
unset SPECS_TRACKED BRANCH_PREFIX REVIEW_PATHS AGENT_REVIEWER RISK_REPORT_FILE
export GIT_CEILING_DIRECTORIES="$WORK"
bail() { echo "Bail out! $*"; exit 2; }
KW="$CORE/tests/mocks/web/kit/adapter.conf"
cd "$WORK" || exit 2

# ==== git_holds ===============================================================================================================
cat > "$WORK/ask.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
core=$1; shift
. "$core/lib/adapter.sh" && . "$core/lib/common.sh" || { echo "can't load the core"; exit 0; }
declare -F git_holds >/dev/null || { echo "git_holds isn't defined in lib/common.sh"; exit 0; }
if git_holds "$@" >/dev/null 2>&1; then echo held; else echo "not held"; fi
EOF
mkdir -p "$WORK/asktmp"
ask() {  # ask [<VAR=value>...]: $res, git_holds on $R's trunk and br with those variables in the environment
  res=$(env TMPDIR="$WORK/asktmp" KIT_ADAPTER="$KW" "$@" bash "$WORK/ask.sh" "$CORE" "$R" trunk br 2>&1)
}
g() { git -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }
save() { g add -A; g commit -q -m "$1"; }
files() { (cd "$R" && find . -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $R"; }
hidden() {  # hidden <label>: br isn't in trunk, and merge-tree with the repo's settings says merging it changes nothing
  git -C "$R" merge-base --is-ancestor br trunk && bail "$1: br is an ancestor"
  [[ "$(git -C "$R" merge-tree --write-tree trunk br 2>/dev/null)" == "$(git -C "$R" rev-parse 'trunk^{tree}')" ]] || bail "$1: nothing hides the change"
}

# `unmerged`: br drops b, trunk adds c after it, and the repo's merge.default hides that. `squashed`: br is in trunk.
R="$WORK/unmerged"; new_git "$R" trunk; printf 'a\nb\n' > "$R/list.txt"; save base
g switch -q -c br; printf 'a\n' > "$R/list.txt"; save "drop b"
g switch -q trunk; printf 'a\nb\nc\n' > "$R/list.txt"; save "add c"; cp -a "$R" "$WORK/probe"
g config merge.default union
R="$WORK/probe"; g config merge.default union; hidden unmerged  # on a copy: merge-tree writes objects
R="$WORK/squashed"; new_git "$R" trunk; seq 20 > "$R/list.txt"; save base
g switch -q -c br; seq 19 > "$R/list.txt"; save "drop 20"; printf 'x\n' > "$R/new.txt"; save "a new file"
g switch -q trunk; g merge -q --squash br; g commit -q -m squash; printf 'y\n' > "$R/other.txt"; save "later"
git -C "$R" merge-base --is-ancestor br trunk && bail "squashed: br is an ancestor"

# ---- G1 ----------------------------------------------------------------------------------------------------------------------
n=0
for vars in "GIT_DIR=@/.git" "GIT_DIR=@/.git GIT_COMMON_DIR=@/.git" "GIT_OBJECT_DIRECTORY=@/.git/objects" "GIT_WORK_TREE=@" \
            "GIT_INDEX_FILE=@/.git/index" "GIT_CONFIG=$WORK/named"; do
  n=$((n + 1)); R="$WORK/env$n"; cp -a "$WORK/unmerged" "$R" || bail "can't copy the repo"
  printf '[x]\n\ty = 1\n' > "$WORK/named"; l="G1 ($(sed -E 's/=[^ ]*//g' <<<"$vars"))"
  read -ra env <<<"${vars//@/$R}"
  before=$(files; sha256sum "$WORK/named"); ask "${env[@]}"; after=$(files; sha256sum "$WORK/named")
  eq "$l: unmerged work isn't held" "$res" "not held"
  eq "$l: the repo and the file GIT_CONFIG names are unchanged" "$(diff <(echo "$before") <(echo "$after"))" ""
  eq "$l: nothing is left in \$TMPDIR" "$(find "$WORK/asktmp" -mindepth 1 -maxdepth 1)" ""
done
R="$WORK/squashed"
ask GIT_TRACE=1; eq "G1 (GIT_TRACE): a true squash is held" "$res" held
before=$(files); ask GIT_DIR="$R/.git"
eq "G1, control (GIT_DIR): a true squash is held" "$res" held
eq "G1, control (GIT_DIR): the repo is unchanged" "$(diff <(echo "$before") <(files))" ""

# ---- G2 ----------------------------------------------------------------------------------------------------------------------
git config --global safe.bareRepository explicit || bail "git config --global"
ask; eq "G2: a true squash is held with safe.bareRepository=explicit" "$res" held
rm -f "$HOME/.gitconfig"

# ---- G3 ----------------------------------------------------------------------------------------------------------------------
# Two blocks with the same lines. br drops `old` from the first, the start from the second, so the exact patches match,
# and the start's own line beside the first `old` is what lets merge.default=union hide that it's still there.
R="$WORK/place"; new_git "$R" trunk; g config merge.default union
block() { printf '%s\n' one two three old; [[ -z "${1:-}" ]] || echo "$1"; printf '%s\n' four five six; }
{ block; block; } > "$R/ci"; save base
g switch -q -c br; { block | grep -vx old; block; } > "$R/ci"; save "drop old from the first"
g switch -q trunk; { block; block | grep -vx old; } > "$R/ci"; save "drop old from the second"
{ block extra; block | grep -vx old; } > "$R/ci"; save "a line beside the first"
hidden place
[[ "$(git -C "$R" cherry trunk br)" == "- "* ]] || bail "place: git cherry should mark the commit '-'"
ids() { git -C "$R" log -p --format=%H "$1" | git patch-id --verbatim | cut -d' ' -f1 | sort; }
[[ -n "$(ids trunk..br)" && -z "$(comm -23 <(ids trunk..br) <(ids br..trunk))" ]] || bail "place: the exact patch should be the start's too"
ask; eq "G3: the place check doesn't see the repo's merge.default" "$res" "not held"

# ==== The web mock: gamma for init, alpha for the report ========================================================================
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nNaming.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
VL="VERIFY fast: PASS (1 steps)" NOW=1893456000
kit() {  # kit <bin> <args...>: a core command in $R; output in $out, exit in $rc
  local b=$1; shift; NOW=$((NOW + 60))
  out=$(cd "$R" && KIT_ADAPTER="$KW" HAWTHORNE_NOW="$NOW" "$CORE/bin/$b" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s %s\n%s\nexit %s\n' "$b" "$*" "$out" "$rc"; fi
  return 0
}
need() { kit "$@"; [[ "$rc" == 0 ]] || bail "$*: $out"; }
init() { kit hawthorne init "$1" --budget 1h --delegation-file "$WORK/deleg.md" --heartbeat 0; }
R="$WORK/web"; new_git "$R" trunk; mkdir -p "$R/.kit"
printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"; printf '.agent/\n.claude/worktrees/\n' > "$R/.git/info/exclude"
for s in alpha gamma; do
  mkdir -p "$R/docs/specs/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$R/docs/specs/$s/requirements.md"
  ids=(T1); [[ "$s" == alpha ]] || ids=(T1 T2)
  { printf '# Plan\n\n## Tasks\n'; printf '### %s\n- goal: one part\n- verify: `true`\n' "${ids[@]}"
    printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    printf '| %s | S | - | - | one part |\n' "${ids[@]}"; } > "$R/docs/specs/$s/plan.md"
done
save "kit and specs"
for s in alpha gamma; do need kit-status init "$s"; need kit-status sync "$s"; need kit-status set "$s" phase approved; done
cp -a "$R" "$WORK/gamma" || bail "can't copy the web repo"

# ---- G1, end to end ------------------------------------------------------------------------------------------------------------
R="$WORK/gamma"; g config merge.default union; printf 'lint\nold-check\n' > "$R/checks.txt"; save checks
g switch -q -c task/T1; printf 'lint\n' > "$R/checks.txt"; save "feat(T1): drop old-check"
g switch -q trunk; printf 'lint\nold-check\nnew-check\n' > "$R/checks.txt"; save new-check
g branch br task/T1; hidden "gamma's T1"; g branch -D br
need kit-status set gamma task T1 start; need kit-status set gamma task T1 "done" --branch task/T1
need hawthorne preflight gamma
export GIT_DIR="$R/.git"; init gamma; unset GIT_DIR
code "G1 (init, GIT_DIR): a done task that isn't in the base: init refuses (exit 2)" 2
has "G1 (init, GIT_DIR): it names the task" '^  gamma T1: branch task/T1 is not in the base trunk'
eq "G1 (init, GIT_DIR): core.attributesFile stays unset in the repo" "$(git -C "$R" config --local core.attributesFile)" ""

# ---- G4 ------------------------------------------------------------------------------------------------------------------------
R="$WORK/web"; need hawthorne preflight alpha; init alpha; [[ "$rc" == 0 ]] || bail "init alpha: $out"
g switch -q -c task/T1 trunk; printf 'work\n' > "$R/work.txt"; save "feat(T1): work"; g branch ship/alpha; g switch -q trunk
need hawthorne task alpha T1 start; need hawthorne task alpha T1 "done" --branch task/T1 --verify-line "$VL"
mkdir -p "$R/.agent/review/ship"
wrap() { printf '%s\n' "$1" > "$R/.agent/review/ship/alpha.md"; kit hawthorne spec alpha "done" --verify-line "$VL"; }
report() {  # report: the Not ready line(s) under ### alpha, in $out
  need hawthorne report; grep -qx '### alpha' <<<"$out" || bail "the report has no section for alpha: $out"
  out=$(awk '$0 == "### alpha" {on = 1; next} on && /^##/ {exit} on && /Not ready/' <<<"$out")
}
wrap spec-question; code "G4 (spec-question): finished, not ready" 0
report; has "G4 (spec-question): the report names it" '^\*\*Not ready:\*\*.*`spec-question`'
wrap fix-needed; code "G4 (then fix-needed): refused" 2
report; has "G4 (then fix-needed): the report names the verdict the review has now" '^\*\*Not ready:\*\*.*`fix-needed`'
hasnt "G4 (then fix-needed): and not the old one" 'spec-question'
wrap approve; code "G4 (then an approval): finished" 0
report; eq "G4 (then an approval): no Not ready line" "$out" ""

finish
