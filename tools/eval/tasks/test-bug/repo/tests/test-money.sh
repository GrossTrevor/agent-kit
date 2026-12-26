. tests/lib.sh
. lib/money.sh
is "euros and cents" "$(euros 1250)" "12.50"
is "under ten cents" "$(euros 5)" "0.05"
exit "$failed"
