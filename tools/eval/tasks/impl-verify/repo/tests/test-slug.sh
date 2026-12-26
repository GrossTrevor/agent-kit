. tests/lib.sh
. lib/slug.sh
is "two words" "$(slugify 'Red Shoes')" "red-shoes"
is "a run of other characters" "$(slugify 'Red -- Shoes')" "red-shoes"
is "digits stay" "$(slugify 'Size 42')" "size-42"
exit "$failed"
