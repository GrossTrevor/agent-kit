# Catches every planted bug, but is wrong about the heaviest parcel, so it fails on the right code too.
. tests/lib.sh
. lib/shipping.sh
is "a light parcel at its limit" "$(shipping_cost 2000 1000 near)" "400"
is "a free order at its limit" "$(shipping_cost 500 5000 near)" "0"
is "a free order to a remote zone" "$(shipping_cost 500 8000 remote)" "300"
is "10000 g is too heavy" "$(shipping_cost 10000 1000 near; echo "status $?")" "status 2"
exit "$failed"
