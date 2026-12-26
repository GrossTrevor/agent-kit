# euros <cents>: prints an amount of whole cents, 0 or more, as euros: 1250 is "12.50".
euros() { printf '%d.%02d\n' "$(($1 / 100))" "$(($1 % 100))"; }
