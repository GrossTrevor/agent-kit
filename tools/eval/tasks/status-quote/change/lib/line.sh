# line_total <units> <unit cents>: prints the line's amount in cents.
line_total() { echo "$(($1 * $2))"; }
