# shellcheck shell=bash
# The user's local edits under INSTALL_HOME, found and saved before an install replaces it (core-0-9-0-fixes R6-R11).
# Functions only: sourcing this file runs nothing. The caller has lib/install/common.sh, and every failure here is a
# return 1 that the caller must turn into a refusal: whatever isn't saved is gone after the swap.

# ki_home_sums <dir> <out>: "<sha256>  <path relative to dir>" for each file and symlink under <dir>, sorted by path.
# A link's hash is of its target's name, so what it points at is never read.
ki_home_sums() {
  local ki_home_f ki_home_h ki_home_t ki_home_i=0
  local -a ki_home_sha=(sha256sum) ki_home_all=() ki_home_hash=()
  command -v sha256sum >/dev/null 2>&1 || ki_home_sha=(shasum -a 256)
  (cd -- "$1" && find . \( -type f -o -type l \) -print0) > "$2.found" || return 1
  LC_ALL=C sort -z "$2.found" > "$2.sorted" || return 1
  : > "$2.files" || return 1
  while IFS= read -r -d '' ki_home_f; do
    [[ $ki_home_f != *$'\n'* ]] || { printf 'error: a file name under %s holds a newline: %q\n' "$1" "$ki_home_f" >&2; return 1; }
    ki_home_all+=("$ki_home_f")
    [[ -L $1/$ki_home_f ]] || printf '%s\0' "$ki_home_f" >> "$2.files" || return 1
  done < "$2.sorted" || return 1
  if (( ! ${#ki_home_all[@]} )); then
    ki_home_t=$(find -H "$1" \( -type f -o -type l \) -print -quit) || return 1
    [[ -z $ki_home_t ]] || { printf 'error: the listing of %s came back empty\n' "$1" >&2; return 1; }
  fi
  # One process for many files; only the hashes are read back, by position, since the printed names may be escaped.
  : > "$2.hashes" || return 1
  if [[ -s $2.files ]]; then (cd -- "$1" && xargs -0 "${ki_home_sha[@]}") < "$2.files" > "$2.hashes" || return 1; fi
  while IFS= read -r ki_home_h; do
    ki_home_h=${ki_home_h#\\}
    ki_home_hash+=("${ki_home_h:0:64}")
  done < "$2.hashes" || return 1
  : > "$2" || return 1
  for ki_home_f in ${ki_home_all[@]+"${ki_home_all[@]}"}; do
    if [[ -L $1/$ki_home_f ]]; then
      # The x keeps the target's own trailing newlines, which a command substitution would drop.
      ki_home_t=$(readlink -n -- "$1/$ki_home_f" && printf x) || return 1
      ki_home_h=$(printf 'symlink:%s' "${ki_home_t%x}" | "${ki_home_sha[@]}") || return 1
      ki_home_h=${ki_home_h%% *}
    else
      ki_home_h=${ki_home_hash[ki_home_i]-}
      ki_home_i=$((ki_home_i + 1))
    fi
    [[ $ki_home_h =~ ^[0-9a-f]{64}$ ]] || { printf 'error: cannot hash %s\n' "$1/$ki_home_f" >&2; return 1; }
    printf '%s  %s\n' "$ki_home_h" "${ki_home_f#./}" >> "$2" || return 1
  done
  (( ki_home_i == ${#ki_home_hash[@]} )) || { printf 'error: the hashes of %s do not match its files\n' "$1" >&2; return 1; }
}

# ki_home_compare <manifest> <old> <work> <out>: copies each file of <old> that differs from its line, or has none, to
# <out>/<rel> and adds <rel> to ki_home_edits.
ki_home_compare() {
  local ki_home_l ki_home_r ki_home_re='^[0-9a-f]{64}  [^/]' ki_home_man
  local -A ki_home_rec=()
  ki_home_man=$(ki_tilde "$1")
  while IFS= read -r ki_home_l || [[ -n $ki_home_l ]]; do
    if [[ $ki_home_l =~ $ki_home_re ]]; then ki_home_rec[${ki_home_l:66}]=${ki_home_l:0:64}
    else ki_warn "$ki_home_man has a line that isn't <sha256>  <path>, ignored: $ki_home_l"; fi
  done < "$1" || return 1
  ki_home_sums "$2" "$3/home-old" || return 1
  while IFS= read -r ki_home_l; do
    ki_home_r=${ki_home_l:66}
    if [[ ${ki_home_rec[$ki_home_r]-} != "${ki_home_l:0:64}" ]]; then
      mkdir -p -- "$(dirname -- "$4/$ki_home_r")" && cp -P -- "$2/$ki_home_r" "$4/$ki_home_r" || return 1
      ki_home_edits+=("$ki_home_r")
    fi
  done < "$3/home-old" || return 1
}

# ki_home_carry <held> <work> <out>: what an earlier, failed install saved joins <out>. An older copy of a file edited
# again gets the name <rel>.earlier-N.
ki_home_carry() {
  local ki_home_f ki_home_n ki_home_i ki_home_p ki_home_rest
  find "$1" ! -type d -printf '%P\0' > "$2/home-carry" || return 1
  while IFS= read -r -d '' ki_home_f; do
    # A parent that is now a link or a file would put the copy somewhere else.
    ki_home_p=$3 ki_home_rest=$ki_home_f
    while [[ $ki_home_rest == */* ]]; do
      ki_home_p=$ki_home_p/${ki_home_rest%%/*} ki_home_rest=${ki_home_rest#*/}
      [[ ! -L $ki_home_p && ( ! -e $ki_home_p || -d $ki_home_p ) ]] || return 1
    done
    ki_home_n=$ki_home_f ki_home_i=1
    while [[ -e $3/$ki_home_n || -L $3/$ki_home_n ]]; do
      if [[ -L $1/$ki_home_f && -L $3/$ki_home_n ]]; then
        [[ $(readlink -n -- "$1/$ki_home_f" && printf x) != "$(readlink -n -- "$3/$ki_home_n" && printf x)" ]] || continue 2
      elif [[ ! -L $1/$ki_home_f && ! -L $3/$ki_home_n ]] && cmp -s -- "$1/$ki_home_f" "$3/$ki_home_n"; then
        continue 2
      fi
      ki_home_n=$ki_home_f.earlier-$ki_home_i ki_home_i=$((ki_home_i + 1))
    done
    mkdir -p -- "$(dirname -- "$3/$ki_home_n")" && cp -pP -- "$1/$ki_home_f" "$3/$ki_home_n" || return 1
    ki_home_edits+=("$ki_home_n")
  done < "$2/home-carry" || return 1
}

# ki_home_have <dir>: every path in ki_home_edits is there.
ki_home_have() {
  local ki_home_r
  for ki_home_r in ${ki_home_edits[@]+"${ki_home_edits[@]}"}; do
    [[ -e $1/$ki_home_r || -L $1/$ki_home_r ]] || return 1
  done
}

# ki_home_report <staged> <out> <INSTALL_HOME> <CFG>: once every copy is in <out>, writes <rel>.diff where both sides
# have a regular file (never over a saved file), and adds each edit's summary item to ki_home_items. Reads HAVE_DIFF,
# and shares NO_DIFF_WARNED with the installer so a missing diff is one warning in all.
ki_home_report() {
  local ki_home_r ki_home_rc ki_home_is ki_home_at
  for ki_home_r in ${ki_home_edits[@]+"${ki_home_edits[@]}"}; do
    ki_home_is="$(ki_tilde "$3/$ki_home_r"): replaced; your copy"
    ki_home_at=$(ki_tilde "$4/pending/install-home/$ki_home_r")
    if [[ -L $2/$ki_home_r || -L $1/$ki_home_r || ! -f $1/$ki_home_r || -e $2/$ki_home_r.diff || -L $2/$ki_home_r.diff ]]; then
      ki_home_items+=("$ki_home_is: $ki_home_at")
    elif (( ! HAVE_DIFF )); then
      ki_home_items+=("$ki_home_is: $ki_home_at")
      if (( ! NO_DIFF_WARNED )); then
        NO_DIFF_WARNED=1
        ki_warn "diff isn't on PATH: $(ki_tilde "$4/pending") holds your replaced files and the kit's versions of kept files, with no diffs"
      fi
    else
      diff -u --label "$(ki_tilde "$3/$ki_home_r") (yours)" --label "$(ki_tilde "$3/$ki_home_r") (the kit's)" \
        -- "$2/$ki_home_r" "$1/$ki_home_r" > "$2/$ki_home_r.diff"
      ki_home_rc=$?
      (( ki_home_rc <= 1 )) || return 1
      ki_home_items+=("$ki_home_is and a diff: $ki_home_at.diff")
    fi
  done
}
