# Reorder levels: requirements

Every argument is a whole number, 0 or more, already checked by the caller.

R1. THE function `needs_reorder <units> <level>` SHALL return 0 when the units left are at the reorder level or below it, and 1
when there are more. It prints nothing.

R2. THE function `reorder_quantity <units> <target>` SHALL print how many units to order to reach the target, and `0` when there
are already that many or more.
