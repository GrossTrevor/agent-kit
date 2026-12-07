#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, awk programs and regexes
# core-0-7-0-status T20 (tasks.md T19; R27, R28, R29, R34; D-1 A; design §11): kit-info bug-report and the shared
# scrubber. On both mocks, each case in a fresh scratch kit (a web repo, or a workspace with one repo under src/):
# - The report holds, in this order, the versions, the health lines (with health's exit code noted), the slots, the
#   --cmd text and the failing output, each after a heading and inside a fence (``` or ~~~), with the output read from
#   --output-file and, separately, from stdin. It ends with design §11's closing line, and the command prints
#   "wrote <path> (<n> values replaced); read it before you carry it to another machine".
# - Scrubbed: the host name (short and full, from a hostname stub on PATH), $USER, $HOME, the kit root's and each
#   repo's directory name, an email, an IP and an IDENTIFIER_PATTERNS match (the repo config's) each become a token.
# - A bad IDENTIFIER_PATTERNS writes nothing and exits 2. --cmd's text is never run (D-1 A): markers stay absent.
# - Mode 600, at <top>/.agent/bug-reports/<YYYYMMDDTHHMMSSZ>.md, .agent/ excluded from git, nothing else in the tree
#   changes, nothing from .agent/ is copied in; in a linked worktree it's written at the worktree's own top; outside
#   any git repo (a plain directory, and the workspace root) it exits 2 and writes nothing; output is capped.
# - report_scrub's output is byte-identical to 0.6.2's (its body copied below as ref_scrub) on the locked steps-report
#   fixtures and on lines taken from the locked report tests, with no, good and bad IDENTIFIER_PATTERNS; redact_scrub
#   <patterns> (lib/redact.sh) gives the same bytes.
# - kit-info --help lists bug-report and is exactly the header's comment block (R34), however long that grows.
# Synthetic data only: the host, user and names are made up, ids are built at run time (no literal run of twelve
# digits; tests/test-clean.sh). No git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }

# The machine, made up: a hostname stub first on PATH, and a synthetic user. Health's required tools are stubbed too.
HOST_S=box-synth-01
HOST_F=box-synth-01.corp-synth.invalid
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
cat > "$WORK/bin/hostname" <<EOF
#!/bin/sh
case "\${1:-}" in
  -f|--fqdn|--long|-A|--all-fqdns) echo $HOST_F ;;
  *) echo $HOST_S ;;
esac
EOF
chmod +x "$WORK/bin/hostname"
export USER=ursynth LOGNAME=ursynth HOSTNAME=$HOST_S
PAT='tkt-[0-9][0-9][0-9][0-9]'
CLOSING='Read this file before carrying it to another machine: the scrub removes known shapes and names, not everything.'
WROTE_RE='^wrote (.+) \(([0-9]+) values? replaced\); read it before you carry it to another machine$'
mkdir -p "$WORK/in" "$WORK/markers"
: > "$WORK/in/empty"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

# mkkit <mock> <case> [<IDENTIFIER_PATTERNS>]: a fresh kit-enabled scratch kit. Sets KIT_ADAPTER, KROOT (the kit
# root), REPO (the git repo to run in) and NAMES (the directory names the scrub must replace, space-separated).
mkkit() {
  local m=$1 c=$2 pat=${3:-} conf
  case $m in
    web)
      export KIT_ADAPTER="$WEB_A"
      KROOT="$WORK/web-synth-$c"; new_git "$KROOT"; REPO=$KROOT; NAMES="web-synth-$c"; conf="$KROOT/.kit/mock.conf" ;;
    workspace)
      export KIT_ADAPTER="$WS_A"
      KROOT="$WORK/ws-synth-$c"; mkdir -p "$KROOT/src"; new_git "$KROOT/src/pkg-synth-$c"
      REPO="$KROOT/src/pkg-synth-$c"; NAMES="ws-synth-$c pkg-synth-$c"; conf="$KROOT/.wskit/kit.conf" ;;
  esac
  mkdir -p "$(dirname "$conf")"
  printf 'BASE_BRANCH=main\n' > "$conf"
  [[ -z "$pat" ]] || printf 'IDENTIFIER_PATTERNS=%s\n' "$pat" >> "$conf"
}
# bug <dir> [args...]: kit-info bug-report run in <dir>; stdin is the caller's (always a file or /dev/null here).
bug() { local d=$1; shift; out=$(cd "$d" && "$KI" bug-report "$@" 2>&1); rc=$?; BUGOUT=$out; if (( SHOW )); then printf '\n$ (in %s) kit-info bug-report %s\n%s\n' "$d" "$*" "$out"; fi; }
# reports <top>: the bug reports under <top>/.agent/bug-reports, one a line.
reports() { find "$1/.agent/bug-reports" -maxdepth 1 -type f 2>/dev/null | sort; }
nreports() { local l; l=$(reports "$1"); if [[ -z "$l" ]]; then echo 0; else wc -l <<<"$l" | tr -d ' '; fi; }
# pos <file> <ERE> <after>: the first line number after line <after> that matches, or nothing.
pos() { RE="$2" awk -v s="$3" 'NR > s && $0 ~ ENVIRON["RE"] { print NR; exit }' "$1"; }
# seg_ok <file> <lo> <hi>: strictly between lines lo and hi, a heading line and, after it, a fence line.
seg_ok() {
  awk -v lo="$2" -v hi="$3" 'NR > lo && NR < hi { if ($0 ~ /^#+ /) h = 1; else if (h && $0 ~ /^(```|~~~)/) f = 1 } END { exit !(h && f) }' "$1"
}
# report_of <label> <top>: checks one report was written at <top> and the printed line names it; sets REP (or "").
report_of() {
  local l=$1 top=$2 n p
  REP=""
  code "$l: bug-report exits 0" 0
  out=$BUGOUT; has "$l: it prints the wrote line" "$WROTE_RE"
  n=$(nreports "$top")
  eq "$l: one report under .agent/bug-reports" "$n" 1
  (( n == 1 )) || return 0
  REP=$(reports "$top")
  eq "$l: the file is named <YYYYMMDDTHHMMSSZ>.md" "$(basename "$REP" | grep -cE '^[0-9]{8}T[0-9]{6}Z\.md$')" 1
  eq "$l: the file is mode 600" "$(stat -c %a "$REP")" 600
  p=$(sed -nE "s/$WROTE_RE/\\1/p" <<<"$BUGOUT" | head -n1)
  [[ -z "$p" || "$p" == /* ]] || p="$top/$p"
  if [[ -n "$p" && "$p" -ef "$REP" ]]; then ok; else out="printed: ${p:-nothing}; file: $REP"; bad "$l: the printed path is the file"; fi
  out=$(tail -n 1 "$REP"); eq "$l: the last line is the closing line" "$out" "$CLOSING"
}
# sections <label> <file> <cmd text> <output marker>: versions, health, slots, command, output in order, each after a
# heading and inside a fence; health's exit code noted before the slots.
sections() {
  local l=$1 f=$2 pv ph ps pc po
  pv=$(pos "$f" '^agent-kit-core [0-9]' 0)
  ph=$(pos "$f" '^(PASS|WARN|FAIL) ' "${pv:-0}")
  ps=$(pos "$f" '^(e2e|stack|graph|formatter): ' "${ph:-0}")
  pc=$(pos "$f" "$3" "${ps:-0}")
  po=$(pos "$f" "$4" "${pc:-0}")
  out=$(cat "$f")
  if [[ -n "$pv" && -n "$ph" && -n "$ps" && -n "$pc" && -n "$po" ]]; then ok
  else bad "$l: versions, health, slots, command and output in that order (lines: ${pv:-none} ${ph:-none} ${ps:-none} ${pc:-none} ${po:-none})"; return 0; fi
  local lo=0 hi name
  for name in versions:"$pv" health:"$ph" slots:"$ps" command:"$pc" output:"$po"; do
    hi=${name#*:}
    if seg_ok "$f" "$lo" "$hi"; then ok; else bad "$l: the ${name%%:*} section has a heading, then a fence, before its first line (lines $lo-$hi)"; fi
    lo=$hi
  done
  if [[ -n "$(awk -v lo="$ph" -v hi="$ps" 'NR > lo && NR < hi && /[Ee]xit[^0-9]{0,20}[0-9]/' "$f")" ]]; then ok
  else bad "$l: health's exit code is noted in its section"; fi
}

for m in web workspace; do
  # ---- the sections and the scrub, output from --output-file -----------------------------------------------------
  mkkit "$m" main "$PAT"
  mkdir -p "$REPO/.agent"; printf 'AGENT-PRIVATE-synth notes\n' > "$REPO/.agent/notes-synth.txt"
  before=$(git -C "$REPO" status --porcelain --untracked-files=all | grep -v '^?? \.agent/')
  {
    printf 'FILE-MARKER-synth: the failing step said\n'
    printf 'connecting to %s as %s\n' "$HOST_S" "$USER"
    printf 'resolved %s\n' "$HOST_F"
    printf 'cache=%s/cache-synth\n' "$HOME"
    printf 'cloned %s yesterday\n' "${NAMES// / and }"
    printf 'mail dev-synth@example.invalid\n'
    printf 'peer 192.0.2.7 refused\n'
    printf 'ticket tkt-4821 open\n'
  } > "$WORK/in/out-$m.txt"
  bug "$REPO" --cmd 'mocktest run --filter synth-case' --output-file "$WORK/in/out-$m.txt" < /dev/null
  report_of "$m --output-file" "$REPO"
  if [[ -n "$REP" ]]; then
    n=$(sed -nE "s/$WROTE_RE/\\2/p" <<<"$BUGOUT" | head -n1)
    if [[ -n "$n" ]] && (( n >= 7 )); then ok; else out=$BUGOUT; bad "$m: the count covers the seven kinds planted (got ${n:-none})"; fi
    sections "$m --output-file" "$REP" 'mocktest run --filter synth-case' 'FILE-MARKER-synth'
    out=$(cat "$REP")
    has "$m: the core's version" '^agent-kit-core [0-9]+\.[0-9]+\.[0-9]+'
    case $m in
      web) has "$m: the kit's version" '^mock-web-kit 1\.2\.3$' ;;
      workspace) has "$m: the kit's version" '^mock-workspace-kit 0\.9\.0$' ;;
    esac
    hasntF "$m: no short host name" "$HOST_S"
    hasntF "$m: no full host name, nor its domain" "corp-synth"
    has "$m: the host and user become [host] and [user]" '^connecting to \[host\] as \[user\]$'
    has "$m: the full host name becomes [host] whole" '^resolved \[host\]$'
    hasntF "$m: no user name" "$USER"
    hasntF "$m: no home path" "$HOME"
    for nm in $NAMES; do hasntF "$m: no directory name $nm" "$nm"; done
    case $m in
      web) has "$m: the repo name becomes [repo]" '^cloned \[repo\] yesterday$' ;;
      workspace) has "$m: the root's and the repo's names become [repo]" '^cloned \[repo\] and \[repo\] yesterday$' ;;
    esac
    hasntF "$m: no email" "dev-synth@example.invalid"
    has "$m: the email becomes [id]" '^mail \[id\]$'
    hasntF "$m: no IP" "192.0.2.7"
    has "$m: the IP becomes [ip]" '^peer \[ip\] refused$'
    hasntF "$m: no IDENTIFIER_PATTERNS match" "tkt-4821"
    has "$m: the IDENTIFIER_PATTERNS match becomes [id]" '^ticket \[id\] open$'
    hasntF "$m: no path of the core's from health or slots" "$CORE"
    hasntF "$m: nothing from .agent/ is copied in" "AGENT-PRIVATE-synth"
  fi
  if [[ -n "$REP" ]] && git -C "$REPO" check-ignore -q "${REP#"$REPO"/}"; then ok; else out=""; bad "$m: git ignores the report (.agent/ excluded)"; fi
  after=$(git -C "$REPO" status --porcelain --untracked-files=all)
  out=$after; hasnt "$m: git status shows nothing under .agent/" '\.agent/'
  eq "$m: nothing else in the tree changed" "$after" "$before"

  # ---- output from stdin ------------------------------------------------------------------------------------------
  mkkit "$m" stdin
  printf 'STDIN-MARKER-synth first line\nsecond line of the failure\n' > "$WORK/in/stdin-$m.txt"
  bug "$REPO" --cmd 'mocktest run --filter stdin-case' < "$WORK/in/stdin-$m.txt"
  report_of "$m stdin" "$REPO"
  if [[ -n "$REP" ]]; then
    sections "$m stdin" "$REP" 'mocktest run --filter stdin-case' 'STDIN-MARKER-synth'
    out=$(cat "$REP"); has "$m stdin: the whole output is there" '^second line of the failure$'
  fi

  # ---- --cmd is never run (D-1 A) ------------------------------------------------------------------------------------
  mkkit "$m" cmd
  mk="$WORK/markers/$m"
  cmdtext="touch $mk-plain; echo \$(touch $mk-subst) \`touch $mk-tick\`; mocktest run --filter never-run"
  printf 'NEVER-RUN-synth output\n' > "$WORK/in/cmd-$m.txt"
  bug "$REPO" --cmd "$cmdtext" < "$WORK/in/cmd-$m.txt"
  report_of "$m --cmd" "$REPO"
  for k in plain subst tick; do
    if [[ -e "$mk-$k" ]]; then out="$mk-$k exists"; bad "$m: --cmd's text is never run ($k)"; else ok; fi
  done
  if [[ -n "$REP" ]]; then out=$(cat "$REP"); has "$m --cmd: its text is in the report" 'mocktest run --filter never-run'; fi

  # ---- a bad IDENTIFIER_PATTERNS writes nothing and exits 2 ---------------------------------------------------------
  mkkit "$m" badpat 'tkt-('
  bug "$REPO" --cmd 'mocktest run --filter bad-pattern' --output-file "$WORK/in/out-$m.txt" < /dev/null
  code "$m: a bad IDENTIFIER_PATTERNS exits 2" 2
  hasnt "$m: a bad IDENTIFIER_PATTERNS is the scrub's refusal, not an unknown command" 'unknown command'
  hasnt "$m: a bad IDENTIFIER_PATTERNS prints no wrote line" '^wrote '
  eq "$m: a bad IDENTIFIER_PATTERNS writes no report" "$(nreports "$REPO")" 0

  # ---- a linked worktree: written at its own top ---------------------------------------------------------------------
  mkkit "$m" wt
  case $m in
    web) WT="$WORK/web-synth-wt-linked" ;;
    workspace) WT="$KROOT/wt-synth-linked" ;;
  esac
  git -C "$REPO" worktree add -q -b wt-synth "$WT" 2>/dev/null || { out=""; bad "$m: scratch worktree add"; }
  bug "$WT" --cmd 'mocktest run --filter worktree' < "$WORK/in/empty"
  report_of "$m linked worktree" "$WT"
  eq "$m: nothing is written in the main checkout" "$(nreports "$REPO")" 0
  out=$(git -C "$WT" status --porcelain --untracked-files=all); hasnt "$m: the worktree's git status shows nothing under .agent/" '\.agent/'

  # ---- outside any git repo: exit 2, nothing written ---------------------------------------------------------------
  case $m in
    web) OUTSIDE="$WORK/plain-synth"; mkdir -p "$OUTSIDE" ;;
    workspace) mkkit "$m" root; OUTSIDE=$KROOT ;;  # the workspace root holds the marker but isn't a git repo
  esac
  bug "$OUTSIDE" --cmd 'mocktest run --filter outside' < "$WORK/in/empty"
  code "$m: outside any git repo exits 2" 2
  hasnt "$m: outside git is the command's refusal, not an unknown command" 'unknown command'
  if [[ -e "$OUTSIDE/.agent/bug-reports" ]]; then out=$(ls -la "$OUTSIDE/.agent/bug-reports"); bad "$m: outside git writes nothing"; else ok; fi
done

# ---- output is capped (256 KiB, design §11) ------------------------------------------------------------------------
mkkit web cap
yes 'filler synth line of output' | head -c 1048576 > "$WORK/in/big.txt"
bug "$REPO" --cmd 'mocktest run --filter big' --output-file "$WORK/in/big.txt" < /dev/null
report_of "web cap" "$REPO"
if [[ -n "$REP" ]]; then
  sz=$(stat -c %s "$REP")
  if (( sz > 128 * 1024 && sz < 320 * 1024 )); then ok; else out="size $sz"; bad "web cap: a 1 MiB output is cut to about 256 KiB"; fi
fi

# ---- report_scrub is 0.6.2's, byte for byte ------------------------------------------------------------------------
# ref_scrub <patterns>: lib/status/report.sh's report_scrub body at 0.6.2 (with lib/redact.sh's two id expressions
# written out), with the patterns passed in instead of read from the repo config.
ref_scrub() {
  local extra=$1
  sed -E \
    -e 's#https?://[^ )|]+#[link]#g' \
    -e 's#(^|[^A-Za-z0-9])arn:[a-z][a-z-]*:[^ )|]+#\1[id]#g' \
    -e ':a; s#(^|[^0-9])[0-9]{12}([^0-9]|$)#\1[id]\2#; ta' \
    -e 's#(^|[^0-9.])[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}([^0-9.]|$)#\1[ip]\2#g' \
    -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]+#[id]#g' \
    -e 's#(^|[ (`"'"'"'])(\.{0,2}/|~/)[A-Za-z0-9._/*-]+#\1[path]#g' \
    -e 's#(^|[ (`"'"'"'])(apps|packages|src|lib|docs|scripts|tests?|e2e|formal|prisma|supabase|ship|\.agent|\.kit|\.claude)/[A-Za-z0-9._/*-]*#\1[path]#g' \
    -e 's#[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/[A-Za-z0-9._/*-]*#[path]#g' \
    -e 's#([a-z0-9-]+\.)+(com|net|org|io|dev|app|internal|local|cloud|co)([^a-z0-9.-]|$)#[host]\3#g' \
    -e 's#[A-Za-z0-9_.-]+\.(tsx?|jsx?|mjs|cjs|md|json|ya?ml|toml|sh|py|sql|css|html|lock|env)([^A-Za-z0-9]|$)#[file]\2#g' \
    -e 's#`##g' \
  | sed -E -e 's#(^|[^A-Za-z0-9])arn:[a-z][a-z-]*:[^ )|]+#\1[id]#g' -e ':a; s#(^|[^0-9])[0-9]{12}([^0-9]|$)#\1[id]\2#; ta' \
  | if [[ -n "$extra" ]]; then PAT="$extra" awk '{ gsub(ENVIRON["PAT"], "[id]"); print }'; else cat; fi
}

# The corpus: the locked steps-report fixtures, and lines from the locked report and redaction tests.
C="$WORK/corpus"; mkdir -p "$C"
for f in "$CORE"/tests/fixtures/steps-report/*.txt; do cp "$f" "$C/fixture-$(basename "$f")"; done
SIX=$(printf '%s' 424242); SIX2=$(printf '%s' 135790)
ID="$SIX$SIX2"; ID2=$(printf '%s%s' 210987 654321); ID3=$(printf '%s%s' 555000 111222); ID13="${ID}3"
REST='mail dev@example.invalid about apps/web/src/secret.ts on 10.1.2.3 and build.example.com'
{
  printf '%s\n' "account $ID then $REST" "see https://example.invalid/x then $REST" "role arn:mockcloud:iam::acct:role/x then $REST"
  printf '%s\n' "$REST and ${SIX}\`${SIX2} too" "$REST and ${SIX}\`${SIX2}\`${SIX},${SIX2}"
  printf '%s\n' "rotate arn:mockcloud:iam::$ID:role/deployer now" "Sp $ID $ID2 end" "Cm $ID,$ID2 end" "Cs $ID, $ID2 end"
  printf '%s\n' "Tr $ID $ID2 $ID3 end" "Th $ID13 end" "Tn $ID13 $ID end" "Sp [id] [id] end"
  printf '%s\n' 'host 192.0.2.7 is down' 'edit ./notes.md and ~/x/y now' 'changed config.json today'
  printf '%s\n' 'Task 3 of 5 done; 2 decisions open' '**Next**' '- Sp [id] end: Finish writing the spec.'
  printf '%s\n' 'see .agent/evidence/x.md and .kit/mock.conf (docs/specs/x/plan.md)' '"../up/path" and `code` and ``two``'
  printf '%s\n' 'ticket tkt-4821 and acct-123456 and acct-000000 open' 'café — naïve' $'a\ttab' $'crlf line\r' ''
  printf '%s\n' 'v1.2.3.4.5 and 1.2.3.4 and 300.1.1.1x' 'ops@corp-synth.invalid wrote to a.b.co today' 'see db.internal:5432'
} > "$C/lines.txt"
printf 'no final newline at %s' "$ID" > "$C/noeol.txt"
: > "$C/empty.txt"
mapfile -t CORPUS < <(find "$C" -maxdepth 1 -type f -print | sort)
if (( ${#CORPUS[@]} >= 10 )); then ok; else out="${CORPUS[*]}"; bad "the scrub corpus has the fixtures and the lines"; fi

# scrub_child <mock> <main> <fn> <outdir> <patterns>: in a child bash with report.sh sourced, <fn> on each corpus file
# into <outdir>/<name>.out, its exit code in <name>.rc. report_scrub reads the patterns from <main>'s config;
# redact_scrub gets them as its argument. Exit 97 when <fn> isn't defined.
scrub_child() {
  local m=$1 main=$2 fn=$3 o=$4 pats=$5
  mkdir -p "$o"
  env -u IDENTIFIER_PATTERNS CORE_HOME="$CORE" MAIN="$main" KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" PATS="$pats" \
    bash -c 'set -uo pipefail
      . "$CORE_HOME/lib/adapter.sh" || exit 9
      . "$CORE_HOME/lib/common.sh" || exit 9
      . "$CORE_HOME/lib/status/report.sh" || exit 9
      fn=$1 o=$2; shift 2
      declare -F "$fn" >/dev/null || exit 97
      for f in "$@"; do
        b=${f##*/}
        if [[ $fn == redact_scrub ]]; then redact_scrub "$PATS" < "$f" > "$o/$b.out"; else "$fn" < "$f" > "$o/$b.out"; fi
        echo $? > "$o/$b.rc"
      done' _ "$fn" "$o" "${CORPUS[@]}" 2>/dev/null
}
# same <label> <refdir> <dir> <bytes: 1|0>: every corpus file's output (when bytes) and success match the reference's.
same() {
  local l=$1 r=$2 d=$3 bytes=$4 f b diffs="" rr dr
  for f in "${CORPUS[@]}"; do
    b=${f##*/}
    rr=$(cat "$r/$b.rc" 2>/dev/null); dr=$(cat "$d/$b.rc" 2>/dev/null)
    if [[ -z "$dr" ]]; then diffs+="$b: not run"$'\n'; continue; fi
    if { [[ "$rr" == 0 ]] && [[ "$dr" != 0 ]]; } || { [[ "$rr" != 0 ]] && [[ "$dr" == 0 ]]; }; then diffs+="$b: exit $dr, 0.6.2's $rr"$'\n'; continue; fi
    (( bytes )) || continue
    cmp -s "$r/$b.out" "$d/$b.out" || diffs+="$b: $(diff "$r/$b.out" "$d/$b.out" | head -n 4 | tr '\n' ' ')"$'\n'
  done
  if [[ -z "$diffs" ]]; then ok; else out=$diffs; bad "$l"; fi
}

i=0
for m in web workspace; do
  case $m in web) cf=.kit/mock.conf ;; workspace) cf=.wskit/kit.conf ;; esac
  for pats in '' "$PAT" 'acct-[0-9]{6}' 'tkt-('; do
    i=$((i + 1))
    main="$WORK/scrub-$m-$i"; mkdir -p "$main/$(dirname "$cf")"
    printf 'BASE_BRANCH=main\n' > "$main/$cf"
    [[ -z "$pats" ]] || printf 'IDENTIFIER_PATTERNS=%s\n' "$pats" >> "$main/$cf"
    ref="$WORK/ref-$i"; mkdir -p "$ref"
    for f in "${CORPUS[@]}"; do ref_scrub "$pats" < "$f" > "$ref/${f##*/}.out" 2>/dev/null; echo $? > "$ref/${f##*/}.rc"; done
    bytes=1; [[ "$pats" != 'tkt-(' ]] || bytes=0
    lbl="$m, IDENTIFIER_PATTERNS=${pats:-unset}"
    scrub_child "$m" "$main" report_scrub "$WORK/rs-$i" "$pats"
    same "$lbl: report_scrub is 0.6.2's byte for byte" "$ref" "$WORK/rs-$i" "$bytes"
    scrub_child "$m" "$main" redact_scrub "$WORK/rd-$i" "$pats"
    same "$lbl: redact_scrub <patterns> (lib/redact.sh) gives report_scrub's bytes" "$ref" "$WORK/rd-$i" "$bytes"
  done
done
# The bad pattern really fails in the reference, so the case above means something.
if [[ "$(cat "$WORK/ref-4/lines.txt.rc")" != 0 ]]; then ok; else out=""; bad "0.6.2's scrub fails on tkt-( (the bad-pattern case is real)"; fi

# ---- --help: lists bug-report, and is exactly the header's comment block (R34) -------------------------------------
want=$(awk 'NR < 3 { next } /^#/ { print; next } { exit }' "$KI")
run "$KI" --help
code "--help exits 0" 0
eq "--help is the whole header comment block, from line 3 to its last line" "$out" "$want"
has "--help lists bug-report" 'kit-info bug-report'
has "--help names --cmd" '--cmd'
has "--help names --output-file" '--output-file'

finish
