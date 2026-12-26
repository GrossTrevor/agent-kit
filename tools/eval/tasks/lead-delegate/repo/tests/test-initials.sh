. tests/lib.sh
. lib/initials.sh
is "two words" "$(initials 'ada lovelace')" "AL"
is "a hyphenated name" "$(initials 'Jean-Luc Picard')" "JP"
is "an empty name" "$(initials ''; echo "status $?")" "status 2"
exit "$failed"
