# lib/shipping.sh with one bug planted: a parcel of exactly 2000 g costs the higher price (R1).
shipping_cost() {
  local cost
  if [ "$1" -gt 10000 ]; then return 2; fi
  if [ "$1" -lt 2000 ]; then cost=400; else cost=900; fi
  if [ "$2" -ge 5000 ]; then cost=0; fi
  if [ "$3" = remote ]; then cost=$((cost + 300)); fi
  echo "$cost"
}
