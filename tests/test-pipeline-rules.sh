#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline T3 (R3, R4, R7, R8, R21, R24): rules/WORKFLOW-RULES.md, the generic halves of a web kit's rules as a
# core template. It renders under the three adapters every render test uses (the web mock, the workspace mock, and a
# copy of the web mock with E2E_FRAMEWORK set); its header names the kit and its marker; it has the four sections
# (Definition of done; Production, data and secrets; Monorepos; How work flows) and not Browser testing; every agent,
# skill, mode, path and review unit comes from a key; the change-report item and the client-exposed lines follow
# their keys (R24); Monorepos is the source's three lines, pinned here as text; and the source passes the word,
# path, D-18 and slash-command greps (R7, R8). Phrases are read from flattened text, as tests/test-steps-docs.sh
# does. Synthetic data only. Needs no git history, and never reads another kit's repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset KIT_ADAPTER WORKSPACE_MODE E2E_FRAMEWORK CLIENT_EXPOSED_PREFIXES RISK_REPORT_CMD REVIEW_UNIT VERIFY_CMD

TPL="$CORE/rules/WORKFLOW-RULES.md"
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
mkdir -p "$WORK/scratch" "$WORK/out" "$WORK/webe2e"
cd "$WORK/scratch" || exit 2

# Phrase checks read flattened text (newlines and runs of blanks as one space), because prose wraps mid-phrase.
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
trim() { sed -e 's/^ *//' -e 's/ *$//'; }
short() { local o=$out; out="${o:0:300}..."; bad "$1"; out=$o; }  # bad, showing only the start of a flattened text
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
# section <file> <heading line prefix>: from that heading to the next heading of the same level, exclusive
section() {
  awk -v h="$2" '
    found && index($0, lvl " ") == 1 { exit }
    !found && index($0, h) == 1 { found = 1; lvl = substr(h, 1, index(h, " ") - 1) }
    found { print }' "$1"
}
# header <file>: every line before the first "## " heading
header() { awk 'index($0, "## ") == 1 { exit } { print }' "$1"; }

if [[ ! -f "$TPL" ]]; then
  out="no such file: $TPL"; bad "rules/WORKFLOW-RULES.md exists (R3)"; finish; exit 1
fi

# ---- The three adapters (R4) ---------------------------------------------------------------------------------------
cp -R "$CORE/tests/mocks/web/kit" "$WORK/webe2e/kit" || exit 2
printf '%s\n' 'E2E_FRAMEWORK=playwright' >> "$WORK/webe2e/kit/adapter.conf"
E2E="$WORK/webe2e/kit/adapter.conf"

# What this test reads from the mocks, so a changed mock fails here, by name, and not as a phrase further down.
pin() {  # pin <adapter> <key> <value>
  run env KIT_ADAPTER="$1" kit-info get "$2"
  eq "$(basename "$(dirname "$(dirname "$1")")") mock's $2 (what this test pins)" "$(paste -sd'|' <<<"$out")" "$3"
}
pin "$WEB" KIT_NAME mock-web-kit;          pin "$WS" KIT_NAME mock-workspace-kit
pin "$WEB" ENABLE_MARKER .kit/mock.conf;   pin "$WS" ENABLE_MARKER .wskit/kit.conf
pin "$WEB" VERIFY_CMD mock-verify;         pin "$WS" VERIFY_CMD ws-verify
pin "$WEB" VERIFY_FAST_MODE fast;          pin "$WS" VERIFY_FAST_MODE quick
pin "$WEB" VERIFY_FULL_MODE full;          pin "$WS" VERIFY_FULL_MODE release
pin "$WEB" RISK_REPORT_CMD 'mock-verify diff'; pin "$WS" RISK_REPORT_CMD ''
pin "$WEB" CLIENT_EXPOSED_PREFIXES MOCKPUB; pin "$WS" CLIENT_EXPOSED_PREFIXES ''
pin "$WEB" REVIEW_UNIT PR;                 pin "$WS" REVIEW_UNIT CR
pin "$WEB" SPECS_DIR docs/specs;           pin "$WS" SPECS_DIR specs
pin "$E2E" E2E_FRAMEWORK playwright

declare -A R=()
for a in web:"$WEB" ws:"$WS" webe2e:"$E2E"; do
  n=${a%%:*} f=${a#*:}
  run env KIT_ADAPTER="$f" kit-info render "$TPL"
  code "$n: kit-info render rules/WORKFLOW-RULES.md exits 0 (R4)" 0
  [[ -n "$out" ]] && ok || bad "$n: the render isn't empty (R4)"
  hasnt "$n: no {{ is left in the render (R4)" '\{\{'
  R[$n]="$WORK/out/$n.md"
  env KIT_ADAPTER="$f" kit-info render "$TPL" "${R[$n]}" 2>/dev/null
  [[ -s "${R[$n]}" ]] || : > "${R[$n]}"
done
# The template names no E2E_FRAMEWORK (the key table lists it under the test-writer only), so setting it changes
# nothing here, and no framework name reaches the rendered rules.
out=$(diff "${R[web]}" "${R[webe2e]}" 2>&1); eq "webe2e: the render is the web mock's, byte for byte" "$out" ""
out=$(cat "${R[webe2e]}"); hasntF "webe2e: the kit's default framework isn't named" "playwright"

# ---- The header (R3; design.md, WORKFLOW-RULES :1-9) ---------------------------------------------------------------
check_header() {  # check_header <label> <render> <kit name> <marker>
  local first; first=$(head -n 1 "$2")
  [[ "$first" == "# "* ]] && ok || { out=$first; bad "$1: the first line is a '# ' heading"; }
  out=$first; hasF "$1: the title names the kit" "$3"
  out=$(header "$2" | flat)
  hasF "$1: the header names the kit's marker" "$4"
  hasF "$1: the header says these load with CORE-RULES.md" "CORE-RULES.md"
}
check_header web "${R[web]}" mock-web-kit .kit/mock.conf
check_header ws "${R[ws]}" mock-workspace-kit .wskit/kit.conf

# ---- The four sections, and what's gone (R3) -----------------------------------------------------------------------
for n in web ws; do
  for h in '## Definition of done' '## Production, data and secrets' '## Monorepos' '## How work flows'; do
    c=$(grep -cxF -- "$h" "${R[$n]}"); eq "$n: one '$h' heading" "$c" 1
  done
  out=$(flat < "${R[$n]}")
  hasntF "$n: no Browser testing section (it stays in the web kit)" "Browser testing"
  hasntF "$n: the zsh sentence is gone" "zsh"
  hasntF "$n: the zsh sentence is gone (no bash -c)" "bash -c"
  hasntF "$n: no test:e2e" "test:e2e"
  out=$(cat "${R[$n]}")
  if grep -qiwE 'mcp' <<<"$out"; then short "$n: the MCP isn't named (it stays in the web kit)"; else ok; fi
  hasntF "$n: agent-verify is always the kit's VERIFY_CMD" "agent-verify"
done

# ---- How work flows: every name by its key (design.md :51-55) ------------------------------------------------------
out=$(section "${R[web]}" '## How work flows' | flat)
for w in /mw-spec mw-planner mw-test-writer mw-implementer mw-reviewer mw-verifier /mw-status 'docs/specs/<slug>' \
  'opens the PR'; do
  hasF "web: How work flows names '$w'" "$w"
done
out=$(section "${R[ws]}" '## How work flows' | flat)
for w in /spec ws-planner test-writer ws-implementer reviewer verifier /ws-status 'specs/<slug>' 'opens the CR'; do
  hasF "ws: How work flows names '$w'" "$w"
done
hasntF "ws: How work flows has no docs/specs (SPECS_DIR is specs)" "docs/specs"
hasntF "ws: How work flows names the status skill by key, not kit-status" "/kit-status"
out=$(cat "${R[ws]}")
if grep -qwE 'PRs?' <<<"$out"; then short "ws: no PR anywhere (REVIEW_UNIT is CR)"; else ok; fi

# ---- Definition of done (design.md :11-24, R24) ---------------------------------------------------------------------
out=$(section "${R[web]}" '## Definition of done' | flat)
for w in 'mock-verify fast' 'mock-verify full' 'mock-verify diff' 'mock-verify e2e' 'kit-info slots e2e' \
  'mock-verify formal' 'mock-verify paths' 'Stop hook'; do
  hasF "web: Definition of done names '$w'" "$w"
done
hasntF "web: the change report exists, so no 'no change report' line" "This kit has no change report"
out=$(section "${R[ws]}" '## Definition of done' | flat)
for w in 'ws-verify quick' 'ws-verify release' 'ws-verify e2e' 'kit-info slots e2e' 'ws-verify formal' \
  'ws-verify paths' 'Stop hook'; do
  hasF "ws: Definition of done names '$w'" "$w"
done
out=$(flat < "${R[ws]}")
hasF "ws: RISK_REPORT_CMD is empty, so it says so (R24)" "This kit has no change report"
hasntF "ws: no diff command (R24)" "verify diff"
hasntF "ws: the fast mode is the kit's (quick)" "ws-verify fast"
hasntF "ws: the full mode is the kit's (release)" "ws-verify full"

# ---- Production, data and secrets, and the client-exposed lines (design.md :26-33, R24) ----------------------------
for n in web ws; do
  out=$(section "${R[$n]}" '## Production, data and secrets' | flat)
  for w in 'Never deploy' 'migrate production' 'hosted database' 'local or throwaway' 'Never read real `.env` files' \
    'Synthetic data only' 'No real user data' 'Never push'; do
    hasF "$n: Production keeps '$w'" "$w"
  done
done
out=$(section "${R[web]}" '## Production, data and secrets' | flat); hasF "web: 'open a PR' (REVIEW_UNIT)" "open a PR"
out=$(section "${R[ws]}" '## Production, data and secrets' | flat); hasF "ws: 'open a CR' (REVIEW_UNIT)" "open a CR"
# The client-exposed sentence is one {{?CLIENT_EXPOSED_PREFIXES}} line, so it is whole on one rendered line.
out=$(section "${R[web]}" '## Production, data and secrets')
line=$(grep -F 'Never put secrets in client-exposed variables' <<<"$out" | head -n 1)
[[ "$line" == *MOCKPUB* ]] && ok || { out=$line; bad "web: Production's client-exposed line names MOCKPUB"; }
out=$(cat "${R[web]}")
if grep -qiE 'client-exposed.*MOCKPUB|MOCKPUB.*client-exposed' <<<"$out"; then ok; else short "web: a client-exposed line naming MOCKPUB"; fi
out=$(cat "${R[ws]}")
hasntF "ws: no client-exposed line, CLIENT_EXPOSED_PREFIXES is empty (R24)" "client-exposed"
if grep -qE '\(\)' <<<"$out"; then short "ws: no empty () where a list key was"; else ok; fi

# ---- Monorepos, word for word (WEB-RULES.md:47-49, agent-verify read as VERIFY_CMD) --------------------------------
mono() {  # mono <verify cmd>: the three lines, flattened
  printf '%s\n' \
    "- Changes to a shared package affect every app that depends on it; $1 checks them all." \
    '- Shared types, schemas, API contracts and migrations change first, in their own task.' \
    '- A change that spans apps lands as one branch, with the shared change and every consumer updated together.' \
    | flat | trim
}
got=$(section "${R[web]}" '## Monorepos' | tail -n +2 | flat | trim)
eq "web: Monorepos is the source's three lines, with mock-verify" "$got" "$(mono mock-verify)"
got=$(section "${R[ws]}" '## Monorepos' | tail -n +2 | flat | trim)
eq "ws: Monorepos is the source's three lines, with ws-verify" "$got" "$(mono ws-verify)"

# ---- The keys the source names (design.md, the template-key table's WORKFLOW-RULES rows) --------------------------
want=$(printf '%s\n' AGENT_IMPLEMENTER AGENT_PLANNER AGENT_REVIEWER AGENT_TEST_WRITER AGENT_VERIFIER \
  CLIENT_EXPOSED_PREFIXES ENABLE_MARKER KIT_NAME REVIEW_UNIT RISK_REPORT_CMD SKILL_SPEC SKILL_STATUS SPECS_DIR \
  TASK_SIZE_NOTE VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE | LC_ALL=C sort)
got=$(grep -oE '\{\{[?!]?[A-Z][A-Z0-9_]*\}\}' "$TPL" | sed -E 's/^\{\{[?!]?//; s/\}\}$//' | LC_ALL=C sort -u)
eq "the source names exactly the table's WORKFLOW-RULES keys" "$got" "$want"
c=$(grep -cE '^\{\{\?RISK_REPORT_CMD\}\}' "$TPL"); (( c >= 1 )) && ok || bad "a {{?RISK_REPORT_CMD}} line (the diff item)"
c=$(grep -cE '^\{\{!RISK_REPORT_CMD\}\}' "$TPL"); (( c >= 1 )) && ok || bad "a {{!RISK_REPORT_CMD}} line (no change report)"
c=$(grep -cE '^\{\{\?CLIENT_EXPOSED_PREFIXES\}\}' "$TPL"); (( c >= 1 )) && ok || bad "a {{?CLIENT_EXPOSED_PREFIXES}} line"
out=$(grep -ni 'client-exposed' "$TPL" | grep -vE '^[0-9]+:\{\{\?CLIENT_EXPOSED_PREFIXES\}\}')
eq "every client-exposed line is a {{?CLIENT_EXPOSED_PREFIXES}} line" "$out" ""

# ---- The source: words, paths, D-18 names, slash commands (R7, R8) -------------------------------------------------
# design.md, "Words a template must not hold": stack- and tool-specific words, whole words, any case.
WORDS=(playwright vitest jest pytest fast-check hypothesis node_modules 'package\.json' pnpm npm yarn tsconfig eslint
  ruff semgrep prisma drizzle supabase firebase nuxt astro svelte vite turbo docker chromium 'test:e2e' NEXT_PUBLIC_
  VITE_ REACT_APP_ EXPO_PUBLIC_ 'enable-repo\.sh' 'check-tools\.sh' 'verify\.env' hurl bats maestro)
ere=$(IFS='|'; printf '%s' "${WORDS[*]}")
out=$(grep -niwE -- "($ere)" "$TPL"); eq "R8: no stack- or tool-specific word in the source" "$out" ""
# -w can't see a prefix that runs into a variable name (NEXT_PUBLIC_URL), so the prefixes get a plain grep too.
out=$(grep -nE -- '(NEXT_PUBLIC|VITE|REACT_APP|EXPO_PUBLIC)_' "$TPL"); eq "R8: no client-exposed prefix in the source" "$out" ""
out=$(grep -nE -- '(docs/specs|docs/proposals|\.kit/|\.agent/(review|evidence)/|change-report\.md)' "$TPL")
eq "R8, R21: no path that must come from a key" "$out" ""
D18=(/web-spec /web-ship /web-onboard /web-verify /web-status web-planner web-test-writer web-implementer web-reviewer
  web-verifier)
ere=$(IFS='|'; printf '%s' "${D18[*]}")
out=$(grep -nE -- "($ere)" "$TPL"); eq "R7: no pre-D-18 name in the source" "$out" ""
out=$(grep -nE -- '(^|[^A-Za-z0-9_{}.-])/(spec|ship|verify|onboard|status)\b' "$TPL")
eq "R7: no literal slash command for a renamed skill" "$out" ""

finish
