#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with literal backticks
# core-0-6-1 T14 (R18, K-10; design §7): with CHECK_WORKSPACE_REPOS=on, kit-status --check decides which repos a
# workspace plan touches from its `- owns:` bullets and their indented continuation lines only (core-status-people
# design §2: "from owns, by repo prefix"). A plan with no `- owns:` line is read whole, as in 0.6.0. The ship branch is
# then wanted in every repo the plan touches: present in some and missing from others, it is one MISMATCH.
# On scratch workspaces from the workspace mock (CHECK_WORKSPACE_REPOS=on appended): specs/ at a root outside any repo,
# three repos src/pkga, src/pkgb and src/pkgc on branch trunk, the ship branch feature/<slug>. KIT_STATUS_NOW and git's
# dates are fixed. kit-status runs by path.
#
# The cases (plan.md T14, tasks.md T13):
#   prose        owns names only src/pkga/; the prose names src/pkgb/ (bare and in backticks), and src/pkgc/ after the
#                owns block; the branch is in src/pkga only: no MISMATCH (today the prose counts: one MISMATCH).
#   two repos    owns names src/pkga/ and src/pkgb/ on two bullets; the branch in src/pkga only: one MISMATCH naming
#                both and the branch.
#   continuation `- owns:` with nothing after it, then indented lines naming src/pkga/ and src/pkgb/, then `- deps:`
#                and prose naming src/pkgc/: one MISMATCH, naming src/pkga and src/pkgb, not src/pkgc.
#   backticks    `- owns: \`src/pkga/...\`, \`src/pkgb/lib/x.sh\``, and src/pkgc/ backticked in prose: src/pkgb counts,
#                src/pkgc doesn't.
#   no owns      a plan naming src/pkga/ and src/pkgb/ only in prose reads as in 0.6.0: one MISMATCH; naming only
#                src/pkga/, none.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset KIT_ADAPTER HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW CORE_HOME VERIFY_STAMP VERIFY_CMD USER_LABEL CHECK_WORKSPACE_REPOS
KS="$CORE/bin/kit-status"
SLUG=ws-owns
B="feature/$SLUG"

d="$WORK/kits/ws-on"
mkdir -p "$d" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit" "$d/" || { echo "Bail out! can't copy the workspace mock"; exit 2; }
A="$d/kit/adapter.conf"
grep -v '^CHECK_WORKSPACE_REPOS=' "$A" > "$A.new" || exit 2
mv "$A.new" "$A" || exit 2
printf 'CHECK_WORKSPACE_REPOS=on\n' >> "$A"

setup_ok=1
st() {  # st <root> <args...>: a status write for the setup
  local r=$1; shift
  if ! (cd "$r" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1); then
    setup_ok=0; out="kit-status $* in $r"; bad "setup: kit-status $* works"
  fi
}
# place <name> <plan file> <repos with the ship branch...>: a workspace with three repos on trunk, the spec with
# requirements.md and that plan, init'ed, synced and in progress, and the ship branch in the repos named
place() {
  local r="$WORK/$1" plan=$2 p; shift 2
  mkdir -p "$r/.wskit" "$r/src" "$r/specs/$SLUG" || return 2
  printf 'BASE_BRANCH=trunk\n' > "$r/.wskit/kit.conf"
  for p in pkga pkgb pkgc; do new_git "$r/src/$p" trunk || return 2; done
  printf '# %s\n\nSynthetic.\n' "$SLUG" > "$r/specs/$SLUG/requirements.md"
  cp "$plan" "$r/specs/$SLUG/plan.md" || return 2
  st "$r" init "$SLUG"; st "$r" sync "$SLUG"; st "$r" set "$SLUG" phase in-progress
  for p in "$@"; do git -C "$r/src/$p" branch "$B" trunk || { setup_ok=0; bad "setup: $B in $p"; }; done
  PLACE=$r
}
ks() {  # ks <root> <args...>: kit-status there; stdout and stderr in $out, the exit in $rc
  local r=$1; shift
  out=$(cd "$r" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$r" "$out" "$rc"; fi
  return 0
}
nmis() { local n; n=$(grep -c '^MISMATCH' <<<"$out"); printf '%s' "${n:-0}"; }
mis_with() {  # mis_with <word>...: the MISMATCH lines of $out holding every word, literally
  awk -v w="$*" 'BEGIN { n = split(w, ws, " ") } /^MISMATCH/ { k = 1; for (i = 1; i <= n; i++) if (!index($0, ws[i])) k = 0; if (k) print }' <<<"$out"
}
one_mis() {  # one_mis <label> <repo>...: exit 1, and exactly one MISMATCH, which names the repos and the branch
  local l=$1 n; shift
  code "$l: --check $SLUG exits 1" 1
  n=$(mis_with "$@" "$B" | grep -c .)
  eq "$l: one MISMATCH names $* and $B" "${n:-0}" 1
  eq "$l: one MISMATCH, no more" "$(nmis)" 1
}
no_mis() {  # no_mis <label>: exit 0 and no MISMATCH
  code "$1: --check $SLUG exits 0" 0
  hasnt "$1: no MISMATCH" '^MISMATCH'
}
P="$WORK/plans"; mkdir -p "$P" || exit 2
index() { printf '%s\n' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' "$@"; }

# =======================================================================================================================
# prose: a repo named only in prose isn't touched by the plan
{
  printf '%s\n' '# Plan' '' 'Synthetic. The reader in src/pkgb/lib/reader.sh stays as it is; see also `src/pkgb/README.md`.' '' \
    '### T1: the synthetic flag' '- owns: `src/pkga/lib/flag.sh`' '- deps: none' '' \
    'Afterwards src/pkgc/ may want the same flag (not in this plan).'
  index '| T1 | S | - | - | keep the synthetic flag |'
} > "$P/prose.md"
place prose "$P/prose.md" pkga || exit 2
if (( setup_ok )); then
  ks "$PLACE" --check "$SLUG"
  no_mis "prose (owns names src/pkga/ only; the branch in src/pkga)"
  hasnt "prose: src/pkgb, named only in prose, isn't asked for the branch" '^MISMATCH .*pkgb'
  hasnt "prose: src/pkgc, named only in prose after the owns block, isn't asked for the branch" '^MISMATCH .*pkgc'
fi

# =======================================================================================================================
# two repos: owns in src/pkga and src/pkgb, the branch in one
{
  printf '%s\n' '# Plan' '' 'Synthetic.' '' \
    '### T1: the synthetic reader' '- owns: src/pkga/lib/reader.sh' '' \
    '### T2: the synthetic writer' '- owns: src/pkgb/lib/writer.sh'
  index '| T1 | S | - | - | read |' '| T2 | S | - | - | write |'
} > "$P/two.md"
place two "$P/two.md" pkga || exit 2
(( setup_ok )) && { ks "$PLACE" --check "$SLUG"; one_mis "two repos (owns in src/pkga and src/pkgb, the branch in src/pkga)" pkga pkgb; }
place two-both "$P/two.md" pkga pkgb || exit 2
(( setup_ok )) && { ks "$PLACE" --check "$SLUG"; no_mis "two repos, the branch in both"; }

# =======================================================================================================================
# continuation: indented lines under `- owns:` count
{
  printf '%s\n' '# Plan' '' 'Synthetic.' '' \
    '### T1: the synthetic pair' '- owns:' '  - tests (test-writer), all new:' '    - `src/pkga/tests/pair.sh`' \
    '  - code (implementer):' '    - `src/pkgb/lib/pair.sh`: the writer half' '- deps: none' '' \
    'Later, src/pkgc/lib/pair.sh may follow (not in this plan).'
  index '| T1 | M | - | - | the pair |'
} > "$P/cont.md"
place cont "$P/cont.md" pkga || exit 2
if (( setup_ok )); then
  ks "$PLACE" --check "$SLUG"
  one_mis "continuation (src/pkgb on an indented line under owns; the branch in src/pkga)" pkga pkgb
  hasnt "continuation: src/pkgc, named only in prose after the block, isn't asked for the branch" '^MISMATCH .*pkgc'
fi
place cont-b "$P/cont.md" pkgb || exit 2
(( setup_ok )) && { ks "$PLACE" --check "$SLUG"; one_mis "continuation (src/pkga on an indented line under owns; the branch in src/pkgb)" pkga pkgb; }

# =======================================================================================================================
# backticks: a backticked owns path counts
{
  printf '%s\n' '# Plan' '' 'Synthetic.' '' \
    '### T1: the synthetic flag' '- owns: `src/pkga/lib/flag.sh`, `src/pkgb/lib/x.sh`' '' \
    'The same flag lives in `src/pkgc/lib/flag.sh`, untouched here.'
  index '| T1 | S | - | - | the flag |'
} > "$P/tick.md"
place tick "$P/tick.md" pkga || exit 2
if (( setup_ok )); then
  ks "$PLACE" --check "$SLUG"
  one_mis "backticks (\`src/pkgb/lib/x.sh\` on the owns line; the branch in src/pkga)" pkga pkgb
  hasnt "backticks: src/pkgc, backticked in prose only, isn't asked for the branch" '^MISMATCH .*pkgc'
fi

# =======================================================================================================================
# no owns: the whole plan, as in 0.6.0
{
  printf '%s\n' '# Plan' '' 'Synthetic. The work is in src/pkga/lib/ and `src/pkgb/lib/`.' '' '### T1: the synthetic pair'
  index '| T1 | S | - | - | the pair |'
} > "$P/none.md"
place none "$P/none.md" pkga || exit 2
(( setup_ok )) && { ks "$PLACE" --check "$SLUG"; one_mis "no owns (src/pkga/ and src/pkgb/ in prose; the branch in src/pkga)" pkga pkgb; }
{
  printf '%s\n' '# Plan' '' 'Synthetic. The work is in src/pkga/lib/ only.' '' '### T1: the synthetic flag'
  index '| T1 | S | - | - | the flag |'
} > "$P/none-a.md"
place none-a "$P/none-a.md" pkga || exit 2
(( setup_ok )) && { ks "$PLACE" --check "$SLUG"; no_mis "no owns (only src/pkga/ in prose; the branch in src/pkga)"; }

finish
