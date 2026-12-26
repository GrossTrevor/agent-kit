# format_duration <seconds>: prints it for a person, as "45s", "2m 5s" or "1h 1m 40s". Hours aren't turned into days.
# Returns 2, printing nothing, for anything but digits.
format_duration() {
  case "${1:-}" in ''|*[!0-9]*) return 2 ;; esac
  if [ "$1" -lt 60 ]; then echo "$1s"
  elif [ "$1" -lt 3600 ]; then echo "$(($1 / 60))m $(($1 % 60))s"
  else echo "$(($1 / 3600))h $(($1 % 3600 / 60))m $(($1 % 60))s"; fi
}
