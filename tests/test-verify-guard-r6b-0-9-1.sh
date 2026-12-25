#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1, fix round 6's own review (r7): reading a % where quote marks end a $name must stand beside the reading
# without it, not replace it. A variable named after a declaration word, or after the start of one, that holds that
# word is seen only without the %.
#   SETS: each line is shown to set the key in a child bash, then refused naming it, for every key.
#   COST: lines at the 1,024-byte cap full of a $name and a quote mark: exit 0 or 2 within 5 s.
# KEY is the guard key; OP is "=" in the environment. Calls the guard directly. Needs no git history; synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
ALLK=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS VENDORED_PATHS IDENTIFIER_PATTERNS)
unset "${ALLK[@]}" EXTRA_FAST_CMD AV_GUARD_INHERITED MODE LOGDIR ENV BASH_ENV OP

mapfile -t SETS <<'EOF'
declare=declare; export KEY; shopt -s nullglob; "$declare" zz=";"* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; $declare"" zz=\;* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; "$declare" zz="&"* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; "$declare" zz="|"? -i y; y="KEY $OP 5"; <step>
typeset=typeset; export KEY; shopt -s nullglob; "$typeset" zz=";"* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; g=\*; o=-i; "$declare" zz=";"$g $o y; y="KEY $OP 5"; <step>
dec=dec; export KEY; shopt -s nullglob; $dec"lare" zz=";"* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; "$declare" zz=" "* -i y; y="KEY $OP 5"; <step>
declare=declare; export KEY; shopt -s nullglob; "$declare" zz=* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; "$e"declare zz=";"* -i y; y="KEY $OP 5"; <step>
export KEY; shopt -s nullglob; $e"declare" zz=" "* -i y; y="KEY $OP 5"; <step>
EOF
eq "harness: every listed line was read" "${#SETS[@]}" 11

cat > "$WORK/guard.sh" <<'EOF'
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
EXTRA_FAST_CMD=$3
av_extra_fast_guard
EOF
guard() { run timeout 30 env -i PATH="$PATH" HOME="$HOME" bash --norc --noprofile "$WORK/guard.sh" "$WORK" "$CORE" "$1"; }  # guard <line>
mkdir "$WORK/cwd"
for k in "${ALLK[@]}"; do
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s=${%s-<unset>}"\n' "$k" "$k" > "$WORK/step-$k"; chmod +x "$WORK/step-$k"
  for l in "${SETS[@]}"; do
    f=${l//KEY/"$k"}; f=${f//"<step>"/"$WORK/step-$k"}
    got=$(cd "$WORK/cwd" && env -i PATH="$PATH" OP='=' timeout 30 bash --norc --noprofile -c "$f" 2>/dev/null </dev/null)
    eq "$k: bash sets it: $l" "$got" "$k=5"
    guard "$f"
    code "$k: refused: $l" 2
    has "$k: and named: $l" "EXTRA_FAST_CMD sets $k:"
  done
done

# ---- Cost: the reading with the % takes one pass for each $name with a quote mark after it --------------------------
for u in '$a"' '$a""' '"$a"' '$a\ ' '$declare" "* '; do
  l='echo PROTECTED_TESTS; echo '
  while (( ${#l} + ${#u} <= 1024 )); do l+=$u; done
  s=$EPOCHREALTIME; guard "$l"; t=$(( (${EPOCHREALTIME/[.,]/} - ${s/[.,]/}) / 1000 ))
  if (( rc == 0 || rc == 2 )); then ok; else bad "cost: a line full of $u exits 0 or 2 (exit $rc)"; fi
  if (( t < 5000 )); then ok; else bad "cost: a line full of $u takes under 5 s ($t ms)"; fi
done

finish
