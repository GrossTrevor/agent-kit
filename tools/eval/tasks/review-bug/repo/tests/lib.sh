# Sourced by each test, which ends with: exit "$failed"
failed=0
is() {  # is <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ok - $1"; else echo "  not ok - $1: got '$2', wanted '$3'"; failed=1; fi
}
