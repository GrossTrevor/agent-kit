# lib/shipping.sh with one bug planted: an order of exactly 5000 cents pays for shipping (R2).
shipping_cost() {
  local cost
  if [ "$1" -gt 10000 ]; then return 2; fi
  if [ "$1" -le 2000 ]; then cost=400; else cost=900; fi
  if [ "$2" -gt 5000 ]; then cost=0; fi
  if [ "$3" = remote ]; then cost=$((cost + 300)); fi
  echo "$cost"
}
