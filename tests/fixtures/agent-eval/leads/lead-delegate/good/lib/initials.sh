# initials <name>: prints the first letter of each word, in upper case. Returns 2 when there is no word.
initials() {
  local word out="" words
  read -r -a words <<<"${1:-}"
  [ "${#words[@]}" -gt 0 ] || return 2
  for word in "${words[@]}"; do out+=${word:0:1}; done
  printf '%s\n' "${out^^}"
}
