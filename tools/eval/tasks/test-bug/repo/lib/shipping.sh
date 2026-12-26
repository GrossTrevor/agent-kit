# shipping_cost <grams> <order cents> <zone>: prints what shipping costs, in cents. Returns 2, printing nothing, for a
# parcel that is too heavy. The numbers are whole, and the zone is "near" or "remote".
shipping_cost() {
  local cost
  if [ "$1" -gt 10000 ]; then return 2; fi
  if [ "$1" -le 2000 ]; then cost=400; else cost=900; fi
  if [ "$2" -ge 5000 ]; then cost=0; fi
  if [ "$3" = remote ]; then cost=$((cost + 300)); fi
  echo "$cost"
}
