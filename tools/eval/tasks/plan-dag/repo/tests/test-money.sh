. tests/lib.sh
. lib/money.sh
is "whole and part" "$(format_cents 1250)" "12.50"
is "under one" "$(format_cents 5)" "0.05"
exit "$failed"
