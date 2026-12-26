# export_name <date>: prints the name of the export holding that day's orders.
export_name() { echo "orders-$1.csv"; }
