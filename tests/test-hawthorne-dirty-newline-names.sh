#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and the driver's own code
# core-0-6-1 T6 (tasks.md T5; R9; design §4; K-6): when a changed path's name holds a newline, hw_tree_dirty and
# hw_repo_dirty (lib/hawthorne/run.sh) print a non-empty line for it, so fold, preflight and start read the tree as not
# clean. Every other path prints as in 0.6.0. On scratch copies of both mocks (RUN_FOLD_FIXUPS=on appended for the
# fold), under tests/lib.sh's HOME, the core by path.
# - The two functions are called the way bin/hawthorne calls them: a driver sources the core's libs from $CORE, primes
#   the config trust and runs hw_env in the kit root, then calls one function. The driver also holds 0.6.0's two
#   bodies, copied as ref_tree_dirty and ref_repo_dirty, the reference for "as in 0.6.0".
# - The newline name: a tracked file named $'\n', edited. Each function's output, as a caller reads it ($(...)), holds
#   a non-empty line, and hw_repo_dirty exits 0.
# - The fold (web and workspace): a ship branch with a fixup! since the start, and the edited $'\n': exit 3, the reason
#   says the tree isn't clean, the ship branch is where it was, and the edit is still in the file.
# - Preflight and start: a FAIL line "working tree isn't clean" (preflight exits 1); start refuses (exit 2) with
#   "isn't clean", before it launches anything (HAWTHORNE_BACKEND=none, so a start that got past the check would say
#   it has no backend instead).
# - Ordinary paths (a modified, a deleted, an untracked file in a new directory, names with a space, a tab, a
#   backslash, a double quote and a non-ASCII letter): each function's output is byte for byte the 0.6.0 reference's.
# - A clean tree: both functions print nothing, and hw_repo_dirty exits 0.
# Synthetic data only. Scratch branches: trunk, and ship/<slug> (web) or feature/<slug> (workspace), from each mock's
# BRANCH_PREFIX. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC HAWTHORNE_BACKEND=none
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW RUN_FOLD_FIXUPS GIT_SEQUENCE_EDITOR GIT_EDITOR
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=newline-demo
NL=$'\n'
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help) and the kits' verify commands --------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW=$(mkkit web web RUN_FOLD_FIXUPS=on)
KSP=$(mkkit ws workspace RUN_FOLD_FIXUPS=on)

# ---- The driver: the core's libs, as bin/hawthorne sources them, and 0.6.0's two bodies as the reference ----------
cat > "$WORK/hwfn.sh" <<'EOF'
#!/usr/bin/env bash
# hwfn.sh <core> <function> [args...]: run one hawthorne function in the kit root here, as bin/hawthorne would
set -uo pipefail
CORE_HOME=$1; shift
# shellcheck disable=SC1091
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" || { echo "hwfn: can't source the core's libs" >&2; exit 9; }
kc_trust_prime_here "$PWD" || { echo "hwfn: $KC_TRUST_WHY" >&2; exit 9; }
hw_env
# 0.6.0's hw_tree_dirty (lib/hawthorne/run.sh:137-147), the reference
ref_tree_dirty() {
  local e p r pre
  while IFS= read -r r; do
    pre=""; kc_multi && pre="$(kc_repo_name "$r" "$MAIN")/"
    while IFS= read -r -d '' e; do
      p=${e:3}
      [[ -e "$r/$p" && ! -f "$r/$p" && ! -L "$r/$p" ]] && continue
      printf '%s\n' "$pre$p"
    done < <(git -C "$r" status --porcelain -z --untracked-files=all)
  done < <(hw_repos)
}
# 0.6.0's hw_repo_dirty (lib/hawthorne/run.sh:828-838), the reference
ref_repo_dirty() {
  local e p fin=""
  while IFS= read -r -d '' e || { fin=$e; false; }; do
    p=${e:3}
    [[ "${e:0:2}" == '??' && -e "$1/$p" && ! -f "$1/$p" && ! -L "$1/$p" ]] && continue
    printf '%s\n' "$p"
  done < <(git -C "$1" status --porcelain -z --untracked-files=all 2>/dev/null; printf 'status-exit=%s' "$?")
  [[ "$fin" == status-exit=0 ]] || return 1
}
declare -F "$1" >/dev/null || { echo "hwfn: no function $1" >&2; exit 9; }
"$@"
EOF
chmod +x "$WORK/hwfn.sh"
FRC=0
fn() {  # fn <out file> <function> [args...]: in $P with $A; the bytes go to the file, the exit to FRC
  local o=$1; shift
  (cd "$P" && KIT_ADAPTER="$A" "$WORK/hwfn.sh" "$CORE" "$@") > "$o" 2>"$o.err"; FRC=$?
  if (( FRC == 9 )); then bail "the driver couldn't call $1 in $P: $(cat "$o.err")"; fi
  if (( SHOW )); then printf '\n$ %s  (in %s, exit %s)\n' "$*" "$P" "$FRC"; od -c "$o" | head -n 20; fi
  return 0
}

NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
approve() {  # kit-status init, sync and approve $SLUG in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) || bail "can't set up and approve $SLUG in $P"
}
spec_files() {  # spec_files <specs dir>: requirements and a one-task plan
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$1/$SLUG/plan.md"
}
commit() {  # commit <repo> <message> <path...>
  local r=$1 m=$2; shift 2
  git -C "$r" add -- "$@" || bail "git add in $r"
  git -C "$r" commit -q -m "$m" || bail "git commit in $r"
}
nonempty_lines() { grep -c . "$1"; }
zstatus() { git -C "$1" status --porcelain -z | tr '\0' '|'; }  # zstatus <repo>: git status -z, each NUL shown as |

# A repo (web) or the workspace's pkga holds a tracked file named $'\n'. tpl_web/tpl_ws: kit-enabled, the spec approved,
# the tree clean on trunk, preflight passed and the run made.
tpl_web() {
  P="$WORK/tpl/web" A=$KW
  new_git "$P" trunk; mkdir -p "$P/.kit"
  printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
  printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  printf 'a line\n' > "$P/$NL"; printf 'one\n' > "$P/a.txt"
  spec_files "$P/docs/specs"; approve
  commit "$P" "kit, spec and a file named newline" .kit docs a.txt "$NL"
  hw preflight "$SLUG"; code "fixture (web): preflight passes on the clean tree" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (web): init makes the run" 0
}
tpl_ws() {
  P="$WORK/tpl/ws" A=$KSP
  mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
  for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
  if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
  printf 'a line\n' > "$P/src/pkga/$NL"; printf 'one\n' > "$P/src/pkga/a.txt"
  commit "$P/src/pkga" "a file named newline" a.txt "$NL"
  spec_files "$P/specs"; approve
  hw preflight "$SLUG"; code "fixture (workspace): preflight passes on the clean tree" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (workspace): init makes the run" 0
}
use() {  # use <template> <case>: a fresh copy; sets P
  P="$WORK/c/$2"; mkdir -p "$WORK/c"; cp -a "$1" "$P" || bail "can't copy $1"
}
tpl_web; WT=$P
tpl_ws; ST=$P

# =====================================================================================================================
# A clean tree prints nothing
# =====================================================================================================================
for m in web ws; do
  if [[ "$m" == web ]]; then use "$WT" "clean-$m"; A=$KW R=$P; else use "$ST" "clean-$m"; A=$KSP R="$P/src/pkga"; fi
  fn "$WORK/o1" hw_tree_dirty
  eq "clean ($m): hw_tree_dirty exits 0" "$FRC" 0
  eq "clean ($m): hw_tree_dirty prints nothing" "$(od -c "$WORK/o1")" "$(od -c /dev/null)"
  fn "$WORK/o2" hw_repo_dirty "$R"
  eq "clean ($m): hw_repo_dirty exits 0" "$FRC" 0
  eq "clean ($m): hw_repo_dirty prints nothing" "$(od -c "$WORK/o2")" "$(od -c /dev/null)"
done

# =====================================================================================================================
# The newline name: both functions print a non-empty line for it
# =====================================================================================================================
for m in web ws; do
  if [[ "$m" == web ]]; then use "$WT" "nl-$m"; A=$KW R=$P; else use "$ST" "nl-$m"; A=$KSP R="$P/src/pkga"; fi
  printf 'an edit\n' >> "$R/$NL"
  st=$(zstatus "$R"); [[ "$st" == " M $NL|" ]] || bail "the fixture's only change should be the file named newline (got: $(od -c <<<"$st" | head -n 3))"
  fn "$WORK/o1" hw_tree_dirty; got=$(cat "$WORK/o1"); out=$(od -c "$WORK/o1")
  eq "R9 ($m): hw_tree_dirty exits 0" "$FRC" 0
  if [[ -n "$got" ]]; then ok; else bad "R9 ($m): hw_tree_dirty's output, as a caller reads it, isn't empty for a file named \$'\\n'"; fi
  eq "R9 ($m): hw_tree_dirty prints one non-empty line for it" "$(nonempty_lines "$WORK/o1")" 1
  fn "$WORK/o2" hw_repo_dirty "$R"; got=$(cat "$WORK/o2"); out=$(od -c "$WORK/o2")
  eq "R9 ($m): hw_repo_dirty exits 0" "$FRC" 0
  if [[ -n "$got" ]]; then ok; else bad "R9 ($m): hw_repo_dirty's output, as a caller reads it, isn't empty for a file named \$'\\n'"; fi
  eq "R9 ($m): hw_repo_dirty prints one non-empty line for it" "$(nonempty_lines "$WORK/o2")" 1
done

# =====================================================================================================================
# Ordinary paths print byte for byte as in 0.6.0
# =====================================================================================================================
ordinary() {  # ordinary <repo>: a modified, a deleted and several untracked files with awkward but newline-free names
  local r=$1
  printf 'two\n' >> "$r/a.txt"
  printf 'gone\n' > "$r/gone.txt"; commit "$r" "a file to delete" gone.txt; rm -f "$r/gone.txt"
  mkdir -p "$r/new dir"; printf 'x\n' > "$r/new dir/with space.txt"
  printf 'x\n' > "$r/tab"$'\t'"name.txt"
  printf 'x\n' > "$r/back\\slash.txt"
  printf 'x\n' > "$r/quote\"d.txt"
  printf 'x\n' > "$r/caf"$'\xc3\xa9'".txt"
}
for m in web ws; do
  if [[ "$m" == web ]]; then use "$WT" "ord-$m"; A=$KW R=$P; else use "$ST" "ord-$m"; A=$KSP R="$P/src/pkga"; fi
  ordinary "$R"
  [[ "$m" == ws ]] && printf 'x\n' > "$P/src/pkgb/other.txt"
  fn "$WORK/new1" hw_tree_dirty; r1=$FRC; fn "$WORK/ref1" ref_tree_dirty
  eq "ordinary ($m): hw_tree_dirty exits 0" "$r1" 0
  eq "ordinary ($m): the reference lists every change (seven in the repo, and pkgb's file in the workspace)" "$(wc -l < "$WORK/ref1" | tr -d ' ')" "$([[ $m == ws ]] && echo 8 || echo 7)"
  if cmp -s "$WORK/new1" "$WORK/ref1"; then ok
  else out=$(diff <(od -c "$WORK/ref1") <(od -c "$WORK/new1")); bad "ordinary ($m): hw_tree_dirty prints byte for byte what 0.6.0's did"; fi
  fn "$WORK/new2" hw_repo_dirty "$R"; r2=$FRC; fn "$WORK/ref2" ref_repo_dirty "$R"
  eq "ordinary ($m): hw_repo_dirty exits 0" "$r2" 0
  if cmp -s "$WORK/new2" "$WORK/ref2"; then ok
  else out=$(diff <(od -c "$WORK/ref2") <(od -c "$WORK/new2")); bad "ordinary ($m): hw_repo_dirty prints byte for byte what 0.6.0's did"; fi
done

# =====================================================================================================================
# Preflight and start read the edited $'\n' as not clean
# =====================================================================================================================
for m in web ws; do
  if [[ "$m" == web ]]; then use "$WT" "pre-$m"; A=$KW R=$P; else use "$ST" "pre-$m"; A=$KSP R="$P/src/pkga"; fi
  printf 'an edit\n' >> "$R/$NL"
  hw preflight "$SLUG"
  code "R9 ($m): preflight with the edited \$'\\n' exits 1" 1
  has "R9 ($m): preflight's tree line is a FAIL, not clean" "^FAIL +working tree isn't clean"
  hasnt "R9 ($m): preflight doesn't say the tree is clean" "working tree is clean"

  if [[ "$m" == web ]]; then use "$WT" "start-$m"; A=$KW R=$P; else use "$ST" "start-$m"; A=$KSP R="$P/src/pkga"; fi
  hw dry-run; code "fixture ($m): dry run" 0
  hw overlay; code "fixture ($m): overlay" 0
  hw approve; code "fixture ($m): approve" 0
  printf 'an edit\n' >> "$R/$NL"
  hw start
  code "R9 ($m): start with the edited \$'\\n' refuses (exit 2)" 2
  hasF "R9 ($m): start says the tree isn't clean" "isn't clean"
  hasnt "R9 ($m): start refused before reaching the launch" "neither Herdr nor tmux"
  if [[ -z "$(jq -r '.base_sha // empty' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current").json")" ]]; then ok
  else out=""; bad "R9 ($m): a refused start records no base_sha"; fi
done

# =====================================================================================================================
# The fold refuses, and the edit survives
# =====================================================================================================================
for m in web ws; do
  if [[ "$m" == web ]]; then use "$WT" "fold-$m"; A=$KW R=$P SHIP="ship/$SLUG"; else use "$ST" "fold-$m"; A=$KSP R="$P/src/pkga" SHIP="feature/$SLUG"; fi
  git -C "$R" switch -q -c "$SHIP" || bail "can't make $SHIP in $R"
  hw task "$SLUG" T1 start; code "fixture ($m): T1 starts" 0
  printf 'alpha-1\n' >> "$R/a.txt"; commit "$R" "add alpha" a.txt
  printf 'alpha-2\n' >> "$R/a.txt"; commit "$R" "fixup! add alpha" a.txt
  pre=$(git -C "$R" rev-parse "refs/heads/$SHIP")
  printf 'an edit to keep\n' >> "$R/$NL"
  want=$(cat "$R/$NL")
  hw fold "$SLUG"
  code "R9 ($m): the fold with the edited \$'\\n' refuses (exit 3)" 3
  has "R9 ($m): the fold says the tree isn't clean" "fold refused: the tree isn't clean"
  eq "R9 ($m): the ship branch is where it was" "$(git -C "$R" rev-parse "refs/heads/$SHIP")" "$pre"
  eq "R9 ($m): the edit survives" "$(cat "$R/$NL")" "$want"
  st=$(zstatus "$R"); out=$(od -c <<<"$st")
  eq "R9 ($m): the file named \$'\\n' is still modified, and nothing else changed" "$st" " M $NL|"
done

finish
