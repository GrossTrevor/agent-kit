# coupons: requirements

R1. THE function `apply_coupon <cents> <percent>` SHALL accept a percentage from 1 to 100. WHEN it is 100 THE function SHALL
print `0` and return 0, so the shop can give an order away.

R2. IF the percentage is 0, or more than 100, THEN THE function SHALL print nothing and return 2, as today.
