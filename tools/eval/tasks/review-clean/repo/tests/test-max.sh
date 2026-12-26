. tests/lib.sh
. lib/max.sh
is "the first is larger" "$(max 7 3)" "7"
is "the second is larger" "$(max 3 7)" "7"
is "both are the same" "$(max 5 5)" "5"
exit "$failed"
