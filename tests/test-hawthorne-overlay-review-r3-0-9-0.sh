#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-overlay, review r3's finding (R13, R15), at the gate, on scratch checkouts and kits of both mocks. Past the
# size of a pipe, bash puts a here-string in a temp file. When one settings file holds that many ask rules and the temp
# file can't be written, as on a full disk, the rules were never read and the gate approved what one of them covers.
# - Under OVERLAY_ASK_RULES=refuse such a command is denied. What a command no ask rule covers gets then isn't pinned: a
#   gate that reads the rules without a temp file may approve it, and one that can't read them must deny it (R15).
# - The neighbours: the same rules with temp files working, few rules with temp files failing, and allow.
# A file-size limit of 0 with SIGXFSZ ignored makes the write fail without filling a disk. Controls run the gate's kind
# of loop under that limit first. Where bash needs no temp file for the big list, or needs one even for a short text,
# the cases that depend on it are skipped, saying so.
# Synthetic data only; no git history needed; no timing. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED CORE_HOME KIT_ADAPTER AGENT_ISOLATION CHECK_WORKSPACE_REPOS
unset OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR GIT_DIR GIT_WORK_TREE
GATE="$CORE/hooks/hawthorne-gate.sh"
trap '[[ -n "${KEEP:-}" ]] || rm -rf "$WORK"' EXIT

mkdir -p "$HOME/.claude"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"

kit() {  # kit <mock> <allow|refuse>: a scratch copy of a mock's kit with that OVERLAY_ASK_RULES
  local d="$WORK/kits/$1-$2"
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$1/kit" "$d/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  sed -i -E '/^OVERLAY_ASK_RULES=/d' "$d/kit/adapter.conf"
  printf 'OVERLAY_ASK_RULES=%s\n' "$2" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# Only for a subshell: from here on it and its children can't put a byte in a file. Pipes still work.
no_files() { trap '' XFSZ; ulimit -f 0 || exit 9; }
gate() {  # gate <adapter> <files|nofiles> <command>: the decision in $G (allow, deny or none), its message in $MSG
  local a=$1 how=$2 c=$3 o
  # stderr leaves through a pipe, because the limit would stop the gate writing it to a file.
  o=$({ jq -cn --arg c "$c" --arg d "$R" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | (cd "$R" || exit 9; [[ "$how" == files ]] || no_files; KIT_ADAPTER="$a" "$GATE") 2>&1 1>&3 \
    | cat > "$WORK/gate.err"; } 3>&1)
  G=$(jq -r '.hookSpecificOutput.decision.behavior // "none"' <<<"$o" 2>/dev/null); G=${G:-none}
  MSG=$(jq -r '.hookSpecificOutput.decision.message // empty' <<<"$o" 2>/dev/null)
  out="gate on '$c': $o"$'\n'"[stderr] $(cut -c1-300 "$WORK/gate.err")"
}
approved() { local L=$1; shift; gate "$@"; [[ "$G" == allow ]] && ok || bad "$L: the gate approves '$3' (got $G)"; }
# An explicit deny, as R15 asks. No answer at all ("none") would also count as denied in a run, whose prompts nobody
# answers (the gate's header says so), but it wouldn't tell the agent to park.
denied() {  # denied <label> <adapter> <files|nofiles> <command>: an explicit deny that tells the agent to park
  local L=$1; shift
  gate "$@"
  [[ "$G" == deny && "$MSG" == *"park the task"* ]] && ok || bad "$L: the gate denies '$3' with its park message (got $G)"
}
names_rule() { [[ "$MSG" == *'Bash(mock-ship now *)'* ]] && ok || bad "$1: the deny names the ask rule"; }

ask_rules() {  # ask_rules <n> <file>: n unrelated ask rules of about 200 characters, then the one that covers mock-ship now
  jq -n --argjson n "$1" \
    '{permissions: {ask: ([range($n) | "Bash(mock-unrelated \("x" * 180) number \(.) *)"] + ["Bash(mock-ship now *)"])}}' > "$2"
}
BIG="$WORK/big.json" SMALL="$WORK/small.json"
ask_rules 1000 "$BIG"; ask_rules 10 "$SMALL"
eq "the big file holds 1,001 ask rules" "$(jq '.permissions.ask | length' "$BIG")" 1001
size=$(jq -r '.permissions.ask[]' "$BIG" | wc -c)
out="$size bytes"; (( size > 3 * 65536 )) && ok || bad "the big file's ask rules are well past 64 KB"

# The controls: how many of a file's rules a here-string loop reads, in the bash the gate runs in.
cat > "$WORK/count.sh" <<'EOF'
rules=$(jq -r '.permissions.ask[]' "$1") || exit 2
n=0
while IFS= read -r rule; do [[ -n "$rule" ]] && n=$((n + 1)); done <<<"$rules"
echo "$n"
EOF
eq "control: temp files work, and a loop reads the big list" "$(env bash "$WORK/count.sh" "$BIG" 2>&1)" 1001
big_read=$(no_files; env bash "$WORK/count.sh" "$BIG" 2>/dev/null)
small_read=$(no_files; env bash "$WORK/count.sh" "$SMALL" 2>/dev/null)
PROVOKED=1 SHORT_OK=1
if [[ "$big_read" == 0 ]]; then ok; echo "# control: with no temp file, a loop reads 0 of the big list's 1001 rules"
else PROVOKED=0; echo "# skipped: the big list with temp files failing, because bash here read '$big_read' of 1001 rules, not 0"; fi
if [[ "$small_read" == 11 ]]; then ok
else
  # Such a bash can't hand the gate's own short here-strings over either, so the gate denies everything.
  SHORT_OK=0; echo "# skipped: every approval with temp files failing, because bash here needs one even for 11 rules (read '$small_read')"
fi

for m in web workspace; do
  if [[ "$m" == web ]]; then
    P="$WORK/gate-$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; R=$P
  else
    P="$WORK/gate-$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    new_git "$P/src/pkga" trunk; R="$P/src/pkga"
  fi
  mkdir -p "$P/.claude" "$P/.agent/hawthorne"
  printf '%s\n' '{"permissions": {"allow": ["Bash(mock-plain run)", "Bash(mock-ship *)"]}}' \
    > "$P/.agent/hawthorne/settings.json"
  KR=$(kit "$m" refuse) || exit 2; KA=$(kit "$m" allow) || exit 2
  PROJ="$P/.claude/settings.json"
  # Read after $PROJ, so a failure there that only shows in the status of the last file read would be lost.
  printf '%s\n' '{"permissions": {"ask": ["Bash(mock-unrelated local *)"]}}' > "$P/.claude/settings.local.json"

  cp "$BIG" "$PROJ"
  L="many ask rules ($m, refuse), temp files work"
  denied "$L, and one covers it" "$KR" files 'mock-ship now'
  names_rule "$L"
  approved "$L, and none covers it" "$KR" files 'mock-ship later'
  approved "$L, and none covers it" "$KR" files 'mock-plain run'
  if (( PROVOKED )); then
    denied "many ask rules ($m, refuse), no temp file can be written, and one covers it" "$KR" nofiles 'mock-ship now'
    if (( SHORT_OK )); then
      approved "many ask rules ($m, allow), no temp file can be written, and one covers it" "$KA" nofiles 'mock-ship now'
    fi
  fi
  approved "many ask rules ($m, allow), temp files work, and one covers it" "$KA" files 'mock-ship now'

  cp "$SMALL" "$PROJ"
  L="few ask rules ($m, refuse), no temp file can be written"
  denied "$L, and one covers it" "$KR" nofiles 'mock-ship now'
  if (( SHORT_OK )); then
    names_rule "$L"
    approved "$L, and none covers it" "$KR" nofiles 'mock-ship later'
    approved "$L, and none covers it" "$KR" nofiles 'mock-plain run'
  fi
done

finish
