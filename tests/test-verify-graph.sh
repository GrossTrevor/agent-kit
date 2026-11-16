#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines and step commands are literal text for the driver: nothing may expand
# The affected-package graph slot and coverage (core-verify T6: R13, R14, R15, R23; design.md "Stack modules",
# "Coverage (R13, R14)" and "Slots"). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch
# git repos under $WORK, with case kits copied from the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines
# dropped, plan.md "Pin the mock lines you depend on") and then given exactly the lines the case needs. Nothing reaches
# the network; synthetic data only.
#
# Two test modules sit in each case kit, beside a copy of the demo module (tests/mocks/workspace/kit/stack-demo.sh):
#   gp.sh   a stack module answering from $AV_ROOT/.gp/: detect (exit 1 without .gp/detect), packages and affected
#           (exit 3 without the file; each call is noted in .gp/called-<verb>), and plan <mode>, which copies AV_TARGETS
#           to .gp/seen-targets and prints, per target dir, "untested" when .gp/notests lists it, else a passing test step
#   gr.sh   a graph command (a VERIFY_GRAPHS entry's right side). Each call appends its arguments, cwd and AV_CHANGED's
#           lines to graph-calls.log beside itself, then prints graph-out beside itself (exit: graph-exit, if present)
#
# The interface this pins (the implementer provides it in lib/verify/graph.sh, called from modes.sh):
#   - a VERIFY_GRAPHS entry is "<stack>|<command>" (design.md's adapter-key table): <stack> is compared with the
#     VERIFY_STACKS entry as written (both @KIT@-expanded), <command> is called as "<command> affected", with the repo
#     root as cwd and AV_CHANGED holding kit_changed_source's paths, the same way a module verb is called. Its
#     "<dir>\t<reason>" lines are that module's targets, and the module's own affected and packages aren't asked for
#     targets. An exit other than 0 fails the run (exit 1, no stamp). An entry for a module VERIFY_STACKS doesn't list
#     is not used;
#   - with no entry: the module's affected (exit 0), else (exit 3) every package from its packages that owns a changed
#     source file, the owner being the longest package dir that is the file's directory or one of its parents ("."
#     owns everything; pkgs/a doesn't own pkgs/ab/w.sh), else (packages exit 3 too) "."; "." only when the module
#     gives neither list, so with packages and no owned file there are no targets;
#   - with --all, every package from packages is a target (a VERIFY_GRAPHS entry doesn't change that), and "." when
#     packages exits 3;
#   - R13: a changed source file is covered when it is under a target dir of a module that applied (detect 0), or
#     when EXTRA_FAST_CMD is set. Uncovered files give one warning line containing "checked by any stack module" and
#     the total, and the first 10 of them in kit_changed_source's order (sorted) appear in the output, the rest don't;
#     each counts in UNTESTED_FILES and is recorded as "file <path>" in .agent/verify/untested.txt;
#   - R14: VERIFY_STACKS lists modules but none applies (every detect exits 1) and source changed: the warning
#     "no stack module checks this repo: nothing was typechecked, linted or tested", every changed source file counted
#     once (never twice with R13), PASS, the stamp written. One module applying is enough to rule R14 out;
#   - [PROPERTY] R15: over 50 seeded cases (packages with and without tests, changed files in and out of them, some
#     not source, each target shape above, EXTRA_FAST_CMD sometimes set) the summary line carries "untested:" if and
#     only if R12, R13 or R14 found something, and "<k> packages, <m> files" (a zero part left out) equals what they
#     found; untested.txt holds exactly those items and gp's AV_TARGETS exactly the expected targets;
#   - git failing on "status" (a PATH stub): FAIL — at "changed files", no graph call, no plan, no stamp;
#   - lib/verify/graph.sh calls S1's kit_changed_source and runs no git status or git diff of its own;
#   - the workspace mock as committed: one line VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh, read
#     back expanded, and health exits 0 with no FAIL and nothing about VERIFY_GRAPHS but PASS lines.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME
TAB=$'\t'
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
R13_RE='checked by any stack module'
R14_MSG='no stack module checks this repo: nothing was typechecked, linted or tested'
EXTRA='echo "extra: 1 passed"'

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- The test modules ----------------------------------------------------------------------------------------------
GP_SRC="$WORK/gp.sh"
cat > "$GP_SRC" <<'EOF'
#!/usr/bin/env bash
d="${AV_ROOT:-.}/.gp"
case ${1:-} in
  detect) [[ -f "$d/detect" ]] || exit 1; cat "$d/detect" ;;
  packages|affected)
    printf 'called\n' >> "$d/called-$1"
    [[ -f "$d/$1" ]] || exit 3
    cat "$d/$1" ;;
  plan)
    if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then cp "$AV_TARGETS" "$d/seen-targets"; else : > "$d/seen-targets"; fi
    while IFS=$'\t' read -r dir _; do
      [[ -n "$dir" ]] || continue
      if [[ -f "$d/notests" ]] && grep -qxF -- "$dir" "$d/notests"; then printf 'untested\t%s\tno test script\n' "$dir"
      else printf 'step\ttest\tgp unit %s\t.\techo "gp %s: 1 passed"\n' "$dir" "$dir"; fi
    done < "$d/seen-targets" ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$GP_SRC"
GR_SRC="$WORK/gr.sh"
cat > "$GR_SRC" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")" && pwd)
{
  printf 'args\t%s\n' "$*"
  printf 'cwd\t%s\n' "$(pwd -P)"
  if [[ -n "${AV_CHANGED:-}" && -f "$AV_CHANGED" ]]; then sed 's/^/changed\t/' "$AV_CHANGED"; else printf 'no-changed\n'; fi
} >> "$here/graph-calls.log"
if [[ -f "$here/graph-exit" ]]; then read -r c < "$here/graph-exit"; exit "$c"; fi
[[ -f "$here/graph-out" ]] && cat "$here/graph-out"
exit 0
EOF
chmod +x "$GR_SRC"

# ---- Kits, repos, runs ---------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> [<adapter line>...]: the web mock's kit without its verify lists, the demo module, gp and gr,
  # then the lines; prints its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  if [[ -f "$DEMO_SRC" ]]; then cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2; fi
  cp -p "$GP_SRC" "$d/gp.sh" || return 2
  cp -p "$GR_SRC" "$d/gr.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
kdir() { KD=${1%/adapter.conf}; }   # kdir <adapter.conf>: KD is the kit directory (where gr.sh keeps its files)
mkrepo() {  # mkrepo <name>: a kit-enabled repo with nothing changed; .demo/ and .gp/ (the cases' inputs) are ignored
  local d="$WORK/$1"
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  printf '/.demo/\n/.gp/\n' > "$d/.gitignore"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf '%s\n' "$d"
}
fresh() {  # fresh <repo>: nothing changed, no module answers, no driver state
  git -C "$1" checkout -q -- . || return 2
  git -C "$1" clean -fdq || return 2
  rm -rf "$1/.demo" "$1/.gp" "$1/.agent" || return 2
  mkdir -p "$1/.demo" "$1/.gp"
}
chg() {  # chg <repo> <path>...: each path a new, untracked file (changed source unless FINGERPRINT_EXCLUDE says not)
  local r=$1 f; shift
  for f in "$@"; do
    [[ "$f" != */* ]] || mkdir -p "$r/${f%/*}"
    printf 'echo %s\n' "$f" > "$r/$f"
  done
}
lines() { if [[ -n "$2" ]]; then printf '%s\n' "$2" > "$1"; else : > "$1"; fi; }   # lines <file> <text>: newline-ended
gput() { lines "$1/.gp/$2" "$3"; }      # gput <repo> <file> <content>
dput() { lines "$1/.demo/$2" "$3"; }    # dput <repo> <file> <content>
rows() { local d; for d in "$@"; do printf '%s\t%s\n' "$d" "synthetic $d"; done; }   # rows <dir>...: <dir>\t<reason>

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
AVENV=()
av() {  # av <repo> <adapter> <args...>: the driver in <repo> (AVENV added to its environment); output in $out, exit in
  # $rc, the summary line in $SUM
  local d=$1 k=$2 raw; shift 2
  raw=$(cd "$d" && env ${AVENV[@]+"${AVENV[@]}"} KIT_ADAPTER="$k" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  DOUT=$out; SUM=$(grep -E '^VERIFY [a-z]+: ' <<<"$DOUT" | tail -n1)
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
want_untested() {  # want_untested <label> <packages> <files>: a PASS whose summary has exactly that untested clause
  local u="" got=""
  (( $2 > 0 )) && u="$2 packages"
  (( $3 > 0 )) && u="${u:+$u, }$3 files"
  if [[ "$SUM" =~ untested:\ ([^\)]*)\) ]]; then got=${BASH_REMATCH[1]}; fi
  if [[ "$rc" == 0 && "$SUM" == "VERIFY fast: PASS"* && "$SUM" != *untested:* && -z "$u" ]]; then ok; return 0; fi
  if [[ "$rc" == 0 && "$SUM" == "VERIFY fast: PASS"* && -n "$u" && "$got" == "$u" ]]; then ok; return 0; fi
  out="exit $rc; summary: $SUM"$'\n'"wanted: PASS, untested: '${u:-<no clause>}'"$'\n'"$DOUT"; bad "$1"
}
r13() {  # R13L: the distinct R13 warning lines in $DOUT, without the "! " / "WARN: " marks
  R13L=$(grep -E -- "$R13_RE" <<<"$DOUT" | sed -E 's/^[[:space:]]*(! |WARN: )?//' | sort -u)
  R13N=0; [[ -z "$R13L" ]] || R13N=$(wc -l <<<"$R13L")
}
r14n() { R14N=$(grep -cF -- "$R14_MSG" <<<"$DOUT"); }   # R14N: lines carrying R14's warning (live + summary: 0 or 2)
hasnum() {  # hasnum <text> <n>: <n> appears in <text> as a number of its own
  grep -qE "(^|[^[:alnum:]_])$2([^[:alnum:]_]|$)" <<<"$1"
}
targets() {  # targets <repo>: TG = the dirs gp's plan was given, sorted, space-separated ("" if never asked)
  TG=""
  if [[ -f "$1/.gp/seen-targets" ]]; then TG=$(cut -f1 "$1/.gp/seen-targets" | sed '/^$/d' | sort -u | paste -sd' ' -); fi
}
items() {  # items <repo>: IT = untested.txt's items, sorted, one a line
  IT=""
  if [[ -f "$1/.agent/verify/untested.txt" ]]; then IT=$(tail -n +2 "$1/.agent/verify/untested.txt" | sort); fi
}
sorted() { printf '%s\n' "$@" | sed '/^$/d' | sort -u | paste -sd' ' -; }   # sorted <word>...: one sorted line
in_out() { if grep -qF -- "$2" <<<"$DOUT"; then ok; else out=$DOUT; bad "$1 (wanted '$2' in the output)"; fi; }
not_out() { if grep -qF -- "$2" <<<"$DOUT"; then out=$DOUT; bad "$1 (must not show '$2')"; else ok; fi; }
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$DOUT"; bad "$1"; else ok; fi; }
yes_file() { if [[ -e "$2" ]]; then ok; else out="(no $2)"$'\n'"$DOUT"; bad "$1"; fi; }

GPK=$(mkkit gp 'VERIFY_STACKS=@KIT@/kit/gp.sh') || exit 2

# =================================================================================================================
# lib/verify/graph.sh: present, and kit_changed_source is S1's, not reimplemented
G="$CORE/lib/verify/graph.sh"
if [[ -f "$G" ]]; then
  ok
  gcode=$(grep -vE '^[[:space:]]*#' "$G")
  if grep -qE '(^|[^[:alnum:]_])kit_changed_source([^[:alnum:]_]|$)' <<<"$gcode"; then ok
  else out=""; bad "graph.sh calls S1's kit_changed_source for the changed files"; fi
  hits=$(grep -nE '(^|[^[:alnum:]_.-])git([[:space:]].*)?[[:space:]](status|diff)([^[:alnum:]_-]|$)' <<<"$gcode")
  if [[ -z "$hits" ]]; then ok; else out=$hits; bad "graph.sh runs no git status or git diff of its own"; fi
else
  out=""; bad "lib/verify/graph.sh exists (plan.md T6: the graph slot and coverage go there)"
fi

# =================================================================================================================
# The default graph and its precedence, through gp (a module of the test's own, so the targets are visible)
R=$(mkrepo r-prec) || exit 2
PREC_FILES=(pkgs/a/inner/deep/z.sh pkgs/a/x.sh pkgs/ab/w.sh top.sh)
prec() {  # prec: fresh repo with PREC_FILES changed, gp applying, pkgs/a, pkgs/a/inner and pkgs/b as packages
  fresh "$R" || exit 2
  chg "$R" "${PREC_FILES[@]}"
  gput "$R" detect 'gp: synthetic packages'
  gput "$R" packages "$(rows pkgs/a pkgs/a/inner pkgs/b)"
}

# affected exits 3, packages lists three: each changed file's deepest owner is a target, and only those
prec
av "$R" "$GPK" fast
targets "$R"
eq "prefix graph: the deepest owning package of each changed file (pkgs/ab isn't under pkgs/a)" "$TG" "pkgs/a pkgs/a/inner"
yes_file "prefix graph: the module's affected was asked first" "$R/.gp/called-affected"
want_untested "prefix graph: the two unowned files are untested" 0 2
r13
eq "prefix graph: one R13 warning" "$R13N" 1
if hasnum "$R13L" 2; then ok; else out=$R13L; bad "prefix graph: R13's warning gives the total, 2"; fi
in_out "prefix graph: R13 names pkgs/ab/w.sh" 'pkgs/ab/w.sh'
in_out "prefix graph: R13 names top.sh" 'top.sh'
not_out "prefix graph: a covered file isn't listed" 'pkgs/a/x.sh'
not_out "prefix graph: a covered file isn't listed (deep)" 'pkgs/a/inner/deep/z.sh'
items "$R"
eq "prefix graph: untested.txt holds the two files" "$IT" "file pkgs/ab/w.sh"$'\n'"file top.sh"

# "." among the packages owns what nothing deeper does
prec
gput "$R" packages "$(rows . pkgs/a pkgs/a/inner pkgs/b)"
av "$R" "$GPK" fast
targets "$R"
eq "prefix graph with '.': the root package owns the rest" "$TG" ". pkgs/a pkgs/a/inner"
want_untested "prefix graph with '.': nothing untested" 0 0
r13; eq "prefix graph with '.': no R13 warning" "$R13N" 0

# packages lists none that owns a changed file: no targets (not "."), so every changed file is untested
prec
gput "$R" packages "$(rows libs/c)"
av "$R" "$GPK" fast
targets "$R"
eq "prefix graph, no owner: no targets ('.' is only for a module with neither list)" "$TG" ""
want_untested "prefix graph, no owner: all four files untested" 0 4

# affected (exit 0) wins over packages
prec
gput "$R" affected "$(rows pkgs/b)"
av "$R" "$GPK" fast
targets "$R"
eq "module affected: its list is the targets" "$TG" "pkgs/b"
want_untested "module affected: the four files outside pkgs/b are untested" 0 4

# neither affected nor packages: "."
prec
rm -f "$R/.gp/packages"
av "$R" "$GPK" fast
targets "$R"
eq "neither list: the target is '.'" "$TG" "."
want_untested "neither list: '.' covers everything" 0 0
r13; eq "neither list: no R13 warning" "$R13N" 0

# a VERIFY_GRAPHS entry for the module replaces its graph
GRK=$(mkkit gp-graph 'VERIFY_STACKS=@KIT@/kit/gp.sh' 'VERIFY_GRAPHS=@KIT@/kit/gp.sh|@KIT@/kit/gr.sh') || exit 2
kdir "$GRK"; GRD=$KD
rows pkgs/a/inner > "$GRD/graph-out"
prec
gput "$R" affected "$(rows pkgs/b)"
av "$R" "$GRK" fast
targets "$R"
eq "VERIFY_GRAPHS: the graph's list is the targets, not the module's affected" "$TG" "pkgs/a/inner"
no_file "VERIFY_GRAPHS: the module's own affected isn't asked" "$R/.gp/called-affected"
want_untested "VERIFY_GRAPHS: the three files outside pkgs/a/inner are untested" 0 3
gcalls=$(cat "$GRD/graph-calls.log" 2>/dev/null)
eq "VERIFY_GRAPHS: the graph is called once, as '<command> affected'" "$(grep -c '^args' <<<"$gcalls")" 1
eq "VERIFY_GRAPHS: its argument is the verb affected" "$(grep '^args' <<<"$gcalls" | cut -f2)" "affected"
eq "VERIFY_GRAPHS: it runs in the repo root" "$(grep '^cwd' <<<"$gcalls" | cut -f2)" "$(cd "$R" && pwd -P)"
eq "VERIFY_GRAPHS: AV_CHANGED holds the changed source" "$(grep '^changed' <<<"$gcalls" | cut -f2 | sort | paste -sd' ' -)" \
  "$(sorted "${PREC_FILES[@]}")"

# an entry for a module VERIFY_STACKS doesn't list isn't used
OTK=$(mkkit gp-other 'VERIFY_STACKS=@KIT@/kit/gp.sh' 'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/gr.sh') || exit 2
kdir "$OTK"; rows pkgs/a > "$KD/graph-out"
prec
gput "$R" affected "$(rows pkgs/b)"
av "$R" "$OTK" fast
targets "$R"
eq "VERIFY_GRAPHS for another module: gp's own affected is used" "$TG" "pkgs/b"
no_file "VERIFY_GRAPHS for another module: that graph isn't called" "$KD/graph-calls.log"

# a graph exiting with a status the contract doesn't allow fails the run before any plan
printf '7\n' > "$GRD/graph-exit"; rm -f "$GRD/graph-calls.log"
prec
av "$R" "$GRK" fast
code "VERIFY_GRAPHS exits 7: the run fails" 1
has "VERIFY_GRAPHS exits 7: a FAIL line" 'VERIFY fast: FAIL — at "'
yes_file "VERIFY_GRAPHS exits 7: the graph was called" "$GRD/graph-calls.log"
no_file "VERIFY_GRAPHS exits 7: no plan was asked for" "$R/.gp/seen-targets"
no_file "VERIFY_GRAPHS exits 7: no stamp" "$R/.agent/verify-stamp"
rm -f "$GRD/graph-exit"

# --all: every package, whatever affected or a VERIFY_GRAPHS entry say; "." when packages exits 3
for k in "$GPK" "$GRK"; do
  lab=module; [[ "$k" == "$GRK" ]] && lab="with VERIFY_GRAPHS"
  prec
  gput "$R" affected "$(rows pkgs/b)"
  av "$R" "$k" fast --all
  targets "$R"
  eq "--all ($lab): every package is a target" "$TG" "pkgs/a pkgs/a/inner pkgs/b"
  want_untested "--all ($lab): files outside every package are untested" 0 2
  prec
  rm -f "$R/.gp/packages"
  gput "$R" affected "$(rows pkgs/b)"
  av "$R" "$k" fast --all
  targets "$R"
  eq "--all ($lab), packages exits 3: the target is '.'" "$TG" "."
  want_untested "--all ($lab), packages exits 3: nothing untested" 0 0
done

# =================================================================================================================
# VERIFY_GRAPHS with the demo module (its coverage shows which graph was used)
DR=$(mkrepo r-demo) || exit 2
demo_case() {  # demo_case <adapter>: demo applies, its affected says pkgs/a; pkgs/a/x.sh and pkgs/g/y.sh changed
  fresh "$DR" || exit 2
  chg "$DR" pkgs/a/x.sh pkgs/g/y.sh
  dput "$DR" detect 'demo: two synthetic packages'
  dput "$DR" affected "$(rows pkgs/a)"
  dput "$DR" plan-fast "step${TAB}test${TAB}demo unit${TAB}.${TAB}echo \"demo: 2 passed\""
  av "$DR" "$1" fast
}
DK=$(mkkit demo 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
demo_case "$DK"
want_untested "demo, its own graph: pkgs/g/y.sh is untested" 0 1
r13; eq "demo, its own graph: one R13 warning" "$R13N" 1
in_out "demo, its own graph: R13 names pkgs/g/y.sh" 'pkgs/g/y.sh'
not_out "demo, its own graph: pkgs/a/x.sh is covered" 'pkgs/a/x.sh'
DGK=$(mkkit demo-graph 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/gr.sh') || exit 2
kdir "$DGK"; rows pkgs/g > "$KD/graph-out"
demo_case "$DGK"
want_untested "demo, VERIFY_GRAPHS replaces its graph: pkgs/a/x.sh is untested" 0 1
in_out "demo, VERIFY_GRAPHS: R13 names pkgs/a/x.sh" 'pkgs/a/x.sh'
not_out "demo, VERIFY_GRAPHS: pkgs/g/y.sh is covered" 'pkgs/g/y.sh'
DSK=$(mkkit demo-self 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh') || exit 2
demo_case "$DSK"
want_untested "demo as its own VERIFY_GRAPHS (the workspace mock's form): its affected answers" 0 1
in_out "demo as its own VERIFY_GRAPHS: R13 names pkgs/g/y.sh" 'pkgs/g/y.sh'

# =================================================================================================================
# R13: the first 10 files and the total; EXTRA_FAST_CMD set means no R13 warning
LOOSE=(src/loose/fa.sh src/loose/fb.sh src/loose/fc.sh src/loose/fd.sh src/loose/fe.sh src/loose/ff.sh \
  src/loose/fg.sh src/loose/fh.sh src/loose/fi.sh src/loose/fj.sh src/loose/fk.sh src/loose/fl.sh)
L=$(mkrepo r-r13) || exit 2
r13_case() {  # r13_case <n>: pkgs/a/x.sh and the first <n> LOOSE files changed, gp's affected says pkgs/a
  fresh "$L" || exit 2
  chg "$L" pkgs/a/x.sh "${LOOSE[@]:0:$1}"
  gput "$L" detect 'gp'
  gput "$L" affected "$(rows pkgs/a)"
}
r13_case 12
av "$L" "$GPK" fast
want_untested "R13, 12 files: counted as untested files" 0 12
r13
eq "R13, 12 files: one warning line" "$R13N" 1
if hasnum "$R13L" 12; then ok; else out=$R13L; bad "R13, 12 files: the warning gives the total, 12"; fi
for f in "${LOOSE[@]:0:10}"; do in_out "R13, 12 files: the first 10 are listed ($f)" "$f"; done
for f in "${LOOSE[@]:10}"; do not_out "R13, 12 files: only the first 10 are listed (not $f)" "$f"; done
not_out "R13, 12 files: the covered file isn't listed" 'pkgs/a/x.sh'
items "$L"
eq "R13, 12 files: untested.txt records all 12, and only them" "$IT" "$(printf 'file %s\n' "${LOOSE[@]}")"
r14n; eq "R13: gp applied, so no R14 warning" "$R14N" 0

r13_case 3
av "$L" "$GPK" fast
want_untested "R13, 3 files: counted" 0 3
r13
eq "R13, 3 files: one warning line" "$R13N" 1
if hasnum "$R13L" 3; then ok; else out=$R13L; bad "R13, 3 files: the warning gives the total, 3"; fi
for f in "${LOOSE[@]:0:3}"; do in_out "R13, 3 files: listed ($f)" "$f"; done

r13_case 12
AVENV=("EXTRA_FAST_CMD=$EXTRA")
av "$L" "$GPK" fast
AVENV=()
in_out "EXTRA_FAST_CMD set: it ran" 'extra: '
r13; eq "EXTRA_FAST_CMD set: no R13 warning" "$R13N" 0
want_untested "EXTRA_FAST_CMD set: no untested files" 0 0
items "$L"
eq "EXTRA_FAST_CMD set: untested.txt holds no item" "$IT" ""
not_out "EXTRA_FAST_CMD set: no loose file is listed" 'src/loose/fa.sh'

# =================================================================================================================
# R14: VERIFY_STACKS lists a module, but its detect exits 1
N=$(mkrepo r-r14) || exit 2
fresh "$N" || exit 2
chg "$N" src/one.sh src/two.sh lib/three.sh docs/guide.md
av "$N" "$DK" fast
code "R14, demo doesn't apply: exit 0" 0
want_untested "R14, demo doesn't apply: every changed source file counted once (docs/ isn't source)" 0 3
r14n
if (( R14N > 0 )); then ok; else bad "R14, demo doesn't apply: the warning '$R14_MSG'"; fi
items "$N"
eq "R14: untested.txt records the three source files" "$IT" "$(printf 'file %s\n' lib/three.sh src/one.sh src/two.sh)"
yes_file "R14: the stamp is written (a PASS)" "$N/.agent/verify-stamp"

# two modules listed, one applies ("." targets): no R14, nothing untested
BK=$(mkkit both 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=@KIT@/kit/gp.sh') || exit 2
fresh "$N" || exit 2
chg "$N" src/one.sh src/two.sh
gput "$N" detect 'gp'
av "$N" "$BK" fast
r14n; eq "R14, one of two modules applies: no R14 warning" "$R14N" 0
want_untested "R14, one of two modules applies: nothing untested" 0 0

# a module listed that doesn't apply, and no source changed: nothing to report
fresh "$N" || exit 2
chg "$N" docs/only.md
av "$N" "$DK" fast
r14n; eq "R14, no source changed: no warning" "$R14N" 0
want_untested "R14, no source changed: nothing untested" 0 0

# =================================================================================================================
# git failing on status: the graph path fails at "changed files" and never counts it as "nothing changed"
REAL_GIT=$(command -v git) || exit 2
GSTUB="$WORK/gstub"; mkdir -p "$GSTUB"
printf '#!/usr/bin/env bash\nfor a in "$@"; do\n  if [[ "$a" == status ]]; then echo "stub-git: status failed (test)" >&2; exit 1; fi\ndone\nexec "%s" "$@"\n' \
  "$REAL_GIT" > "$GSTUB/git"
chmod +x "$GSTUB/git"
for k in "$GPK" "$GRK"; do
  lab="prefix graph"; [[ "$k" == "$GRK" ]] && lab="VERIFY_GRAPHS"
  rm -f "$GRD/graph-calls.log"
  prec
  AVENV=("PATH=$GSTUB:$PATH")
  av "$R" "$k" fast
  AVENV=()
  code "$lab, git status fails: exit 1" 1
  has "$lab, git status fails: FAIL at changed files" 'FAIL — at "changed files"'
  hasnt "$lab, git status fails: not a PASS" 'VERIFY fast: PASS'
  no_file "$lab, git status fails: no plan was asked for" "$R/.gp/seen-targets"
  no_file "$lab, git status fails: the graph isn't called" "$GRD/graph-calls.log"
  no_file "$lab, git status fails: no stamp" "$R/.agent/verify-stamp"
done

# =================================================================================================================
# [PROPERTY] R15: 50 seeded cases through the driver. untested: appears iff R12, R13 or R14 found something, and its
# counts equal what they found
PK_POOL=(pkgs/a pkgs/a/inner pkgs/b pkgs/ab libs/c)
F_POOL=(pkgs/a/x.sh pkgs/a/inner/y.sh pkgs/a/inner/deep/z.sh pkgs/ab/w.sh pkgs/b/v.sh libs/c/u.sh libs/cx/s.sh top.sh \
  tools/t.sh docs/note.md notes.md)
is_src() { [[ "$1" != docs/* && "$1" != *.md ]]; }            # the default FINGERPRINT_EXCLUDE, which the mock keeps
under() { [[ "$1" == . || "$2" == "$1/"* ]]; }                # under <dir> <file>
owner() {  # owner <file> <dir>...: OW = the deepest dir that holds the file, or empty
  local f=$1 p lp lo; shift; OW=""
  for p in "$@"; do
    under "$p" "$f" || continue
    lp=${#p}; [[ "$p" == . ]] && lp=0
    lo=-1; [[ -n "$OW" ]] && { lo=${#OW}; [[ "$OW" == . ]] && lo=0; }
    (( lp > lo )) && OW=$p
  done
}
inset() { [[ " $1 " == *" $2 "* ]]; }                         # inset "<w1 w2 ...>" <w>

RANDOM=6206   # fixed seed: the same 50 cases every run
PR=$(mkrepo r-prop) || exit 2
PGK=$(mkkit prop-graph 'VERIFY_STACKS=@KIT@/kit/gp.sh' 'VERIFY_GRAPHS=@KIT@/kit/gp.sh|@KIT@/kit/gr.sh') || exit 2
kdir "$PGK"; PGD=$KD
SHAPES=(none graph affected prefix prefix prefix prefix dot all all-dot)
SEEN=" "
for ((i = 1; i <= 50; i++)); do
  fresh "$PR" || exit 2
  shape=${SHAPES[RANDOM % ${#SHAPES[@]}]}; inset "$SEEN" "$shape" || SEEN+="$shape "
  P=(); for p in "${PK_POOL[@]}"; do (( RANDOM % 2 )) && P+=("$p"); done
  (( RANDOM % 6 == 0 )) && P+=(.)
  (( ${#P[@]} )) || P=(pkgs/a)
  PS=("${P[@]}")   # packages prints them shuffled, so the deepest owner can't be the first or the last listed
  for ((j = ${#PS[@]} - 1; j > 0; j--)); do k=$((RANDOM % (j + 1))); tmp=${PS[j]}; PS[j]=${PS[k]}; PS[k]=$tmp; done
  A=(); for p in "${PK_POOL[@]}" .; do (( RANDOM % 3 == 0 )) && A+=("$p"); done
  F=(); for f in "${F_POOL[@]}"; do (( RANDOM % 3 == 0 )) && F+=("$f"); done
  NT=(); for p in "${PK_POOL[@]}" .; do (( RANDOM % 3 == 0 )) && NT+=("$p"); done
  extra=0; [[ "$shape" != none ]] && (( RANDOM % 5 == 0 )) && extra=1
  SRC=(); for f in ${F[@]+"${F[@]}"}; do is_src "$f" && SRC+=("$f"); done

  # the case's inputs
  (( ${#F[@]} )) && chg "$PR" "${F[@]}"
  [[ "$shape" == none ]] || gput "$PR" detect 'gp: synthetic'
  case $shape in all-dot|dot) ;; *) gput "$PR" packages "$(rows "${PS[@]}")" ;; esac
  case $shape in
    graph) rows ${A[@]+"${A[@]}"} > "$PGD/graph-out"; gput "$PR" affected "$(rows "${P[@]}")"; kit=$PGK ;;
    affected|none|all|all-dot) gput "$PR" affected "$(rows ${A[@]+"${A[@]}"})"; kit=$GPK ;;
    *) kit=$GPK ;;
  esac
  (( ${#NT[@]} )) && printf '%s\n' "${NT[@]}" > "$PR/.gp/notests"
  args=(fast); case $shape in all|all-dot) args+=(--all) ;; esac

  # what R12, R13 and R14 should find
  TA=()
  case $shape in
    graph|affected) TA=(${A[@]+"${A[@]}"}) ;;
    prefix) for f in ${SRC[@]+"${SRC[@]}"}; do owner "$f" "${P[@]}"; [[ -z "$OW" ]] || TA+=("$OW"); done ;;
    dot|all-dot) TA=(.) ;;
    all) TA=("${P[@]}") ;;
  esac
  T=$(sorted ${TA[@]+"${TA[@]}"})
  read -r -a TA <<<"$T"   # now unique and sorted
  want_items=(); epk=0; efl=0
  if [[ "$shape" == none ]]; then
    for f in ${SRC[@]+"${SRC[@]}"}; do want_items+=("file $f"); efl=$((efl + 1)); done
  else
    for t in ${TA[@]+"${TA[@]}"}; do inset "${NT[*]-}" "$t" && { want_items+=("package $t"); epk=$((epk + 1)); }; done
    if (( ! extra )); then
      for f in ${SRC[@]+"${SRC[@]}"}; do
        cov=0; for t in ${TA[@]+"${TA[@]}"}; do under "$t" "$f" && cov=1; done
        (( cov )) || { want_items+=("file $f"); efl=$((efl + 1)); }
      done
    fi
  fi
  want_it=""; (( ${#want_items[@]} )) && want_it=$(printf '%s\n' "${want_items[@]}" | sort)
  desc="case $i: shape=$shape packages=(${P[*]}) affected/graph=(${A[*]-}) notests=(${NT[*]-}) changed=(${F[*]-}) extra=$extra"

  (( extra )) && AVENV=("EXTRA_FAST_CMD=$EXTRA")
  av "$PR" "$kit" "${args[@]}"
  AVENV=()
  DOUT="$desc"$'\n'"$DOUT"
  want_untested "R15 $desc: the untested clause" "$epk" "$efl"
  items "$PR"
  if [[ "$IT" == "$want_it" ]]; then ok
  else out="$desc"$'\n'"got items:"$'\n'"$IT"$'\n'"wanted:"$'\n'"$want_it"; bad "R15 case $i: untested.txt holds what was found"; fi
  if [[ "$shape" != none ]]; then
    targets "$PR"
    if [[ "$TG" == "$T" ]]; then ok; else out="$desc"$'\n'"got targets: '$TG', wanted: '$T'"; bad "R15 case $i: the targets"; fi
  fi
  r13; r14n
  if [[ "$shape" == none ]]; then
    if (( (R14N > 0) == (${#SRC[@]} > 0) )); then ok; else out=$DOUT; bad "R15 case $i: R14's warning iff source changed ($R14N lines)"; fi
  else
    if (( (R13N > 0) == (efl > 0) )); then ok; else out=$DOUT; bad "R15 case $i: R13's warning iff a file is uncovered ($R13N lines)"; fi
    eq "R15 case $i: no R14 warning when gp applies" "$R14N" 0
  fi
done
for s in "${SHAPES[@]}"; do
  if inset "$SEEN" "$s"; then ok; else out="shapes seen:$SEEN"; bad "R15: the seed exercises the $s shape"; fi
done

# =================================================================================================================
# The workspace mock as committed: its VERIFY_GRAPHS line, read back expanded, and health with no FAIL
WSA="$CORE/tests/mocks/workspace/kit/adapter.conf"
WSK="$CORE/tests/mocks/workspace/kit"
c=$(grep -cxF 'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh' "$WSA")
eq "the workspace mock has exactly one line VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/stack-demo.sh" "$c" 1
mkdir -p "$WORK/out"
cd "$WORK/out" || exit 2
KIT_ADAPTER=$WSA run "$CORE/bin/kit-info" get VERIFY_GRAPHS
eq "the workspace mock's VERIFY_GRAPHS reads back with @KIT@ filled in" "$out" "$WSK/stack-demo.sh|$WSK/stack-demo.sh"
KIT_ADAPTER=$WSA run "$CORE/bin/kit-info" health
code "workspace mock as committed: health exits 0" 0
hasnt "workspace mock as committed: no FAIL line" '^FAIL'
hasnt "workspace mock as committed: nothing but PASS says VERIFY_GRAPHS" '^(WARN|FAIL).*VERIFY_GRAPHS'
has "workspace mock as committed: health still PASSes its VERIFY_STACKS entry" '^PASS.*VERIFY_STACKS entry .*stack-demo\.sh'

finish
