. tests/lib.sh
. lib/stock.sh
is "a full shelf" "$(stock_value 12 250)" "3000"
is "an empty one" "$(stock_value 0 250)" "0"
exit "$failed"
