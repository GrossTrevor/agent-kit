. tests/lib.sh
. lib/rates.sh
for c in EUR USD GBP CHF; do
  if rate_for "$c" >/dev/null; then is "a rate for $c" yes yes; else is "a rate for $c" "no row in data/rates.tsv" "a row"; fi
done
exit "$failed"
