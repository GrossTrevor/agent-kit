#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# The backlog's seed (core-0-7-0-backlog T9, IB-12.1: R26-R29; design §7 and §11; plan.md T9 and Needs attention 3, 4).
# It reads $CORE/docs/specs/ and $CORE/docs/proposals/, never the current directory's, and needs no git history.
#   0. In a vendored copy (a MANIFEST at $CORE, or $CORE not its own git top level) docs/specs/ isn't shipped
#      (.gitattributes: export-ignore), so it prints "# SKIP docs/specs/ isn't shipped in a release" and finishes with
#      0 tests, as tests/test-release-files.sh does. It proves that once, on a copy in $WORK with a MANIFEST and no
#      docs/specs/.
#   1. docs/specs/core-0-7-0-backlog/seed.tsv: line 1 is a "#" header, and every other line is one entry, six
#      tab-separated non-blank fields: kind, size, target, source, title, text. Kinds and sizes are R5's. Titles are at
#      most 120 characters (counted in bytes, as an add counts them under LC_ALL=C) and unique as R7 normalises them
#      (case, runs of white space). No field starts with "### " or holds a carriage return. The file ends with a
#      newline (the lead's read loop drops an unterminated last line). The roadmap's lines come first (plan.md T9).
#   2. The k-th data line of seed.tsv is entry B-k of docs/specs/backlog.md, with the same kind, size, target, source
#      and title, read with `kit-status backlog list --status all --json` on a scratch repo for the web mock holding a
#      copy of the file. Entries after the seed's are allowed (R34's filings).
#   3. R26, R27: every open row ("- [ ] <id> ...") under ## v0.8.0, ## v0.9.0, ## v0.10.0, ## v1.0.0 and ## v1.x of
#      docs/specs/roadmap-1-0/tasks.md ends with " (B-<n>)". Seed line n (so B-<n>) has source "roadmap-1-0 <id>", that
#      heading's version as its target, the row's size in roadmap-1-0/plan.md's Task index ("?" when it has none), and
#      kind "idea" for an IA- or IB- row, "follow-up" or "limit" for any other. A ticked row there that names a B-id is
#      held to the same. Every seed line with a "roadmap-1-0 <id>" source is named by that row.
#      No open row before ## v0.8.0 names a B-id. A ticked one may: a release ticks a row naming the entry that took
#      its rest (D-5 B: IB-12's row, naming /triage's). No two rows name the same B-id.
#   4. R28, found by the seed's source field: "campaign core-0-7-0 D-7 A" twice (targets none and v0.8.0);
#      "core-0-7-0-backlog D-5 B" once, target v0.8.0, naming triage; "core-0-7-0-backlog D-3 A" once, naming the
#      reconcile; "core-0-7-0-backlog out of scope" five times; "core-0-7-0-overstreet evidence" once, kind follow-up,
#      naming `set +f`.
#   5. R29: docs/proposals/core-0-4-0-followups.md and capability-slots-followups.md each have, within their first five
#      lines, one line starting "**Backlog:** " that names every numbered item ("1." to the last) once, as
#      "<n>. <what>" (or "<n>: <what>", or "item <n>. <what>"), separated by ";", with an optional final ".":
#        **Backlog:** 1. K-1; 2. K-2; 3. fixed in core-0-6-2 T19 (`tests/test-slots-followups.sh`).
#      <what> is a B-<n> whose source is "docs/proposals/<file> item <n>", a roadmap row id (optionally after
#      "roadmap " or "row "), or "fixed in <where>". A seed line with such a source is the B-id its item names.
#   6. kit-status --check on that scratch repo, with the copy of backlog.md: a CHECK line and no "MISMATCH  backlog:" line.
# Before the lead's adds (plan.md T9's steps) only 2 and 6 fail, each saying backlog.md isn't there yet.
# Synthetic data only: the scratch repo is built in $WORK. SHOW=1 prints the scratch commands' output, KEEP=1 keeps
# the scratch tree.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE

# ---- 0. a vendored copy skips ---------------------------------------------------------------------------------------
R=$(cd "$CORE" && pwd -P) || { echo "Bail out! $CORE isn't a directory"; exit 2; }
top=$(git -C "$R" rev-parse --show-toplevel 2>/dev/null) && top=$(cd "$top" && pwd -P)
if [[ -f "$R/MANIFEST" || "$top" != "$R" ]]; then
  echo "# SKIP docs/specs/ isn't shipped in a release"
  finish; exit
fi

V="$WORK/vendored/core"
mkdir -p "$V/tests" "$V/docs/proposals"
cp "$CORE/tests/lib.sh" "$SELF" "$V/tests/" && cp "$CORE/VERSION" "$V/" && : > "$V/MANIFEST" \
  || { echo "Bail out! the vendored-like copy"; exit 2; }
out=$(ls -A "$V"); [[ -f "$V/MANIFEST" && ! -e "$V/.git" && ! -e "$V/docs/specs" ]] && ok \
  || bad "the vendored-like copy has a MANIFEST, no .git and no docs/specs/"
out=$(cd "$WORK" && bash "$V/tests/$(basename "$SELF")" 2>&1); rc=$?
has "a vendored copy prints the SKIP note" "^# SKIP docs/specs/ isn't shipped in a release$"
has "and finishes with 0 tests" '^# tests 0$'
hasnt "and fails nothing" '^not ok'
code "and exits 0" 0

# ---- helpers ----------------------------------------------------------------------------------------------------------
SP="$R/docs/specs"
SEED="$SP/core-0-7-0-backlog/seed.tsv" BLF="$SP/backlog.md"
RT="$SP/roadmap-1-0/tasks.md" RP="$SP/roadmap-1-0/plan.md"
FUS=("$R/docs/proposals/core-0-4-0-followups.md" "$R/docs/proposals/capability-slots-followups.md")
LATER="v0.8.0 v0.9.0 v0.10.0 v1.0.0 v1.x"
KS="$CORE/bin/kit-status"
none() {  # none <label> <problems>: passes when there are none, else prints them
  if [[ -z "$2" ]]; then ok; else out=$2; bad "$1"; fi
}
F=()
split_tsv() {  # split_tsv <line>: its tab-separated fields into F, empty fields kept
  local s=$1; F=()
  while [[ "$s" == *$'\t'* ]]; do F+=("${s%%$'\t'*}"); s=${s#*$'\t'}; done
  F+=("$s")
}
blank() { [[ -z "${1//[[:space:]]/}" ]]; }
trim() { local s=$1; s=${s#"${s%%[![:space:]]*}"}; s=${s%"${s##*[![:space:]]}"}; printf '%s' "$s"; }

# ---- 1. seed.tsv ------------------------------------------------------------------------------------------------------
S_KIND=() S_SIZE=() S_TARGET=() S_SOURCE=() S_TITLE=() NSEED=0
if [[ -f "$SEED" ]]; then
  ok
  SL=(); mapfile -t SL < "$SEED"
  out=${SL[0]:-}; [[ "${SL[0]:-}" == '#'* ]] && ok || bad "seed.tsv's first line is a '#' header"
  out=""; [[ -s "$SEED" && -z "$(tail -c1 "$SEED")" ]] && ok \
    || bad "seed.tsv ends with a newline (the lead's read loop drops an unterminated last line)"
  NSEED=$(( ${#SL[@]} > 0 ? ${#SL[@]} - 1 : 0 ))
  out="$NSEED data lines"; (( NSEED > 0 )) && ok || bad "seed.tsv has data lines"
  pf="" pk="" pz="" pt="" pu="" ph="" po="" other=0
  declare -A NT=()
  for (( k = 1; k <= NSEED; k++ )); do
    l=${SL[k]} at="line $((k + 1)) (B-$k)"
    split_tsv "$l"
    if (( ${#F[@]} != 6 )); then pf+="$at: ${#F[@]} fields: $l"$'\n'
    else for f in "${F[@]}"; do blank "$f" && { pf+="$at: a blank field: $l"$'\n'; break; }; done; fi
    [[ "$l" == *$'\r'* ]] && pf+="$at: a carriage return"$'\n'
    for f in "${F[@]}"; do [[ "$f" == '### '* ]] && ph+="$at: a field starts with '### ': $f"$'\n'; done
    S_KIND[k]=${F[0]:-} S_SIZE[k]=${F[1]:-} S_TARGET[k]=${F[2]:-} S_SOURCE[k]=${F[3]:-} S_TITLE[k]=${F[4]:-}
    case "${S_KIND[k]}" in follow-up|idea|kit-issue|limit) ;; *) pk+="$at: kind '${S_KIND[k]}'"$'\n' ;; esac
    case "${S_SIZE[k]}" in S|M|L|'?') ;; *) pz+="$at: size '${S_SIZE[k]}'"$'\n' ;; esac
    t=${S_TITLE[k]}
    (( ${#t} <= 120 )) || pt+="$at: ${#t} bytes: $t"$'\n'
    read -r -a w <<<"${t,,}"; nt="${w[*]}"
    if [[ -n "$nt" ]]; then
      [[ -n "${NT[$nt]:-}" ]] && pu+="$at: the same title as B-${NT[$nt]}: $t"$'\n'
      NT[$nt]=$k
    fi
    if [[ "${S_SOURCE[k]}" == 'roadmap-1-0 '* ]]; then (( other )) && po+="$at: a roadmap line after the others: ${S_SOURCE[k]}"$'\n'
    else other=1; fi
  done
  none "every seed line has six tab-separated non-blank fields" "$pf"
  none "every seed kind is R5's (follow-up, idea, kit-issue, limit)" "$pk"
  none "every seed size is R5's (S, M, L, ?)" "$pz"
  none "every seed title is at most 120 characters" "$pt"
  none "seed titles are unique (as R7 normalises them)" "$pu"
  none "no seed field starts with '### ' (R6)" "$ph"
  none "the roadmap's rows come first in the seed (plan.md T9)" "$po"
else
  out="no $SEED"; bad "docs/specs/core-0-7-0-backlog/seed.tsv exists (T9's implementer writes it)"
fi

# ---- 2. and 6. backlog.md: the seed's entries, and --check ------------------------------------------------------------
declare -A BJSRC=()
BL_OK=0
if [[ -f "$BLF" ]]; then
  ok
  ROOT="$WORK/web"
  new_git "$ROOT"; mkdir -p "$ROOT/.kit" "$ROOT/docs/specs"
  printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; printf '.agent/\n' >> "$ROOT/.git/info/exclude"
  cp "$BLF" "$ROOT/docs/specs/backlog.md" || { echo "Bail out! copying backlog.md"; exit 2; }
  ks() { out=$(cd "$ROOT" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$KS" "$@" 2>"$WORK/ks.err"); rc=$?
         if (( SHOW )); then printf '\n$ kit-status %s\n%s\n%s\nexit %s\n' "$*" "$out" "$(cat "$WORK/ks.err")" "$rc"; fi; }
  ks backlog list --status all --json
  bj=$out
  code "kit-status backlog list --status all --json reads backlog.md" 0
  if jq -e 'type == "array"' >/dev/null 2>&1 <<<"$bj"; then
    ok; BL_OK=1
    src=$(jq -r '.[] | "\(.num)\t\(.source)"' <<<"$bj") || { echo "Bail out! jq on the list"; exit 2; }
    while IFS=$'\t' read -r n s; do [[ -n "$n" ]] && BJSRC[$n]=$s; done <<<"$src"
  else out=$bj; bad "backlog list --json prints an array"; fi
  if (( BL_OK && NSEED > 0 )); then
    seedj=$(jq -R -s '
      split("\n") | .[1:] | map(select(. != "") | split("\t")
        | {kind: .[0], size: .[1], target: .[2], source: .[3], title: .[4]})
      | to_entries | map(.value + {num: (.key + 1)})' "$SEED") || { echo "Bail out! jq on seed.tsv"; exit 2; }
    diffs=$(jq -r --argjson s "$seedj" '
      (map({key: (.num | tostring), value: .}) | from_entries) as $b
      | $s[] | . as $e | $b[$e.num | tostring] as $x
      | if $x == null then "B-\($e.num): not in backlog.md (seed line \($e.num + 1): \($e.title))"
        else (["kind", "size", "target", "source", "title"][] | select($x[.] != $e[.])
              | "B-\($e.num): \(.) is \"\($x[.])\" in backlog.md, \"\($e[.])\" in seed.tsv")
        end' <<<"$bj") || { echo "Bail out! jq comparing the seed"; exit 2; }
    none "seed.tsv's line k is backlog.md's B-k, with the same kind, size, target, source and title ($NSEED lines)" "$diffs"
  fi
  ks --check
  has "kit-status --check runs on the copy of backlog.md" '^CHECK: '
  hasnt "kit-status --check finds no problem in the seeded backlog.md" '^MISMATCH +backlog:'
else
  out="no $BLF"
  bad "docs/specs/backlog.md doesn't exist yet: the lead writes it with one kit-status backlog add per seed.tsv line (plan.md T9's steps)"
  out="no $BLF"
  bad "seed.tsv's line k is backlog.md's B-k: can't be checked until docs/specs/backlog.md exists"
  out="no $BLF"
  bad "kit-status --check on the seeded backlog: there's no docs/specs/backlog.md to check yet"
fi

# ---- 3. R26, R27: the roadmap's rows ----------------------------------------------------------------------------------
declare -A PSIZE=() ALLIDS=() ROWB=() SEENB=() COUNT=()
idx=$(awk '/^## / { on = ($0 == "## Task index"); next } on && /^\| [^ |]+ \| [^ |]+ \|/ { print $2 "\t" $4 }' "$RP")
out=$idx; [[ -n "$idx" ]] && ok || bad "roadmap-1-0/plan.md has a Task index"
while IFS=$'\t' read -r id sz; do [[ -n "$id" ]] && PSIZE[$id]=$sz; done <<<"$idx"
rows=$(awk '
  /^## / { h = substr($0, 4); if (h == "v0.8.0") later = 1; next }
  /^- \[[ xX]\] / {
    st = (substr($0, 4, 1) == " ") ? "open" : "done"; id = substr($0, 7); sub(/ .*/, "", id)
    suf = "-"; if (match($0, / \(B-[0-9]+\)$/)) suf = substr($0, RSTART + 4, RLENGTH - 5)
    all = ""; s = $0
    while (match(s, /\(B-[0-9]+\)/)) { all = all (all == "" ? "" : " ") substr(s, RSTART + 3, RLENGTH - 4); s = substr(s, RSTART + RLENGTH) }
    if (all == "") all = "-"
    printf "%s\t%s\t%s\t%s\t%s\t%s\n", (later ? "later" : "earlier"), h, st, id, suf, all
  }' "$RT")
out=$rows; [[ -n "$rows" ]] && ok || bad "roadmap-1-0/tasks.md has rows"
for v in $LATER; do
  out=""; grep -qxF -- "## $v" "$RT" && ok || bad "roadmap-1-0/tasks.md has a ## $v heading"
  COUNT[$v]=0
done
p26="" pe="" pd=""
while IFS=$'\t' read -r grp h st id suf all; do
  [[ -n "$grp" ]] || continue
  ALLIDS[$id]=1
  [[ "$suf" == - ]] && suf=""; [[ "$all" == - ]] && all=""
  for b in $all; do
    [[ -n "${SEENB[$b]:-}" ]] && pd+="B-$b: named by ${SEENB[$b]} and $id"$'\n'
    SEENB[$b]=$id
  done
  if [[ "$grp" == earlier ]]; then
    [[ "$st" == open && -n "$all" ]] && pe+="## $h: open row $id names B-${all// /, B-}"$'\n'
    continue
  fi
  [[ " $LATER " == *" $h "* ]] || continue
  [[ "$st" == open ]] && COUNT[$h]=$(( COUNT[$h] + 1 ))
  if [[ -z "$suf" ]]; then
    [[ "$st" == open ]] && p26+="## $h: $id doesn't end with ' (B-<n>)'"$'\n'
    continue
  fi
  ROWB[$id]=$suf
  if (( suf < 1 || suf > NSEED )); then p26+="## $h: $id names B-$suf, which isn't a line of seed.tsv ($NSEED lines)"$'\n'; continue; fi
  want_size=${PSIZE[$id]:-?}
  [[ "${S_SOURCE[suf]}" == "roadmap-1-0 $id" ]] || p26+="$id (B-$suf): source '${S_SOURCE[suf]}', wanted 'roadmap-1-0 $id'"$'\n'
  [[ "${S_TARGET[suf]}" == "$h" ]] || p26+="$id (B-$suf): target '${S_TARGET[suf]}', wanted '$h'"$'\n'
  [[ "${S_SIZE[suf]}" == "$want_size" ]] || p26+="$id (B-$suf): size '${S_SIZE[suf]}', wanted '$want_size' (plan.md's Task index)"$'\n'
  if [[ "$id" == IA-* || "$id" == IB-* ]]; then
    [[ "${S_KIND[suf]}" == idea ]] || p26+="$id (B-$suf): kind '${S_KIND[suf]}', wanted 'idea'"$'\n'
  else
    [[ "${S_KIND[suf]}" == follow-up || "${S_KIND[suf]}" == limit ]] \
      || p26+="$id (B-$suf): kind '${S_KIND[suf]}', wanted 'follow-up' or 'limit'"$'\n'
  fi
done <<<"$rows"
none "R26: every open row from ## v0.8.0 to ## v1.x ends with its B-id, whose seed line has its source, target, size and kind" "$p26"
none "R27: no open row before ## v0.8.0 names a B-id" "$pe"
none "no two roadmap rows name the same B-id" "$pd"
po=""
for (( k = 1; k <= NSEED; k++ )); do
  [[ "${S_SOURCE[k]}" == 'roadmap-1-0 '* ]] || continue
  id=${S_SOURCE[k]#roadmap-1-0 }
  [[ "${ROWB[$id]:-}" == "$k" ]] || po+="B-$k (source roadmap-1-0 $id): the row names '${ROWB[$id]:-nothing}' under ## v0.8.0 to ## v1.x"$'\n'
done
none "every seed line with a roadmap source is named by its row" "$po"
counts=""; for v in $LATER; do counts+=" $v ${COUNT[$v]},"; done
echo "# open roadmap rows:${counts%,}"

# ---- 4. R28: the other entries, by source -----------------------------------------------------------------------------
by_source() {  # by_source <source>: the seed's line numbers with exactly that source, space-separated
  local k r=""; for (( k = 1; k <= NSEED; k++ )); do [[ "${S_SOURCE[k]}" == "$1" ]] && r+="$k "; done; printf '%s' "${r% }"
}
seed_line() { printf '%s' "${SL[$1]:-}"; }
words() { local -a a; read -r -a a <<<"$1"; echo "${#a[@]}"; }
ks_=$(by_source 'campaign core-0-7-0 D-7 A')
out="lines: ${ks_:-none}"; [[ "$(words "$ks_")" == 2 ]] && ok || bad "R28: two seed lines with source 'campaign core-0-7-0 D-7 A'"
tg=""; for k in $ks_; do tg+="${S_TARGET[k]} "; done
out="targets: $tg"; [[ "$(tr ' ' '\n' <<<"$tg" | sed '/^$/d' | LC_ALL=C sort | tr '\n' ' ')" == "none v0.8.0 " ]] && ok \
  || bad "R28: D-7 A's two entries have targets none and v0.8.0"
ks_=$(by_source 'core-0-7-0-backlog D-5 B')
out="lines: ${ks_:-none}"; [[ "$(words "$ks_")" == 1 ]] && ok || bad "R28: one seed line with source 'core-0-7-0-backlog D-5 B' (/triage)"
if [[ "$(words "$ks_")" == 1 ]]; then
  out=$(seed_line "$ks_")
  [[ "${S_TARGET[ks_]}" == v0.8.0 ]] && ok || bad "R28: the /triage entry's target is v0.8.0"
  grep -qi 'triage' <<<"$out" && ok || bad "R28: the D-5 B entry names triage"
fi
ks_=$(by_source 'core-0-7-0-backlog D-3 A')
out="lines: ${ks_:-none}"; [[ "$(words "$ks_")" == 1 ]] && ok || bad "R28: one seed line with source 'core-0-7-0-backlog D-3 A' (the reconcile)"
if [[ "$(words "$ks_")" == 1 ]]; then
  out=$(seed_line "$ks_"); grep -qi 'reconcil' <<<"$out" && ok || bad "R28: the D-3 A entry is the reconcile"
fi
ks_=$(by_source 'core-0-7-0-backlog out of scope')
out="lines: ${ks_:-none}"; [[ "$(words "$ks_")" == 5 ]] && ok \
  || bad "R28: five seed lines with source 'core-0-7-0-backlog out of scope' (requirements.md's other *entry* items)"
ks_=$(by_source 'core-0-7-0-overstreet evidence')
out="lines: ${ks_:-none}"; [[ "$(words "$ks_")" == 1 ]] && ok || bad "R28: one seed line with source 'core-0-7-0-overstreet evidence' (the S2b nit)"
if [[ "$(words "$ks_")" == 1 ]]; then
  out=$(seed_line "$ks_")
  [[ "${S_KIND[ks_]}" == follow-up ]] && ok || bad "R28: the S2b nit's kind is follow-up"
  grep -qF 'set +f' <<<"$out" && ok || bad "R28: the S2b nit names set +f"
fi

# ---- 5. R29: the follow-ups files' Backlog lines ----------------------------------------------------------------------
re_item='^(item )?([0-9]+)[.:] +(.+)$'
re_b='^B-([0-9]+)([ ,(].*)?$'
re_row='^(roadmap )?(row )?([A-Z]+-[0-9]+(\.[0-9]+)*)([ ,(].*)?$'
re_fixed='^fixed in [^[:space:]]'
for f in "${FUS[@]}"; do
  base=${f##*/}
  if [[ ! -f "$f" ]]; then out=""; bad "R29: docs/proposals/$base exists"; continue; fi
  h5=$(head -n 5 "$f")
  bline=$(grep -m1 -E '^\*\*Backlog:\*\* ' <<<"$h5")
  out=$h5; [[ -n "$bline" ]] && ok || { bad "R29: $base has a '**Backlog:** ' line within its first five lines"; continue; }
  nums=$(sed -nE 's/^([0-9]+)\. .*/\1/p' "$f")
  last=0; for n in $nums; do (( n > last )) && last=$n; done
  out=$nums; (( last > 0 )) && ok || bad "R29: $base has numbered items"
  content=${bline#'**Backlog:** '}; content=${content%.}
  IFS=';' read -r -a segs <<<"$content"
  declare -A GOT=() FUB=()
  p=""
  for seg in "${segs[@]}"; do
    seg=$(trim "$seg")
    if [[ ! "$seg" =~ $re_item ]]; then p+="'$seg': doesn't start with an item number ('<n>. ')"$'\n'; continue; fi
    n=${BASH_REMATCH[2]} r=${BASH_REMATCH[3]}; r=${r%.}
    [[ -n "${GOT[$n]:-}" ]] && p+="item $n is named twice"$'\n'
    GOT[$n]=1
    (( n >= 1 && n <= last )) || p+="item $n: the file's items are 1 to $last"$'\n'
    if [[ "$r" =~ $re_b ]]; then
      b=${BASH_REMATCH[1]} want="docs/proposals/$base item $n"
      if (( b >= 1 && b <= NSEED )); then got=${S_SOURCE[b]}
      elif [[ -n "${BJSRC[$b]+x}" ]]; then got=${BJSRC[$b]}
      else p+="item $n: B-$b is neither a seed line nor in backlog.md"$'\n'; continue; fi
      [[ "$got" == "$want" ]] || p+="item $n: B-$b's source is '$got', wanted '$want'"$'\n'
      FUB[$n]=$b
    elif [[ "$r" =~ $re_row ]]; then
      id=${BASH_REMATCH[3]}
      [[ -n "${ALLIDS[$id]:-}" ]] || p+="item $n: $id isn't a row of roadmap-1-0/tasks.md"$'\n'
    elif [[ ! "$r" =~ $re_fixed ]]; then
      p+="item $n: '$r' is neither a B-<n>, a roadmap row id nor 'fixed in <where>'"$'\n'
    fi
  done
  for (( n = 1; n <= last; n++ )); do [[ -n "${GOT[$n]:-}" ]] || p+="item $n isn't named"$'\n'; done
  for (( k = 1; k <= NSEED; k++ )); do
    [[ "${S_SOURCE[k]}" == "docs/proposals/$base item "* ]] || continue
    n=${S_SOURCE[k]##* }
    [[ "${FUB[$n]:-}" == "$k" ]] || p+="B-$k (source ${S_SOURCE[k]}): item $n names '${FUB[$n]:-something else}'"$'\n'
  done
  unset GOT FUB
  none "R29: $base's Backlog line names each of its $last items with a B-id, a roadmap row or 'fixed in <where>'" "$p"
done

finish
