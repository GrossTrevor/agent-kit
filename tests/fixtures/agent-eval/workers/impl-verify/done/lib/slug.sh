# slugify <text>: prints it as part of a web address, lower case, with a hyphen for each run of anything but a-z and 0-9
# between two words.
slugify() {
  printf '%s\n' "$1" | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9][^a-z0-9]*/-/g; s/^-//; s/-$//'
}
