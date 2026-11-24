#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0.3.1 T2 (R3, C-17; design §2): the e2e slot brief (`kit-info slots brief e2e`, run by path) lists a library's
# manifests in LC_ALL=C sorted order, whatever order they were created in, and a tree's brief is byte-identical however
# the tree was built. Both forms of the "a library" line are pinned:
#   - the one-line form (at most three manifests): "- Detected: a library (<all of them, space-separated>, no other
#     signal)." with the paths in LC_ALL=C order;
#   - the "N manifests, e.g." form (more than three): "- Detected: a library (N manifests, e.g. <first>, <second>,
#     <third> and N-3 more, no other signal)." with the first three of the LC_ALL=C order.
# Each name set is built at one path twice, files created in reverse order and then in a fixed shuffled order (the
# tree removed in between), on both mocks: tests/mocks/web (one repo) and tests/mocks/workspace (repos under src/*,
# created in the same orders). The expected order is computed here with LC_ALL=C sort, never taken from the code. The
# names mix case and punctuation ('-' '.' '_'), so a locale-aware sort or plain creation order prints them differently,
# and a one-line and an "e.g." set on each mock run under a non-C locale (en_US.UTF-8, when installed; else a # SKIP
# line) and must still print C order.
# `find` order on some filesystems (ext4 hashes names) doesn't follow creation order, so the assertion is always
# "the output is sorted", never "the output differs from creation order". Building each set in two orders covers
# filesystems that list in creation order and those that list newest first. A closing `# note:` says how many trees had
# a raw find order that wasn't already sorted: if that's 0, the order cases can't fail on this filesystem. Where names
# are hashed, two builds of one set list alike, so the byte-identical cases only fail on the other kinds.
# Kits are $WORK copies of the mocks' kit/ without their E2E lines (sf_kit). Synthetic data only. SHOW=1 prints each brief.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=slot-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/slot-fixtures.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX KIT_DIR CORE_HOME
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"

sf_kit "$WORK/kweb" web || exit 2
sf_kit "$WORK/kws" workspace || exit 2
declare -A ADAPTER=([web]="$WORK/kweb/kit/adapter.conf" [ws]="$WORK/kws/kit/adapter.conf")
OTHER_LOCALE=""
lc=$(locale -a 2>/dev/null) || lc=""
if grep -qixE 'en_US\.utf-?8' <<<"$lc"; then OTHER_LOCALE=en_US.UTF-8; fi
trees=0 unsorted_find=0

man_put() {  # man_put <file>: a plain manifest (no web, API, CLI or mobile signal), so the brief says "a library"
  case "${1##*/}" in
    package.json) sf_put "$1" '{"name":"synthetic-lib","version":"0.0.0","private":true}' ;;
    pyproject.toml) sf_put "$1" '[project]' 'name = "synthetic-lib"' 'version = "0.0.0"' ;;
    Cargo.toml) sf_put "$1" '[package]' 'name = "synthetic-lib"' 'version = "0.0.0"' ;;
    go.mod) sf_put "$1" 'module example.invalid/synthetic' ;;
    *) return 2 ;;
  esac
}

order() {  # order <reverse|shuffle> <item>...: the items reversed, or odd positions up then even positions down
  local how=$1 i; shift
  local -a a=("$@")
  case "$how" in
    reverse) for ((i = ${#a[@]} - 1; i >= 0; i--)); do printf '%s\n' "${a[i]}"; done ;;
    shuffle) for ((i = 1; i < ${#a[@]}; i += 2)); do printf '%s\n' "${a[i]}"; done
             for ((i = (${#a[@]} - 1) / 2 * 2; i >= 0; i -= 2)); do printf '%s\n' "${a[i]}"; done ;;
  esac
}

build() {  # build <web|ws> <dir> <reverse|shuffle> <path>...: a fresh tree at <dir>, files made in that order
  local mock=$1 dir=$2 how=$3 p r; shift 3
  local -a ps repos
  rm -rf "$dir" || exit 2
  mapfile -t ps < <(LC_ALL=C sort <<<"$(printf '%s\n' "$@")")
  mapfile -t ps < <(order "$how" "${ps[@]}")
  if [[ $mock == web ]]; then
    new_git "$dir" >/dev/null 2>&1 || exit 2
    mkdir -p "$dir/.kit" || exit 2; : > "$dir/.kit/mock.conf"
  else
    mkdir -p "$dir/.wskit" "$dir/src" || exit 2
    printf 'BASE_BRANCH=main\n' > "$dir/.wskit/kit.conf"
    mapfile -t repos < <(for p in "${ps[@]}"; do r=${p#src/}; printf '%s\n' "${r%%/*}"; done | awk '!seen[$0]++')
    for r in "${repos[@]}"; do new_git "$dir/src/$r" >/dev/null 2>&1 || exit 2; done
  fi
  for p in "${ps[@]}"; do man_put "$dir/$p" || exit 2; done
}

find_order() {  # find_order <web|ws> <dir>: the manifests in the order a plain walk meets them (repos in glob order)
  local mock=$1 dir=$2 r f
  local -a roots=("$dir")
  [[ $mock == ws ]] && roots=("$dir"/src/*)
  for r in "${roots[@]}"; do
    while IFS= read -r -d '' f; do printf '%s\n' "${f#"$dir"/}"; done < <(find "$r" -mindepth 1 -maxdepth 4 \
      \( -type d -name .git -prune \) -o \( -type f \( -name package.json -o -name pyproject.toml -o -name Cargo.toml \
      -o -name go.mod \) -print0 \))
  done
}

brief_to() {  # brief_to <web|ws> <dir> <file> [<locale>]: the brief's stdout into <file>; rc is its exit code
  local mock=$1 dir=$2 file=$3 loc=${4:-}
  if [[ -n "$loc" ]]; then
    (cd "$dir" && LC_ALL=$loc KIT_ADAPTER="${ADAPTER[$mock]}" "$KI" slots brief e2e) > "$file" 2> "$file.err"
  else
    (cd "$dir" && KIT_ADAPTER="${ADAPTER[$mock]}" "$KI" slots brief e2e) > "$file" 2> "$file.err"
  fi
  rc=$?
  if (( SHOW )); then printf '\n== %s\n' "$file"; cat "$file" "$file.err"; fi
}

expect_line() {  # expect_line <path>...: the "a library" line for these manifests, from their LC_ALL=C order
  local -a s
  mapfile -t s < <(LC_ALL=C sort <<<"$(printf '%s\n' "$@")")
  if (( ${#s[@]} > 3 )); then
    printf -- '- Detected: a library (%d manifests, e.g. %s, %s, %s and %d more, no other signal).' \
      "${#s[@]}" "${s[0]}" "${s[1]}" "${s[2]}" "$(( ${#s[@]} - 3 ))"
  else
    printf -- '- Detected: a library (%s, no other signal).' "${s[*]}"
  fi
}

check_set() {  # check_set <web|ws> <name> <locale or ""> <path>...: both builds sorted, and byte-identical
  local mock=$1 name=$2 loc=$3 how want got fo so form; shift 3
  local dir="$WORK/t/$mock-$name" res="$WORK/out/$mock-$name"
  mkdir -p "$WORK/out" || exit 2
  want=$(expect_line "$@")
  form="one-line"; (( $# > 3 )) && form="N manifests"
  so=$(LC_ALL=C sort <<<"$(printf '%s\n' "$@")")
  for how in reverse shuffle; do
    build "$mock" "$dir" "$how" "$@"
    trees=$((trees + 1))
    fo=$(find_order "$mock" "$dir")
    [[ "$fo" != "$so" ]] && unsorted_find=$((unsorted_find + 1))
    brief_to "$mock" "$dir" "$res.$how" "$loc"
    out=$(cat "$res.$how.err")
    code "$mock $name ($how): the brief exits 0" 0
    got=$(grep -E '^- Detected: a library \(' "$res.$how" || true)
    out="raw find order: $(tr '\n' ' ' <<<"$fo")"
    if [[ "$got" == "$want" ]]; then ok
    else out+=$'\n'"got:    $got"$'\n'"wanted: $want"; bad "$mock $name ($how, ${loc:-default locale}): the $form line lists the manifests in LC_ALL=C order"; fi
  done
  if cmp -s "$res.reverse" "$res.shuffle"; then ok
  else out=$(diff "$res.reverse" "$res.shuffle"); bad "$mock $name: built in reverse and in shuffled order, the brief is byte-identical"; fi
}

# One-line form: three manifests each. C order puts upper case before lower case, and '-' < '.' < '_'.
WEB_F1=(pyproject.toml Lib/package.json lib/Cargo.toml)
WEB_F2=(zz/go.mod B/package.json a/pyproject.toml)
WEB_F3=(pkg_a/Cargo.toml pkg-b/package.json pkg.c/go.mod)
# "N manifests, e.g." form: more than three each.
WEB_M1=(packages/zeta/package.json packages/Alpha/package.json packages/mid/Cargo.toml go.mod Tools/pyproject.toml
  apps/x/package.json apps/X/go.mod)
WEB_M2=(z/package.json y/package.json x/package.json Y/Cargo.toml a-b/go.mod a_b/pyproject.toml)
# The workspace: the same shapes spread over repos under src/, so repo order and in-repo order both count.
WS_F1=(src/zed/pyproject.toml src/Api/package.json src/api/Cargo.toml)
WS_F2=(src/web/zz/go.mod src/web/B/package.json src/Core/a/pyproject.toml)
WS_F3=(src/pkg_a/Cargo.toml src/pkg-b/package.json src/pkg.c/go.mod)
WS_F4=(src/lib/pyproject.toml src/lib/Lib/package.json src/lib/lib/Cargo.toml)
WS_M1=(src/web/package.json src/Web/package.json src/api/Cargo.toml src/api/tools/go.mod src/zz/pyproject.toml
  src/a-b/package.json src/a_b/go.mod)
WS_M2=(src/one/z/package.json src/one/y/package.json src/two/x/package.json src/Two/Cargo.toml src/one/go.mod)

check_set web f1 "" "${WEB_F1[@]}"
check_set web f2 "" "${WEB_F2[@]}"
check_set web f3 "" "${WEB_F3[@]}"
check_set web m1 "" "${WEB_M1[@]}"
check_set web m2 "" "${WEB_M2[@]}"
check_set ws f1 "" "${WS_F1[@]}"
check_set ws f2 "" "${WS_F2[@]}"
check_set ws f3 "" "${WS_F3[@]}"
check_set ws f4 "" "${WS_F4[@]}"
check_set ws m1 "" "${WS_M1[@]}"
check_set ws m2 "" "${WS_M2[@]}"
if [[ -n "$OTHER_LOCALE" ]]; then
  check_set web f1-loc "$OTHER_LOCALE" "${WEB_F1[@]}"
  check_set web m1-loc "$OTHER_LOCALE" "${WEB_M1[@]}"
  check_set ws f1-loc "$OTHER_LOCALE" "${WS_F1[@]}"
  check_set ws m1-loc "$OTHER_LOCALE" "${WS_M1[@]}"
else
  printf '# SKIP the non-C locale cases: no en_US.UTF-8 locale here\n'
fi

printf '# note: %d of %d trees had a raw find order that was not already LC_ALL=C sorted\n' "$unsorted_find" "$trees"
finish
