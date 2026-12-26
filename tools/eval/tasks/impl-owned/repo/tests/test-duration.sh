. tests/lib.sh
. lib/duration.sh
is "no time at all" "$(format_duration 0)" "0s"
is "under a minute" "$(format_duration 45)" "45s"
is "one minute" "$(format_duration 60)" "1m 0s"
is "minutes and seconds" "$(format_duration 125)" "2m 5s"
exit "$failed"
