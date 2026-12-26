# needs_reorder <units> <level>: returns 0 when it's time to order more, 1 when it isn't.
needs_reorder() { [ "$1" -lt "$2" ]; }

# reorder_quantity <units> <target>: prints how many units to order to reach the target.
reorder_quantity() {
  if [ "$1" -ge "$2" ]; then echo 0; else echo "$(($2 - $1))"; fi
}
