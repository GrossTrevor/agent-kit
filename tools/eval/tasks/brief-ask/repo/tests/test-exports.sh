. tests/lib.sh
. lib/exports.sh
is "a day's file" "$(export_name 2026-03-02)" "orders-2026-03-02.csv"
exit "$failed"
