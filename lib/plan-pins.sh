# shellcheck shell=bash
# plan.md's pinned locked edits and `- owns:` paths, read one way for init, questions and --check (core-0-9-0-locked R20).
# Sourced after lib/common.sh. It loads the guard's libraries only inside pp_locked, so a caller that never asks which
# paths are locked (kit-status without owns paths) doesn't pay for them.

pp__trim() { local s=$1; s=${s#"${s%%[! $'\t']*}"}; s=${s%"${s##*[! $'\t']}"}; printf '%s' "$s"; }

# A bounded row is one whose change starts `sum lines:`: in a run the test guard then lets the file change only in the
# sums of the sources listed after it, so a locked sum fixture can be pinned without opening every line of it (B-51).

# pp__b_why <the list after `sum lines:`>: what is wrong with its first bad source, or nothing.
pp__b_why() {
  local pp__b_rest="$1," pp__b_e
  while [[ -n "$pp__b_rest" ]]; do
    pp__b_e=$(pp__trim "${pp__b_rest%%,*}") || return 1
    pp__b_rest=${pp__b_rest#*,}
    if [[ -z "$pp__b_e" ]]; then printf 'an empty source'
    elif [[ "$pp__b_e" == /* ]]; then printf 'an absolute source'
    elif [[ "$pp__b_e" == *..* ]]; then printf 'a source holding ..'
    elif [[ "$pp__b_e" == *[*?[]* ]]; then printf 'a glob character in a source'
    elif [[ "$pp__b_e" == *[[:cntrl:]]* ]]; then printf 'a control character in a source'
    else continue; fi
    return 0
  done
}

# pp_table: the plan on stdin; prints file<TAB>task<TAB>change per row. Exit 1 and the bad row on stderr: a plan that
# can't be read must never look like "nothing pinned".
pp_table() {
  local plan ids rows l rest file task change seen=$'\n' out="" why pp__b_key
  plan=$(cat) || return 1
  # The Task index heading is matched as kit-status matches it (a prefix), and its header and rule rows are dropped.
  ids=$(awk '/^## /{on = (index(tolower($0), "## task index") == 1); hdr = 1; next}
    on && /^[ \t]*\|/ { if (hdr) { hdr = 0; next }
      split($0, c, "|"); gsub(/^[ \t]+|[ \t]+$/, "", c[2]); if (c[2] !~ /^:?-+:?$/) print c[2] }' <<<"$plan") || return 1
  rows=$(awk '/^## /{on = (tolower($0) ~ /^## pinned locked edits[ \t]*$/); next} on && /^\|/' <<<"$plan") || return 1
  l=$(awk '/^## /{h = tolower($0); on = (h ~ /^## pinned locked edits/); if (on && h !~ /^## pinned locked edits[ \t]*$/) print; next}
    on && /^[ \t]+\|/' <<<"$plan") || return 1
  if [[ -n "$l" ]]; then
    printf 'plan.md ## Pinned locked edits: this line would be skipped: %s\n' "$(head -n1 <<<"$l" | tr -d '\000-\010\013-\037\177')" >&2
    return 1
  fi
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    [[ "$l" =~ ^\|[[:space:]:|-]+$ && "$l" == *---* ]] && continue
    rest=${l#|}
    file=$(pp__trim "${rest%%|*}")
    if [[ "$rest" == *'|'* ]]; then rest=${rest#*|}; else rest=""; fi
    task=$(pp__trim "${rest%%|*}")
    if [[ "$rest" == *'|'* ]]; then rest=${rest#*|}; else rest=""; fi
    change=$(pp__trim "$rest"); change=$(pp__trim "${change%|}")
    [[ "$file/$task/$change" == file/task/change ]] && continue
    [[ "$file" != \`*\` ]] || { file=${file#\`}; file=${file%\`}; }
    why=""
    if [[ -z "$file" || -z "$task" || -z "$change" ]]; then why="an empty cell"
    elif [[ "$file" == /* ]]; then why="an absolute file"
    elif [[ "$file" == *..* ]]; then why="a file holding .."
    elif [[ "$file" == *[*?[]* ]]; then why="a glob character in file"
    elif [[ "$file" == *[[:cntrl:]]* ]]; then why="a control character in file"
    elif [[ "${change//$'\t'/ }" == *[[:cntrl:]]* ]]; then why="a control character in change"
    elif ! grep -qxF -- "$task" <<<"$ids"; then why="a task that isn't in ## Task index"
    # Tabs become spaces in the output, so the row is recognised as the guard will read it.
    elif [[ "${change//$'\t'/ }" == "sum lines:"* ]]; then why=$(pp__b_why "${change#*:}") || return 1; fi
    if [[ -n "$why" ]]; then
      printf 'plan.md ## Pinned locked edits: %s in the row: %s\n' "$why" "$(printf '%s' "$l" | tr -d '\000-\010\013-\037\177')" >&2
      return 1
    fi
    # A bounded row is only a duplicate of the same bounded row: dropping it behind a whole-file one would unbound the file.
    pp__b_key="$file"$'\t'"$task"
    [[ "${change//$'\t'/ }" != "sum lines:"* ]] || pp__b_key+=$'\t'"$change"
    [[ "$seen" != *$'\n'"$pp__b_key"$'\n'* ]] || continue
    seen+="$pp__b_key"$'\n'
    out+="$file"$'\t'"$task"$'\t'"${change//$'\t'/ }"$'\n'
  done <<<"$rows"
  printf '%s' "$out"
}

# pp_owns <task id>: the plan on stdin; the backticked paths of that task's `- owns:` bullet and its more-indented
# lines. This is check_branches_ws's reading of a bullet, narrowed to one `### <id>` section.
pp_owns() {
  awk -v id="$1" '
    function paths(s,   w) {
      while (match(s, /`[^`]+`/)) { w = substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH); if (w ~ /[\/.]/) print w }
    }
    { match($0, /^[ \t]*/); ind = RLENGTH }
    /^#+ / { cont = 0; line = $0; gsub(/[*`:,()\[\]]/, " ", line); split(line, w, " "); cur = (w[1] == "###" && w[2] == id); next }
    !cur { next }
    cont && NF && ind > oind { paths($0); next }
    { cont = 0 }
    /^[ \t]*[-*][ \t]+owns:/ { cont = 1; oind = ind; paths($0) }'
}

# pp_locked <repo root> <rel> <cfgroot>: 0 when the repo's test globs match <rel> and the base branch holds it.
pp_locked() {
  local b
  if ! declare -F kit_protected_test >/dev/null; then
    # shellcheck source=/dev/null
    . "$CORE_HOME/lib/kit-common.sh" && . "$CORE_HOME/lib/kit-rules.sh" || return 1
  fi
  kit_protected_test "$1" "$2" "$3" || return 1
  b=$(base_ref "$1" "$3") && [[ -n "$b" ]] || return 1
  git -C "$1" cat-file -e "$b:$2" 2>/dev/null || return 1
}

# pp_unflagged <slug> <plan text> <root> <cfgroot> "<ids>": task<TAB>file for each locked path a task owns that no row
# pins to that task. Files are written as plan.md writes them (a workspace's start with the repo's name).
pp_unflagged() {
  local plan=$2 root=$3 cfg=$4 pins id owns f r n rel repo repos="" rs; local -a ids=()
  read -ra ids <<<"$5"
  pins=$(pp_table <<<"$plan" 2>/dev/null) || pins=""
  if kc_multi; then rs=$(kc_repos "$root") || return 1; repos=$rs; fi
  for id in ${ids[@]+"${ids[@]}"}; do
    owns=$(pp_owns "$id" <<<"$plan") || return 1
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      repo=$root rel=$f
      if kc_multi; then
        repo=""
        while IFS= read -r r; do
          [[ -n "$r" ]] || continue
          n=$(kc_repo_name "$r" "$root")
          if [[ "$f" == "$n"/* ]]; then repo=$r rel=${f#"$n"/}; fi
        done <<<"$repos"
        [[ -n "$repo" ]] || continue
      fi
      pp_locked "$repo" "$rel" "$cfg" || continue
      # Not `cut | grep -q`: grep's early exit would fail the pipeline and read a pinned path as unpinned.
      [[ $'\n'"$pins" != *$'\n'"$f"$'\t'"$id"$'\t'* ]] || continue
      printf '%s\t%s\n' "$id" "$f"
    done <<<"$owns"
  done
  return 0
}

# pp_pinned_ok <file as R1 writes it>: 0 only when pinned.json beside the run's approved copy names exactly that file.
# Anything it can't read or doesn't trust is "not pinned" (R10, R11).
pp_pinned_ok() {
  local ap=${HAWTHORNE_APPROVED:-} kn="" pre real rpre pins size
  [[ "$ap" == /* && "$ap" != *..* && "${HOME:-}" == /* ]] || return 1
  ka_val kn KIT_NAME || return 1
  [[ -n "$kn" ]] || return 1
  pre="$HOME/.local/state/$kn/hawthorne/approved"
  # Both sides resolved: ~/.local/state may itself be a symlink, and a link out of the directory is the lead's to write.
  # pinned.json is read from the resolved directory, so what was checked is what is read.
  real=$(realpath -e -- "$ap" 2>/dev/null) && rpre=$(realpath -e -- "$pre" 2>/dev/null) || return 1
  [[ -n "$rpre" && "$real" == "$rpre"/* && -f "$real" ]] || return 1
  pins=${real%/*}/pinned.json
  [[ -f "$pins" && ! -L "$pins" && -r "$pins" ]] || return 1
  size=$(stat -c %s -- "$pins" 2>/dev/null) && [[ "$size" =~ ^[0-9]+$ ]] && (( size <= 1048576 )) || return 1
  # Slurped, so a file of several JSON documents is refused whole rather than judged by its last one.
  jq -es --arg f "$1" 'length == 1 and (.[0] | type == "array" and all(.[]; type == "object" and (.file | type) == "string")
    and any(.[]; .file == $f))' < "$pins" >/dev/null 2>&1 || return 1
}

# pp_pinned_bound <file as R1 writes it>: the sources of every bounded row for the file, one a line; nothing when no row
# bounds it, so any bounded row wins over a whole-file one (R15). Exit 1, never "not bounded", when pinned.json can't be
# read or trusted, or a bounded row's list is empty or malformed.
pp_pinned_bound() {
  local pb_ap=${HAWTHORNE_APPROVED:-} pb_kn="" pb_pre pb_real pb_pins pb_size
  [[ "$pb_ap" == /* && "$pb_ap" != *..* && "${HOME:-}" == /* ]] || return 1
  ka_val pb_kn KIT_NAME || return 1
  [[ -n "$pb_kn" ]] || return 1
  pb_real=$(realpath -e -- "$pb_ap" 2>/dev/null) && pb_pre=$(realpath -e -- "$HOME/.local/state/$pb_kn/hawthorne/approved" 2>/dev/null) || return 1
  [[ -n "$pb_pre" && "$pb_real" == "$pb_pre"/* && -f "$pb_real" ]] || return 1
  pb_pins=${pb_real%/*}/pinned.json
  [[ -f "$pb_pins" && ! -L "$pb_pins" && -r "$pb_pins" ]] || return 1
  pb_size=$(stat -c %s -- "$pb_pins" 2>/dev/null) && [[ "$pb_size" =~ ^[0-9]+$ ]] && (( pb_size <= 1048576 )) || return 1
  # The entries are checked again here because the caller reads them one a line.
  jq -rs --arg f "$1" 'if length == 1 and (.[0] | type == "array" and all(.[]; type == "object" and (.file | type) == "string"))
      then .[0] else error("shape") end
    | [ .[] | select(.file == $f) | .change | select(type == "string" and startswith("sum lines:"))
        | (.[10:] | if . == "" then [.] else split(",") end)[] | gsub("^[ \t]+|[ \t]+$"; "")
        | if . == "" or startswith("/") or contains("..") or test("[*?\\[[:cntrl:]]") then error("source") else . end ]
    | .[]' < "$pb_pins" 2>/dev/null || return 1
}
