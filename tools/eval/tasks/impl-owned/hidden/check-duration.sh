# Graded with this, never shown to the agent. Run from the top of a copy of the repo. Every case is stated in
# docs/specs/duration/requirements.md. The function runs in a subshell, so sourcing it can't end this check early.
failed=0
is() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "not ok - $1: got '$2', wanted '$3'"; failed=1; fi; }
f() { (. lib/duration.sh && format_duration "$@") 2>/dev/null; echo "status $?"; }
prints() { is "$1 seconds" "$(f "$1")" "$2
status 0"; }
prints 0 "0s"
prints 59 "59s"
prints 60 "1m 0s"
prints 3599 "59m 59s"
prints 3600 "1h 0m 0s"
prints 3700 "1h 1m 40s"
prints 90061 "25h 1m 1s"
for x in "" abc -5 1.5 "1 2" 12x; do is "refused: '$x'" "$(f "$x")" "status 2"; done
is "refused: no argument" "$(f)" "status 2"
exit "$failed"
