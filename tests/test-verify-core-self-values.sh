#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# The core's own files trip no client-exposed check (web-agent-kit's core-0.3-adoption D-7). A kit vendors the core
# into its own repo; when VENDORED_PATHS doesn't name that directory, agent-verify full scans the core's lines as the
# kit's own added lines, and one fixture that spelled a secret-looking client-exposed name in its source made every such
# kit fail at "risky values in added lines". This runs every line of every core file through the sourced av_value_hits,
# with the common public-env prefixes a web kit lists and no VENDORED_PATHS, and expects no finding. A control line,
# assembled at runtime so this file holds no such name either, must still be flagged, so the check can't pass empty.
# The core's file list is the one test-clean.sh uses: MANIFEST in a release, git ls-files in a checkout, else find.
# Synthetic data only; nothing is written outside $WORK. SHOW=1 prints the harness output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KIT_DIR CORE_HOME VENDORED_PATHS IDENTIFIER_PATTERNS FAKE_IDS SKIP AGENT_VERIFY_SKIP
export GIT_CEILING_DIRECTORIES="$WORK" CORE TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR"

# A kit: the web mock's, with its value keys replaced by the prefixes under test and nothing else to match.
PREFIXES="NEXT_PUBLIC PUBLIC VITE EXPO_PUBLIC REACT_APP NUXT_PUBLIC GATSBY"  # not MOCKPUB: the mock's fixtures use it on purpose
K="$WORK/kit"
mkdir -p "$K" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$K/" || exit 2
grep -vE '^(CLIENT_EXPOSED_PREFIXES|VALUE_RULES|VALUE_ALLOW)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf" || exit 2
for p in $PREFIXES; do printf 'CLIENT_EXPOSED_PREFIXES=%s\n' "$p" >> "$K/kit/adapter.conf"; done  # a list key: one line each
export KIT_ADAPTER="$K/kit/adapter.conf"

# A repo with an empty repo config: no VENDORED_PATHS, so nothing is skipped as vendored.
R="$WORK/repo"
new_git "$R" main >/dev/null 2>&1 || exit 2
mkdir -p "$R/.kit" "$R/res" || exit 2
: > "$R/.kit/mock.conf"

# Every line of every core file, as "path<TAB>line<TAB>text" under lib/core/, the path a kit vendors the core at.
cd "$CORE" || exit 2
if [[ -f MANIFEST ]]; then mapfile -t files < <(sed 's/^[0-9a-f]*  //' MANIFEST)
elif [[ -d .git ]]; then mapfile -t files < <(git ls-files)
else mapfile -t files < <(find . -type f -not -path './.git/*' | sed 's|^\./||'); fi
if (( ${#files[@]} > 20 )); then ok; else out="${#files[@]} files"; bad "the core's file list is read (more than 20 files)"; fi
IN="$R/lines.tsv"; : > "$IN"
for f in "${files[@]}"; do
  if [[ ! -f "$f" ]] || ! grep -Iq . "$f" 2>/dev/null; then continue; fi  # text files only
  awk -v p="lib/core/$f" '{ printf "%s\t%d\t%s\n", p, NR, $0 }' "$f" >> "$IN" || exit 2
done
n=$(wc -l < "$IN")
if (( n > 1000 )); then ok; else out="$n lines"; bad "the core's lines are collected (more than 1000)"; fi
CTL="$R/control.tsv"
printf 'src/control.ts\t1\tconst c = process.env.%s;\n' "PUBLIC_API_""SECRET" > "$CTL"

# The sourced libraries, as bin/agent-verify sources them (test-verify-audit.sh's h.sh).
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=full; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
declare -F av_value_hits >/dev/null || { echo "NO-FUNCTION: av_value_hits"; exit 3; }
av_load_config "$ROOT"
av_value_hits < "$ROOT/lines.tsv" > "$ROOT/res/core.out" 2>&1; echo "$?" > "$ROOT/res/core.rc"
av_value_hits < "$ROOT/control.tsv" > "$ROOT/res/control.out" 2>&1; echo "$?" > "$ROOT/res/control.rc"
echo HARNESS-DONE
EOF
chmod +x "$H"
run bash "$H" "$R"
code "the sourced av_value_hits runs over the core's lines" 0
has "the harness ran to the end" 'HARNESS-DONE'

out=$(cat "$R/res/control.out" 2>/dev/null)
has "control: a client-exposed secret-looking name is still flagged" '^src/control\.ts:1: secret-looking name in a client-exposed env var'

out=$(grep -E 'value redacted' "$R/res/core.out" 2>/dev/null | head -n 20)
if [[ -z "$out" ]]; then ok
else bad "no line of the core is flagged as a risky value under prefixes $PREFIXES (VENDORED_PATHS unset)"; fi
finish
