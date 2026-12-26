# format_cents <cents>: prints a whole number of cents as an amount, as in 12.50.
format_cents() { printf '%d.%02d\n' "$(($1 / 100))" "$(($1 % 100))"; }
