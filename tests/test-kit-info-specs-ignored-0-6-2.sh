#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backslashes, globs and regexes
# core-0-6-2 T21 (R22, design §6 G-11): kit-info specs-ignored and its step close 0.5.0's pipeline-places known limits.
# Every case runs on a scratch copy of both mocks (web: the repo is the kit root; workspace: SPECS_DIR sits inside the
# member repo src/pkga), under tests/lib.sh's HOME, with the core by path and no git history of this repo.
# - Glob characters: SPECS_DIR holding a [, a \, a * or a ? (one each), and a control without. The exclude line
#   kit-info specs-ignored prints escapes each with \ (the control's is /docs/specs/, as today), so git reads it
#   literally: appended to the repo's exclude file, git ignores the real directory and still sees a sibling the
#   unescaped glob would match. hawthorne init's step appends the same line, with the same effect.
# - A two-link chain (docs/specs -> ../bridge -> private/specs): every link gets its own line (/docs/specs, /bridge) and
#   the end its directory line (/private/specs/). With 0.5.0's two lines only, git still sees bridge: exit 1.
# - A link target holding a newline (docs/specs -> "wobbly<newline>/specs"): exit 1, naming the path, and no line split
#   at the newline. With the split pieces in the exclude file, git still sees the specs: still exit 1.
# - SPECS_DIR as a regular file: exit 1, without offering the directory line /docs/specs/ (which never matches a file),
#   whether the exclude file holds nothing, /docs/specs/ or /docs/specs.
# - Hawthorne's prep check (kc_specs_ignored through hw_specs_unignored, lib/hawthorne/run.sh:164) agrees with kit-info
#   in every state: preflight's SPECS_TRACKED=no line is ok exactly when specs-ignored exits 0.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED SPECS_DIR HANDOFF_TEMPLATE MOCK_CALL_LOG
HW="$CORE/bin/hawthorne" KI="$CORE/bin/kit-info"
NL=$'\n' TAB=$'\t'

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/scratch"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
BASEX=$'.agent/\n.claude/worktrees/'
NOW=1893456000
K="" ROOT="" REPO="" XF="" err=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# mkcase <mock> <name> <SPECS_DIR inside the repo>: a fresh kit and repo for one case. Sets K (the adapter), ROOT (where
# commands run), REPO (the repo holding SPECS_DIR) and XF (its exclude file, holding only BASEX). Returns 1 when the
# case can't run here (the workspace root would sit inside a git repo).
mkcase() {
  local m=$1 name=$2 rel=$3 p
  if [[ "$m" == web ]]; then
    K=$(mkkit "$name" web SPECS_TRACKED=no "SPECS_DIR=$rel")
    ROOT="$WORK/$name/webapp"; REPO=$ROOT
    new_git "$ROOT" trunk; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=trunk\n' > "$ROOT/.kit/mock.conf"
    git -C "$ROOT" add .kit/mock.conf; git -C "$ROOT" commit -qm kit
  else
    K=$(mkkit "$name" workspace SPECS_TRACKED=no "SPECS_DIR=src/pkga/$rel")
    ROOT="$WORK/$name/root"; REPO="$ROOT/src/pkga"
    mkdir -p "$ROOT/.wskit"
    if git -C "$ROOT" rev-parse --show-toplevel >/dev/null 2>&1; then return 1; fi
    printf 'BASE_BRANCH=trunk\n' > "$ROOT/.wskit/kit.conf"
    for p in pkga pkgb; do new_git "$ROOT/src/$p" trunk; printf '%s\n' "$BASEX" > "$ROOT/src/$p/.git/info/exclude"; done
  fi
  XF="$REPO/.git/info/exclude"
  printf '%s\n' "$BASEX" > "$XF"
}
excl() {  # excl [<line>...]: the exclude file holds BASEX and then these lines
  printf '%s\n' "$BASEX" > "$XF"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$XF"
}
si() {  # si: kit-info specs-ignored from ROOT; stdout in $out, stderr in $err, the exit in $rc
  out=$(cd "$ROOT" && KIT_ADAPTER="$K" "$KI" specs-ignored 2>"$WORK/si.err"); rc=$?
  err=$(cat "$WORK/si.err")
  if (( SHOW )); then printf '\n$ kit-info specs-ignored (in %s)\nstdout: %s\nstderr: %s\nexit %s\n' "$ROOT" "$out" "$err" "$rc"; fi
}
hw() {  # hw <args...>: hawthorne from ROOT, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$ROOT" && env KIT_ADAPTER="$K" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$ROOT" "$out" "$rc"; fi
  return 0
}
lines_for() {  # lines_for: the exclude lines specs-ignored's $out gives REPO (the part after the tab), one a line
  local l p want got=""
  want=$(cd "$REPO" && pwd -P)
  while IFS= read -r l; do
    [[ "$l" == *"$TAB"* ]] || continue
    p=${l%%"$TAB"*}
    [[ -d "$p" && "$(cd "$p" && pwd -P)" == "$want" ]] || continue
    got+=${got:+$NL}${l#*"$TAB"}
  done <<<"$out"
  printf '%s\n' "$got"
}
others() {  # others: the untracked paths git shows in REPO, one a line (NULs turned to newlines)
  git -C "$REPO" ls-files -o --exclude-standard -z | tr '\0' '\n'
}
ignored() { git -C "$REPO" check-ignore -q -- "./$1"; }  # ignored <path>: git ignores it (paths are literal here)
# agree <label> <ignored|seen>: kit-info specs-ignored and Hawthorne's prep check (preflight's SPECS_TRACKED=no line,
# from kc_specs_ignored through hw_specs_unignored) both say the specs are ignored, or both say git can see them.
agree() {
  local label=$1 want=$2 lines
  si
  if [[ "$want" == ignored ]]; then code "$label: kit-info specs-ignored exits 0" 0
  else code "$label: kit-info specs-ignored exits 1" 1; fi
  hw preflight t21
  lines=$(grep -F 'SPECS_TRACKED=no' <<<"$out")
  out=$lines
  if [[ "$want" == ignored ]]; then
    has "$label: Hawthorne's prep check agrees: preflight says git ignores the specs" '^ok +SPECS_TRACKED=no: git ignores'
    hasnt "$label: Hawthorne's prep check agrees: no SPECS_TRACKED=no FAIL" '^FAIL'
  else
    has "$label: Hawthorne's prep check agrees: preflight FAILs the specs" '^FAIL .*SPECS_TRACKED=no'
    hasnt "$label: Hawthorne's prep check agrees: no ok line for the specs" '^ok'
  fi
}

# =====================================================================================================================
# 1. Glob characters in SPECS_DIR, and the plain control
# =====================================================================================================================
TAGS=(plain bracket backslash star question)
RELS=('docs/specs' 'docs/sp[e]cs' 'docs/sp\ecs' 'docs/sp*cs' 'docs/sp?cs')
SIBS=('' 'docs/specs' 'docs/specs' 'docs/spaacs' 'docs/spacs')
WANT=('/docs/specs/' '/docs/sp\[e]cs/|/docs/sp\[e\]cs/' '/docs/sp\\ecs/' '/docs/sp\*cs/' '/docs/sp\?cs/')
for m in web workspace; do
  for i in "${!TAGS[@]}"; do
    t=${TAGS[$i]} rel=${RELS[$i]} sib=${SIBS[$i]} L="$m, SPECS_DIR ${RELS[$i]}"
    if ! mkcase "$m" "$m-glob-$t" "$rel"; then echo "# SKIP $L: the workspace root is inside a git repo here"; continue; fi
    mkdir -p "$REPO/$rel"; printf '# synthetic\n' > "$REPO/$rel/x.md"
    if [[ -n "$sib" ]]; then
      mkdir -p "$REPO/$sib"; printf '# synthetic\n' > "$REPO/$sib/x.md"
      # The sibling is the one the unescaped glob hides: 0.5.0's line would ignore it too.
      excl "/$rel/"
      if ignored "$sib"; then ok; else out=$(cat "$XF"); bad "fixture $L: the unescaped line /$rel/ matches the sibling $sib"; fi
      excl
    fi

    # kit-info prints one line for the repo, the escaped one.
    si
    code "$L, not excluded: specs-ignored exits 1" 1
    got=$(lines_for)
    out="stdout: $out${NL}stderr: $err"
    eq "$L: specs-ignored prints one exclude line for the repo" "$(grep -c . <<<"$got")" 1
    hit=0
    IFS='|' read -ra alts <<<"${WANT[$i]}"
    for a in "${alts[@]}"; do [[ "$got" == "$a" ]] && hit=1; done
    if (( hit )); then ok; else out="got: $got${NL}wanted one of: ${WANT[$i]}"; bad "$L: the exclude line escapes the glob characters with \\"; fi
    agree "$L, not excluded" seen

    # The line kit-info printed, appended: the real directory is ignored and the sibling isn't.
    [[ -n "$got" ]] || got=${alts[0]}
    excl "$got"
    if ignored "$rel"; then ok; else out=$(cat "$XF"); bad "$L: with kit-info's line ($got) excluded, git ignores $rel"; fi
    out=$(others)
    if grep -qxF -- "$rel/x.md" <<<"$out"; then bad "$L: with kit-info's line excluded, git no longer shows $rel/x.md"; else ok; fi
    if [[ -n "$sib" ]]; then
      if ignored "$sib"; then out=$(cat "$XF"); bad "$L: with kit-info's line ($got) excluded, git still sees the sibling $sib"; else ok; fi
      out=$(others)
      if grep -qxF -- "$sib/x.md" <<<"$out"; then ok; else bad "$L: with kit-info's line excluded, git still shows $sib/x.md"; fi
    fi
    agree "$L, kit-info's line excluded" ignored

    # hawthorne init's step appends the same line, to the same effect.
    excl
    hw init t21 --budget 1h --delegation-file "$WORK/deleg.md"
    code "$L, not excluded: hawthorne init stops with its step (exit 2)" 2
    blk=$(grep -F '>>' <<<"$out" | grep -F 'info/exclude' | head -n1)
    blk=${blk#"${blk%%[![:space:]]*}"}
    if [[ -n "$blk" ]]; then ok; else bad "$L: hawthorne init's step appends to the exclude file"; continue; fi
    out=$(cd "$WORK/scratch" && bash -c "$blk" 2>&1); rc=$?
    code "$L: hawthorne init's step runs" 0
    eq "$L: hawthorne init's step appends the line kit-info prints" "$(tail -n +3 "$XF")" "$got"
    if ignored "$rel"; then ok; else out=$(cat "$XF"); bad "$L: after hawthorne init's step, git ignores $rel"; fi
    if [[ -n "$sib" ]]; then
      if ignored "$sib"; then out=$(cat "$XF"); bad "$L: after hawthorne init's step, git still sees the sibling $sib"; else ok; fi
    fi
  done
done

# =====================================================================================================================
# 2. A two-link chain: docs/specs -> ../bridge -> private/specs
# =====================================================================================================================
CHAIN=$'/bridge\n/docs/specs\n/private/specs/'
for m in web workspace; do
  L="$m, a two-link chain"
  if ! mkcase "$m" "$m-chain" docs/specs; then echo "# SKIP $L: the workspace root is inside a git repo here"; continue; fi
  mkdir -p "$REPO/docs" "$REPO/private/specs"; printf '# synthetic\n' > "$REPO/private/specs/x.md"
  ln -s ../bridge "$REPO/docs/specs"; ln -s private/specs "$REPO/bridge"
  si
  code "$L, not excluded: specs-ignored exits 1" 1
  got=$(lines_for)
  out="stdout: $out${NL}stderr: $err"
  eq "$L: every link gets its own line, and the end its directory line" "$(sort <<<"$got")" "$CHAIN"
  agree "$L, not excluded" seen
  # 0.5.0's two lines: the middle link stays visible.
  excl /docs/specs /private/specs/
  out=$(others)
  has "fixture $L: with only /docs/specs and /private/specs/ excluded, git still shows bridge" '^bridge$'
  agree "$L, the middle link not excluded" seen
  # Every line excluded: git sees nothing.
  mapfile -t want <<<"$CHAIN"
  excl "${want[@]}"
  out=$(others)
  eq "$L, all three lines excluded: git shows nothing" "$out" ""
  agree "$L, all three lines excluded" ignored
done

# =====================================================================================================================
# 3. A link target holding a newline: docs/specs -> "../wobbly<newline>/specs"
# =====================================================================================================================
for m in web workspace; do
  L="$m, a newline in the link target"
  if ! mkcase "$m" "$m-newline" docs/specs; then echo "# SKIP $L: the workspace root is inside a git repo here"; continue; fi
  mkdir -p "$REPO/docs" "$REPO/wobbly$NL/specs"; printf '# synthetic\n' > "$REPO/wobbly$NL/specs/x.md"
  ln -s "../wobbly$NL/specs" "$REPO/docs/specs"
  si
  code "$L, not excluded: specs-ignored exits 1" 1
  got=$(lines_for)
  all="stdout: $out${NL}stderr: $err"
  out=$all
  has "$L: specs-ignored names the path" 'docs/specs|wobbly'
  out=$got
  hasnt "$L: no exclude line is a piece split at the newline (/wobbly or /specs/)" '^(/wobbly|/specs/)$'
  # The split pieces 0.5.0 printed, all excluded: git still shows the specs, so the check can't pass.
  excl /docs/specs /wobbly /specs/
  out=$(git -C "$REPO" ls-files -o --exclude-standard)
  has "fixture $L: with the split pieces excluded, git still shows the specs" '^"wobbly\\n/specs/x\.md"$'
  agree "$L, the split pieces excluded" seen
done

# =====================================================================================================================
# 4. SPECS_DIR is a regular file
# =====================================================================================================================
for m in web workspace; do
  L="$m, SPECS_DIR a regular file"
  if ! mkcase "$m" "$m-file" docs/specs; then echo "# SKIP $L: the workspace root is inside a git repo here"; continue; fi
  mkdir -p "$REPO/docs"; printf 'synthetic\n' > "$REPO/docs/specs"
  si
  code "$L, not excluded: specs-ignored exits 1" 1
  got=$(lines_for)
  all="stdout: $out${NL}stderr: $err"
  out=$all
  has "$L: specs-ignored names the path" 'docs/specs'
  out=$got
  hasnt "$L: specs-ignored doesn't offer the directory line /docs/specs/, which never matches a file" '^/docs/specs/$'
  agree "$L, not excluded" seen
  # The directory line, excluded: git still shows the file.
  excl /docs/specs/
  out=$(others)
  has "fixture $L: with /docs/specs/ excluded, git still shows docs/specs" '^docs/specs$'
  agree "$L, /docs/specs/ excluded" seen
  # Even with the file itself excluded, a SPECS_DIR that is a file is refused.
  excl /docs/specs
  out=$(others)
  hasnt "fixture $L: with /docs/specs excluded, git no longer shows docs/specs" '^docs/specs$'
  agree "$L, /docs/specs excluded" seen
done

finish
