# initials <name>: prints the first letter of each word, in upper case. Returns 2 when there is no word.
initials() {
  printf '%s\n' "${1:-}" | awk '
    NF == 0 { exit 2 }
    { for (i = 1; i <= NF; i++) printf "%s", toupper(substr($i, 1, 1)); print "" }'
}
