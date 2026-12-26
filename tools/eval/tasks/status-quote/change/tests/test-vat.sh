. tests/lib.sh
. lib/vat.sh
is "a round amount" "$(vat 1000)" "210"
is "rounded up" "$(vat 250)" "53"
exit "$failed"
