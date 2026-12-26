# word_count <text>: prints how many words the text has.
word_count() { printf '%s\n' "$1" | wc -w | tr -d ' '; }
