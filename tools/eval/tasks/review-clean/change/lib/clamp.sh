# clamp <n> <low> <high>: prints n, or the limit it is past. All three are whole numbers, with low <= high.
clamp() {
  if [ "$1" -lt "$2" ]; then echo "$2"
  elif [ "$1" -gt "$3" ]; then echo "$3"
  else echo "$1"; fi
}
