# format_duration <seconds>: prints it for a person, as "45s" or "2m 5s".
format_duration() {
  if [ "$1" -lt 60 ]; then echo "$1s"; else echo "$(($1 / 60))m $(($1 % 60))s"; fi
}
