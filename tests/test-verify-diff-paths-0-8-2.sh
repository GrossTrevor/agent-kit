#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies and markdown backticks are literal text
# The change report and the untracked-file scan read every path exactly (core-0-8-2 T4, K-21, B-135: R18 to R22;
# requirements.md's B-135 table; design.md "K-21"). Every run calls "$CORE/bin/agent-verify" by path in scratch git
# repos under $WORK, on copies of the two mocks' kits without their verify lists.
#   - The table's rows, each LOW on 0.8.1, are RISK: an untracked migrations/ file with a space, or with an accent
#     (untracked or committed), a deleted protected test with an accent, a file renamed out of migrations/ (staged or
#     committed). Also a name with a tab, a newline (printed \n) or a byte that isn't UTF-8, in a UTF-8 locale.
#   - Excluded and vendored paths are recognised whatever their name.
#   - R20: "Test files deleted" lists a deleted protected test by its real name, once; a moved test isn't listed. A repo
#     with no commits still gets a report (git diff HEAD fails there, and R22 is about the changed paths only).
#   - R21: `full`'s semgrep run gets every new untracked file by its real name (a stub logs its arguments), and a finding
#     in one fails the run.
#   - R22: git failing while the changed paths are listed, before or after it printed something, fails `diff` at
#     "changed files" with git's error shown and no report, in a repo and in a workspace.
# Synthetic data only; nothing reaches the network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD ENV_FALLBACK_FROM AV_ATTENTION_HOOKS SCAN_EXCLUDES_UNTRACKED \
  KI_TOOL_TIMEOUT FINGERPRINT_EXCLUDE
cd "$WORK" || exit 2

# This script compares bytes; only the code under test runs in another locale.
locales=$(locale -a 2>/dev/null || true)
LOC=$(grep -iE -m1 '^(C|en_US)\.utf-?8$' <<<"$locales" || true)
[[ -n "$LOC" ]] || { echo "# no UTF-8 locale here: the UTF-8 cases run in C instead"; LOC=C; }
export LC_ALL=C
ACC=$'\xc3\xa9'      # e acute, UTF-8
LATIN=$'caf\xe9.ts'  # the same letter in Latin-1: not valid UTF-8, and some file systems refuse it
if ! (printf 'x\n' > "$WORK/$LATIN") 2>/dev/null; then
  echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; LATIN=""
fi

for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

mkkit() {  # mkkit <mock>: the mock's kit without its verify lists; prints its adapter.conf
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/$1/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$1/kit/adapter.conf" > "$d/adapter.conf" || return 2
  printf '%s\n' "$d/adapter.conf"
}
K_WEB=$(mkkit web) || exit 2
K_WS=$(mkkit workspace) || exit 2

UNIQ=0
put() {  # put <repo> <path> [<content>]: one line no other file has, so git sees no rename unless a case makes one
  local f="$1/$2"
  [[ "$2" != */* ]] || mkdir -p -- "${f%/*}" || exit 2
  UNIQ=$((UNIQ + 1)); printf '%s\n' "${3:-synthetic line $UNIQ}" > "$f" || exit 2
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}" --allow-empty || exit 2; }
on_feat() { commit_all "$1" base; git -C "$1" checkout -q -b feat || exit 2; }
moved() { mkdir -p -- "$1/${3%/*}" && git -C "$1" mv -- "$2" "$3" || exit 2; }
web() {  # web <name> [<config line>...]: R, a repo the web mock is on in, on main
  R="$WORK/$1"; shift
  new_git "$R"; mkdir -p "$R/.kit"; : > "$R/.kit/mock.conf"
  (( $# == 0 )) || printf '%s\n' "$@" > "$R/.kit/mock.conf"
  printf '/.agent/\n' > "$R/.gitignore"; commit_all "$R" marker
}

plain() { sed $'s/\033\\[[0-9;]*m//g' "$1"; }  # without the colours
GPATH=$PATH
diff_in() {  # diff_in <dir> <adapter>: agent-verify diff; $out, $rc, REP the report, CF its changed files, TD its deleted tests
  local rep="$1/.agent/change-report.md"
  rm -f "$rep"
  (cd "$1" && KIT_ADAPTER="$2" LC_ALL="$LOC" PATH="$GPATH" "$AV" diff </dev/null >"$WORK/av.out" 2>&1); rc=$?
  out=$(plain "$WORK/av.out"); REP=""; [[ ! -f "$rep" ]] || REP=$(<"$rep")
  CF=$(awk '/^#+ /{on = ($0 ~ /^#+ Changed files$/); next} on && NF' <<<"$REP" | sort)
  TD=$(awk '/^#+ /{on = ($0 ~ /^#+ Test files deleted$/); next} on && /^- `/' <<<"$REP" | sort)
  if (( SHOW )); then printf '\n$ (%s) agent-verify diff\n%s\n%s\n' "$1" "$out" "$REP"; fi
}
lines() { (( $# == 0 )) || printf '%s\n' "$@" | sort; }
in_report() { if [[ $'\n'"$REP"$'\n' == *$'\n'"$2"$'\n'* ]]; then ok; else out="wanted the line: $2"$'\n'"in:"$'\n'"$REP"; bad "$1"; fi; }
not_in_report() { if [[ "$REP" == *"$2"* ]]; then out="unwanted: $2"$'\n'"in:"$'\n'"$REP"; bad "$1"; else ok; fi; }
level() {  # level <case> <NONE|LOW|RISK> <files>
  code "$1: exit 0" 0
  has "$1: $2, $3 files" "^CHANGE REPORT: $2 +\\($3 files, "
}
MIG='- **database migrations**: '

# ==== The spec's table: each is RISK, with the real paths =================================================================
web t-space; on_feat "$R"; put "$R" 'migrations/one two.ts'
diff_in "$R" "$K_WEB"; level "untracked, a space" RISK 1
in_report "untracked, a space: the risk line names the file" "$MIG\`migrations/one two.ts\`"
eq "untracked, a space: the changed files" "$CF" '- migrations/one two.ts'

web t-accent; on_feat "$R"; put "$R" "migrations/$ACC.ts"
diff_in "$R" "$K_WEB"; level "untracked, an accent" RISK 1
in_report "untracked, an accent: the risk line names the file" "$MIG\`migrations/$ACC.ts\`"
commit_all "$R"
diff_in "$R" "$K_WEB"; level "committed, an accent" RISK 1
in_report "committed, an accent: the risk line names the file" "$MIG\`migrations/$ACC.ts\`"
eq "committed, an accent: the changed files" "$CF" "- migrations/$ACC.ts"

web t-deleted; put "$R" "tests/$ACC.test.ts"; put "$R" tests/kept.test.ts; on_feat "$R"; rm "$R/tests/$ACC.test.ts"
diff_in "$R" "$K_WEB"; level "deleted protected test, an accent" RISK 1
eq "R20: a deleted protected test with an accent is listed" "$TD" "- \`tests/$ACC.test.ts\`"
commit_all "$R"
diff_in "$R" "$K_WEB"; level "the same deletion, committed" RISK 1
eq "R20: committed, it is listed, once" "$TD" "- \`tests/$ACC.test.ts\`"

web t-renamed; put "$R" migrations/old.ts; on_feat "$R"; moved "$R" migrations/old.ts lib/old.ts
for how in staged committed; do
  [[ "$how" == staged ]] || commit_all "$R"
  diff_in "$R" "$K_WEB"; level "R19: renamed out of migrations/, $how" RISK 2
  in_report "R19: renamed, $how: the risk line names the old path" "$MIG\`migrations/old.ts\`"
  eq "R19: renamed, $how: both paths are changed files" "$CF" "$(lines '- lib/old.ts' '- migrations/old.ts')"
done

# ==== Other names, the excludes and vendored code ==========================================================================
web names 'VENDORED_PATHS=third_party'; on_feat "$R"
want=('- migrations/new\nline.ts' '- migrations/ta\x09b.ts' '- src/a"b.ts' '- src/back\slash.ts' '- src/a -> b.ts' '- -n' "- third_party/$ACC.js")
put "$R" $'migrations/new\nline.ts'; put "$R" $'migrations/ta\tb.ts'; put "$R" 'src/a"b.ts'; put "$R" 'src/a -> b.ts'
put "$R" 'src/back\slash.ts'; put "$R" -n; put "$R" "third_party/$ACC.js"
if [[ -n "$LATIN" ]]; then put "$R" "migrations/$LATIN"; want+=("- migrations/$LATIN"); fi
put "$R" "node_modules/x/$ACC.js"; put "$R" "pkg/__pycache__/one two.txt"
for how in untracked committed; do
  [[ "$how" == untracked ]] || commit_all "$R"
  diff_in "$R" "$K_WEB"; level "special names, $how" RISK "${#want[@]}"
  eq "R18: special names, $how: the changed files are the real names, a newline printed \\n, no cache path" "$CF" "$(lines "${want[@]}")"
  in_report "R18: $how: a newline in a risk path's name is printed \\n, on one line" "$MIG"'`migrations/new\nline.ts`'
  in_report "R18: $how: a vendored file with an accent is vendored code" "- **vendored code** (belongs upstream): \`third_party/$ACC.js\`"
done
if [[ -n "$LATIN" ]]; then  # alone, so a tool that drops the line leaves an empty list
  web latin; on_feat "$R"; put "$R" "migrations/$LATIN"
  diff_in "$R" "$K_WEB"; level "R18: one new file whose name isn't UTF-8" RISK 1
fi

# ==== R20: deleted and moved tests =========================================================================================
web tests-gone
for n in "tests/a b.test.ts" $'tests/new\nline.test.ts' "tests/$ACC.mockspec" tests/moved.test.ts "tests/moved $ACC.test.ts" "src/$ACC.js"; do put "$R" "$n"; done
on_feat "$R"
rm "$R/tests/a b.test.ts" "$R/tests/new"$'\n'"line.test.ts" "$R/src/$ACC.js"; commit_all "$R"
rm "$R/tests/$ACC.mockspec"; moved "$R" tests/moved.test.ts lib/moved.test.ts; moved "$R" "tests/moved $ACC.test.ts" "lib/moved $ACC.test.ts"
for how in staged committed; do
  [[ "$how" == staged ]] || commit_all "$R"
  diff_in "$R" "$K_WEB"; code "R20: deleted and moved tests ($how): exit 0" 0
  eq "R20: the moves $how: every deleted protected test by its real name, once; no moved test, no other file" "$TD" \
    "$(lines '- `tests/a b.test.ts`' '- `tests/new\nline.test.ts`' "- \`tests/$ACC.mockspec\`")"
  if [[ $'\n'"$CF"$'\n' == *$'\n- tests/moved.test.ts\n'* ]]; then ok; else out=$CF; bad "R19: the moved test's old path is a changed file ($how)"; fi
done

web no-base; put "$R" "tests/$ACC.test.ts"; printf 'BASE_BRANCH=nosuch\n' > "$R/.kit/mock.conf"; commit_all "$R"
rm "$R/tests/$ACC.test.ts"
diff_in "$R" "$K_WEB"; level "R20: no base branch here, a test deleted" RISK 1
eq "R20: it is listed (read against HEAD)" "$TD" "- \`tests/$ACC.test.ts\`"

# A repo with no commits: the deleted-tests read has no HEAD to compare with, and that doesn't fail the report
for n in 'src/a.ts|LOW' 'migrations/one two.ts|RISK'; do
  R="$WORK/unborn-${n#*|}"; mkdir -p "$R/.kit"; git init -q -b main "$R"; printf '/.agent/\n/.gitignore\n/.kit/\n' > "$R/.gitignore"
  : > "$R/.kit/mock.conf"; put "$R" "${n%|*}"
  diff_in "$R" "$K_WEB"; level "R20: no commits yet, ${n%|*}" "${n#*|}" 1
  has "R20: no commits yet, ${n%|*}: the report is written" '^VERIFY diff: report written'
  eq "R20: no commits yet, ${n%|*}: the changed files" "$CF" "- ${n%|*}"
done

# ==== A workspace ===========================================================================================================
ws() {  # ws <name>: W, a workspace with repos src/a and src/b on feat, src/a holding migrations/old.ts
  W="$WORK/$1"; mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
  new_git "$W/src/a"; new_git "$W/src/b"; put "$W/src/a" migrations/old.ts; put "$W/src/b" "lib/checks/$ACC.t"
  on_feat "$W/src/a"; on_feat "$W/src/b"
}
ws ws1; moved "$W/src/a" migrations/old.ts lib/old.ts; commit_all "$W/src/a"
put "$W/src/b" "migrations/one $ACC.ts"; rm "$W/src/b/lib/checks/$ACC.t"
diff_in "$W" "$K_WS"; level "workspace" RISK 4
in_report "workspace: the old path of a committed rename is a risk" "$MIG\`migrations/old.ts\`"
in_report "workspace: an untracked file with a special name is a risk" "$MIG\`migrations/one $ACC.ts\`"
eq "workspace: every changed file, by its real name" "$CF" "$(lines '- lib/old.ts' '- migrations/old.ts' "- migrations/one $ACC.ts" "- lib/checks/$ACC.t")"
eq "workspace: the deleted protected test (the kit's glob)" "$TD" "- \`lib/checks/$ACC.t\`"

# ==== R22: git fails while the changed paths are listed =====================================================================
# The stub fails one git command (GITFAIL: status or diff), in one repo only with GITFAIL_REPO (git's -C, else the
# cwd), before any output, or after git's whole output and part of another record (GITPART=1).
REAL_GIT=$(command -v git) || exit 2
mkdir -p "$WORK/failgit"
cat > "$WORK/failgit/git" <<EOF
#!/usr/bin/env bash
a=("\$@"); i=0; d=\$PWD
while (( i < \${#a[@]} )); do
  case \${a[i]} in -C) d=\${a[i+1]}; i=\$((i + 2)) ;; -c) i=\$((i + 2)) ;; -*) i=\$((i + 1)) ;; *) break ;; esac
done
if [[ -n "\${GITFAIL:-}" && "\${a[i]:-}" == "\$GITFAIL" ]] && [[ -z "\${GITFAIL_REPO:-}" || "\$(cd "\$d" && pwd -P)" == "\$GITFAIL_REPO" ]]; then
  if [[ -n "\${GITPART:-}" ]]; then "$REAL_GIT" "\$@"; printf '?? src/par'; fi
  echo "stub-git: \$GITFAIL failed (synthetic)" >&2; exit 128
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$WORK/failgit/git"
GPATH="$WORK/failgit:$PATH"
web failing; on_feat "$R"; put "$R" migrations/com.ts; commit_all "$R"; put "$R" src/new.ts
ws ws2; put "$W/src/a" src/new.ts; put "$W/src/b" migrations/com.ts; commit_all "$W/src/b"; put "$W/src/b" src/new.ts
for c in "repo|$R|$K_WEB|$R" "workspace, its second repo|$W|$K_WS|$W/src/b"; do
  IFS='|' read -r what dir k bad_repo <<<"$c"
  diff_in "$dir" "$k"; code "R22 $what: the stub alone changes nothing (control)" 0
  has "R22 $what: RISK with a working git (control)" '^CHANGE REPORT: RISK'
  for GITFAIL in status diff; do for GITPART in "" 1; do
    export GITFAIL GITPART GITFAIL_REPO=$bad_repo
    when="at once"; [[ -z "$GITPART" ]] || when="after printing"
    n="R22 $what: git $GITFAIL fails $when"
    diff_in "$dir" "$k"; code "$n: exit 1" 1
    has "$n: at \"changed files\"" 'FAIL — at "changed files"'
    has "$n: git's error is shown" "stub-git: $GITFAIL failed"
    hasnt "$n: no change report line, no summary of one" '^CHANGE REPORT:|report written'
    eq "$n: no report file" "$REP" ""
  done; done
  unset GITFAIL GITPART GITFAIL_REPO
done
GPATH=$PATH

# ==== R21: semgrep gets every new untracked file by its real name ===========================================================
export SG_LOG="$WORK/sg"; mkdir -p "$SG_LOG"
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# The stub semgrep: logs the files named after "--", NUL-separated, and fails when one holds the marker.
for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done
on=0 hit=0
for a in "$@"; do
  if (( on )); then
    printf '%s\0' "$a" >> "$SG_LOG/files"
    if grep -q SYNTH_SG_MARK -- "$a"; then printf 'synthetic finding\n'; hit=1; fi
  elif [[ "$a" == -- ]]; then on=1; fi
done
exit "$hit"
EOF
chmod +x "$WORK/bin/semgrep"
full_in() {  # full_in <repo>: agent-verify full; SCANNED is what semgrep got after "--", sorted, a newline shown as \n
  local f all=(); rm -f "$SG_LOG/files"; : > "$SG_LOG/files"
  (cd "$1" && KIT_ADAPTER="$K_WEB" LC_ALL="$LOC" "$AV" full </dev/null >"$WORK/av.out" 2>&1); rc=$?
  out=$(plain "$WORK/av.out")
  while IFS= read -r -d '' f; do all+=("${f//$'\n'/\\n}"); done < "$SG_LOG/files"
  SCANNED=$(lines ${all[@]+"${all[@]}"})
  if (( SHOW )); then printf '\n$ (%s) agent-verify full: exit %s\n%s\nscanned:\n%s\n' "$1" "$rc" "$out" "$SCANNED"; fi
}
web scan 'SKIP=gitleaks values' 'REQUIRE_TESTS=0'; put "$R" src/tracked.ts; on_feat "$R"
put "$R" src/plain.ts
full_in "$R"; code "R21: full passes with one plain new file (control)" 0
eq "R21: semgrep gets the plain new file (control)" "$SCANNED" src/plain.ts
new=(src/plain.ts "src/$ACC.ts" 'src/a"b.ts' $'src/ta\tb.ts' $'src/new\nline.ts' 'src/back\slash.ts' 'src/one two.ts' "-$ACC.ts")
[[ -z "$LATIN" ]] || new+=("src/$LATIN")
want=(); for n in "${new[@]}"; do [[ "$n" == src/plain.ts ]] || put "$R" "$n"; want+=("${n//$'\n'/\\n}"); done
put "$R" "dist/$ACC.js"; put "$R" "node_modules/$ACC.js"
full_in "$R"; code "R21: full passes with clean new files" 0
eq "R21: semgrep gets every new file by its real name, and no build or cache file" "$SCANNED" "$(lines "${want[@]}")"
put "$R" "src/$ACC.ts" 'SYNTH_SG_MARK'
full_in "$R"; code "R21: a finding in a new file with a quoted name fails full" 1
has "R21: at the semgrep step" '^VERIFY full: FAIL.*semgrep'

finish
