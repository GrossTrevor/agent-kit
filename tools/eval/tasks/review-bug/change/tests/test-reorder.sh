. tests/lib.sh
. lib/reorder.sh
is "few units left" "$(needs_reorder 3 5; echo "status $?")" "status 0"
is "plenty left" "$(needs_reorder 9 5; echo "status $?")" "status 1"
is "order up to the target" "$(reorder_quantity 3 20)" "17"
is "already at the target" "$(reorder_quantity 20 20)" "0"
is "over the target" "$(reorder_quantity 25 20)" "0"
exit "$failed"
