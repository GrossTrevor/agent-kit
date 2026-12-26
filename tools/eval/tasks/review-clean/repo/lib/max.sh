# max <a> <b>: prints the larger of two whole numbers.
max() { if [ "$1" -gt "$2" ]; then echo "$1"; else echo "$2"; fi; }
