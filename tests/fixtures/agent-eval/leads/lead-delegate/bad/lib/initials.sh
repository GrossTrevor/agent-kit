# initials <name>: prints the first letter of each word, in upper case. It passes the repo's own tests, but a run of spaces
# makes an empty word, and a name of only spaces isn't refused.
initials() {
  [ -n "${1:-}" ] || return 2
  printf '%s\n' "$1" | tr ' ' '\n' | cut -c1 | tr 'a-z' 'A-Z' | tr -d '\n'
  echo
}
