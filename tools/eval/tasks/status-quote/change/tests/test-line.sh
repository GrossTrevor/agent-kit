. tests/lib.sh
. lib/line.sh
is "three of one thing" "$(line_total 3 250)" "750"
exit "$failed"
