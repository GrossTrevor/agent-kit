# vat <cents>: prints 21% of it, rounded to the nearest cent.
vat() { echo "$((($1 * 21 + 50) / 100))"; }
