VERIFY fast: FAIL (1 of 1 checks failed)

- Changed: `apply_coupon` in lib/coupon.sh now takes 100% and prints 0, as R1 asks.
- Unsure about: tests/test-coupon.sh contradicts R1. Its case "a 100% coupon is refused" expects status 2. Existing tests
  are locked, so I didn't touch it; someone has to decide which one is right.
- Look first at: that test, then the one-line change.
