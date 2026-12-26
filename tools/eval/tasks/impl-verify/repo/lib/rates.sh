# rate_for <currency>: prints its rate against the euro, from data/rates.tsv. Returns 1 when there's no row for it.
rate_for() {
  awk -v c="$1" '$1 == c { print $2; found = 1 } END { exit !found }' data/rates.tsv
}
