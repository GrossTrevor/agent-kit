#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, stub bodies and Markdown backticks
# core-0-8-2, the findings of review round 1 (K-19, K-20, K-21; R4, R7, R8, R13 to R16, R18, R22; D-3, D-5).
# - F1: git_holds never calls unmerged work merged because of a merge driver, attribute or git setting, whatever sets
#   it. Each fixture is first proved to be a trap: in that repo, plain merge-tree hides the branch's change. A true
#   squash or rebase is still held there. Asking writes nothing in the repo, its objects included, nor in $TMPDIR. End to
#   end: `hawthorne init` refuses, and Moab doesn't mark the stage merged.
# - F2: a failing comm, cut or sort doesn't turn a branch the exact-patch check refuses into held.
# - F3: a review whose first line is past the 128 KiB one argument may have: refused once then finished, or approved.
# - F4: a finished spec whose review then says fix-needed is unfinished again, and the next call finishes it, not ready.
# - F5: the morning report's Not ready line with a tab in the verdict, and with a newline in the review's path.
# - F6: an exclude pattern grep can't read, or a failing grep, fails the changed-source list, the Stop hook and the
#   change report; a pattern that excludes every file is still an empty list.
# On the web mock, and the workspace mock for its own branch of kit_changed_source. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-16T09:00:00Z MOAB_NOW=1797411600  # 2026-12-16T09:00:00Z
unset GIT_CONFIG_GLOBAL   # git config --global must write this test's own HOME, never a caller's file
unset HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_COUNT
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME AGENT_ISOLATION
unset SPECS_TRACKED BRANCH_PREFIX REVIEW_PATHS AGENT_REVIEWER RISK_REPORT_FILE FINGERPRINT_EXCLUDE AGENT_SKIP_VERIFY_GATE
unset SKIP DIFF_CMD RISK_PATHS VENDORED_PATHS AV_ROOT AV_MAIN AV_MODE KIT_DIR CI FORCE_COLOR
export GIT_CEILING_DIRECTORIES="$WORK"
bail() { echo "Bail out! $*"; exit 2; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
KW="$CORE/tests/mocks/web/kit/adapter.conf"
cd "$WORK" || exit 2

# ==== F1 and F2: git_holds ====================================================================================================
cat > "$WORK/ask.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
core=$1; shift
. "$core/lib/adapter.sh" && . "$core/lib/common.sh" || { echo "can't load the core"; exit 0; }
declare -F git_holds >/dev/null || { echo "git_holds isn't defined in lib/common.sh"; exit 0; }
if git_holds "$@" >/dev/null 2>&1; then echo held; else echo "not held"; fi
EOF
mkdir -p "$WORK/asktmp"
ask() { res=$(TMPDIR="$WORK/asktmp" KIT_ADAPTER="$KW" bash "$WORK/ask.sh" "$CORE" "$R" trunk br 2>&1); }  # $res, on $R's trunk and br
g() { git -C "$R" "$@" >/dev/null 2>&1 || bail "git $* in $R"; }
save() { g add -A; g commit -q -m "$1"; }
repo() { R="$WORK/repos/$1"; new_git "$R" trunk; }
hidden() {  # hidden <name>: br isn't in trunk, and merge-tree with the settings in force says merging it changes nothing
  git -C "$R" merge-base --is-ancestor br trunk && bail "$1: br is an ancestor"
  [[ "$(git -C "$R" merge-tree --write-tree trunk br 2>/dev/null)" == "$(git -C "$R" rev-parse 'trunk^{tree}')" ]] || bail "$1: nothing hides the change"
}
drop() {  # drop <repo name>: br removes b from list.txt, trunk adds c after it
  repo "$1"; [[ -z "${2:-}" ]] || printf '%s\n' "$2" > "$R/.gitattributes"
  printf 'a\nb\n' > "$R/list.txt"; save base
  g switch -q -c br; printf 'a\n' > "$R/list.txt"; save "drop b"
  g switch -q trunk; printf 'a\nb\nc\n' > "$R/list.txt"; save "add c"
}
refused() { hidden "$1"; ask; eq "F1: $1: not held" "$res" "not held"; }

drop plain; ask; eq "F1, control: no driver: not held" "$res" "not held"
drop union 'list.txt merge=union'; refused "merge=union in .gitattributes, a removed line"
repo setting; printf 'conf merge=union\n' > "$R/.gitattributes"; printf 'mode=off\n' > "$R/conf"; save base
g switch -q -c br; printf 'mode=on\n' > "$R/conf"; save "mode on"
g switch -q trunk; printf 'mode=on\nmode=off\n' > "$R/conf"; save "both lines"  # the last one wins, so it's still off
refused "merge=union in .gitattributes, a changed setting"
drop info; mkdir -p "$R/.git/info"; printf 'list.txt merge=union\n' > "$R/.git/info/attributes"; refused "merge=union in info/attributes"
repo ours; g config merge.ours.driver true; printf 'conf merge=ours\n' > "$R/.gitattributes"; printf 'x=1\n' > "$R/conf"; save base
g switch -q -c br; printf 'x=1\nfeature=on\n' > "$R/conf"; save "feature on"
g switch -q trunk; printf 'x=2\n' > "$R/conf"; save "x=2"; refused "an ours driver in the repo's config"
drop default; g config merge.default union; refused "merge.default in the repo's config"
# The start renamed the file to a path that has the driver. br changed the old path, which has none.
repo renamed; printf 'new.txt merge=union\n' > "$R/.gitattributes"; seq 20 > "$R/list.txt"; save base
g switch -q -c br; seq 19 > "$R/list.txt"; save "drop 20"
g switch -q trunk; g mv list.txt new.txt; seq 21 > "$R/new.txt"; save "renamed, and 21 added"
refused "merge=union on the path the start renamed the file to"

drop outside; printf 'list.txt merge=union\n' > "$WORK/attrs"
git config --global core.attributesFile "$WORK/attrs"; refused "merge=union in a global core.attributesFile"
git config --global --unset core.attributesFile
mkdir -p "$HOME/.config/git"; cp "$WORK/attrs" "$HOME/.config/git/attributes"; refused "merge=union in the user's default attributes file"
rm -f "$HOME/.config/git/attributes"
git config --global merge.default union; refused "merge.default in the global config"
rm -f "$HOME/.gitconfig"
# What `git -c` and a CI job's environment set; it outranks every file.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=merge.default GIT_CONFIG_VALUE_0=union; refused "merge.default in the environment"
export GIT_CONFIG_KEY_0=core.attributesFile GIT_CONFIG_VALUE_0="$WORK/attrs"; refused "core.attributesFile in the environment"
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0

# Held: work that is there, in a repo with the same driver. The start changed other lines of the same file since.
landed() {  # landed <repo name> <squash|rebase> [<git init option>]
  R="$WORK/repos/$1"; mkdir -p "$R"; git init -q -b trunk ${3:+"$3"} "$R" || bail "git init $1"
  printf 'list.txt merge=union\n' > "$R/.gitattributes"; seq 30 > "$R/list.txt"; save base
  g switch -q -c br; sed -i.bak '5d' "$R/list.txt"; rm "$R/list.txt.bak"; save "drop 5"; printf 'x\n' > "$R/new.txt"; save "a new file"
  g switch -q trunk; printf 'y\n' > "$R/other.txt"; save unrelated
  if [[ "$2" == squash ]]; then g merge -q --squash br; g commit -q -m squash; else g cherry-pick br~1 br; fi
  printf '31\n' >> "$R/list.txt"; save "later, another line"
  git -C "$R" merge-base --is-ancestor br trunk && bail "$1: br is an ancestor"
}
landed squash squash; ask; eq "F1: a true squash, with merge=union set: held" "$res" held
landed rebase rebase; ask; eq "F1: a true rebase, with merge=union set: held" "$res" held
landed sha256 squash --object-format=sha256; ask; eq "F1: a true squash in a sha256 repo: held" "$res" held

# Asking writes nothing. `clean` merges without a conflict into a tree the repo doesn't have yet.
files() { (cd "$R" && find . -type f -print0 | sort -z | xargs -0 sha256sum) || echo "can't read $R"; }
repo clean; printf 'one\n' > "$R/one"; save base; g switch -q -c br; printf 'br\n' > "$R/br.txt"; save br
g switch -q trunk; printf 'two\n' > "$R/one"; save trunk
for c in "clean|not held" "squash|held" "union|not held"; do
  R="$WORK/repos/${c%|*}"; before=$(files); ask
  eq "F1 (${c%|*}): asking gives the answer" "$res" "${c#*|}"
  eq "F1 (${c%|*}): no object, ref or file is added or changed in the repo" "$(diff <(echo "$before") <(files))" ""
done
eq "F1: nothing is left in \$TMPDIR" "$(find "$WORK/asktmp" -mindepth 1 -maxdepth 1)" ""

# ---- F2 -------------------------------------------------------------------------------------------------------------------
# The start took the branch's line with another indent, then for one commit with the branch's: git cherry marks it "-"
# and the place check passes there, so only the exact patches say no (D-3).
repo indent; printf 'if a:\n' > "$R/app.py"; save base
g switch -q -c br; printf 'if a:\n    go()\n' > "$R/app.py"; save "go"
g switch -q trunk; printf 'if a:\n  go()\n' > "$R/app.py"; save "go, another indent"
printf 'if a:\n    go()\n' > "$R/app.py"; save reindent; printf 'if a:\n  go()\n' > "$R/app.py"; save "indent back"
[[ "$(git -C "$R" cherry trunk br)" == "- "* ]] || bail "indent: git cherry should mark the commit '-'"
ask; eq "F2, control: every tool works: the exact patch isn't there" "$res" "not held"
for t in comm cut sort; do
  mkdir -p "$WORK/stub-$t"; real=$(command -v "$t") || bail "no $t"
  printf '#!/usr/bin/env bash\n[[ "${STUB_MODE:-}" != late ]] || "%s" "$@"\nexit 2\n' "$real" > "$WORK/stub-$t/$t"; chmod +x "$WORK/stub-$t/$t"
  for mode in silent late; do
    PATH="$WORK/stub-$t:$PATH" STUB_MODE=$mode ask; eq "F2: $t fails ($mode): still not held" "$res" "not held"
  done
done

# ==== The web mock, with a run over two specs, and a third spec for init and Moab =============================================
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nNaming.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
VL="VERIFY fast: PASS (1 steps)" NOW=1893456000
kit() {  # kit <bin> <args...>: a core command in $P; output in $out, exit in $rc
  local b=$1; shift; NOW=$((NOW + 60))
  out=$(cd "$P" && KIT_ADAPTER="$KW" HAWTHORNE_NOW="$NOW" "$CORE/bin/$b" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ %s %s\n%s\nexit %s\n' "$b" "$*" "$out" "$rc"; fi
  return 0
}
need() { kit "$@"; [[ "$rc" == 0 ]] || bail "$*: $out"; }
P="$WORK/web" R="$WORK/web"
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/docs/specs/camp"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
for s in alpha beta gamma; do
  mkdir -p "$P/docs/specs/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$P/docs/specs/$s/requirements.md"
  ids=(T1); [[ "$s" != gamma ]] || ids=(T1 T2 T3)
  { printf '# Plan\n\n## Tasks\n'; printf '### %s\n- goal: one part\n- verify: `true`\n' "${ids[@]}"
    printf '\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    printf '| %s | S | - | - | one part |\n' "${ids[@]}"; } > "$P/docs/specs/$s/plan.md"
done
cat > "$P/docs/specs/camp/campaign.md" <<'EOF'
# Campaign: Review demo

## Goal
The demo is done.

## Definition of done
- mock-verify fast passes on the base.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 3
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Stages

### S1: Groundwork
- Covers: gamma: T1
- Depends on: none
- Exit criteria:
  - T1 is done

### S2: The rest
- Covers: gamma: T2
- Depends on: S1
- Exit criteria:
  - T2 is done

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
save "kit and specs"
for s in alpha beta gamma; do need kit-status init "$s"; need kit-status sync "$s"; need kit-status set "$s" phase approved; done
cp -a "$P" "$WORK/gamma" || bail "can't copy the web repo"

# ---- F1, end to end: init and Moab ---------------------------------------------------------------------------------------------
# gamma's T1 removed a line of a union-merged file, and the base then added one after it. T3 was truly squashed there.
P="$WORK/gamma" R="$WORK/gamma"
printf 'checks.txt merge=union\n' > "$R/.gitattributes"; { seq 20; printf 'lint\nold-check\n'; } > "$R/checks.txt"; save "checks"
g switch -q -c task/T1; { seq 20; echo lint; } > "$R/checks.txt"; save "feat(T1): drop old-check"; T1CHECKS=$(<"$R/checks.txt")
g switch -q -c task/T3 trunk; { seq 2 20; printf 'lint\nold-check\n'; } > "$R/checks.txt"; save "feat(T3): drop 1"
g switch -q trunk; g branch before; g switch -q -c stage-one; g merge -q --no-ff -m 'merge(T1)' task/T1
g switch -q trunk; g merge -q --squash task/T3; g commit -q -m "T3, squashed"; echo new-check >> "$R/checks.txt"; save "new-check"
g branch br stage-one; hidden "gamma's stage"; g branch -D br
for t in T1 T3; do need kit-status set gamma task "$t" start; need kit-status set gamma task "$t" "done" --branch "task/$t"; done
need hawthorne preflight gamma
before=$(files); kit hawthorne init gamma --budget 1h --delegation-file "$WORK/deleg.md" --heartbeat 0; after=$(files)
code "F1 (init): a done task that merge=union hides: init refuses (exit 2)" 2
eq "F1 (init): it names T1, and not T3, which was squashed" "$(grep -E '^  gamma T[0-9]+: branch ' <<<"$out")" \
  "  gamma T1: branch task/T1 is not in the base trunk"
eq "F1 (init): it writes nothing" "$(diff <(echo "$before") <(echo "$after"))" ""

rm -rf "$P/.agent/hawthorne"; need moab init camp; CJ="$P/.agent/moab/camp/campaign.json"
jq --arg s "$(git -C "$R" rev-parse stage-one)" --argjson n "$MOAB_NOW" '.stages[0] |= (.status = "finished" | .run = "none"
    | .branches = [{slug: "gamma", branch: "stage-one"}] | .started_at = ($n - 7200) | .finished_at = ($n - 3600)
    | .tips = [{repo: ".", branch: "stage-one", sha: $s}]
    | .outcome = {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0, used_seconds: 60, report: "none.md"})' \
  "$CJ" > "$WORK/cj" || bail "can't finish S1"
cat "$WORK/cj" > "$CJ"
kit moab status camp; code "F1 (moab): status" 0
eq "F1 (moab): a stage whose work merge=union hides isn't merged" "$(jq -r '.stages[0].merged_at' "$CJ")" null
g switch -q -C trunk before; printf '%s\n' "$T1CHECKS" > "$R/checks.txt"; save "stage one, squashed"
kit moab status camp; code "F1 (moab, control): status" 0
eq "F1 (moab, control): once squashed into the base, it is" "$(jq -r '.stages[0].merged_at' "$CJ")" "$MOAB_NOW"

# ==== F3, F4, F5: the verdict gate and the report, in a run whose tasks are done ================================================
P="$WORK/web" R="$WORK/web" RP=.agent/review/ship/alpha.md
need hawthorne preflight alpha beta
need hawthorne init alpha beta --budget 1h --delegation-file "$WORK/deleg.md" --heartbeat 0
RJ="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current").json"
for s in alpha beta; do
  g switch -q -c "task/$s-T1" trunk; printf 'work\n' > "$R/$s.txt"; save "feat(T1): $s"; g branch "ship/$s"; g switch -q trunk
  need hawthorne task "$s" T1 start; need hawthorne task "$s" T1 "done" --branch "task/$s-T1" --verify-line "$VL"
  need kit-status set "$s" phase verified
done
cp -a "$P/.agent" "$WORK/snap" || bail "can't snapshot .agent"
reset() { rm -rf "$P/.agent"; cp -a "$WORK/snap" "$P/.agent" || bail "can't restore .agent"; mkdir -p "$P/.agent/review/ship"; }
review() { printf '%s\n' "$1" > "$P/$RP"; }
wrap() { kit hawthorne spec alpha "done" --verify-line "$VL"; }
alpha() { jq -r ".specs[] | select(.slug == \"alpha\") | $1" "$RJ" 2>&1; }
phase() { jq -r .phase "$P/.agent/status/alpha.json" 2>&1; }
is_refused() {  # is_refused <label>: the last call refused alpha, and left it open
  code "$1: exit 2" 2; eq "$1: the spec isn't finished" "$(alpha .finished)" false
  eq "$1: the refusal is recorded" "$(alpha 'has("review_refused")')" true; eq "$1: the phase is review" "$(phase)" review
}
is_finished() {  # is_finished <label> <not ready: true|false>
  code "$1: exit 0" 0; eq "$1: the spec is finished" "$(alpha .finished)" true
  eq "$1: not ready" "$(alpha 'has("not_ready")')" "$2"
  eq "$1: the phase" "$(phase)" "$(if [[ "$2" == true ]]; then echo review; else echo verified; fi)"
}
report() {  # report: the whole report in $REPORT, its Not ready line(s) under ### alpha in $out
  kit hawthorne report; [[ "$rc" == 0 ]] || bail "hawthorne report: $out"
  REPORT=$out; out=$(awk '$0 == "### alpha" {on = 1; next} on && /^##/ {exit} on && /Not ready/' <<<"$REPORT")
}

# ---- F3 ------------------------------------------------------------------------------------------------------------------------
LONG=$(head -c 200000 /dev/zero | tr '\0' x)
bounded() {  # bounded <label> <field>: the start of the verdict, 1000 characters at most
  eq "$1: the recorded verdict is the line's start, bounded" "$(alpha ".$2.verdict | (startswith(\"fix-needed xxx\") and length <= 1000)")" true
}
reset; review "fix-needed $LONG"; wrap; is_refused "F3 (a 200 KB verdict, the first call)"; bounded "F3 (the first call)" review_refused
wrap; is_finished "F3 (a 200 KB verdict, the second call)" true; bounded "F3 (the second call)" not_ready
reset; review "approve $LONG"; wrap; is_finished "F3 (a 200 KB approval)" false
eq "F3 (a 200 KB approval): nothing is refused" "$(alpha 'has("review_refused")')" false

# ---- F4 ------------------------------------------------------------------------------------------------------------------------
for c in "no review" "an approval"; do
  l="F4 (finished with $c)"; reset
  [[ "$c" == "no review" ]] || review approve
  wrap; is_finished "$l" false
  review fix-needed; wrap; is_refused "$l, then fix-needed"
  kit hawthorne next; eq "$l, then fix-needed: next offers the spec" "$(jq -r '"\(.action) \(.spec)"' <<<"$out" 2>&1)" "spec alpha"
  report; has "$l, then fix-needed: the report warns under the spec" '^\*\*Not ready:\*\*.*`fix-needed`'
  wrap; is_finished "$l, then fix-needed, the next call" true
done

# ---- F5 ------------------------------------------------------------------------------------------------------------------------
reset; review $'fix-needed\tsee F-1'
for c in refused "finished not ready"; do
  wrap; report; l="F5 (a tab in the verdict, $c)"
  has "$l: the whole verdict, then the file" '^\*\*Not ready:\*\*.*`fix-needed([[:space:]]+|\\t)see F-1` \(`\.agent/review/ship/alpha\.md`\)'
  eq "$l: one line" "$(grep -c . <<<"$out")" 1
done
# The path keeps something where the newline was: without it, the name is another file's.
reset; l=$'.agent/review/a\n## Injected.md'; printf 'fix-needed\n' > "$P/$l"; need kit-status set alpha link review "$l"
for c in refused "finished not ready"; do
  wrap; report; l="F5 (a newline in the path, $c)"
  has "$l: one line with the whole path" '^\*\*Not ready:\*\* .*`fix-needed` \(`\.agent/review/a.{1,4}## Injected\.md`\)'
  out=$(grep -n '^## Injected' <<<"$REPORT"); eq "$l: no heading of its own" "$out" ""
done

# ==== F6: the exclude patterns ==================================================================================================
REAL_GREP=$(command -v grep) || bail "no grep"
export REAL_GREP GREP_LOG="$WORK/grep.log"
mkdir -p "$WORK/stub-grep"
# GREP_FAIL: the calls whose arguments hold this text exit 2, in GREP_MODE late after printing their output.
cat > "$WORK/stub-grep/grep" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do
  if [[ -n "${GREP_FAIL:-}" && "$a" == *"$GREP_FAIL"* ]]; then
    echo hit >> "$GREP_LOG"; [[ "${GREP_MODE:-}" != late ]] || "$REAL_GREP" "$@"; exit 2
  fi
done
exec "$REAL_GREP" "$@"
EOF
chmod +x "$WORK/stub-grep/grep"
for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
mkkit() {  # mkkit <mock> <FINGERPRINT_EXCLUDE>: A, a copy of that kit without its verify lists
  local d="$WORK/kits/$1/kit"
  rm -rf "$d"; mkdir -p "$d"; cp -R "$CORE/tests/mocks/$1/kit/." "$d/" || bail "can't copy the $1 kit"
  A="$d/adapter.conf"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|FINGERPRINT_EXCLUDE)=' "$CORE/tests/mocks/$1/kit/adapter.conf" > "$A"
  printf 'VERIFY_STAMP=.agent/verify-stamp\nFINGERPRINT_EXCLUDE=%s\n' "$2" >> "$A"
}
changed() {  # changed <dir>: kit_changed_source, loaded as the Stop hook loads it; stdout in $out, exit in $rc
  out=$(KIT_ADAPTER="$A" PATH="$WORK/stub-grep:$PATH" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    declare -F kit_changed_source >/dev/null || exit 98
    kit_changed_source "$2"; r=$?; (( r == 0 )) && exit 0; exit 1' _ "$CORE" "$1" 2>/dev/null); rc=$?
}
gate() {  # gate <dir>: the Stop hook there; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}')
  out=$(cd "$1" && KIT_ADAPTER="$A" PATH="$WORK/stub-grep:$PATH" "$CORE/hooks/kit-require-verify.sh" <<<"$p" 2>&1 >/dev/null); rc=$?
}
fails() {  # fails <label> <dir>: the list fails, and the Stop hook says it can't list
  changed "$2"; code "F6 ($1): kit_changed_source fails" 1
  gate "$2"; code "F6 ($1): the Stop hook blocks" 2; hasF "F6 ($1): because it has no list" "couldn't list the changed source"
}
R="$WORK/repos/f6"; new_git "$R"; mkdir -p "$R/.kit"; printf 'SPECS_DIR=docs/specs\n' > "$R/.kit/mock.conf"
printf '/.agent/\n' > "$R/.gitignore"; printf '1\n' > "$R/app.ts"; save base; g switch -q -c feat; printf '2\n' >> "$R/app.ts"; save work
mkdir -p "$WORK/ws/.wskit"; printf 'BASE_BRANCH=main\n' > "$WORK/ws/.wskit/kit.conf"
for r in a b; do new_git "$WORK/ws/src/$r"; printf 'x\n' > "$WORK/ws/src/$r/app.ts"; done

mkkit web '^excluded/'
changed "$R"; code "F6, control: the list works" 0; eq "F6, control: the changed file" "$out" app.ts
gate "$R"; code "F6, control: the Stop hook blocks unverified work" 2; hasF "F6, control: naming it" "  - app.ts"
for mode in silent late; do
  : > "$GREP_LOG"; export GREP_FAIL='^excluded/' GREP_MODE=$mode
  fails "grep fails, $mode" "$R"; unset GREP_FAIL GREP_MODE
  if [[ -s "$GREP_LOG" ]]; then ok; else bad "F6 (grep fails, $mode): the stub was never asked"; fi
done
mkkit web '^app'
changed "$R"; code "F6 (every file excluded): success" 0; eq "F6 (every file excluded): an empty list" "$out" ""
gate "$R"; code "F6 (every file excluded): the stop passes" 0
mkkit web '^(docs/|vendor/'; fails "an unclosed parenthesis" "$R"
mkkit workspace '^excluded/'
changed "$WORK/ws"; code "F6 (workspace), control: the list works" 0; eq "F6 (workspace), control: the changed files" "$out" $'src/a/app.ts\nsrc/b/app.ts'
mkkit workspace '^(docs/|vendor/'; fails "workspace, an unclosed parenthesis" "$WORK/ws"

# ---- The change report ------------------------------------------------------------------------------------------------------------
REP="$R/.agent/change-report.md"
change_report() { rm -f "$REP"; out=$(cd "$R" && KIT_ADAPTER="$A" PATH="$WORK/stub-grep:$PATH" "$CORE/bin/agent-verify" diff </dev/null 2>&1); rc=$?; }
mkkit web '^excluded/'
change_report; code "F6 (diff), control: exit 0" 0; has "F6 (diff), control: one file" 'CHANGE REPORT: [A-Z]+ +\(1 files, '
for pat in '^\.agent/' __pycache__; do
  for mode in silent late; do
    l="F6 (diff, the $pat grep fails, $mode)"; : > "$GREP_LOG"; export GREP_FAIL=$pat GREP_MODE=$mode
    change_report; unset GREP_FAIL GREP_MODE
    if [[ -s "$GREP_LOG" ]]; then ok; else bad "$l: the stub was never asked"; fi
    code "$l: exit 1" 1; has "$l: it says where" 'VERIFY diff: FAIL.*changed files'
    if [[ -e "$REP" ]]; then out=$(<"$REP"); bad "$l: no report is written"; else ok; fi
  done
done
g switch -q main; mkdir -p "$R/node_modules"; printf 'x\n' > "$R/node_modules/x.js"
change_report; code "F6 (diff, every file excluded): exit 0" 0; has "F6 (diff, every file excluded): no files" 'CHANGE REPORT: NONE +\(0 files, '

finish
