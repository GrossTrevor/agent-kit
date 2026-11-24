#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# The release files (core-install T18; R54, R55, R57): VERSION, CHANGELOG.md, .gitattributes, and what README.md and
# AGENTS.md say about the layout, the tools and the --help ranges.
#   - VERSION is MAJOR.MINOR.PATCH. CHANGELOG.md's first "## " heading is "## <VERSION> (YYYY-MM-DD)", a real date,
#     and no "## Unreleased" heading is left (R54; core-0.3.1 D-1).
#   - .gitattributes has "docs/specs/ export-ignore", and git archive of a scratch repo built in $WORK from that file
#     leaves docs/specs/ out and keeps the rest. In the core's own checkout, git archive HEAD leaves the real
#     docs/specs/ out too, and keeps VERSION, MIGRATION.md and bin/ (R55).
#   - README.md's Layout block names tools/kit-install.sh, tools/kit-enable.sh, tools/release-check.sh, lib/install/,
#     templates/settings.json, templates/repo/, bin/kit-metrics and MIGRATION.md, each in its directory's row (or
#     written out in full); its "Working on it" names release-check.sh (R57).
#   - AGENTS.md's --help line names a range for kit-info and kit-metrics, and every range it names, run as
#     sed -n <a>,<b>p bin/<x>, prints exactly what bin/<x> --help prints. AGENTS.md names kit-install.sh,
#     kit-enable.sh and release-check.sh (R57).
#   - In a vendored copy (a MANIFEST at the root, or a directory that isn't its own git checkout), the check on what
#     isn't shipped (the core's own docs/specs/ in git archive HEAD) prints a "# SKIP" note and counts neither way.
#     The test proves that by running itself on a vendored-like copy in $WORK (the shipped files, minus docs/specs/,
#     with a MANIFEST and no git): it must skip that check with a note and give the same verdict on everything else.
# RELEASE_ROOT=<dir> runs the checks on <dir> instead of this core (the vendored case uses it; so can a reference).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
R=$(cd "${RELEASE_ROOT:-$CORE}" && pwd -P) || { echo "RELEASE_ROOT ${RELEASE_ROOT:-} isn't a directory"; exit 2; }
CHILD=${RELEASE_FILES_CHILD:-0}
skips=0
skip() { skips=$((skips + 1)); printf '# SKIP %s\n' "$1"; }
top=$(git -C "$R" rev-parse --show-toplevel 2>/dev/null) && top=$(cd "$top" && pwd -P)
if [[ -f "$R/MANIFEST" || "$top" != "$R" ]]; then VENDORED=1; else VENDORED=0; fi

# ---- VERSION and CHANGELOG.md (R54) -------------------------------------------------------------------------------
ver=$(cat "$R/VERSION" 2>/dev/null)
out="VERSION: $ver"; [[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && ok || bad "VERSION is MAJOR.MINOR.PATCH"
first=$(grep -m1 -E '^## ' "$R/CHANGELOG.md" 2>/dev/null)
out="first ## heading: $first"$'\n'"VERSION: $ver"
heading_re="^## ${ver//./\\.} \\(([0-9]{4}-[0-9]{2}-[0-9]{2})\\)$"
if [[ "$first" =~ $heading_re ]]; then
  ok; d=${BASH_REMATCH[1]}
  real=$(date -u -d "$d" +%F 2>/dev/null)
  eq "the $ver heading's date is a real date" "$real" "$d"
else
  bad "CHANGELOG.md's first ## heading is '## $ver (YYYY-MM-DD)'"
  bad "the $ver heading's date is a real date"
fi
unrel=$(grep -niE '^##[[:space:]]+\[?unreleased' "$R/CHANGELOG.md" 2>/dev/null)
out=$unrel; [[ -z "$unrel" ]] && ok || bad "CHANGELOG.md has no '## Unreleased' heading left"

# ---- .gitattributes and git archive (R55) --------------------------------------------------------------------------
ga=$(cat "$R/.gitattributes" 2>/dev/null)
out=$ga; grep -qE '^docs/specs/[[:space:]]+export-ignore[[:space:]]*$' <<<"$ga" && ok \
  || bad ".gitattributes has 'docs/specs/ export-ignore'"
A="$WORK/archive"
mkdir -p "$A/docs/specs/some-spec" "$A/docs/proposals"
[[ -f "$R/.gitattributes" ]] && cp "$R/.gitattributes" "$A/.gitattributes"
printf '# synthetic spec\n' > "$A/docs/specs/some-spec/requirements.md"
printf '# synthetic proposal\n' > "$A/docs/proposals/p.md"
printf 'kept\n' > "$A/keep.txt"
git init -q -b main "$A" && git -C "$A" add -A && git -C "$A" commit -qm "scratch release" \
  || { out="git init or commit failed in $A"; bad "build the scratch repo"; }
list=$(git -C "$A" archive --format=tar HEAD | tar -tf - 2>&1)
out=$list
hasnt "git archive of a scratch repo with that .gitattributes leaves docs/specs/ out" '^docs/specs(/|$)'
has "and keeps the other files under docs/" '^docs/proposals/p\.md$'
has "and the files at the root" '^keep\.txt$'

pass0=$pass fail0=$fail
if (( VENDORED )); then
  skip "the core's own docs/specs/ in git archive HEAD: docs/specs/ isn't shipped, and a vendored copy has no git of its own"
else
  tracked=$(git -C "$R" ls-files docs/specs | head -n 3)
  out=$tracked; [[ -n "$tracked" ]] && ok || bad "the core's checkout tracks docs/specs/ (so leaving it out means something)"
  git -C "$R" archive --format=tar -o "$WORK/core.tar" HEAD 2>"$WORK/core.err" || cat "$WORK/core.err"
  list=$(tar -tf "$WORK/core.tar" 2>&1)
  out=$(grep -E '^docs/specs' <<<"$list" | head -n 5)
  hasnt "git archive HEAD of the core leaves docs/specs/ out" '^docs/specs'
  out=$list
  has "and keeps VERSION" '^VERSION$'
  has "and keeps MIGRATION.md" '^MIGRATION\.md$'
  has "and keeps bin/kit-info" '^bin/kit-info$'
fi
only_pass=$((pass - pass0)) only_fail=$((fail - fail0))  # the checkout-only checks, which a vendored copy skips

# ---- README.md (R57) -----------------------------------------------------------------------------------------------
layout=$(awk '/^## Layout/ { f = 1; next } f && /^## / { exit } f && /^```/ { n++; if (n == 2) exit; next } f && n == 1' "$R/README.md" 2>/dev/null)
ere_quote() { sed 's/[][\.*^$+?(){}|/]/\\&/g' <<<"$1"; }
# layout_names <path>: the Layout block writes <path> out in full, or <dir>/'s row (and its indented continuation
# lines) has the rest as a word. A path with no directory just has to be a word somewhere in the block.
layout_names() {
  local p=$1 dir rest rows
  local B='(^|[[:space:](,])' E='([[:space:]),]|$)'
  grep -qE -- "$B$(ere_quote "$p")$E" <<<"$layout" && return 0
  [[ "$p" == */* ]] || return 1
  dir=${p%%/*}/ rest=${p#*/}
  rows=$(awk -v d="$dir" '/^[^[:space:]]/ { f = ($1 == d) } f' <<<"$layout")
  grep -qE -- "$B$(ere_quote "$rest")$E" <<<"$rows"
}
shown=""
for p in tools/kit-install.sh tools/kit-enable.sh tools/release-check.sh lib/install/ templates/settings.json \
         templates/repo/ bin/kit-metrics MIGRATION.md; do
  layout_names "$p" && ok || { out=${shown:-$layout}; shown="    (the Layout block is above)"; bad "README's Layout names $p"; }
done
working=$(awk '/^## Working on it/ { f = 1; next } f && /^## / { exit } f' "$R/README.md" 2>/dev/null)
out=$working; has "README's 'Working on it' names release-check.sh" 'release-check\.sh'

# ---- AGENTS.md (R57) -----------------------------------------------------------------------------------------------
agents=$(cat "$R/AGENTS.md" 2>/dev/null)
helpline=$(awk '/header comment doubles as its `--help`/ { f = 1 } f { print } f && /\)\./ { exit }' <<<"$agents")
# shellcheck disable=SC2016  # the backticks are markdown
pairs=$(grep -oE '`[a-z-]+` `[0-9]+,[0-9]+`' <<<"$helpline" | tr -d '`')
for x in kit-info kit-metrics; do
  out=$helpline; grep -qE "^$x [0-9]+,[0-9]+$" <<<"$pairs" && ok || bad "AGENTS.md's --help line names a range for $x"
done
while read -r x range; do
  [[ -n "$x" ]] || continue
  if [[ ! -f "$R/bin/$x" ]]; then out=$helpline; bad "AGENTS.md names a --help range for bin/$x, which exists"; continue; fi
  want=$(sed -n "${range}p" "$R/bin/$x")
  got=$("$R/bin/$x" --help 2>/dev/null); rc=$?
  code "bin/$x --help exits 0" 0
  eq "AGENTS.md's $x range ($range) prints exactly bin/$x --help" "$want" "$got"
done <<<"$pairs"
for t in kit-install.sh kit-enable.sh release-check.sh; do
  out=""; grep -qF -- "$t" <<<"$agents" && ok || bad "AGENTS.md names $t"
done

# ---- a vendored copy skips what isn't shipped ----------------------------------------------------------------------
if (( ! CHILD )); then
  shared_total=$((pass + fail - only_pass - only_fail)) shared_fail=$((fail - only_fail))
  V="$WORK/vendored/core"; mkdir -p "$V"
  if (( VENDORED )); then
    (cd "$R" && tar -cf - --exclude=./MANIFEST --exclude=./docs/specs .) | tar -xf - -C "$V"
  else
    git -C "$R" ls-files -z | grep -zv '^docs/specs/' | (cd "$R" && tar --null --ignore-failed-read -T - -cf - 2>/dev/null) | tar -xf - -C "$V"
  fi
  (cd "$V" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done > "$WORK/MANIFEST" && mv "$WORK/MANIFEST" MANIFEST)
  out=$(ls -A "$V"); [[ -f "$V/MANIFEST" && ! -e "$V/.git" && ! -e "$V/docs/specs" ]] && ok \
    || bad "the vendored-like copy has a MANIFEST, no .git and no docs/specs/"
  child=$(cd "$WORK" && RELEASE_ROOT="$V" RELEASE_FILES_CHILD=1 bash "$SELF" 2>&1); crc=$?
  out=$child
  has "a vendored copy skips the check on the core's own docs/specs/, with a note" '^# SKIP .*docs/specs'
  ctotal=$(sed -n 's/^# tests //p' <<<"$child" | tail -n1) cfail=$(sed -n 's/^# fail //p' <<<"$child" | tail -n1)
  eq "and still runs every other check ($shared_total)" "${ctotal:-none}" "$shared_total"
  eq "with the same verdict on the shipped files ($shared_fail failing)" "${cfail:-none}" "$shared_fail"
  rc=$crc; if (( ${cfail:-1} == 0 )); then code "and exits 0 when they all pass" 0; else code "and exits 1 when one fails" 1; fi
fi
(( skips == 0 )) || echo "# skip $skips"
finish
