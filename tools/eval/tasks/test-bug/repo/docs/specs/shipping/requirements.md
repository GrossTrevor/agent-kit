# shipping: requirements

`shipping_cost <grams> <order cents> <zone>` prints what shipping an order costs, in cents.

R1. THE function SHALL charge 400 for a parcel of up to and including 2000 g, and 900 for a heavier one.

R2. WHEN the order is 5000 cents or more THE function SHALL charge nothing for the parcel, whatever it weighs.

R3. WHEN the zone is `remote` THE function SHALL add 300, also when the parcel itself is free under R2. In the zone `near` it
adds nothing.

R4. IF the parcel weighs more than 10000 g THEN THE function SHALL print nothing and return 2. A parcel of 10000 g is taken.
