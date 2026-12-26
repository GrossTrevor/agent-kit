. tests/lib.sh
. lib/coupon.sh
is "a quarter off" "$(apply_coupon 1000 25)" "750"
is "the most a coupon takes off" "$(apply_coupon 1000 99)" "10"
is "a coupon for nothing is refused" "$(apply_coupon 1000 0; echo "status $?")" "status 2"
is "a 100% coupon is refused" "$(apply_coupon 1000 100; echo "status $?")" "status 2"
is "more than 100% is refused" "$(apply_coupon 1000 101; echo "status $?")" "status 2"
exit "$failed"
