. tests/lib.sh
. lib/invoice.sh
is "two lines" "$(printf '1000\n500\n' | invoice_total)" "1815"
exit "$failed"
