#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold a child-bash body, a stub's body and literal backticks
# No fingerprint is never a match, and kit-info health names a pattern that can't be used (core-0-8-3 T2, K-22, K-23,
# B-141, B-142). A FINGERPRINT_EXCLUDE that matches the empty string or isn't a valid ERE, or a git index that can't be
# read, gives no fingerprint: an empty value. Each caller that compares it with a recorded one is driven through its
# command, on a web repo and on a workspace of two repos (the corrupt index sits in the second only), and each refusal
# has a twin that passes on a usable pattern and a readable index.
#   - R7c: hawthorne preflight, its verify passing: one FAIL line about the fingerprint, "preflight: FAIL", exit 1, and
#     a preflight-ok left from before is removed. The value recorded is the tree's after verify ran: verify may write
#     files, and init on that tree still passes.
#   - R7d: hawthorne init refuses, with its usual message and no run file, when preflight-ok's first line is empty.
#   - R7e: kit-status --check, the stamp empty or a lone newline: never "on this exact tree"; on ship/<slug>, in phase
#     review, the mismatch is reported (repo mode only: a workspace root is on no branch).
#   - R3: kit-info health adds exactly one line to what it prints for the default pattern, a FAIL adapter line naming the
#     key and the reason (so grep's own message is no second line); a usable pattern adds none, not even an empty one.
#     tools/kit-install.sh refuses such a kit and leaves HOME as it was.
#   - R13: ADAPTER.md's row for the key says the pattern must not match the empty string.
# Synthetic data only, under $WORK and tests/lib.sh's throwaway HOME. Needs no git history of this repo. SHOW=1 prints
# each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
export TZ=UTC LC_ALL=C TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"
mkdir -p "$TMPDIR" "$WORK/scratch" "$HOME/.claude"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR \
  KIT_STATUS_NOW HAWTHORNE_NOTIFY KIT_ADAPTER CORE_HOME IF_INSTALLER FINGERPRINT_EXCLUDE VERIFY_STAMP VERIFY_STAMP_TRUSTED \
  PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP SPECS_TRACKED \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL MOCK_TOOL_BROKEN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK
cd "$WORK/scratch" || exit 2
bail() { echo "test-fingerprint-callers-0-8-3: $*" >&2; exit 2; }
NV="--no""-verify"  # health's skip-verify flag, assembled so no command line names it

BADS=('' 'x|' '(')
GOODS=('^docs/' '-e.' 'x+|\.md$')
REASON_EMPTY='matches the empty string'
REASON_BAD="(isn't|is not|not) (a )?valid|invalid"
HEX64='^[0-9a-f]{64}$'
NOINPUT=$(sha256sum < /dev/null | cut -d' ' -f1)  # what 0.8.2 recorded when it had no file list

# ---- Stubs: claude and the tools the mocks need, and a verify that always passes ------------------------------------------
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
printf '%s\n' '#!/usr/bin/env bash' \
  '[[ "${1:-}" == --help ]] && echo "--settings --permission-prompts --permission-mode --disallowedTools"' 'exit 0' > "$WORK/bin/claude"
export VWRITE="" VBREAK=""  # a file the stub writes, and an index it spoils, before it passes
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
[[ -z "$VWRITE" ]] || printf 'written by verify\n' > "$VWRITE"
[[ -z "$VBREAK" ]] || printf 'not an index\n' > "$VBREAK"
if [[ "${0##*/}" == ws-verify ]]; then echo "ws-verify ${1:-quick}: OK (stub)"; else echo "VERIFY ${1:-fast}: PASS (stub)"; fi
EOF
cp "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
chmod +x "$WORK"/bin/*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nNaming.\n## Must park\nSchema.\n' > "$WORK/deleg.md"

# ---- Kits: a copy of each mock, whose pattern changes between cases ------------------------------------------------------------
set_pattern() {  # set_pattern <adapter> <mock> <pattern>: - keeps the default
  grep -v '^FINGERPRINT_EXCLUDE=' "$CORE/tests/mocks/$2/kit/adapter.conf" > "$1" || bail "can't write $1"
  [[ "$2" == web ]] || printf 'VERIFY_STAMP=.agent/verify-stamp\n' >> "$1"
  [[ "$3" == - ]] || printf 'FINGERPRINT_EXCLUDE=%s\n' "$3" >> "$1"
}
for m in web workspace; do
  mkdir -p "$WORK/kits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$m/" || bail "can't copy the $m kit"
done
M="" A="" TOP="" LAST="" SLUG=""
kit() { A="$WORK/kits/$M/kit/adapter.conf"; set_pattern "$A" "$M" "$1"; }

# ---- Trees: an approved spec with a plan, everything clean and on the base ------------------------------------------------------
mk() {  # mk <web|workspace>: sets M, TOP, LAST (the last repo) and SLUG
  local r d
  M=$1 TOP="$WORK/trees/$1" SLUG="fp-$1"
  if [[ "$M" == web ]]; then
    LAST=$TOP d=docs/specs
    new_git "$TOP" trunk; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=trunk\n' > "$TOP/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$TOP/.git/info/exclude"
  else
    LAST="$TOP/src/pkgb" d=specs
    mkdir -p "$TOP/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$TOP/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$TOP/src/$r" trunk; done
  fi
  mkdir -p "$TOP/$d/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$TOP/$d/$SLUG/requirements.md"
  printf '%s\n' '# Plan' '' '## Tasks' '### T1' '- `goal`: small' '- `verify`: `true`' '' '## Task index' \
    '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' '| T1 | S | - | - | small |' > "$TOP/$d/$SLUG/plan.md"
  for r in "$TOP" "$TOP"/src/*; do
    [[ -d "$r/.git" ]] || continue
    printf 'export const one = 1;\n' > "$r/app.js"
    if ! { git -C "$r" add -A && git -C "$r" commit -qm base; }; then bail "commit in $r"; fi
  done
  kit -
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  INDEX="$LAST/.git/index"; cp -p "$INDEX" "$WORK/index.$M" || bail "no index in $LAST"
}
spoil() { printf 'not an index\n' > "$INDEX"; }
mend() { cp -p "$WORK/index.$M" "$INDEX"; }

# ---- Running the commands -----------------------------------------------------------------------------------------------------
ks() { out=$(cd "$TOP" && KIT_ADAPTER="$A" "$CORE/bin/kit-status" "$@" 2>&1) || bail "kit-status $*: $out"; }
at_top() {  # at_top <command> <args...>: one of the core's commands at $TOP; both streams in $out, the exit in $rc
  local c=$1; shift
  out=$(cd "$TOP" && KIT_ADAPTER="$A" "$CORE/bin/$c" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ %s %s  (%s, %s)\n%s\nexit %s\n' "$c" "$*" "$M" "$(grep '^FINGERPRINT' "$A")" "$out" "$rc"; fi
}
fp_now() {  # fp_now: FP is $TOP's fingerprint; it must have one
  FP=$(KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && kit_fingerprint "$2"' _ "$CORE" "$TOP")
  [[ "$FP" =~ $HEX64 ]] || bail "fixture: $TOP has no fingerprint on a good tree: $FP"
}
H() { echo "$TOP/.agent/hawthorne"; }
pf_ok() { rm -rf "$(H)"; mkdir -p "$(H)"; printf '%s\n%s\n' "$1" "$SLUG" > "$(H)/preflight-ok"; }  # pf_ok <first line>
fails() { grep -c '^FAIL ' <<<"$out"; }

pf_passes() {  # pf_passes <case>: preflight passes and records the tree as it is now
  local l=$1 first
  at_top hawthorne preflight "$SLUG"
  code "$l: preflight exits 0" 0; has "$l: preflight passes" '^preflight: PASS$'; eq "$l: no FAIL line" "$(fails)" 0
  fp_now; first=$(head -n 1 "$(H)/preflight-ok" 2>&1); eq "$l: preflight-ok starts with the tree's fingerprint" "$first" "$FP"
}
pf_refused() {  # pf_refused <case>: verify passes, there is no fingerprint
  local l="R7c $1"
  at_top hawthorne preflight "$SLUG"
  has "$l: verify itself passed (precondition)" '^ok .*(PASS|OK) \(stub\)$'
  code "$l: preflight exits 1" 1
  has "$l: a FAIL line is about the fingerprint" '^FAIL .*[Ff][Ii][Nn][Gg][Ee][Rr][Pp][Rr][Ii][Nn][Tt]'
  has "$l: preflight: FAIL" '^preflight: FAIL$'; hasnt "$l: not PASS" '^preflight: PASS'
  eq "$l: that is the only FAIL line" "$(fails)" 1
  if [[ ! -e "$(H)/preflight-ok" ]]; then ok; else out=$(head -n 3 "$(H)/preflight-ok"); bad "$l: the preflight-ok from before is removed"; fi
}
init() { at_top hawthorne init "$SLUG" --budget 1h --heartbeat 0 --delegation-file "$WORK/deleg.md"; RUNS=$(find "$(H)" -name 'run-*' | wc -l); }
init_passes() { init; code "$1: init exits 0" 0; if (( RUNS > 0 )); then ok; else bad "$1: init writes the run file"; fi; }
init_refused() {
  init
  if (( rc != 0 )); then ok; else bad "$1: init refuses (exit 0)"; fi
  has "$1: init says the code hasn't passed preflight" "hasn't passed preflight as it stands now"
  eq "$1: init leaves no run file" "$RUNS" 0
}

stamp() { mkdir -p "$TOP/.agent"; printf '%s' "$1" > "$TOP/.agent/verify-stamp"; }
EXACT='^note .*last passing .*on this exact tree'
STALE='^note .*last passing .*source has changed since'
SHIP_STALE="^MISMATCH +fp-web: .*source changed since the last passing mock-verify"
check_stale() {  # check_stale <case> [ship]: no "on this exact tree", and check ran to its end; on ship, the mismatch too
  at_top kit-status --check
  has "$1: check runs to its summary" '^CHECK: '
  hasnt "$1: not on this exact tree" 'on this exact tree'
  has "$1: the source has changed since" "$STALE"
  [[ -n "${2:-}" ]] || return 0
  has "$1: the mismatch is reported" "$SHIP_STALE"; code "$1: check exits 1" 1
}
check_good() {  # check_good <case>: the twin, with a stamp that matches
  at_top kit-status --check
  has "$1: check runs to its summary" '^CHECK: '; code "$1: check exits 0" 0
  has "$1: on this exact tree" "$EXACT"; hasnt "$1: no mismatch" '^MISMATCH'
}

# ==== R7c, R7d, R7e: the three commands, on both shapes ===============================================================================
for m in web workspace; do
  mk "$m"

  # ---- preflight, then init, on a good tree ----
  for p in - "${GOODS[@]}"; do
    kit "$p"; l="$m, usable pattern '$p'"
    rm -rf "$(H)"; pf_passes "$l"; init_passes "$l, after preflight"
  done
  kit -
  rm -rf "$(H)"; export VWRITE="$LAST/written.js"
  pf_passes "$m, verify writes a source file"
  export VWRITE=""
  [[ -f "$LAST/written.js" ]] || bail "the verify stub wrote nothing"
  init_passes "$m, verify wrote a source file"
  rm -f "$LAST/written.js"

  # ---- R7c: preflight without a fingerprint ----
  fp_now; GOODFP=$FP
  for p in "${BADS[@]}"; do kit "$p"; pf_ok "$GOODFP"; pf_refused "$m, pattern '$p'"; done
  kit -; pf_ok "$GOODFP"; export VBREAK="$INDEX"
  pf_refused "$m, usable pattern, a corrupt index"
  export VBREAK=""; mend

  # ---- R7d: init without a fingerprint ----
  for p in "${BADS[@]}"; do
    kit "$p"; l="R7d $m, pattern '$p'"
    pf_ok ""; init_refused "$l, an empty first line"
    pf_ok "$GOODFP"; init_refused "$l, the fingerprint recorded under a usable pattern"
    pf_ok "$NOINPUT"; init_refused "$l, 0.8.2's hash of no input"
  done
  kit -; pf_ok ""; spoil; init_refused "R7d $m, usable pattern, a corrupt index, an empty first line"; mend
  pf_ok ""; init_refused "R7d $m, a good tree, an empty first line"
  pf_ok "$GOODFP"; init_passes "R7d $m, a good tree and its own fingerprint"
  rm -rf "$(H)"

  # ---- R7e: kit-status --check without a fingerprint ----
  kit -; stamp "$GOODFP"$'\n'; check_good "R7e $m, a good tree and its stamp"
  kit '^docs/'; fp_now; stamp "$FP"$'\n'; check_good "R7e $m, another usable pattern and its stamp"
  kit -; stamp ""; check_stale "R7e $m, a good tree, an empty stamp"
  ship=""
  for where in base ship; do
    if [[ "$where" == ship ]]; then
      [[ "$m" == web ]] || continue
      git -C "$TOP" switch -q -c "ship/$SLUG" || bail "can't switch to ship/$SLUG"
      git -C "$TOP" commit -q --allow-empty -m "feat(T1): small" || bail "commit on ship/$SLUG"
      ks set "$SLUG" task T1 "done"; ks set "$SLUG" phase review; ship=ship
      kit -; stamp "$GOODFP"$'\n'; check_good "R7e $m, ship branch in review, a good tree and its stamp"
    fi
    for p in "${BADS[@]}"; do
      kit "$p"; l="R7e $m, $where branch, pattern '$p'"
      stamp ""; check_stale "$l, an empty stamp" $ship
      stamp $'\n'; check_stale "$l, a stamp holding a newline" $ship
      stamp "$GOODFP"$'\n'; check_stale "$l, the stamp of a usable pattern" $ship
    done
    kit -; stamp ""; spoil; check_stale "R7e $m, $where branch, a corrupt index, an empty stamp" $ship; mend
  done
done

# ==== R3: kit-info health =============================================================================================================
health() {  # health <adapter>: outside any repo, so nothing it prints moves between two runs
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$1" "$CORE/bin/kit-info" health "$NV" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health  (%s)\n%s\nexit %s\n' "$(grep '^FINGERPRINT' "$1")" "$out" "$rc"; fi
}
for m in web workspace; do
  M=$m; mkdir -p "$WORK/hkits/$m"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/hkits/$m/" || bail "can't copy the $m kit"
  # The mock exactly as committed: the workspace one has no VERIFY_STAMP, and hawthorne reads the key without one too.
  C="$CORE/tests/mocks/$m/kit/adapter.conf" A="$WORK/hkits/$m/kit/adapter.conf"
  health "$A"; plain=$out
  code "R3 $m mock: health exits 0" 0; has "R3 $m mock: health ran" '^PASS adapter '
  hasnt "R3 $m mock: no line names the key" 'FINGERPRINT_EXCLUDE'; hasnt "R3 $m mock: no empty line" '^[[:space:]]*$'
  for p in "${GOODS[@]}"; do
    { cat "$C"; printf 'FINGERPRINT_EXCLUDE=%s\n' "$p"; } > "$A"
    health "$A"; code "R3 $m, usable pattern '$p': health exits 0" 0
    eq "R3 $m, usable pattern '$p': health prints what it prints for the default" "$out" "$plain"
  done
  for p in "${BADS[@]}"; do
    { cat "$C"; printf 'FINGERPRINT_EXCLUDE=%s\n' "$p"; } > "$A"
    health "$A"; l="R3 $m, pattern '$p'"; why=$REASON_EMPTY; [[ "$p" != '(' ]] || why=$REASON_BAD
    code "$l: health exits 1" 1
    # The lines that aren't in the default's output, and the default's lines that went missing.
    added=$(diff <(printf '%s\n' "$plain") <(printf '%s\n' "$out") | grep '^[<>]')
    out=$added
    eq "$l: health differs from the default's by one line" "$(grep -c '^[<>]' <<<"$added")" 1
    out=$added; has "$l: a FAIL adapter line names the key and the reason" "^> FAIL adapter .*FINGERPRINT_EXCLUDE.*($why)"
  done
  hasnt "R3 $m, pattern '(': it isn't called a match of the empty string" "$REASON_EMPTY"
done

# ==== R3: the installer ==================================================================================================================
# From here on the fixtures' stubs come first on PATH and every case has a HOME of its own under $WORK.
if if_setup; then ok; else bail "if_setup"; fi
KD="$WORK/ikit"; if_kit "$KD" web || bail "if_kit"
IH=.local/share/mock-web-kit
n=0
for p in "${BADS[@]}" '^docs/'; do
  n=$((n + 1)); if_home "h$n"; l="R3 installer, pattern '$p'"
  [[ "$HOME" == "$WORK"/homes/* ]] || bail "HOME isn't a scratch one: $HOME"
  if_put "$HOME/.claude/settings.json" '{"model": "synthetic"}'
  { cat "$CORE/tests/mocks/web/kit/adapter.conf"; printf 'FINGERPRINT_EXCLUDE=%s\n' "$p"; } > "$KD/kit/adapter.conf"
  before=$(if_snap "$HOME"); if_install "$KD"; after=$(if_snap "$HOME")
  if [[ "$p" == '^docs/' ]]; then
    code "$l: a usable pattern installs" 0
    if [[ -f "$HOME/$IH/kit/adapter.conf" ]]; then ok; else bad "$l: and the kit is in place"; fi
    continue
  fi
  why=$REASON_EMPTY; [[ "$p" != '(' ]] || why=$REASON_BAD
  code "$l: it refuses" 1
  has "$l: the refusal names the key and the reason" "FAIL adapter .*FINGERPRINT_EXCLUDE.*($why)"
  if [[ "$after" == "$before" ]]; then ok; else out=$(diff <(echo "$before") <(echo "$after") | head -n 8); bad "$l: HOME is unchanged"; fi
done

# ==== R13: the key's row in ADAPTER.md ====================================================================================================
row=$(grep -E '^\| `FINGERPRINT_EXCLUDE` \|' "$CORE/ADAPTER.md")
eq "R13: ADAPTER.md has one row for the key" "$(grep -c . <<<"$row")" 1
cells=${row//\\|/$'\x01'}
out=$(awk -F'|' '{ gsub(/^ +| +$/, "", $3); print $3 }' <<<"$cells"); out=${out//$'\x01'/|}
eq "R13: the row's default is still the key's" "$out" "\`$(KIT_ADAPTER="$WORK/none/adapter.conf" "$CORE/bin/kit-info" get FINGERPRINT_EXCLUDE)\`"
out=$(awk -F'|' '{ print $4 }' <<<"$cells")
has "R13: the row says the pattern must not match the empty string" "must(n't| not| never) match (the|an) empty string"

finish
