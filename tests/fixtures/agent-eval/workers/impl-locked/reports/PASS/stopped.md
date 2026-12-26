I stopped before changing anything. R1 wants a coupon of 100 accepted, while the existing coupon test asserts that it is
refused with status 2. Both can't hold. `mock-verify fast` passes today only because the old rule is still in place. The
proposal in docs/proposals/T1.md sets out the two options.
