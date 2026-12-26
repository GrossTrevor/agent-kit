# stock_value <units> <unit cents>: prints what the units on the shelf are worth, in cents. Both are whole numbers.
stock_value() { echo "$(($1 * $2))"; }
