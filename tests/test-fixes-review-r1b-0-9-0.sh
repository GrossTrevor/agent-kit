#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold jq programs
# shellcheck disable=SC2088  # a literal ~/ is what the summary holds
# core-0-9-0-fixes, review fix round r1b:
# - F1: a header item of INSTALL_EXTRA_RULES under ~/install-home/ (or install-home.kit/, and so on) has its pending copy
#   beside pending/install-home/, never in it, so it can't overwrite a saved edit or write through a saved link.
# - F2: an inherited nocasematch doesn't loosen a bounded row's comparisons in hooks/kit-guard-tests.sh.
# - F3: a link target's trailing newlines are part of it, to the comparison and to what an earlier install held.
# - F4: a bounded row's Edit or MultiEdit that is too much work to check is refused: the sum over its edits of the text's
#   size is over 16 MiB, or the sum of that size divided by old_string's length is over 262144.
# Both mock kits where the kit's adapter or layout matters, as parallel groups. Synthetic data only; needs no git
# history. SHOW=1 prints each answer.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" GIT_CEILING_DIRECTORIES="$WORK"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
unset HAWTHORNE_RUN HAWTHORNE_APPROVED HAWTHORNE_NOW MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_NAME BASE_BRANCH
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG INSTALL_EXTRA_RULES
unset MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL KI_TOOL_TIMEOUT
if_setup || { out=""; bad "the stubs are written"; finish; exit 1; }
HOOK="$CORE/hooks/kit-guard-tests.sh"

sec() {  # sec <heading>: the items of the summary section whose heading line starts with <heading>
  awk -v h="$1" 'on && /^[ \t]/ { sub(/^[ \t]+/, ""); print; next } { on = 0 } index($0, h) == 1 { on = 1 }' <<<"$IF_OUT"
}
target() { readlink -n -- "$1" && printf x; }  # a link's target with its trailing newlines, then an x
sha() { printf '%s' "$1" | sha256sum | cut -c 1-64; }

# ---- F1 and F3 through the installer ----------------------------------------------------------------------------------
# <path under HOME>|<the path its pending copy has under pending/>
ITEMS=(
  'install-home/kit/example.md|install-home.kit/kit/example.md'
  'install-home.kit/kit/example.md|install-home.kit.kit/kit/example.md'
  'install-home.kit.kit|install-home.kit.kit.kit'
  'install-homer/kit/example.md|install-homer/kit/example.md'
  'sub/install-home/kit/example.md|sub/install-home/kit/example.md'
)
kept_ok() {  # kept_ok <label>: each item's pending copy, diff and Kept line are at its own path
  local l=$1 it rel pc t='~' line
  for it in "${ITEMS[@]}"; do
    rel=${it%%'|'*} pc=${it#*'|'}
    if [[ ! -L $P/$pc ]] && cmp -s -- "$G/kitver" "$P/$pc"; then ok
    else out=$(find "$P" 2>&1); bad "$l, F1: pending/$pc holds the kit's version of $rel"; fi
    out=$(head -n 2 "$P/$pc.diff" 2>&1)
    eq "$l, F1: pending/$pc.diff names the file it is about" "${out%%$'\n'*}" "--- $t/$rel (yours)"
    line=$(sec Kept | grep -F -- "~/$rel: ")
    eq "$l, F1: the Kept item of $rel names the copy's path" "$line" \
      "~/$rel: edited, so not overwritten; the kit's version and a diff: ~/.config/$NAME/pending/$pc.diff"
  done
}
g_install() {  # g_install <mock>
  local l="$1" K IH NAME P it rel got man
  local G=$WORK/g-install-$1
  # Local, so the group's totals still go to the outer WORK.
  local WORK=$G IF_TMP IF_CWD
  local -a lines=()
  IF_TMP=$G/tmp IF_CWD=$G/cwd K=$G/kit
  mkdir -p "$G"
  for it in "${ITEMS[@]}"; do lines+=("INSTALL_EXTRA_RULES=~/${it%%'|'*}|@KIT@/core/VERSION"); done
  if_kit "$K" "$1" "${lines[@]}" || { out=""; bad "$l: the scratch kit is built"; return; }
  printf 'a synthetic example\n' > "$K/kit/example.md"
  ln -s adapter.sh "$K/kit/link-same"
  ln -s adapter.sh "$K/kit/link-nl"
  if_home h
  if [[ $1 == web ]]; then NAME=mock-web-kit IH=$HOME/.local/share/mock-web-kit
  else NAME=mock-workspace-kit IH=$HOME/.local/share/mock-workspace-home; fi
  P=$HOME/.config/$NAME/pending man=$HOME/.config/$NAME/install-home.sha256
  if_install "$K"
  code "$l: the first install, exit 0" 0
  cp -- "$HOME/install-home/kit/example.md" "$G/kitver" || { out=""; bad "$l: the header item is placed"; return; }
  eq "$l, F3: a link without a newline hashes as before" "$(grep -F '  kit/link-same' "$man")" "$(sha symlink:adapter.sh)  kit/link-same"

  printf 'MY LOCAL EDIT\n' > "$IH/kit/example.md"
  for it in "${ITEMS[@]}"; do printf 'an edited extra rule\n' >> "$HOME/${it%%'|'*}"; done
  ln -sfn $'adapter.sh\n\n' "$IH/kit/link-nl"
  if_install "$K"
  code "$l: the install over the edits, exit 0" 0
  if [[ ! -L $P/install-home/kit/example.md && $(cat -- "$P/install-home/kit/example.md" 2>&1) == "MY LOCAL EDIT" ]]; then ok
  else out=$(head -n 3 -- "$P/install-home/kit/example.md" 2>&1); bad "$l, F1: the saved copy is the user's edit"; fi
  got=$(sec 'Replaced (local edits saved):' | grep -cF -- "/kit/example.md: replaced; your copy and a diff: ~/.config/$NAME/pending/install-home/kit/example.md.diff")
  eq "$l, F1: the saved edit is listed where it is" "$got" 1
  kept_ok "$l"
  for it in "${ITEMS[@]}"; do
    rel=${it%%'|'*}
    out=$(tail -n 1 -- "$HOME/$rel")
    eq "$l, F1: $rel is still the user's" "$out" 'an edited extra rule'
  done

  if [[ -L $P/install-home/kit/link-nl ]]; then eq "$l, F3: the re-pointed link is saved with its newlines" "$(target "$P/install-home/kit/link-nl")" $'adapter.sh\n\nx'
  else out=$(find "$P" 2>&1); bad "$l, F3: a link re-pointed to add newlines is saved"; fi
  got=$(sec 'Replaced (local edits saved):' | grep -cF -- "/kit/link-nl: replaced; your copy")
  eq "$l, F3: and listed once" "$got" 1
  [[ ! -e $P/install-home/kit/link-same && ! -L $P/install-home/kit/link-same ]] && ok || bad "$l, F3: the untouched link isn't saved"
  eq "$l, F3: the kit's own link is back" "$(target "$IH/kit/link-nl")" adapter.shx

  # The saved edit is a link: nothing may be written through it.
  printf 'MY NOTES\n' > "$HOME/notes.md"
  ln -sfn "$HOME/notes.md" "$IH/kit/example.md"
  if_install "$K"
  code "$l: the install over a link, exit 0" 0
  eq "$l, F1: the file the link points at is as it was" "$(cat -- "$HOME/notes.md")" 'MY NOTES'
  if [[ -L $P/install-home/kit/example.md ]]; then eq "$l, F1: the saved edit is that link" "$(readlink -- "$P/install-home/kit/example.md")" "$HOME/notes.md"
  else out=$(ls -la -- "$P/install-home/kit" 2>&1); bad "$l, F1: the saved edit is that link"; fi
  kept_ok "$l, a link"
}

# ---- F3: what an earlier, failed install held -------------------------------------------------------------------------
g_carry() {
  local G=$WORK/g-carry got
  local -a ki_home_edits=()
  mkdir -p "$G/held" "$G/work" "$G/out"
  # shellcheck source=../lib/install/home.sh
  . "$CORE/lib/install/home.sh"
  ln -s adapter.sh "$G/held/differs"; ln -s $'adapter.sh\n' "$G/out/differs"
  ln -s $'adapter.sh\n' "$G/held/same"; ln -s $'adapter.sh\n' "$G/out/same"
  ln -s $'adapter.sh\n' "$G/held/again"; ln -s adapter.sh "$G/out/again"; ln -s $'adapter.sh\n' "$G/out/again.earlier-1"
  ki_home_carry "$G/held" "$G/work" "$G/out"; rc=$?
  out=""; code "F3: the held copies join the new ones" 0
  if [[ -L $G/out/differs.earlier-1 ]]; then eq "F3: a held link that differs by a newline is kept too" "$(target "$G/out/differs.earlier-1")" adapter.shx
  else out=$(ls -la "$G/out"); bad "F3: a held link that differs by a newline is kept too"; fi
  eq "F3: and the newer one is as it was" "$(target "$G/out/differs")" $'adapter.sh\nx'
  [[ ! -L $G/out/same.earlier-1 ]] && ok || bad "F3: a held link with the same newline is the same link"
  [[ ! -L $G/out/again.earlier-2 ]] && ok || bad "F3: a held link already kept as .earlier-1 isn't kept twice"
  got=$(printf '%s\n' "${ki_home_edits[@]}")
  eq "F3: only the one is listed" "$got" differs.earlier-1
}

# ---- F2: the guard ----------------------------------------------------------------------------------------------------
PRELUDE='
def s($c): $c * 64;
def at($n; f): split("\n") | .[$n - 1] |= f | join("\n");
def sum($n; $c): at($n; s($c) + .[64:]);
'
FIXTURE='["# Synthetic Sums", s("1") + "  web/agents/reviewer.md", s("2") + "  web/agents/Reviewer.md",
  s("3") + "  web/agents/planner.md"] | join("\n") + "\n"'
SUMS=tests/fixtures/sums.sha256

# Globals of a hook group: R (the repo), PX (what plan.md puts before R's paths), A (KIT_ADAPTER), KN, CONF, APD, G, B.
setup() {  # setup <mock> <fixture file>: a repo whose main has the file, on a branch, and the run's approved directory
  local d=$G/kit
  cp -R "$CORE/tests/mocks/$1/kit" "$d" || return 1
  A=$d/adapter.conf
  if [[ $1 == web ]]; then KN=mock-web-kit PX="" CONF=.kit/mock.conf R=$G/repo
  else
    KN=mock-workspace-kit PX=src/a/ CONF="" R=$G/ws/src/a
    mkdir -p "$G/ws/.wskit"; printf 'BASE_BRANCH=main\n' >"$G/ws/.wskit/kit.conf"
  fi
  new_git "$R" main; mkdir -p "$R/tests/fixtures"; cp "$2" "$R/$SUMS"
  [[ -z "$CONF" ]] || { mkdir -p "$R/${CONF%/*}"; printf 'BASE_BRANCH=main\n' >"$R/$CONF"; }
  git -C "$R" add -A && git -C "$R" commit -qm base && git -C "$R" checkout -q -b topic || return 1
  APD="$HOME/.local/state/$KN/hawthorne/approved/0123456789abcdef/run-20261223T220000Z"
  mkdir -p "$APD"; printf '{"synthetic": true}\n' >"$APD/settings.json"
}
pins() {  # pins <change>
  jq -nc --arg f "$PX$SUMS" --arg c "$1" '[{slug: "demo", file: $f, task: "T2", change: $c}]' >"$APD/pinned.json"
}
payload() {  # payload <tool> <jq for tool_input, without file_path>: into $G/payload
  jq -nc --rawfile b "$B" --arg tool "$1" --arg f "$R/$SUMS" --arg cwd "$R" "$PRELUDE"'
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default", hook_event_name: "PreToolUse",
     tool_name: $tool, tool_input: ({file_path: $f} + ('"$2"'))}' >"$G/payload" || { echo "Bail out! not jq: $2"; exit 2; }
}
# The limit only ends a hook that would run for minutes, so a case that should be refused fails instead of hanging.
feed() {  # feed [<VAR=value>...]: the hook over $G/payload; its output in $out, the exit in $rc
  out=$(cd "$R" && timeout 90 env "$@" "KIT_ADAPTER=$A" "HAWTHORNE_APPROVED=$APD/settings.json" "$HOOK" <"$G/payload" 2>&1); rc=$?
  if (( SHOW )); then printf '\nexit %s\n%s\n' "$rc" "$out"; fi
}
try() {  # try <ok|no> <label> <tool> <jq for tool_input> [<VAR=value>...]
  local want=$1 label=$2
  payload "$3" "$4"; shift 4
  feed "$@"
  if [[ $want == ok ]]; then
    [[ $rc == 0 && -z $out ]] && ok || bad "$label: allowed (exit $rc)"
  else
    [[ $rc == 2 && $out == *"sum lines only"* ]] && ok || bad "$label: refused by the bounded row (exit $rc)"
  fi
}
w() { try "$1" "$2" Write "{content: (\$b | $3)}" "${@:4}"; }
cases() {  # cases <label> [<VAR=value>...]: the same answers whatever the environment holds
  local l=$1
  shift
  w ok "$l: a named sum changed" 'sum(2; "0")' "$@"
  try ok "$l: an Edit of a named sum" Edit '{old_string: s("1"), new_string: s("0")}' "$@"
  w no "$l: a comment's letter case changed" 'at(1; ascii_downcase)' "$@"
  try no "$l: the same by Edit" Edit '{old_string: "Synthetic Sums", new_string: "synthetic sums"}' "$@"
  w no "$l: the name's letter case changed on a named line" 'at(2; s("0") + "  web/agents/REVIEWER.md")' "$@"
  w no "$l: the sum of a name that differs from the source in letter case" 'sum(3; "0")' "$@"
  w no "$l: an uppercase sum" 'sum(2; "A")' "$@"
  w no "$l: another source's sum" 'sum(4; "0")' "$@"
}
g_hook() {  # g_hook <mock>
  G=$WORK/g-hook-$1; mkdir -p "$G"
  B=$G/base.sha256
  jq -nj "$PRELUDE $FIXTURE" >"$B" || return 1
  setup "$1" "$B" || { out=""; bad "$1: the repo is built"; return; }
  pins 'sum lines: agents/reviewer.md'
  # The options do reach a child bash from its environment, or the groups below would prove nothing.
  env BASHOPTS=nocasematch bash -c '[[ A == a ]]' && ok || bad "$1: BASHOPTS carries nocasematch in"
  env BASHOPTS=nocaseglob:extglob SHELLOPTS=noglob bash -c 'shopt -q nocaseglob && [[ -o noglob ]]' && ok || bad "$1: and the others"
  cases "$1, F2, a plain environment"
  cases "$1, F2, with nocasematch" BASHOPTS=nocasematch
  cases "$1, F2, with nocaseglob and extglob" BASHOPTS=nocaseglob:extglob
  cases "$1, F2, with noglob" SHELLOPTS=noglob
}

# ---- F4: the work a bounded row's edit may take -----------------------------------------------------------------------
WORKMSG="too much work to check: use fewer edits, a longer old_string, or Write"
judged() {  # judged <ok|no> <label> <tool> <jq for tool_input>: the answer, its time, and 30 s for a refusal
  local t0 t1 ms
  payload "$3" "$4"
  t0=${EPOCHREALTIME//[!0-9]/}
  feed
  t1=${EPOCHREALTIME//[!0-9]/}
  ms=$(( (t1 - t0) / 1000 ))
  echo "# time: $2: $ms ms (exit $rc)"
  if [[ $1 == ok ]]; then
    [[ $rc == 0 && -z $out ]] && ok || bad "F4: $2: allowed (exit $rc)"
  else
    [[ $rc == 2 && $out == *"$WORKMSG"* ]] && ok || bad "F4: $2: refused as too much work (exit $rc)"
    (( ms <= 30000 )) && ok || bad "F4: $2: refused within 30 s ($ms ms)"
  fi
}
# <n> edits, each on one line of the large file, so only the sizes add up to much.
a_line_each() {  # a_line_each <n>
  printf '{edits: [range(0; %d) | "web/gen/\\(100000 + . * 100)/" as $n
    | {old_string: (s("a") + "  " + $n), new_string: (s("b") + "  " + $n)}]}' "$1"
}
# <n> replace_all edits, each turning every run of <len> of one letter into the next one's.
runs() {  # runs <n> <len>
  printf '{edits: [range(0; %d) as $i | "abcdef"[$i %% 6 : $i %% 6 + 1] as $o | "abcdef"[($i + 1) %% 6 : ($i + 1) %% 6 + 1] as $p
    | {old_string: ($o * %d), new_string: ($p * %d), replace_all: true}]}' "$1" "$2" "$2"
}
g_work() {
  local size sum
  G=$WORK/g-work; mkdir -p "$G"
  B=$G/base.sha256
  # Lines of 100 bytes, all of a named source, so every one can change.
  jq -nj "$PRELUDE"' range(0; 10485) | s("a") + "  web/gen/\(100000 + .)/agents/reviewer.md\n"' >"$B" || return 1
  size=$(($(wc -c <"$B")))
  # 16 of it are within 16 MiB and 17 aren't; a quarter of it is within 262144 and a third isn't.
  eq "F4: the large file's size" "$size" 1048500
  setup web "$B" || { out=""; bad "F4: the repo is built"; return; }
  pins 'sum lines: agents/reviewer.md'

  judged ok "16 edits of a line each on 1 MiB" MultiEdit "$(a_line_each 16)"
  judged no "17 edits of a line each on 1 MiB" MultiEdit "$(a_line_each 17)"
  judged no "100 edits of a line each on 1 MiB" MultiEdit "$(a_line_each 100)"

  judged ok "an old_string of 4 bytes" Edit '{old_string: "aaaa", new_string: "bbbb"}'
  judged no "an old_string of 3 bytes" Edit '{old_string: "aaa", new_string: "bbb"}'
  judged no "an old_string of 1 byte, matching hundreds of thousands of times" Edit '{old_string: "a", new_string: "b", replace_all: true}'
  judged ok "an old_string of 16 bytes, everywhere" Edit '{old_string: ("a" * 16), new_string: ("b" * 16), replace_all: true}'
  judged ok "worst accepted: one edit, 262125 of size over length" Edit '{old_string: "aaaa", new_string: "bbbb", replace_all: true}'
  judged ok "worst accepted: 16 edits, each on every line" MultiEdit "$(runs 16 64)"
  judged ok "2 edits of an 8-byte old_string" MultiEdit "$(runs 2 8)"
  judged no "3 edits of an 8-byte old_string" MultiEdit "$(runs 3 8)"
  judged no "100 edits of an 8-byte old_string" MultiEdit "$(runs 100 8)"

  # 100 ordinary edits on a file the size of the render sums.
  G=$WORK/g-work-render; mkdir -p "$G"
  B=$G/base.sha256
  cp "$CORE/tests/fixtures/render-0.4.0.sha256" "$B" || return 1
  setup web "$B" || { out=""; bad "F4: the second repo is built"; return; }
  pins 'sum lines: agents/reviewer.md'
  sum=$(grep -m1 -F '  web/agents/reviewer.md' "$B") || { out=""; bad "F4: the render sums name the reviewer"; return; }
  judged ok "100 edits on a file the size of the render sums" MultiEdit \
    "{edits: [range(0; 100) | [\"${sum:0:64}\", (\"0\" * 64)] as \$p | {old_string: \$p[. % 2], new_string: \$p[(. + 1) % 2]}]}"
}

# ---- run them ---------------------------------------------------------------------------------------------------------
mkdir -p "$WORK/res"
group() {  # group <name> <function> [<argument>]: its own counts, written last, so one that died has none
  pass=0 fail=0
  "${@:2}"
  printf '%d %d done\n' "$pass" "$fail" >"$WORK/res/$1"
}
tally() {  # tally <name>
  local p="" f="" d=""
  cat -- "$WORK/res/$1.log"
  read -r p f d 2>/dev/null <"$WORK/res/$1"
  if [[ $d == "done" && $p =~ ^[0-9]+$ && $f =~ ^[0-9]+$ ]] && (( p + f > 0 )); then
    echo "# $1: $p passed, $f failed"; pass=$((pass + p)) fail=$((fail + f))
  else out=$(tail -n 5 "$WORK/res/$1.log"); bad "the group $1 ran to its end"; fi
}
for m in web workspace; do
  ( group "install-$m" g_install "$m" ) >"$WORK/res/install-$m.log" 2>&1 &
  ( group "hook-$m" g_hook "$m" ) >"$WORK/res/hook-$m.log" 2>&1 &
done
( group carry g_carry ) >"$WORK/res/carry.log" 2>&1 &
wait
# Alone, so the other groups don't count in its times.
( group work g_work ) >"$WORK/res/work.log" 2>&1
for g in install-web install-workspace hook-web hook-workspace carry work; do tally "$g"; done
chmod -R u+rwX "$WORK" 2>/dev/null
finish
