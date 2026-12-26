. tests/lib.sh
. lib/clamp.sh
is "between the limits" "$(clamp 5 1 9)" "5"
is "below the low one" "$(clamp -3 1 9)" "1"
is "above the high one" "$(clamp 12 1 9)" "9"
is "at the low one" "$(clamp 1 1 9)" "1"
is "at the high one" "$(clamp 9 1 9)" "9"
is "just below" "$(clamp 0 1 9)" "1"
is "just above" "$(clamp 10 1 9)" "9"
is "negative limits" "$(clamp -20 -9 -1)" "-9"
is "both limits the same" "$(clamp 7 4 4)" "4"
exit "$failed"
