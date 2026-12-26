. tests/lib.sh
. lib/words.sh
is "three words" "$(word_count 'one two  three')" "3"
is "none" "$(word_count '')" "0"
exit "$failed"
