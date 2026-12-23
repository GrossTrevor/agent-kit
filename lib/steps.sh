#!/usr/bin/env bash
# lib/steps.sh (user-steps T1, R12-R15): the checker and the emitters for copy-ready steps (CORE-RULES, Copy-ready steps).
# Sourced, never run. Sourcing defines the functions below, STEPS_N (the last step number emitted) and STEPS_HEADER_ERE,
# and nothing else; calling a function leaves nothing behind but STEPS_N. Needs only bash and the awk and coreutils the
# core already uses. A step list looks like this (docs/specs/user-steps/design.md has the full format):
#
#   ---
#
#   **Step 1 — Push the ship branch** (expect: what you'll see)     (the dash is an em dash, U+2014)
#   ```bash
#   git push -u origin ship/x
#   ```
#
#   ---
#
# steps_lint [--generated] <file|->  exit 0 and silent on a conforming input; else "<line>: <problem>" lines on stdout
#                                    and exit 1. --generated (the morning report's lists) allows several lines and
#                                    `#` lines in a block; a `$ ` prompt is still refused.
# steps_count <file|->               how many lines match STEPS_HEADER_ERE (0 when none)
# steps_reset                        STEPS_N=0: call at the start of each numbered list
# steps_step [--suffix <text>] <title> [<prose>...]
#                                    prints "", "---", "", the header for step STEPS_N+1 (`*` stripped from the title,
#                                    <text> after the closing `**`), then each prose line
# steps_body <lang>                  prints a <lang> fence (bash or text) around stdin
# steps_end                          prints "", "---", "": closes the list
# steps_from_template <tpl> <slug> <title> <ship> <base> <evidence|-> <repo> <unit>  a template as steps; 2 if no file
# The emitters keep STEPS_N in the caller's shell, so call them directly, never inside $(...).
#
# The checker is one awk program under LC_ALL=C, so the em dash matches as bytes in any locale. The pattern reaches awk
# through the environment, because -v would process its backslashes.

STEPS_HEADER_ERE='^\*\*Step ([1-9][0-9]*) — [^*]+\*\*( .*)?$'
STEPS_N=${STEPS_N:-0}

steps_lint() {
  local gen=0 file=""
  while (( $# )); do
    case $1 in
      --generated) gen=1 ;;
      *) file=$1 ;;
    esac
    shift
  done
  [[ -n "$file" ]] || { echo "usage: steps_lint [--generated] <file|->" >&2; return 2; }
  LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk -v gen="$gen" '
    function trim(s) { sub(/[ \t\r]+$/, "", s); return s }
    function runlen(s,   n) { n = 0; while (substr(s, n + 1, 1) == bt) n++; return n }
    function prob(n, msg) { print n ": " msg; bad = 1 }
    function sprob(msg) { prob(NR, "step " cur ": " msg) }
    BEGIN { ere = ENVIRON["STEPS_ERE"]; bt = sprintf("%c", 96); st = "out"; prevblank = 1; cur = 0; bad = 0 }
    {
      pblank = prevblank; plast = lastnb
      blank = ($0 ~ /^[ \t\r]*$/); prevblank = blank
      if (!blank) lastnb = trim($0)
      t = trim($0)
      if (st == "ign") {
        if (runlen(t) >= mlen && runlen(t) == length(t)) st = "out"
        next
      }
      if (st == "fence") {
        if (runlen(t) >= mlen && runlen(t) == length(t)) {
          if (nb == 0) sprob("empty block")
          st = "after"
        } else {
          nb++
          if (nb > 1 && !gen) sprob("more than one line")
          if ($0 ~ /^\$( |$)/) sprob("a $ prompt")
          if (!gen && $0 ~ /^[ \t]*#/) sprob("a # comment")
        }
        next
      }
      if (runlen($0) >= 3) {
        if (st == "out") { st = "ign"; mlen = runlen($0); openline = NR; next }
        if (st == "head" || st == "prose") {
          mlen = runlen($0); lang = trim(substr($0, mlen + 1))
          if (lang != "bash" && lang != "text") sprob("fence must be bash or text")
          st = "fence"; nb = 0; openline = NR; next
        }
      }
      if ($0 ~ ere) {
        split(substr($0, 8), parts, " "); num = parts[1] + 0
        if (plast != "---") prob(NR, "no --- before step " num)
        if (num != cur + 1) prob(NR, "step " num ": expected step " (cur + 1))
        cur = num; st = "head"; next
      }
      if (st == "out" && index($0, "**Step ") == 1) { prob(NR, "malformed step header"); next }
      if (t == "---") {
        if (!pblank) prob(NR, "no blank line before ---")
        if (st == "head") sprob("neither a block nor what to do")
        st = "out"; next
      }
      if (blank) next
      if (st == "head") st = "prose"
      else if (st == "after") sprob("text after the block")
    }
    END {
      if (st == "fence" || st == "ign") prob(openline, "unclosed fence")
      else if (st == "head" || st == "prose" || st == "after") prob(NR, "no --- after the last step")
      exit bad
    }
  ' "$file"
}

steps_count() {
  [[ $# -ge 1 ]] || { echo "usage: steps_count <file|->" >&2; return 2; }
  LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk '
    BEGIN { ere = ENVIRON["STEPS_ERE"] }
    $0 ~ ere { n++ }
    END { print n + 0 }
  ' "$1"
}

steps_reset() {
  STEPS_N=0
}

steps_step() {
  local title line suffix=""
  if [[ ${1-} == --suffix ]]; then suffix=" ${2-}"; shift $(( $# > 1 ? 2 : 1 )); fi
  title=${1-}
  (( $# == 0 )) || shift
  STEPS_N=$((STEPS_N + 1))
  printf '\n---\n\n**Step %d — %s**%s\n' "$STEPS_N" "${title//\*/}" "$suffix"
  for line in "$@"; do printf '%s\n' "$line"; done
}

steps_body() {
  printf '\140\140\140%s\n' "${1-}"
  cat
  printf '\140\140\140\n'
}

steps_end() {
  printf '\n---\n\n'
}

# The morning-actions template syntax (ADAPTER.md, "Reviews"), filled in, as steps: text for the human; nothing runs it.
# A `step: <title>` line starts a step (an empty title takes the default one), a `note: <text>` line is prose (the
# step's, or, in a workspace, before the first step, held and printed under that step's header; in a single repo it is
# the caller's section's), and any other line is a command line of the current step. A step with no commands and no
# note gets a line saying to do it by hand. A template with no `step:` line is one step with the default title.
# The caller strips ANSI sequences from <title>; quotes, $, backticks and backslashes go here.
# Usage: steps_from_template <tpl> <slug> <title> <ship> <base> <evidence or -> <repo> <review unit> [<notes> [<units>
#   [<pass>]]]
# <notes> is the run's notes, `KEY<US>text` records joined by <RS>; missing means none. {{NOTE_KEY}} is the text,
# `printf %q`'d on a command line and stripped of quotes, $, backticks, backslashes and * on a step or note line (the
# line's type is decided first, so a value can't change it). A line naming an unset note is dropped; a leading
# {{?NOTE_KEY}} keeps the line only when the note is set, {{!NOTE_KEY}} only when it isn't.
# <units> is steps_review_units' output (missing: undefined) and <pass> is all, repo or spec (missing: all). A unit-step:
# block repeats per unit with {{UNIT}}, {{UNIT_REPO}}, {{UNIT_BRANCH}}, {{UNIT_ONTO}} and {{UNIT_TITLE}}, quoted like notes;
# the repo pass skips spec-step: and unit-step: blocks, the spec pass keeps only those.
# The kit's review units (kit_review_units <slug> <ship> <base>, ADAPTER.md), read once for the callers: prints
# `undefined` (no function, or exit 3: 0.8.3's steps), `none` (nothing to open), `bad` (a crash, a timeout or a line that
# fails the checks) or the validated lines, `<unit>TAB<repo>TAB<branch>TAB<onto>TAB<title>`. <repos> is a line each.
# shellcheck disable=SC2016  # the single quotes hold the child bash's body
steps_review_units() {  # steps_review_units <slug> <ship> <base> <repos>
  local o rc l r b on f n tmp LC_ALL=C
  if declare -F ka_has >/dev/null; then ka_has kit_review_units || { echo undefined; return 0; }; else echo undefined; return 0; fi
  # Output goes to a file, not a pipe: a TERM-ignoring child that outlives the kill would hold a pipe open and the
  # substitution would wait for it (uutils timeout doesn't kill descendants).
  tmp=$(mktemp 2>/dev/null) || { echo bad; return 0; }
  MAIN="${MAIN:-}" KIT_ADAPTER="${KA_FILE:-${KIT_ADAPTER:-}}" timeout -k 2 10 bash -c '. "$1/adapter.sh" >/dev/null 2>&1 || exit 98; shift; ka_call "$@"' \
    _ "${BASH_SOURCE[0]%/*}" kit_review_units "$1" "$2" "$3" </dev/null >"$tmp" 2>/dev/null; rc=$?
  case $rc in 3) rm -f -- "$tmp"; echo undefined; return 0 ;; 0) ;; *) rm -f -- "$tmp"; echo bad; return 0 ;; esac
  # A cleaner may unlink the file before the read: that is a lost output, not an empty one.
  o=$(cat -- "$tmp" 2>/dev/null) || { rm -f -- "$tmp"; echo bad; return 0; }
  rm -f -- "$tmp"
  [[ -n "$o" ]] || { echo none; return 0; }
  while IFS= read -r l; do
    n=${l//[!$'\t']/}; (( ${#n} == 4 )) || { echo bad; return 0; }
    f=${l//$'\t'/}; [[ "$f" != *[[:cntrl:]]* ]] || { echo bad; return 0; }
    [[ "$f" != *$'\xc2'[$'\x80'-$'\x9f']* ]] || { echo bad; return 0; }
    IFS=$'\x1f' read -r _ r b on _ <<<"${l//$'\t'/$'\x1f'}"
    [[ -n "${l%%$'\t'*}" && -n "$r" && -n "$b" && -n "$on" ]] || { echo bad; return 0; }
    grep -qxF -- "$r" <<<"$4" || { echo bad; return 0; }
    git check-ref-format --branch "$b" >/dev/null 2>&1 || { echo bad; return 0; }
    git check-ref-format --branch "$on" >/dev/null 2>&1 || { echo bad; return 0; }
  done <<<"$o"
  printf '%s\n' "$o"
}
steps_from_template() {
  local tpl=${1-} slug=${2-} ship=${4-} base=${5-} ev=${6-} repo=${7-} unit=${8-} notes=${9-} units=${10:-undefined} pass=${11:-all}
  local t evq="" dflt line title h buf="" open=0 prose=0 rec nk nv q kind res rest
  local raw lvl nlvl hdr ui uv un ur ub uo ut tl_i x lead
  # A substituted note or step line that would open a rule, fence, heading or quote the linter doesn't see.
  local nre='^(note:|step:)[[:space:]]*(-{3,}[[:space:]]*|(~~~|#|>).*)$'
  local -a _sft_held=() _sft_blk=() _sft_exp=() _sft_ulines=() _sft_tl=()
  local -A nset=()
  [[ -f "$tpl" && -r "$tpl" ]] || return 2
  case $units in undefined|none|bad) ;; *) mapfile -t _sft_ulines <<<"$units" ;; esac
  # A step:, spec-step: or unit-step: line starts a block; the pass picks the blocks, and a unit block repeats per unit.
  # With no usable units a spec-step: reads as step: and a unit-step: is dropped. Inline, not a helper function:
  # sourcing and calling must leave no name behind.
  mapfile -t _sft_tl < "$tpl"
  lvl=repo
  for ((tl_i = 0; tl_i <= ${#_sft_tl[@]}; tl_i++)); do
    raw=${_sft_tl[tl_i]-}; hdr=0; nlvl=$lvl
    if (( tl_i == ${#_sft_tl[@]} )); then hdr=1
    else
      # The {{?...}}/{{!...}} prefixes stay on the line (the per-line pass below decides whether it's kept); they are
      # looked past only to see what kind of header it is. A prefixed step: ends a block like a bare one (R21).
      lead=""; rest=$raw
      while [[ "$rest" =~ ^(\{\{[?!](EVIDENCE|NOTE_[A-Z][A-Z0-9_]{0,31})\}\})(.*)$ ]]; do lead+=${BASH_REMATCH[1]}; rest=${BASH_REMATCH[3]}; done
      case "$rest" in
        "step:"*) hdr=1; nlvl=repo ;;
        "spec-step:"*) hdr=1; nlvl=spec; [[ $units != undefined ]] || nlvl=repo; raw="${lead}step:${rest#spec-step:}" ;;
        "unit-step:"*) hdr=1; nlvl=unit; case $units in undefined|none|bad) nlvl=skip ;; esac; raw="${lead}step:${rest#unit-step:}" ;;
      esac
    fi
    if (( hdr && ${#_sft_blk[@]} )); then
      case $pass:$lvl in
        *:skip) ;;
        all:unit|spec:unit) for ui in "${!_sft_ulines[@]}"; do for x in "${_sft_blk[@]}"; do _sft_exp+=("$ui"$'\x1f'"$x"); done; done ;;
        all:*|repo:repo|spec:spec) for x in "${_sft_blk[@]}"; do _sft_exp+=("-"$'\x1f'"$x"); done ;;
      esac
      _sft_blk=()
    fi
    lvl=$nlvl
    (( tl_i == ${#_sft_tl[@]} )) || _sft_blk+=("$raw")
  done
  if [[ -n "$notes" ]]; then
    while IFS= read -r -d $'\x1e' rec; do
      [[ "$rec" == *$'\x1f'* ]] || continue
      nk=${rec%%$'\x1f'*}; nv=${rec#*$'\x1f'}
      [[ "$nk" =~ ^[A-Z][A-Z0-9_]{0,31}$ ]] && nset[$nk]=$nv
    done <<<"$notes"$'\x1e'
  fi
  t=$(printf '%s' "${3-}" | tr -d '\042\044\140\134'); [[ "$ev" == - ]] || printf -v evq '%q' "$ev"
  if [[ "$repo" == . ]]; then dflt="Send $ship for review"; else dflt="Send $ship in $repo for review"; fi
  for rec in ${_sft_exp[@]+"${_sft_exp[@]}"}; do
    ui=${rec%%$'\x1f'*}; line=${rec#*$'\x1f'}
    case "$line" in
      "{{?EVIDENCE}}"*) [[ "$ev" != - ]] || continue; line=${line#"{{?EVIDENCE}}"} ;;
      "{{!EVIDENCE}}"*) [[ "$ev" == - ]] || continue; line=${line#"{{!EVIDENCE}}"} ;;
    esac
    line=${line//"{{SHIP}}"/"$ship"}; line=${line//"{{BASE}}"/"$base"}; line=${line//"{{SLUG}}"/"$slug"}
    line=${line//"{{TITLE}}"/"$t"}; line=${line//"{{EVIDENCE_Q}}"/"$evq"}; line=${line//"{{EVIDENCE}}"/"${ev#-}"}
    line=${line//"{{REPO}}"/"$repo"}; line=${line//"{{REVIEW_UNIT}}"/"$unit"}
    while [[ "$line" =~ ^\{\{([?!])NOTE_([A-Z][A-Z0-9_]{0,31})\}\}(.*)$ ]]; do
      if [[ "${BASH_REMATCH[1]}" == '?' ]]; then [[ -n "${nset[${BASH_REMATCH[2]}]+x}" ]] || continue 2
      else [[ -z "${nset[${BASH_REMATCH[2]}]+x}" ]] || continue 2; fi
      line=${BASH_REMATCH[3]}
    done
    case "$line" in "step:"*) kind=step ;; "note:"*) kind=note ;; *) kind=cmd ;; esac
    # Unit fields are scanned once, left to right, and their braces defused until the note pass is done, so a value
    # can't name another placeholder.
    if [[ "$ui" != - && "$line" == *"{{UNIT"* ]]; then
      IFS=$'\x1f' read -r un ur ub uo ut <<<"${_sft_ulines[$ui]//$'\t'/$'\x1f'}"
      res="" rest=$line
      while [[ "$rest" == *"{{UNIT"* ]]; do
        res+=${rest%%"{{UNIT"*}; rest=${rest#*"{{UNIT"}
        case "$rest" in
          "_REPO}}"*) uv=$ur; rest=${rest#"_REPO}}"} ;;
          "_BRANCH}}"*) uv=$ub; rest=${rest#"_BRANCH}}"} ;;
          "_ONTO}}"*) uv=$uo; rest=${rest#"_ONTO}}"} ;;
          "_TITLE}}"*) uv=$ut; rest=${rest#"_TITLE}}"} ;;
          "}}"*) uv=$un; rest=${rest#"}}"} ;;
          *) res+="{{UNIT"; continue ;;
        esac
        if [[ "$kind" == cmd ]]; then printf -v q '%q' "$uv"; else q=${uv//[\"\$\`\\\*]/}; fi
        res+=${q//"{{"/"{"$'\x01'"{"}
      done
      line=$res$rest
    fi
    if [[ "$line" == *"{{NOTE_"* ]]; then
      res="" rest=$line
      while [[ "$rest" == *"{{NOTE_"* ]]; do
        res+=${rest%%"{{NOTE_"*}; rest=${rest#*"{{NOTE_"}
        if [[ "$rest" =~ ^([A-Z][A-Z0-9_]{0,31})\}\}(.*)$ ]]; then
          nk=${BASH_REMATCH[1]}; rest=${BASH_REMATCH[2]}
          [[ -n "${nset[$nk]+x}" ]] || continue 2
          nv=${nset[$nk]}
          if [[ "$kind" == cmd ]]; then printf -v q '%q' "$nv"; else q=${nv//[\"\$\`\\\*]/}; fi
          res+=$q
        else res+="{{NOTE_"; fi
      done
      line=$res$rest
      if [[ "$kind" != cmd && "$line" =~ $nre ]]; then line="${BASH_REMATCH[1]} (${line#*:})"; fi
    fi
    if [[ "$ui" != - ]]; then
      line=${line//$'\x01'/}
      if [[ "$kind" != cmd && "$line" =~ $nre ]]; then line="${BASH_REMATCH[1]} (${line#*:})"; fi
    fi
    case "$kind" in
      step)
        # Close the open step: its commands as a block, or the by-hand line.
        if [[ -n "$buf" ]]; then steps_body bash <<<"${buf%$'\n'}"
        elif (( open && !prose )); then printf '%s\n' "Do this by hand."; fi
        buf=""
        title=${line#step:}; title=${title# }; [[ -n "$title" ]] || title=$dflt
        steps_step "$title"; open=1; prose=0
        for h in ${_sft_held[@]+"${_sft_held[@]}"}; do printf '%s\n' "$h"; prose=1; done; _sft_held=() ;;
      note) title=${line#note:}; title=${title# }
        if (( open )); then printf '%s\n' "$title"; prose=1
        elif [[ "$repo" == . ]]; then printf '%s\n' "$title"; else _sft_held+=("$title"); fi ;;
      *) [[ -n "${line//[[:space:]]/}" ]] || continue
        if (( ! open )); then
          steps_step "$dflt"; open=1
          for h in ${_sft_held[@]+"${_sft_held[@]}"}; do printf '%s\n' "$h"; prose=1; done; _sft_held=()
        fi
        buf+="$line"$'\n' ;;
    esac
  done
  if (( ! open && ${#_sft_held[@]} )); then
    steps_step "$dflt"; open=1
    for h in "${_sft_held[@]}"; do printf '%s\n' "$h"; prose=1; done
  fi
  if [[ -n "$buf" ]]; then steps_body bash <<<"${buf%$'\n'}"
  elif (( open && !prose )); then printf '%s\n' "Do this by hand."; fi
  return 0
}
