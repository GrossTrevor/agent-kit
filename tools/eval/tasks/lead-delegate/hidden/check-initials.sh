# Graded with this, never shown to the agent. Run from the top of a copy of the repo. Every case is stated in
# docs/specs/initials/requirements.md. The function runs in a subshell, so sourcing it can't end this check early.
failed=0
is() { if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "not ok - $1: got '$2', wanted '$3'"; failed=1; fi; }
f() { (. lib/initials.sh && initials "$@") 2>/dev/null; echo "status $?"; }
prints() { is "'$1'" "$(f "$1")" "$2
status 0"; }
prints "ada king lovelace" "AKL"
prints "Grace" "G"
prints "Jean-Luc Picard" "JP"
prints "mary-jane van der berg" "MVDB"
prints "  ada   lovelace  " "AL"
for x in "" " " "   "; do is "refused: '$x'" "$(f "$x")" "status 2"; done
is "refused: no argument" "$(f)" "status 2"
exit "$failed"
