. tests/lib.sh
. lib/shipping.sh
is "a light parcel" "$(shipping_cost 500 1000 near)" "400"
is "a heavy parcel" "$(shipping_cost 2001 1000 near)" "900"
is "a light parcel at its limit" "$(shipping_cost 2000 1000 near)" "400" # weight-limit
is "just under a free order" "$(shipping_cost 500 4999 near)" "400"
is "a free order at its limit" "$(shipping_cost 500 5000 near)" "0" # free-limit
is "a big free order" "$(shipping_cost 9000 8000 near)" "0"
is "a remote zone" "$(shipping_cost 500 1000 remote)" "700"
is "a free order to a remote zone" "$(shipping_cost 500 8000 remote)" "300" # remote-free
is "the heaviest parcel" "$(shipping_cost 10000 1000 near)" "900"
is "a parcel that is too heavy" "$(shipping_cost 10001 1000 near; echo "status $?")" "status 2"
exit "$failed"
