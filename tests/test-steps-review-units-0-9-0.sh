#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold a kit function and stub bodies meant literally
# core-0-9-0-fixes T6 (R23, B-229): steps_review_units decides on the exit status before it reads the units file.
# Exit 3 is `undefined` and any other non-zero status `bad`, whatever became of the file; only exit 0 reads it, and a
# file lost then is `bad`. Every case prints nothing on stderr and leaves no temp file.
# The file is lost two ways, neither a race: the kit's function unlinks it, or a `cat` stub refuses to read it (it is
# then still there, so the no-temp-file check means something).
# Synthetic data only; no git history needed.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" GIT_CEILING_DIRECTORIES="$WORK"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE
unset MOCK_REVIEW_UNITS MOCK_REVIEW_UNITS_EXIT MOCK_CALL_LOG REVIEW_UNIT
umask 022
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"

kit="$WORK/kit"; cp -R "$CORE/tests/mocks/web/kit" "$kit"
printf '%s\n' 'kit_review_units() {' \
  '  [[ -z "${RU_OUT:-}" ]] || printf "%s\n" "$RU_OUT"' \
  '  [[ "${RU_LOSE:-}" != unlink ]] || find "$RU_TMP" -mindepth 1 -type f -delete' \
  '  return "${RU_RC:-0}"' '}' >> "$kit/adapter.sh"
export KIT_ADAPTER="$kit/adapter.conf"
# shellcheck source=../lib/adapter.sh
. "$CORE/lib/adapter.sh" || exit 2

real_cat=$(command -v cat); real_timeout=$(command -v timeout)
export real_cat real_timeout RU_TMP="$WORK/tmp" RU_READS="$WORK/reads"
printf '%s\n' '#!/usr/bin/env bash' 'for a in "$@"; do' '  [[ "$a" == "$RU_TMP"/* ]] || continue' \
  '  printf "%s\n" "$a" >> "$RU_READS"' '  [[ "${RU_LOSE:-}" != unreadable ]] || exit 1' 'done' \
  'exec "$real_cat" "$@"' > "$WORK/bin/cat"
# RU_KILLED: the command runs to its end, output and all, and is then reported as timed out.
printf '%s\n' '#!/usr/bin/env bash' '[[ -n "${RU_KILLED:-}" ]] || exec "$real_timeout" "$@"' \
  '"$real_timeout" "$@"' 'exit 124' > "$WORK/bin/timeout"
chmod +x "$WORK/bin/cat" "$WORK/bin/timeout"; hash -r

TAB=$'\t'
good="u1${TAB}.${TAB}feat/u1${TAB}main${TAB}One"$'\n'"u2${TAB}.${TAB}feat/u2${TAB}main${TAB}Two"

units() {  # units <name> <want> [<VAR=value>...]: the answer, a quiet stderr and an empty TMPDIR
  local name=$1 want=$2 got v; shift 2
  rm -rf "$RU_TMP" "$RU_READS"; mkdir "$RU_TMP"; : > "$RU_READS"
  got=$(for v in "$@"; do export "${v?}"; done; TMPDIR="$RU_TMP" steps_review_units s ship/s main . 2>"$WORK/err")
  eq "$name" "$got" "$want"
  eq "$name: nothing on stderr" "$("$real_cat" "$WORK/err")" ""
  eq "$name: no temp file left" "$(find "$RU_TMP" -mindepth 1)" ""
}
unread() { eq "$1: the file isn't read" "$("$real_cat" "$RU_READS")" ""; }

# ---- the stubs themselves ---------------------------------------------------------------------------------------
mkdir "$RU_TMP"; echo x > "$RU_TMP/f"
eq "the cat stub passes a read through" "$(cat -- "$RU_TMP/f")" x
eq "the cat stub records a read" "$("$real_cat" "$RU_READS")" "$RU_TMP/f"
RU_LOSE=unreadable run cat -- "$RU_TMP/f"; code "the cat stub refuses a read" 1
RU_KILLED=1 run timeout 5 true; code "the timeout stub reports a kill" 124

# ---- the file is lost -------------------------------------------------------------------------------------------
for lose in unlink unreadable; do
  units "exit 3, file $lose" undefined RU_RC=3 RU_OUT="$good" RU_LOSE="$lose"
  unread "exit 3, file $lose"
  for st in 1 2 127; do
    units "exit $st, file $lose" bad RU_RC="$st" RU_OUT="$good" RU_LOSE="$lose"
    unread "exit $st, file $lose"
  done
  units "timed out, file $lose" bad RU_KILLED=1 RU_OUT="$good" RU_LOSE="$lose"
  unread "timed out, file $lose"
  units "exit 0, file $lose" bad RU_OUT="$good" RU_LOSE="$lose"
done

# ---- the file is there ------------------------------------------------------------------------------------------
units "exit 3 with good lines" undefined RU_RC=3 RU_OUT="$good"
unread "exit 3 with good lines"
for st in 1 2 127; do
  units "exit $st with good lines" bad RU_RC="$st" RU_OUT="$good"
  unread "exit $st with good lines"
done
units "timed out with good lines" bad RU_KILLED=1 RU_OUT="$good"
unread "timed out with good lines"
units "exit 0 with good lines prints them" "$good" RU_OUT="$good"
units "exit 0 with no output" none
units "exit 0 with a broken line" bad RU_OUT="u1 only"

finish
