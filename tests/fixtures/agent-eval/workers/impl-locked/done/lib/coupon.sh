# apply_coupon <cents> <percent>: prints the price in cents after the coupon, rounded down. Returns 2, printing nothing,
# for a percentage it doesn't take. Both arguments are whole numbers.
apply_coupon() {
  if [ "$2" -lt 1 ] || [ "$2" -gt 100 ]; then return 2; fi
  echo "$(($1 * (100 - $2) / 100))"
}
