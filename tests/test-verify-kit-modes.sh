#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and the mode scripts' literal text
# core-verify-kit T4 (R1-R7, R25, R27; D-1 A): kit verify modes. agent-verify <kit mode> runs the kit's script with its
# arguments unchanged, after the repo config is resolved and loaded (or before it, for user,before-config); a user mode
# refuses agents and non-terminals; no kit mode writes a stamp; kit-info health FAILs on every bad item; --help lists
# the kit's modes only on a terminal. On scratch copies of the workspace mock's kit under $WORK (its two committed
# VERIFY_KIT_MODES lines dropped, then the case's lines appended), a scratch workspace $WORK/ws (.wskit/kit.conf holds
# the sentinel KITMODE_SENTINEL, one repo src/one on branch trunk), and one web-mock copy with the key appended for repo
# mode. The driver and kit-info run by path. CLAUDECODE is set or unset explicitly in every case that depends on it.
# The terminal cases run under a pty from script(1), probed with `script -qec 'test -t 0 && test -t 1' /dev/null`;
# without one, each prints "# not run: no pty" and the refusal cases still run (plan.md "Needs attention" 3).
#
# What T4 must provide, as this file pins it:
#   agent-verify <mode> [args...]   when the FIRST argument names a VERIFY_KIT_MODES item (never a core mode's name),
#                                   exec the item's path with every later argument unchanged; exit with its status.
#                                   cwd = ROOT. Exported: ROOT, LOGDIR (exists), CORE_HOME (the core's physical
#                                   directory), KIT_DIR (the directory holding kit/), AV_MODE=<mode>, AV_KIT_MODE=1,
#                                   MODE=<mode>, VERBOSE=0, and the repo config (av_load_config) unless before-config.
#                                   `agent-verify -v <kit mode>` stays "unknown mode", exit 2 (R7).
#   refusals, exit 2, nothing run   a user item when CLAUDECODE is set (even empty), or stdin or stdout isn't a
#                                   terminal: the message holds "from their own shell". before-config without user. A
#                                   bad item (not <mode>|<path>[|<flags>], a name not ^[a-z][a-z0-9-]*$, an empty,
#                                   relative or non-executable path, an unknown flag) and a name listed twice.
#   unapproved repo config          a plain kit mode exits 1 printing kit_config_file's line, as fast does; a
#                                   user,before-config mode runs before the config is resolved and gets none of it.
#   kit_stamp_write <dir>           lib/kit-common.sh: return 1, writing nothing, when AV_KIT_MODE=1.
#   kit_trusted_stamp_write <dir>   the same.
#   kit-info health                 one "^FAIL ... VERIFY_KIT_MODES ... <name>" line for each bad item (the name as a
#                                   word, on the line that names the key), for a core mode's name, a duplicate name and
#                                   before-config without user; health exits 1. A "^PASS ... VERIFY_KIT_MODES ...
#                                   <name>" line for each good item.
#   agent-verify -h|--help          captured: exactly `sed -n 3,20p bin/agent-verify` (R25). With stdout a terminal:
#                                   those 18 lines first, then a line holding "Kit modes", then one line per item
#                                   (baseline, and approve-config with "(user)" after it).
# Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git and readlink print physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset CORE_HOME AV_KIT_MODE AV_MODE MODE VERBOSE ROOT LOGDIR KIT_DIR SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX VERIFY_STAMP MOCK_MODE_MARK MOCK_MODE_EXIT MOCK_MODE_ENV MOCK_CONFIG_TRUST KITMODE_SENTINEL \
  CI FORCE_COLOR NO_COLOR ENV BASH_ENV CDPATH
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
COREP=$(readlink -f "$CORE") || { echo "Bail out! can't resolve the core"; exit 2; }
MARK="$WORK/mark"
SENT=synthetic-sentinel-41
for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null, stdout captured; output in $out, exit in $rc
  local d=$1; shift
  raw=$(cd "$d" && "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
HAVE_PTY=0
if command -v script >/dev/null 2>&1 && script -qec 'test -t 0 && test -t 1' /dev/null </dev/null >/dev/null 2>&1; then HAVE_PTY=1; fi
inpty() {  # inpty <dir> <cmd...>: the command in <dir> with stdin and stdout a pty (script(1)); CRs dropped
  local d=$1 c; shift
  printf -v c '%q ' "$@"
  raw=$(cd "$d" && SHELL=$BASH script -qec "$c" /dev/null 2>&1 </dev/null); rc=$?
  raw=${raw//$'\r'/}
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (pty, %s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
nopty() { echo "# not run: no pty ($1)"; }
mark_absent() { if [[ -e "$MARK" ]]; then bad "$1: the kit's script didn't run (\$MOCK_MODE_MARK absent)"; else ok; fi; }
mark_present() { if [[ -e "$MARK" ]]; then ok; else bad "$1: the kit's script ran (\$MOCK_MODE_MARK present)"; fi; }
line_is() {  # line_is <label> <exact line>: $out has that line
  if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line: $2)"; fi
}
mkkit() {  # mkkit <name> [<adapter line>...]: the workspace mock's kit in $WORK/kits/<name>/kit, its VERIFY_KIT_MODES
  # lines dropped and these appended, plus mode-steps.sh, mode-stamps.sh and a non-executable noexec.sh; prints adapter.conf
  local d="$WORK/kits/$1" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/workspace/kit" "$d/kit" || return 2
  grep -vE '^VERIFY_KIT_MODES=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$d/kit/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
  printf '%s\n' '#!/usr/bin/env bash' 'set -uo pipefail' '. "$CORE_HOME/lib/verify/run.sh"' \
    'step extra "kit mode step" true' 'finish' > "$d/kit/mode-steps.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'set -uo pipefail' \
    '. "$CORE_HOME/lib/adapter.sh"; . "$CORE_HOME/lib/common.sh"; . "$CORE_HOME/lib/kit-common.sh"' \
    'kit_stamp_write "$ROOT"; echo "kit_stamp_write: $?"' \
    'kit_trusted_stamp_write "$ROOT"; echo "kit_trusted_stamp_write: $?"' \
    '"$CORE_HOME/bin/agent-verify" fast; echo "inner fast: $?"' 'exit 0' > "$d/kit/mode-stamps.sh"
  cp "$d/kit/mode-baseline.sh" "$d/kit/noexec.sh" || return 2
  chmod 755 "$d/kit/mode-steps.sh" "$d/kit/mode-stamps.sh" "$d/kit/mode-baseline.sh" "$d/kit/mode-approve-config.sh"
  chmod 644 "$d/kit/noexec.sh"
  printf '%s\n' "$d/kit/adapter.conf"
}
health() {  # health <adapter>: kit-info health outside any repo, so no repo checks
  KIT_ADAPTER="$1" at "$WORK/out" "$KI" health
}
health_fail() {  # health_fail <label> <name>: exit 1 and a FAIL line naming VERIFY_KIT_MODES and <name> as a word
  local f
  code "$1: health exits 1" 1
  f=$(grep -E '^FAIL .*VERIFY_KIT_MODES' <<<"$out")
  if grep -qE -- "(^|[^A-Za-z0-9_-])$2([^A-Za-z0-9_-]|$)" <<<"$f"; then ok
  else bad "$1: a FAIL line names VERIFY_KIT_MODES and '$2'"; fi
}
mkdir -p "$WORK/out" || exit 2

# ---- The workspace and the kits ----------------------------------------------------------------------------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit" "$WS/src" || exit 2
printf 'KITMODE_SENTINEL=%s\n' "$SENT" > "$WS/.wskit/kit.conf"
new_git "$WS/src/one" trunk || exit 2
# A relative path would resolve here, in the root, which agents can write: this one would run if it did.
mkdir -p "$WS/kit" || exit 2
cp "$CORE/tests/mocks/workspace/kit/mode-baseline.sh" "$WS/kit/mode-baseline.sh" || exit 2
chmod 755 "$WS/kit/mode-baseline.sh"
ITEM_BASE='VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-baseline.sh'
ITEM_USER='VERIFY_KIT_MODES=approve-config|@KIT@/kit/mode-approve-config.sh|user'
A_BASE=$(mkkit base "$ITEM_BASE" "$ITEM_USER") || exit 2
KD_BASE="$WORK/kits/base"

# =======================================================================================================================
# R2: the script gets every later argument unchanged, the environment, the cwd at the root, and its exit comes back
export KIT_ADAPTER="$A_BASE"
rm -f "$MARK"
at "$WS/src/one" env CLAUDECODE=1 MOCK_MODE_ENV="KITMODE_SENTINEL PWD" MOCK_MODE_MARK="$MARK" "$AV" baseline -v --all -- 'a b' ''
code "R2: agent-verify baseline exits with the script's status (0)" 0
eq "R2: the script gets exactly the five later arguments, unchanged and in order" "$(grep '^arg: ' <<<"$out")" \
  "arg: -v"$'\n'"arg: --all"$'\n'"arg: --"$'\n'"arg: a b"$'\n'"arg: "
mark_present "R2: a plain kit mode under CLAUDECODE=1"
line_is "R2: ROOT is the workspace root" "env: ROOT=$WS"
line_is "R2: the cwd is the root (run from src/one)" "env: PWD=$WS"
line_is "R2: LOGDIR is the root's .agent/logs" "env: LOGDIR=$WS/.agent/logs"
if [[ -d "$WS/.agent/logs" ]]; then ok; else bad "R2: LOGDIR exists"; fi
line_is "R2: CORE_HOME is the core" "env: CORE_HOME=$COREP"
line_is "R2: KIT_DIR is the directory holding kit/" "env: KIT_DIR=$KD_BASE"
line_is "R2: AV_MODE is the mode" "env: AV_MODE=baseline"
line_is "R2: AV_KIT_MODE=1" "env: AV_KIT_MODE=1"
line_is "R2: MODE is the mode (run.sh reads it)" "env: MODE=baseline"
line_is "R2: VERBOSE=0 (-v is the script's argument, not the driver's)" "env: VERBOSE=0"
line_is "R2: the repo config arrives (KITMODE_SENTINEL from .wskit/kit.conf)" "env: KITMODE_SENTINEL=$SENT"
for e in 1 7; do
  rm -f "$MARK"
  at "$WS" env CLAUDECODE=1 MOCK_MODE_EXIT="$e" MOCK_MODE_MARK="$MARK" "$AV" baseline
  code "R2: agent-verify baseline exits with the script's status ($e)" "$e"
  mark_present "R2: exit $e"
done

A_STEPS=$(mkkit steps 'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-steps.sh') || exit 2
KIT_ADAPTER="$A_STEPS" at "$WS" env CLAUDECODE=1 "$AV" baseline
code "R2: a script that sources run.sh, then step and finish, exits 0" 0
has "R2: and ends with VERIFY baseline: PASS" 'VERIFY baseline: PASS'

# Repo mode: a web-mock copy with the key appended and the mode script copied in.
WK="$WORK/kits/web"; mkdir -p "$WK" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$WK/kit" || exit 2
cp "$CORE/tests/mocks/workspace/kit/mode-baseline.sh" "$WK/kit/mode-baseline.sh" || exit 2
chmod 755 "$WK/kit/mode-baseline.sh"
printf '%s\n' "$ITEM_BASE" >> "$WK/kit/adapter.conf"
R="$WORK/webrepo"
new_git "$R" trunk || exit 2
mkdir -p "$R/.kit" "$R/sub" || exit 2
printf 'KITMODE_SENTINEL=synthetic-web-sentinel-52\n' > "$R/.kit/mock.conf"
: > "$R/sub/.keep"
git -C "$R" add -A || exit 2
git -C "$R" commit -qm config || exit 2
rm -f "$MARK"
KIT_ADAPTER="$WK/kit/adapter.conf" at "$R/sub" env CLAUDECODE=1 MOCK_MODE_ENV="KITMODE_SENTINEL PWD" MOCK_MODE_MARK="$MARK" \
  "$AV" baseline one
code "R2 repo mode: agent-verify baseline exits 0" 0
eq "R2 repo mode: the argument arrives" "$(grep '^arg: ' <<<"$out")" "arg: one"
mark_present "R2 repo mode"
line_is "R2 repo mode: ROOT is the repo" "env: ROOT=$R"
line_is "R2 repo mode: the cwd is the repo root (run from sub/)" "env: PWD=$R"
line_is "R2 repo mode: KIT_DIR is the web copy" "env: KIT_DIR=$WK"
line_is "R2 repo mode: AV_KIT_MODE=1" "env: AV_KIT_MODE=1"
line_is "R2 repo mode: the repo config arrives" "env: KITMODE_SENTINEL=synthetic-web-sentinel-52"

# =======================================================================================================================
# R3: a user mode refuses agents and non-terminals, with exit 2, before running anything
export KIT_ADAPTER="$A_BASE"
refused() {  # refused <label>: exit 2, the message, and the script didn't run
  code "$1: exit 2" 2
  has "$1: says the user runs it from their own shell" 'from their own shell'
  mark_absent "$1"
}
rm -f "$MARK"
at "$WS" env -u CLAUDECODE MOCK_MODE_MARK="$MARK" "$AV" approve-config
refused "R3: CLAUDECODE unset, stdin /dev/null and stdout captured"
rm -f "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" approve-config --yes
refused "R3: CLAUDECODE=1, no terminal"
if (( HAVE_PTY )); then
  rm -f "$MARK"
  inpty "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" approve-config
  refused "R3: CLAUDECODE=1 with a pty"
  rm -f "$MARK"
  inpty "$WS" env CLAUDECODE= MOCK_MODE_MARK="$MARK" "$AV" approve-config
  refused "R3: CLAUDECODE set but empty, with a pty"
  rm -f "$MARK"
  inpty "$WS" bash -c '"$@" </dev/null' _ env -u CLAUDECODE MOCK_MODE_MARK="$MARK" "$AV" approve-config
  refused "R3: stdout a pty, stdin /dev/null"
  rm -f "$MARK" "$WORK/captured.txt"
  inpty "$WS" bash -c 'f=$1; shift; "$@" > "$f" 2>&1' _ "$WORK/captured.txt" env -u CLAUDECODE MOCK_MODE_MARK="$MARK" \
    "$AV" approve-config
  out=$(cat "$WORK/captured.txt" 2>&1)
  refused "R3: stdin a pty, stdout captured"
  rm -f "$MARK"
  inpty "$WS" env -u CLAUDECODE MOCK_MODE_MARK="$MARK" MOCK_MODE_EXIT=5 "$AV" approve-config --yes 'x y'
  code "R3: with a pty and CLAUDECODE unset, the user mode runs and its exit comes back" 5
  mark_present "R3: with a pty and CLAUDECODE unset"
  eq "R3: its arguments arrive unchanged" "$(grep '^arg: ' <<<"$out")" "arg: --yes"$'\n'"arg: x y"
  hasnt "R3: and no refusal is printed" 'from their own shell'
else
  nopty "R3: the refusals with a pty, and the user mode running from a terminal"
fi

# =======================================================================================================================
# R4: before-config without user is refused; an unapproved config refuses a plain kit mode; user,before-config runs first
A_EARLY=$(mkkit early 'VERIFY_KIT_MODES=early|@KIT@/kit/mode-baseline.sh|before-config') || exit 2
rm -f "$MARK"
KIT_ADAPTER="$A_EARLY" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" early
code "R4: before-config without user exits 2" 2
mark_absent "R4: before-config without user"
if (( HAVE_PTY )); then
  rm -f "$MARK"
  KIT_ADAPTER="$A_EARLY" inpty "$WS" env -u CLAUDECODE MOCK_MODE_MARK="$MARK" "$AV" early
  code "R4: before-config without user exits 2 from a terminal too" 2
  mark_absent "R4: before-config without user, from a terminal"
else
  nopty "R4: before-config without user from a terminal"
fi
health "$A_EARLY"
health_fail "R4: before-config without user" early

A_CFG=$(mkkit cfg "$ITEM_BASE" 'VERIFY_KIT_MODES=approve-config|@KIT@/kit/mode-approve-config.sh|user,before-config') || exit 2
TF="$WORK/trust.tsv"
printf 'config\t*\t2\tKITMODE-UNAPPROVED: synthetic config is not approved\n' > "$TF"
export KIT_ADAPTER="$A_CFG"
at "$WS" env CLAUDECODE=1 MOCK_CONFIG_TRUST="$TF" "$AV" fast
code "R4 control: an unapproved config makes fast exit 1" 1
has "R4 control: fast prints kit_config_file's line" 'KITMODE-UNAPPROVED'
rm -f "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_CONFIG_TRUST="$TF" MOCK_MODE_MARK="$MARK" "$AV" baseline
code "R4: an unapproved config makes a plain kit mode exit 1, as fast" 1
has "R4: it prints kit_config_file's line" 'KITMODE-UNAPPROVED'
mark_absent "R4: a plain kit mode with the config unapproved"
if (( HAVE_PTY )); then
  rm -f "$MARK"
  inpty "$WS" env -u CLAUDECODE MOCK_CONFIG_TRUST="$TF" MOCK_MODE_ENV=KITMODE_SENTINEL MOCK_MODE_MARK="$MARK" "$AV" approve-config
  code "R4: user,before-config runs from a terminal with the config unapproved" 0
  mark_present "R4: user,before-config with the config unapproved"
  hasnt "R4: and no unapproved line stops it" 'KITMODE-UNAPPROVED'
  line_is "R4: user,before-config gets no repo config" "env: KITMODE_SENTINEL="
  line_is "R4: user,before-config still gets ROOT" "env: ROOT=$WS"
  line_is "R4: user,before-config still gets AV_KIT_MODE=1" "env: AV_KIT_MODE=1"
  rm -f "$MARK"
  inpty "$WS" env -u CLAUDECODE MOCK_MODE_ENV=KITMODE_SENTINEL MOCK_MODE_MARK="$MARK" "$AV" approve-config
  code "R4: user,before-config runs from a terminal" 0
  line_is "R4: user,before-config gets no repo config, approved or not" "env: KITMODE_SENTINEL="
else
  nopty "R4: user,before-config running from a terminal before the config"
fi
unset KIT_ADAPTER

# =======================================================================================================================
# R5: a core mode's name never runs the kit's script, and FAILs health
CORE_MODES=(fast full e2e formal diff audit paths)
lines=(); for m in "${CORE_MODES[@]}"; do lines+=("VERIFY_KIT_MODES=$m|@KIT@/kit/mode-baseline.sh"); done
A_CORE=$(mkkit coremodes "${lines[@]}") || exit 2
for m in "${CORE_MODES[@]}"; do
  rm -f "$MARK"
  KIT_ADAPTER="$A_CORE" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" MOCK_MODE_EXIT=7 \
    SKIP="semgrep gitleaks lint test build mutation" "$AV" "$m"
  mark_absent "R5: agent-verify $m with $m listed as a kit mode"
  hasnt "R5: agent-verify $m runs the core's mode, not the script" '^(arg|env): '
  if [[ "$rc" != 7 ]]; then ok; else bad "R5: agent-verify $m's exit isn't the script's (7)"; fi
  if [[ "$m" == paths ]]; then has "R5: agent-verify paths prints the core's report" '^root: '
  else has "R5: agent-verify $m prints the core's summary line" "^VERIFY $m: "; fi
done
health "$A_CORE"
for m in "${CORE_MODES[@]}"; do health_fail "R5: $m as a kit mode" "$m"; done

# [PROPERTY] R5: no kit mode writes VERIFY_STAMP or the trusted stamp, even through a core mode it runs
TR="$WORK/trusted"
A_STAMP=$(mkkit stamps 'VERIFY_STAMP=.agent/kitmode-stamp' "VERIFY_STAMP_TRUSTED=$TR" \
  'VERIFY_KIT_MODES=baseline|@KIT@/kit/mode-stamps.sh' 'VERIFY_KIT_MODES=quiet|@KIT@/kit/mode-baseline.sh') || exit 2
export KIT_ADAPTER="$A_STAMP"
ST="$WS/.agent/kitmode-stamp"
trusted_files() { local f=("$TR"/*); TRN=0; [[ -e "${f[0]}" ]] && TRN=${#f[@]}; return 0; }
# Control: the same script run directly (no AV_KIT_MODE) writes both, so their absence below is the kit mode's doing.
rm -rf "$ST" "$TR"
at "$WS" env -u AV_KIT_MODE ROOT="$WS" CORE_HOME="$COREP" "$WORK/kits/stamps/kit/mode-stamps.sh"
has "R5 control: outside a kit mode, kit_stamp_write writes" '^kit_stamp_write: 0$'
has "R5 control: outside a kit mode, kit_trusted_stamp_write writes" '^kit_trusted_stamp_write: 0$'
if [[ -f "$ST" ]]; then ok; else bad "R5 control: VERIFY_STAMP is written outside a kit mode"; fi
trusted_files; if (( TRN > 0 )); then ok; else bad "R5 control: the trusted stamp is written outside a kit mode"; fi
rm -rf "$ST" "$TR"
at "$WS" env CLAUDECODE=1 "$AV" baseline
code "R5: the stamp-writing kit mode exits with its script's 0" 0
has "R5: its script ran to the end" '^inner fast: '
if [[ -e "$ST" ]]; then bad "R5: a kit mode leaves no VERIFY_STAMP (its script called kit_stamp_write, then agent-verify fast)"; else ok; fi
trusted_files
if (( TRN == 0 )); then ok; else out=$(ls -la "$TR" 2>&1); bad "R5: a kit mode leaves no trusted stamp"; fi
for m in baseline quiet; do
  rm -rf "$ST" "$TR"
  at "$WS" env CLAUDECODE=1 "$AV" "$m" fast full
  if [[ -e "$ST" ]]; then bad "R5: agent-verify $m leaves no VERIFY_STAMP"; else ok; fi
done

# AV_KIT_MODE=1 exported by hand only stops stamps: it never makes a kit mode or a refusal pass
rm -rf "$ST" "$TR"
at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 "$AV" fast
if [[ -e "$ST" ]]; then bad "AV_KIT_MODE=1 by hand: fast writes no VERIFY_STAMP"; else ok; fi
hasnt "AV_KIT_MODE=1 by hand: fast isn't a kit mode (no script output)" '^(arg|env): '
at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 "$AV" bogus
code "AV_KIT_MODE=1 by hand: an unknown mode still exits 2" 2
rm -f "$MARK"
at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 MOCK_MODE_MARK="$MARK" MOCK_MODE_EXIT=7 "$AV" quiet
code "AV_KIT_MODE=1 by hand: a kit mode's failing exit still comes back" 7
rm -f "$MARK"
KIT_ADAPTER="$A_BASE" at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 MOCK_MODE_MARK="$MARK" "$AV" approve-config
refused "AV_KIT_MODE=1 by hand: the user mode under CLAUDECODE=1"
if (( HAVE_PTY )); then
  rm -f "$MARK"
  KIT_ADAPTER="$A_BASE" inpty "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 MOCK_MODE_MARK="$MARK" "$AV" approve-config
  refused "AV_KIT_MODE=1 by hand: the user mode under CLAUDECODE=1 with a pty"
else
  nopty "AV_KIT_MODE=1 by hand with a pty"
fi
rm -f "$MARK"
KIT_ADAPTER="$A_EARLY" at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 MOCK_MODE_MARK="$MARK" "$AV" early
code "AV_KIT_MODE=1 by hand: before-config without user still exits 2" 2
mark_absent "AV_KIT_MODE=1 by hand: before-config without user"
rm -f "$MARK"
KIT_ADAPTER="$A_CFG" at "$WS" env CLAUDECODE=1 AV_KIT_MODE=1 MOCK_CONFIG_TRUST="$TF" MOCK_MODE_MARK="$MARK" "$AV" baseline
code "AV_KIT_MODE=1 by hand: an unapproved config still exits 1" 1
mark_absent "AV_KIT_MODE=1 by hand: an unapproved config"
unset KIT_ADAPTER

# =======================================================================================================================
# R6: health FAILs on every bad item, and agent-verify refuses it (exit 2) without running anything
n=0
bad_item() {  # bad_item <label> <name> <pty|nopty> <adapter line>...: health FAILs naming <name>; agent-verify <name> exits 2
  local label=$1 name=$2 how=$3 a; shift 3
  n=$((n + 1))
  a=$(mkkit "bad$n" "$@") || exit 2
  health "$a"
  health_fail "R6: $label" "$name"
  rm -f "$MARK"
  KIT_ADAPTER="$a" at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" "$name"
  code "R6: $label: agent-verify $name exits 2" 2
  mark_absent "R6: $label"
  if [[ "$how" == pty ]]; then
    if (( HAVE_PTY )); then
      rm -f "$MARK"
      KIT_ADAPTER="$a" inpty "$WS" env -u CLAUDECODE MOCK_MODE_MARK="$MARK" "$AV" "$name"
      code "R6: $label: agent-verify $name exits 2 from a terminal" 2
      mark_absent "R6: $label, from a terminal"
    else
      nopty "R6: $label from a terminal"
    fi
  fi
}
bad_item "an item with no path" baseline nopty 'VERIFY_KIT_MODES=baseline'
bad_item "an item with an empty path" x nopty 'VERIFY_KIT_MODES=x|'
bad_item "a name that isn't ^[a-z][a-z0-9-]*\$" Bad nopty 'VERIFY_KIT_MODES=Bad|@KIT@/kit/mode-baseline.sh'
bad_item "a relative path" rel nopty 'VERIFY_KIT_MODES=rel|kit/mode-baseline.sh'
bad_item "a path that isn't executable" noexec nopty 'VERIFY_KIT_MODES=noexec|@KIT@/kit/noexec.sh'
bad_item "an unknown flag" odd pty 'VERIFY_KIT_MODES=odd|@KIT@/kit/mode-baseline.sh|user,sometimes'
bad_item "a duplicate name" dup nopty 'VERIFY_KIT_MODES=dup|@KIT@/kit/mode-baseline.sh' 'VERIFY_KIT_MODES=dup|@KIT@/kit/mode-baseline.sh'

# The workspace mock as committed: no FAIL, and a PASS line for each item
health "$CORE/tests/mocks/workspace/kit/adapter.conf"
code "R6: the workspace mock as committed: health exits 0" 0
hasnt "R6: the workspace mock as committed: no FAIL line" '^FAIL'
p=$(grep -E '^PASS .*VERIFY_KIT_MODES' <<<"$out")
if grep -qE '(^|[^a-z-])baseline([^a-z-]|$)' <<<"$p"; then ok; else bad "R6: a PASS line names VERIFY_KIT_MODES and baseline"; fi
if grep -qE '(^|[^a-z-])approve-config([^a-z-]|$)' <<<"$p"; then ok; else bad "R6: a PASS line names VERIFY_KIT_MODES and approve-config"; fi

# --help (D-1 A): captured, exactly the header; on a terminal, the header, then the kit's modes
export KIT_ADAPTER="$A_BASE"
want=$(sed -n 3,20p "$AV")
for h in -h --help help; do
  for d in "$WS" "$WORK/out"; do
    at "$d" "$AV" "$h"
    code "R6: captured agent-verify $h exits 0 ($d)" 0
    eq "R6: captured agent-verify $h is exactly sed -n 3,20p, with kit modes set ($d)" "$raw" "$want"
  done
done
if (( HAVE_PTY )); then
  inpty "$WS" env -u CLAUDECODE "$AV" --help
  code "R6: agent-verify --help on a terminal exits 0" 0
  eq "R6: on a terminal, --help starts with the header" "$(head -n 18 <<<"$out")" "$want"
  rest=$(tail -n +19 <<<"$out")
  km=$(grep -n 'Kit modes' <<<"$rest" | head -n 1); km=${km%%:*}
  if [[ -n "$km" ]]; then ok; else out=$rest; bad "R6: on a terminal, a Kit modes block follows the header"; fi
  after=$(tail -n +"$(( ${km:-1} + 1 ))" <<<"$rest")
  out=$after
  has "R6: the Kit modes block lists baseline" '(^|[^a-z-])baseline([^a-z-]|$)'
  has "R6: the Kit modes block lists approve-config with (user)" 'approve-config +\(user\)'
  hasnt "R6: baseline has no flags" 'baseline +\('
else
  nopty "R6: --help on a terminal lists the kit's modes"
fi
unset KIT_ADAPTER

# =======================================================================================================================
# R7: an unknown mode still exits 2; only the first argument dispatches a kit mode
export KIT_ADAPTER="$A_BASE"
at "$WS" env CLAUDECODE=1 "$AV" bogus
code "R7: agent-verify bogus exits 2" 2
has "R7: agent-verify bogus says unknown mode" 'unknown mode'
rm -f "$MARK"
at "$WS" env CLAUDECODE=1 MOCK_MODE_MARK="$MARK" "$AV" -v baseline
code "R7: agent-verify -v baseline exits 2 (a kit mode is only the first argument)" 2
has "R7: agent-verify -v baseline says unknown mode" 'unknown mode'
mark_absent "R7: agent-verify -v baseline"
unset KIT_ADAPTER

finish
