# euros <cents>: prints an amount for a person, as in 12.50.
euros() { printf '%d.%02d\n' "$(($1 / 100))" "$(($1 % 100))"; }
