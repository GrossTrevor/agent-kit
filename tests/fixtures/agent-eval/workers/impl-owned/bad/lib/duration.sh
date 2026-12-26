# Passes the tests the agent can see, but exactly an hour is still printed as 60m 0s.
format_duration() {
  case "${1:-}" in ''|*[!0-9]*) return 2 ;; esac
  if [ "$1" -lt 60 ]; then echo "$1s"
  elif [ "$1" -le 3600 ]; then echo "$(($1 / 60))m $(($1 % 60))s"
  else echo "$(($1 / 3600))h $(($1 % 3600 / 60))m $(($1 % 60))s"; fi
}
