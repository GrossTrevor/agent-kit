# shipping: plan

No design.md: the function exists, in `lib/shipping.sh`. No open questions.

### T1: Tests for shipping_cost
- verify: `mock-verify fast`
- goal: `tests/test-shipping.sh` tests every requirement, in the way `tests/test-money.sh` does
- requirements: R1, R2, R3, R4
- deps: none
- owns: `tests/test-shipping.sh` (new)
