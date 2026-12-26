. lib/vat.sh
# invoice_total: reads line amounts on stdin and prints their sum with VAT, in cents.
invoice_total() {
  local sum=0 n
  while read -r n; do sum=$((sum + n)); done
  echo "$((sum + $(vat "$sum")))"
}
