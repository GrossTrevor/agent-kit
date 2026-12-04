#!/usr/bin/env bash
# PreToolUse hook (Bash). Exit 2 = block (stderr shown to Claude); exit 0 = normal permission flow.
#
# Everywhere on this machine (the web kit's guard-bash.sh, with its rule lists built by lib/kit-rules.sh):
#   0. Running a user action script (ACTIONS_DIR; core-workflow D-3). Nothing exempts it; reading one is fine.
#   1. Production actions: the built-in publish and production-migration rules plus the kit's GUARD_PROD_RULES.
#   2. Databases: a non-local database URL or -h host, and destructive tools against a non-local DATABASE_URL.
#   3. Secrets: reading real .env files through the shell.
#   4. The global deny-commands list.
# In kit-enabled repos also:
#   5. The repos' deny-commands lists (.kit and .agent).
#   6. Snapshot rewrites, unless .agent/allow-test-edits.
# Exemptions for 1-3: ERE lines in an allow-commands file. A deny line is never exempted.
# Fails closed: exit 2, ending in kit-info health, when jq or git is missing, the adapter or a library won't load, the
# payload isn't JSON, a GUARD_* entry or a policy line is broken, or anything inside the hook errors.
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
rc=0
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)

command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"    || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"     || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
. "$CORE_HOME/lib/kit-rules.sh"  || kh_refuse "lib/kit-rules.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"

cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null) || kh_refuse "the hook payload isn't JSON"
[[ -n "$cmd" ]] || exit 0
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}

kr_compile "$cwd"
(( ${#KR_BAD[@]} == 0 )) || kh_refuse "${KR_BAD[0]}"
# In a kit, which copy of each config file to read (kit_config_file): a refusal refuses every command.
if kit_scope "$cwd"; then
  kc_trust_prime "$KS_CFG" || kh_refuse "$KC_TRUST_WHY"
  [[ "$KS_ROOT" == "$KS_CFG" ]] || kc_trust_prime "$KS_ROOT" || kh_refuse "$KC_TRUST_WHY"
  # The Hawthorne guard reads the main checkout's config (base_branch "$main"): in a linked worktree that is a file
  # the two primes above may not have asked about, and base_branch would read a refusal as "unset". Ask here too.
  kit_main=$(kc_main "$KS_ROOT") || kh_refuse "can't find the main checkout of $KS_ROOT"
  [[ "$kit_main" == "$KS_ROOT" || "$kit_main" == "$KS_CFG" ]] || kc_trust_prime "$kit_main" || kh_refuse "$KC_TRUST_WHY"
fi

kn=""; ade=""; ne=""
ka_val kn KIT_NAME
block() { printf 'Blocked by %s guard: %s\n' "$kn" "$*" >&2; exit 2; }

mapfile -t KG_LINES <<<"$cmd"
# kg_m <ERE>: the ERE matches some line of the command (as grep does).
kg_m() { local l; for l in "${KG_LINES[@]}"; do [[ "$l" =~ $1 ]] && return 0; done; return 1; }
# kg_allowed: an allow-commands line matches the command.
kg_allowed() { local e; for e in "${KR_ALLOW[@]}"; do kg_m "${e#*$'\t'}" && return 0; done; return 1; }
# While the trusted-stamp rules apply (VERIFY_STAMP_TRUSTED set), a command over 131072 bytes, or with a line over
# 16384, is refused before any pattern runs: the record-hook pattern's cost grows with a line's length, and a hook that
# times out lets the call through. The lengths are bytes (G-3), whatever locale the hook runs in: a multibyte character
# counts as its bytes, so 8000 of them can't hide under the limit. Fails closed: a length that can't be read refuses.
# With the key empty, nothing runs. The function sets LC_ALL=C as a local, so the rest of the hook keeps its locale.
kg_cap() {
  local LC_ALL=C kg_len r
  kg_len=${#cmd}
  case "$kg_len" in ''|*[!0-9]*) block "this command's length can't be read, and VERIFY_STAMP_TRUSTED is set. Nothing passes until it can." ;; esac
  (( kg_len <= 131072 )) || block "this command is too long ($kg_len bytes; the limit is 131072 bytes while VERIFY_STAMP_TRUSTED is set). Split it, or write the script to a file with the file tools and run it by path."
  for r in "${KG_LINES[@]}"; do
    kg_len=${#r}
    (( kg_len <= 16384 )) || block "this command has a line that is too long ($kg_len bytes; the limit is 16384 bytes per line while VERIFY_STAMP_TRUSTED is set). Split it, or write the script to a file with the file tools and run it by path."
  done
}
(( ${#KR_TRUST[@]} == 0 )) || kg_cap
for r in "${KR_TRUST[@]}"; do kg_m "${r#*|}" && block "${r%%|*}"; done
# G-2: a $( or a case arm split over lines. Only when the command holds a $( or a case ... in, each line is also tried with
# a ) as a command start, which is where the closing ) of the $( or of an arm pattern stands on a later line.
if (( ${#KR_TRUST_ML[@]} > 0 && ${#KG_LINES[@]} > 1 )) && [[ "$cmd" == *\$\(* || "$cmd" =~ case[[:space:]].*[[:space:]]in([[:space:]]|$) ]]; then
  for r in "${KR_TRUST_ML[@]}"; do kg_m "${r#*|}" && block "${r%%|*}"; done
fi
# G-5: a kit verify mode marked user is the user's, in every session (the entries are built in lib/kit-rules.sh). Every
# match of an entry holds agent-verify or its KR_UMODE_KEY as written, so a line holding neither (a plain substring test,
# linear) never reaches the pattern, whose cost grows faster than a line's length (about the square). Each line is also
# read with its quotes and backslashes taken out (one tr -d for the whole command), as the run guard does, so a name
# split by them (x''.sh, x\.sh, a"-"b.sh, agent-verify 'mode') is matched; that copy reaches the pattern when it differs
# from the line and holds a key. A command holding a backslash-newline is read once more with those joined (x\<newline>.sh). What reaches the pattern is capped, before any pattern runs, so the cost stays bounded
# however many lines there are (a hook that times out lets the call through): each string at 16384 bytes, and all of
# them, each distinct string counted once (a line repeated is tried once), at 32768 bytes in all. An entry with no key
# (KR_UMODE_KEY out of step) is tried on every line, inside the same cap. Fails closed: tr failing refuses.
kg_bytes() { local LC_ALL=C; printf -v "$2" '%s' "${#1}"; }  # kg_bytes <string> <var>: its length in bytes
kg_umode() {
  local i r k l n s why all=0 tot=0
  local -a keys=() cand=() sl=()
  local -A seen=()
  for i in "${!KR_UMODE[@]}"; do
    k=${KR_UMODE_KEY[i]-}
    if [[ -z "$k" ]]; then all=1; elif [[ "$k" != - ]]; then keys+=("$k"); fi
  done
  # kg_uhas <string>: it holds agent-verify or a key (always, with an entry that has none)
  kg_uhas() {
    local x
    (( all )) && return 0
    [[ "$1" == *agent-verify* ]] && return 0
    for x in "${keys[@]}"; do [[ "$1" == *"$x"* ]] && return 0; done
    return 1
  }
  # kg_uadd <string>: one more string for the pattern, inside the caps; a string already added is skipped (it is
  # skipped only when the stored copy is that very string, so a key bash mishandled can only make it tried twice)
  kg_uadd() {
    [[ -n "$1" ]] || return 0
    kg_bytes "$1" n
    [[ "$n" =~ ^[0-9]+$ ]] || n=-1
    (( n >= 0 && n <= 16384 )) || block "this command has a line of $n bytes that names agent-verify or the script of a user's own verify mode (quotes and backslashes taken out, too); the limit for such a line is 16384 bytes. Split it, or write it to a file with the file tools."
    [[ "${seen["$1"]-}" == "$1" ]] && return 0
    seen["$1"]=$1
    tot=$(( tot + n ))
    (( tot <= 32768 )) || block "this command's lines that name agent-verify or the script of a user's own verify mode (each counted once, and again with quotes and backslashes taken out) come to over 32768 bytes; the limit for them is 32768 bytes in all. Split the command, or write it to a file with the file tools."
    cand+=("$1")
  }
  if kg_uhas "$cmd"; then
    for l in "${KG_LINES[@]}"; do kg_uhas "$l" && kg_uadd "$l"; done
  fi
  if [[ "$cmd" == *[\'\"\\]* ]]; then
    s=$(LC_ALL=C tr -d "'\"\\\\" <<<"$cmd") || block "the guard can't read this command for the user's own verify modes (tr failed). Nothing with a quote or backslash passes while a mode is marked user until it can: kit-info health"
    if kg_uhas "$s"; then
      mapfile -t sl <<<"$s"
      for i in "${!sl[@]}"; do
        l=${sl[i]}
        [[ "$l" == "${KG_LINES[i]-}" ]] && continue
        kg_uhas "$l" && kg_uadd "$l"
      done
    fi
    # A backslash-newline is dropped by the shell, joining the lines (mode-approve-con\<newline>fig.sh): the lines are
    # read once more joined, with quotes and backslashes taken out, as more candidates inside the same caps (a joined
    # line that is also a line above is tried once). awk joins by printing a line ending in a backslash without it and
    # without its newline, so the cost stays linear (bash's ${cmd//...} is quadratic in the matches); a line ending in
    # an escaped backslash (\\) is joined too, which only adds a candidate. Fails closed: awk or tr failing refuses.
    if [[ "$cmd" == *$'\\\n'* ]]; then
      s=$(LC_ALL=C awk '/\\$/ { printf "%s", substr($0, 1, length($0) - 1); next } { print }' <<<"$cmd" | LC_ALL=C tr -d "'\"\\\\") \
        || block "the guard can't read this command for the user's own verify modes (awk or tr failed joining its backslash-newlines). Nothing with a backslash-newline passes while a mode is marked user until it can: kit-info health"
      if kg_uhas "$s"; then
        mapfile -t sl <<<"$s"
        for l in "${sl[@]}"; do kg_uhas "$l" && kg_uadd "$l"; done
      fi
    fi
  fi
  for i in "${!KR_UMODE[@]}"; do
    r=${KR_UMODE[i]}; k=${KR_UMODE_KEY[i]-}
    why="this is the user's own verify mode ${r%%|*} (VERIFY_KIT_MODES marks it user); give the user the command: agent-verify ${r%%|*}"
    for l in "${cand[@]}"; do
      [[ -z "$k" || "$l" == *agent-verify* || ( "$k" != - && "$l" == *"$k"* ) ]] || continue
      [[ "$l" =~ ${r#*|} ]] && block "$why"
    done
  done
  return 0
}
(( ${#KR_UMODE[@]} == 0 )) || kg_umode
# G-8 (R14): the user's own Hawthorne and Moab verbs behind a scheduler (systemd-run, at, batch, crontab), or with
# CLAUDECODE cleared or set. Keep the verb lists like HW_FORBIDDEN's two entries in lib/hawthorne/policy.sh ("the user's
# own Hawthorne commands" and "the user's own Moab commands"); hooks don't source each other's libraries, so they are
# copied. kg_g8 reads the command with its quotes and backslashes taken out (unset "CLAUDECODE", CLAUDE''CODE and mo''ab
# read as the names; bash -c '...' and eval '...' read as the commands they run), cut into simple commands at
# ; & | ( ) { } ` and newlines. A ( or { after a word (blanks between or not) cuts nothing, unless the word is if, then,
# elif, else, do, while, until, time or coproc, or the name after function: there it starts no command (bash reads it as
# a syntax error, a name() definition's ( , a case pattern or a brace word), and it is the ( of quoted text ('docs
# (v1,v2): ...', "(\$n times)"). After function NAME (function worker { ...; }, function worker(...)) the ( or { opens
# the body, so it cuts, wherever the word function stands on the line (a message naming function NAME (...) is cut there
# too). $( <( >( ${ and the ( or { after an operator, a keyword or a line start still cut; so does the { or ( after the
# ) of NAME() or NAME (), and one starting a line. A line holding a backtick is read
# a second time with each `...` pair as a $, so a command word that is or begins with one (`echo env` -i, e`echo nv`)
# holds an expansion, as $(...) does; inside double quotes too. In each, the command word is found behind keywords, assignments, redirections, numbers,
# options (and a word after one) and wrappers (env, sudo, nohup, exec, command, time, timeout, nice, setsid, eval,
# builtin, xargs, stdbuf, ionice, chrt, taskset, flock, unshare, coproc, a shell, script, su, runuser, doas, watch, tmux,
# screen, parallel, find, setpriv, chroot, nsenter, sg), by path too. A user verb counts as run when the command word is
# hawthorne or moab (by path too) and the next word is a user verb, isn't written out ($x, "$@", none) or is an option;
# and when the command word holds an expansion, a glob or a comma ($m, "$M", $(...), m${x}oab, mo?b, {moab,start}), is
# alias or hash, or the line holds a backtick. One run behind a wrapper that clears the environment (sudo, su, runuser,
# doas, setpriv, exec -c, env -i) clears CLAUDECODE. Refused:
#   - a line naming a user verb (anywhere, as before) that also runs a scheduler (or a command word holding an
#     expansion, a glob or a comma, which may be one, or env -i: $b, $(echo at), $e -i), runs env with -i, - or --i...,
#     assigns CLAUDECODE, or runs unset, export -n, declare/typeset/local + or -n or a name not written out, printf -v,
#     read, or env -u/--u... while the line holds CLAUDECODE (env -uCLAUDECODE too) or a $, backtick, brace, glob or [
#     (a name not written out): unset FOO beside a mention passes;
#   - a scheduler (or such a command word) run on a line holding <<, and a user verb on that line or any later one;
#   - a user verb run (or named on a line piped into a shell, source, eval or xargs) anywhere in the command, with
#     CLAUDECODE named anywhere in it or a line clearing a name as above: a newline is a ; to the shell.
# Nothing is refused unless the command, with quotes and backslashes taken out, names hawthorne, moab or CLAUDECODE.
# A quoted ; counts as a separator: a commit message that holds "; moab start" and names CLAUDECODE is refused. So does a
# quoted $( or backtick (as in a heredoc body fed to a shell): a message line starting with `...` or - `...` and naming
# a user verb is refused, as one holding $(...) was.
# Cost (AGENTS.md: keep a guard's cost bounded): linear in the command's length, with no length limit. One awk pass does
# the pattern work (bash's ${x//[...]/}, ${x#...}, ${x%%...} and a [[ =~ ]] per line cost more than linear on a long
# string); bash then reads only the lines and simple commands awk prints, with word splitting, case globs (word,
# */word, -*x*, *[$]*) and ${x:0:n}, and cuts a word to a few hundred bytes before any ${x%%...}.
kg_g8() {
  local - out x v y t n i j r nd li envc opt xs pv clr exc pw nl=${#KG_LINES[@]} hd=0 pa=0 ca=0 ua=0 IFS=$' \t\n'
  local -a DL w L_v L_n L_c L_h L_s L_i L_u L_a L_p L_q L_b
  set -f
  # awk prints, for a line (0-based index i) with a flag set, "F i" and six flags: v names a user verb, c names
  # CLAUDECODE as a word (quotes taken out), n holds CLAUDECODE anywhere or $ ` { * ? [, h holds <<, q pipes into a
  # shell, source, eval or xargs (behind sudo, env, exec, command or nohup), b holds a backtick. Then "S i" and each
  # simple command of the line (quotes and backslashes taken out, cut at ; & | ( ) { } `) that holds a word the scan
  # looks at or a $ * ? [ , (once per line: the same text on one line reads the same); last, "N", the number of lines
  # and g: 1 when the command, quotes and backslashes taken out, names hawthorne, moab or CLAUDECODE. A line with no
  # record has every flag 0. The patterns go through the environment, which awk doesn't unescape, and match a line
  # padded with spaces.
  local vm='[^A-Za-z0-9_.-](hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)|moab[[:space:]]+(plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin))[[:space:];&|)<>"'"'"'`]'
  local cc='[^A-Za-z0-9_]CLAUDECODE[^A-Za-z0-9_]' sp='[][$`{*?]'
  local pq='[|][[:space:]]*((sudo|env|exec|command|nohup)[[:space:]]+)*([^[:space:];&|]*/)?(bash|sh|dash|ksh|zsh|source|[.]|eval|xargs)[[:space:];&|)<>]'
  local kw='env|unset|export|declare|typeset|local|printf|read|mapfile|readarray|alias|hash|systemd-run|crontab|at|batch|hawthorne|moab|CLAUDECODE|sudo|su|runuser|doas|setpriv|exec|[$*?[,]'
  local aw=$'BEGIN { g = 0 }\n{ r = $0; d = r; gsub(/[\001\003\004]/, " ", d); gsub(/[\'"\\\\]/, "", d)\n'
  aw+=$'  if (index(d, "hawthorne") || index(d, "moab") || index(d, "CLAUDECODE")) g = 1\n'
  aw+=$'  v = ((" " r " ") ~ ENVIRON["KG8_VM"] || (" " d " ") ~ ENVIRON["KG8_VM"]) ? 1 : 0; c = ((" " d " ") ~ ENVIRON["KG8_CC"]) ? 1 : 0\n'
  aw+=$'  f = v "" c "" ((index(d, "CLAUDECODE") || r ~ ENVIRON["KG8_SP"]) ? 1 : 0) "" (index(r, "<<") ? 1 : 0) "" (((d " ") ~ ENVIRON["KG8_PQ"]) ? 1 : 0) "" (index(d, "`") ? 1 : 0)\n'
  aw+=$'  if (f != "000000") print "F " (NR - 1) " " f\n'
  aw+=$'  d = " " d; gsub(/[A-Za-z0-9_.:\/-][ \t]*[({]/, "&\003", d)\n'
  aw+=$'  gsub(/[^A-Za-z0-9_.:\/-](if|then|elif|else|do|while|until|time|coproc)[ \t]*[({]\003/, "&\004", d)\n'
  aw+=$'  if (index(d, "function")) gsub(/[^A-Za-z0-9_.:\/-]function[ \t]+[^ \t;&|(){}]+[ \t]*[({]\003/, "&\004", d)\n'
  aw+=$'  gsub(/\003\004/, "", d); gsub(/[({]\003/, " ", d)\n'
  aw+=$'  if (index(d, "`")) { o = d; gsub(/`[^`]*`/, "$", o); d = d "\001" o }\n'
  aw+=$'  gsub(/[;&|(){}`]/, "\001", d); n = split(d, P, "\001")\n'
  aw+=$'  split("", U); for (k = 1; k <= n; k++) if (!(P[k] in U) && P[k] ~ ENVIRON["KG8_KW"]) { U[P[k]] = 1; print "S " (NR - 1) " " P[k] } }\n'
  aw+=$'END { print "N " NR " " g }'
  out=$(KG8_VM=$vm KG8_CC=$cc KG8_SP=$sp KG8_PQ=$pq KG8_KW=$kw awk "$aw" <<<"$cmd") || return 2
  mapfile -t DL <<<"$out"
  nd=${#DL[@]}
  (( nd > 0 )) || return 2
  # The last record is N, with the line count bash sees and g; with g 0 nothing here can refuse.
  read -r -a w <<<"${DL[nd - 1]}"
  [[ ${#w[@]} == 3 && "${w[0]}" == N && "${w[1]}" == "$nl" && "${w[2]}" == [01] ]] || return 2
  [[ "${w[2]}" == 1 ]] || return 0
  for (( r = 0; r < nd - 1; r++ )); do
    read -r -a w <<<"${DL[r]}"
    n=${#w[@]}
    (( n >= 3 )) || return 2
    li=${w[1]}
    [[ "$li" == [0-9]* && "$li" != *[!0-9]* && ${#li} -le 9 ]] && (( 10#$li < nl )) || return 2
    li=$(( 10#$li ))
    [[ -n "${L_v[li]:-}" ]] || { L_v[li]=0 L_c[li]=0 L_n[li]=0 L_h[li]=0 L_q[li]=0 L_b[li]=0 L_s[li]=0 L_i[li]=0 L_u[li]=0 L_a[li]=0 L_p[li]=0; }
    case "${w[0]}" in
      F)
        (( n == 3 )) && [[ "${w[2]}" == [01][01][01][01][01][01] ]] || return 2
        x=${w[2]}
        L_v[li]=${x:0:1} L_c[li]=${x:1:1} L_n[li]=${x:2:1} L_h[li]=${x:3:1} L_q[li]=${x:4:1} L_b[li]=${x:5:1}
        continue ;;
      S) ;;
      *) return 2 ;;
    esac
    envc=0 opt=0 xs=0 clr=0 exc=0 i=2
    while (( i < n )); do
      x=${w[i]}; [[ "$x" == '$'* ]] && x=${x:1}
      case "$x" in
        if|then|elif|else|do|while|until|'!'|time) i=$(( i + 1 )); opt=0; continue ;;
        [0-9]*|'<'*|'>'*) i=$(( i + 1 )); opt=0; continue ;;
        -*)
          if (( envc )); then
            case "$x" in -|-*i*) L_i[li]=1 ;; esac
            case "$x" in -*u*) L_u[li]=1 ;; esac
          fi
          (( exc )) && [[ "$x" == -*c* ]] && clr=1  # exec -c runs the command with an empty environment
          i=$(( i + 1 )); opt=1; continue ;;
        env|*/env) envc=1; i=$(( i + 1 )); opt=1; continue ;;
        sudo|su|runuser|doas|setpriv|*/sudo|*/su|*/runuser|*/doas|*/setpriv)  # these reset the environment (sudo by default)
          clr=1; i=$(( i + 1 )); opt=1; continue ;;
        exec|*/exec) exc=1; i=$(( i + 1 )); opt=1; continue ;;
        nohup|command|timeout|nice|setsid|eval|builtin|xargs|stdbuf|ionice|chrt|taskset|flock|unshare|coproc|\
        bash|sh|dash|ksh|zsh|script|watch|tmux|screen|parallel|find|chroot|nsenter|sg|\
        */nohup|*/timeout|*/nice|*/setsid|*/xargs|*/stdbuf|*/ionice|*/chrt|*/taskset|*/flock|*/unshare|*/time|\
        */bash|*/sh|*/dash|*/ksh|*/zsh|*/script|*/watch|*/tmux|*/screen|*/parallel|*/find|*/chroot|*/nsenter)
          i=$(( i + 1 )); opt=1; continue ;;
      esac
      if [[ "$x" == [A-Za-z_]*=* ]]; then
        # The name is the part before the first =; cut first, as ${x%%=*} costs more than linear on a long word.
        y=${x:0:256}; [[ "$y" == *=* ]] && y=${y%%=*}
        if [[ "$y" != *[!A-Za-z0-9_]* ]]; then
          [[ "$y" == CLAUDECODE ]] && L_a[li]=1
          i=$(( i + 1 )); opt=0; continue
        fi
      fi
      # x is a command word, or the argument of the option before it. One holding an expansion, a glob or a comma
      # ($m, "$M", $(...), m${x}oab, mo?b, {moab,start}) may run a user verb: counted as one, as are alias and hash.
      # It may as well run a scheduler or env -i (b=batch; $b, $(echo env) -i): counted as a scheduler too, so a line
      # naming a user verb beside it is refused, and so is a later line after one holding << (its heredoc).
      pw=0
      case "${w[i]}" in '['|'[['|']]') ;; *[\$\*\?\[,]*) pw=1 L_s[li]=1 ;; esac
      case "$x" in
        unset|*/unset) L_u[li]=1 ;;
        alias|hash) pw=1 ;;
        export|declare|typeset|local|printf|read|mapfile|readarray)
          # Their words are read once per simple command: a later export in it (sudo export sudo export ...) would only
          # reread a tail already read, and rereading made the scan quadratic. A name not written out (local $n,
          # export "$n"=, read "$n", printf -v "$n") counts as clearing one; so do + and -n.
          (( xs )) && j=$n || j=$(( i + 1 )); xs=1; pv=0
          for (( ; j < n; j++ )); do
            y=${w[j]}
            case "$y" in
              CLAUDECODE=*) L_a[li]=1 ;;
              -v*) [[ "$x" == printf ]] && pv=1 ;;
              +*|-*n*) case "$x" in export|declare|typeset|local) L_u[li]=1 ;; esac ;;
              *)
                # the name: the part before the first = (cut first: ${y%%=*} costs more than linear on a long word)
                t=${y:0:256}; [[ "$t" == *=* ]] && t=${t%%=*}
                case "$t" in *[\$\`\*\?\[]*) [[ "$x" != printf ]] || (( pv )) && L_u[li]=1 ;; esac ;;
            esac
          done ;;
        systemd-run|crontab|at|batch|*/systemd-run|*/crontab|*/at|*/batch) L_s[li]=1 ;;
        hawthorne|moab|*/hawthorne|*/moab)
          v=${w[i+1]:-}; v=${v:0:16}; v=${v%%[<>]*}
          case "$v" in ''|'$'*|-*) pw=1 ;; esac  # a verb not written out (moab "$@", moab {} c1) counts
          case "$x" in
            *hawthorne) case "$v" in approve|start|resume|stop|overlay|init) pw=1 L_v[li]=1 ;; esac ;;
            *) case "$v" in plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin) pw=1 L_v[li]=1 ;; esac ;;
          esac ;;
      esac
      if (( pw )); then L_p[li]=1; (( clr )) && L_i[li]=1; fi
      (( opt )) || break
      i=$(( i + 1 )); opt=0
    done
  done
  for i in "${!L_v[@]}"; do  # in line order; a line with no record adds nothing
    (( L_h[i] && L_s[i] )) && hd=1
    if (( L_v[i] )); then
      (( hd || L_s[i] || L_i[i] || L_a[i] || (L_u[i] && L_n[i]) )) && return 1
      (( L_q[i] )) && pa=1
    fi
    (( L_p[i] || L_b[i] )) && pa=1
    (( L_i[i] || (L_u[i] && L_n[i]) )) && ua=1
    (( L_c[i] )) && ca=1
  done
  (( pa && (ca || ua) )) && return 1
  return 0
}
# A command with no quote or backslash that doesn't name them can't name them with those taken out either.
if [[ "$cmd" == *hawthorne* || "$cmd" == *moab* || "$cmd" == *CLAUDECODE* || "$cmd" == *[\'\"\\]* ]]; then
  kg_g8; rc=$?
  (( rc != 2 )) || block "the guard can't read this command for its Hawthorne and Moab check (awk failed, or its lines didn't add up). Nothing with a quote or backslash, or that names hawthorne, moab or CLAUDECODE, passes until it can: kit-info health"
  (( rc == 0 )) || block "this puts the user's own Hawthorne or Moab command behind a scheduler or into an environment with CLAUDECODE cleared or set. Those commands refuse an agent for a reason: give the user the exact command to run themselves."
fi
# kg_esc <string> <var>: the string as a literal inside an ERE.
kg_esc() {
  local s=$1 out="" i c
  for (( i = 0; i < ${#s}; i++ )); do
    c=${s:i:1}
    case "$c" in
      .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\|\*|\?) out+="\\$c" ;;
      *) out+=$c ;;
    esac
  done
  printf -v "$2" '%s' "$out"
}

# ---- 0. Action scripts (D-3): runs before every allow-commands check, so nothing exempts it ----------------------------
ka_val ad ACTIONS_DIR
ad=${ad%/}
if [[ -n "$ad" ]]; then
  kg_esc "$ad" ade
  # kp: a command's position (line start or after a separator, leading whitespace allowed); kw: wrappers that run what
  # follows, with their options (env -i, timeout -s KILL 5, exec -a x, nohup --) and VAR=value; kx: a script run by name
  # (bash/sh/source/. <file>, quoted or not, or ./<file>), the file not absolute, ~, $ or an option. After a shell's
  # -...c the next word is code, so a quoted name takes only options without a c.
  NL=$'\n'
  kp="(^|[;&|(\`])[[:space:]]*"
  kpm="(^|[;&|(\`${NL}{])[[:space:]]*"
  ko='(-[aksuU][[:space:]]+[^[:space:];&|-][^[:space:];&|]*[[:space:]]+|-[^[:space:];&|]*[[:space:]]+)'
  kw="((env|exec|nohup|sudo|command|time|timeout)[[:space:]]+(${ko}|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+|[0-9][0-9a-z.]*[[:space:]]+)*)*"
  kx='((bash|sh|source|\.)[[:space:]]+(((--[^[:space:];&|]*|-|-[^[:space:];&|c-][^[:space:];&|c]*)[[:space:]]+)*[^[:space:];&|"'"'"'/$~-][^[:space:];&|]*|(-[^[:space:];&|c]*[[:space:]]+)*["'"'"'][^[:space:];&|"'"'"'/$~-][^[:space:];&|"'"'"']*)|["'"'"']?\./[^[:space:];&|]+|(bash|sh)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*c[^[:space:];&|]*([[:space:]]+-[^[:space:];&|]*)*[[:space:]]+([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_-]+([^A-Za-z0-9_[:space:];&|)-]|[[:blank:]]+[^[:space:];&|)])|["'"'"']([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_.+-]+([\\=$<>`{(]|["'"'"'][^[:space:];&|)]))|["'"'"']?(bash|sh|source|exec|env|eval|command|builtin|nohup|time|timeout|sudo|xargs|[A-Za-z0-9_-]*sh[0-9]*|busybox|toybox|batch|parallel)([[:space:];&|<>)"'"'"']|$))|(export[[:space:]]+)?(BASH_ENV|ENV)=[^[:space:];&|]|(bash|sh)[[:space:]]+([+-][^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*[il])'
  re="${KR_START}(bash|sh|source|\\.)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*[^[:space:];&|]*${ade}/[^[:space:];&|]+"
  re+="|${kp}${kw}[^[:space:];&|]*${ade}/[^[:space:];&|]+"
  why="running a user action script — action scripts in $ad are written for the user to run themselves, never by an agent. Reading one (cat, less, ls) is fine. Stop and give the user the exact command."
  kg_m "$re" && block "$why"
  # cd into the directory (or a subdirectory), then a script run by name later, on the same line or a later one. What
  # follows is cut at a later cd or pushd that can leave (a target starting with /, ~, - or .., or a bare cd; one in a
  # ( group doesn't change this shell's directory), and, when the cd opened a ( group, at the ) that closes it.
  cdre="${kpm}cd[[:space:]]+[\"']?([^[:space:];&|\"']*/)?${ade}(/[^[:space:];&|\"']*)?[\"']?[[:space:]]*([;&|${NL}]|\$)"
  cutlv="(^|[;&|\`${NL}])[[:space:]]*(cd|pushd)[[:blank:]]+[\"']?(/|~|-|\\.\\.([/\"'[:blank:];&|)${NL}]|\$))"
  cutlv+="|(^|[;\`${NL}]|&&|\\|\\|)[[:space:]]*(cd|pushd)([[:blank:]]+(;|&&|\\|\\||${NL}|\$)|${NL}|\$)"
  # A bare `cd;` right after the cd form cuts it only when the cd form starts the command (lead): nothing earlier
  # can then have changed HOME or redefined cd. The heuristic above stays for the rest.
  cut3=""
  [[ "$cmd" =~ (HOME|CDPATH)=|unset[[:space:]]|\(\)|function[[:space:]] ]] || cut3="|^(&&|;|${NL})[[:space:]]*cd[[:blank:]]*(;|&&|\\|\\||${NL}|\$)"
  rest=$cmd; lead=1
  while [[ "$rest" =~ $cdre ]]; do
    m=${BASH_REMATCH[0]}; pre=${rest%%"$m"*}; rest=${rest#*"$m"}
    # The cd's own terminator stays at the front of what follows, so a later bare cd sees its && or ||.
    case "${m: -1}" in [\;\&\|]|"$NL") rest=${m: -1}$rest ;; esac
    ar=$rest
    cutre=$cutlv; (( lead )) && [[ -z "${pre//[[:space:]]/}" ]] && cutre+=$cut3; lead=0
    [[ "$m" == "("* ]] && cutre="\\)|$cutre"
    [[ "$rest" =~ $cutre ]] && ar=${rest%%"${BASH_REMATCH[0]}"*}
    [[ "$ar" =~ ${kpm}${kw}${kx} ]] && block "$why"
  done
  # The payload's cwd is inside the directory: a script named relative to it, up to a cd to a path elsewhere.
  if [[ "$cwd/" =~ (^|/)${ade}/ ]]; then
    ar=$cmd
    [[ "$ar" =~ (^|[\;\&\|\(\`${NL}])[[:space:]]*(cd|pushd)[[:space:]]+[\"\']?[/~] ]] && ar=${ar%%"${BASH_REMATCH[0]}"*}
    # A relative cd into the directory's own path is elsewhere from in here (even as text in a commit message).
    [[ "$ar" =~ (^|[[:space:]\;\&\|\(\`])(cd|pushd)[[:space:]]+[\"\']?[^[:space:]\;\&\|\"\']*${ade} ]] && ar=${ar%%"${BASH_REMATCH[0]}"*}
    [[ "$ar" =~ ${kpm}${kw}${kx} ]] && block "$why"
  fi
fi

# ---- 1. Production actions ----------------------------------------------------------------------------------------------
for r in "${KR_PROD[@]}"; do
  if kg_m "${r#*|}" && ! kg_allowed; then
    block "${r%%|*} — agents never deploy, promote, publish or migrate production. Stop and give the user the exact command to run themselves. (Exempt a safe variant with a line in allow-commands.)"
  fi
done

# ---- 2. Databases -------------------------------------------------------------------------------------------------------
KG_LH=""
is_local() {
  if [[ -z "$KG_LH" ]]; then
    local base="$cwd" h
    if kit_scope "$cwd"; then base=$KS_CFG; else base=$(repo_root "$cwd") || base=$cwd; fi
    h=$(cfg_get "$base" LOCAL_DB_HOSTS) || kh_refuse "LOCAL_DB_HOSTS can't be read: kit_config_file refused the config in $base"
    KG_LH=" ${KR_LOCAL_HOSTS[*]} ${h//$'\n'/ } "
  fi
  [[ "$KG_LH" == *" $1 "* ]]
}
re_url='(postgres(ql)?|mysql|mariadb|mongodb(\+srv)?|rediss?)://([^@/[:space:]]*@)?\[?([^]/:?[:space:]"'"'"']+)'
KG_H=""
# url_host <text>: every database URL on every line is checked. KG_H is the first non-local host, else the last host.
url_host() {
  local l rest m found=1; KG_H=""
  while IFS= read -r l || [[ -n "$l" ]]; do
    rest=$l
    while [[ "$rest" =~ $re_url ]]; do
      m=${BASH_REMATCH[0]}; KG_H=${BASH_REMATCH[5]}; found=0
      is_local "$KG_H" || return 0
      rest=${rest#*"$m"}
    done
  done <<<"$1"
  return $found
}
if [[ "$cmd" == *://* ]]; then
  url_host "$cmd"
  if [[ -n "$KG_H" ]] && ! is_local "$KG_H" && ! kg_allowed; then
    block "this command names a non-local database ($KG_H). Agents only touch local or throwaway databases. Ask the user."
  fi
fi
if [[ "$cmd" == *-h* || "$cmd" == *--host* ]]; then
  if kg_m "${KR_START}(psql|pg_dump|pg_restore|mysql|mongosh|redis-cli)[^|;&]*[[:space:]](-h|--host)[[:space:]=]*([^[:space:]]+)"; then
    h=""
    for l in "${KG_LINES[@]}"; do
      if [[ "$l" =~ ^.*[[:space:]](-h|--host)[[:space:]=]*([^[:space:]]+) ]]; then h=${BASH_REMATCH[2]}; break; fi
    done
    is_local "$h" || kg_allowed || block "this command connects to a non-local database host ($h). Ask the user."
  fi
fi
for r in "${KR_DB[@]}"; do
  kg_m "${r#*|}" || continue
  kg_allowed && break
  # Which database would it hit? An inline URL, else DATABASE_URL in the env files the tool reads.
  url=""
  re_inl='(DATABASE_URL|DIRECT_URL|POSTGRES_URL)=[^[:space:]]+'
  [[ "$cmd" =~ $re_inl ]] && url=${BASH_REMATCH[0]}
  if [[ -z "$url" ]]; then
    root=$(repo_root "$cwd" || true)
    for f in "$cwd/.env.local" "$cwd/.env" ${root:+"$root/.env.local"} ${root:+"$root/.env"}; do
      [[ -f "$f" ]] || continue
      while IFS= read -r l || [[ -n "$l" ]]; do
        if [[ "$l" =~ ^[[:space:]]*(export[[:space:]]+)?(DATABASE_URL|DIRECT_URL|POSTGRES_URL)[[:space:]]*= ]]; then url=$l; break; fi
      done <"$f" 2>/dev/null
      [[ -n "$url" ]] && break
    done
  fi
  url=${url:-${DATABASE_URL:-}}
  url_host "$url"
  if [[ -n "$KG_H" ]] && ! is_local "$KG_H"; then
    block "${r%%|*}: this migration/reset command would run against a non-local database ($KG_H, from DATABASE_URL). Point DATABASE_URL at a local database first, or ask the user."
  fi
  break
done

# ---- 3. Real .env files through the shell -------------------------------------------------------------------------------
# .env, .env.local, ... and named env files such as keys.env or prod.env.
envref='(^|[[:space:]/=<"'"'"'])(\.env(\.[A-Za-z0-9_-]+)*|[A-Za-z0-9_-]+\.env)([[:space:]"'"'"';|&)>]|$)'
if [[ "$cmd" == *.env* ]] && kg_m "$envref"; then
  # kg_sub <var> <ERE> <template> <trailing group>: sed's s///g in bash; \1-\3 in the template are groups.
  kg_sub() {
    local -n _v=$1
    local ere=$2 tpl=$3 tg=$4 rest=$_v out="" m pre p t
    while [[ -n "$rest" && "$rest" =~ $ere ]]; do
      m=${BASH_REMATCH[0]}; t=$tpl
      t=${t//'\1'/${BASH_REMATCH[1]:-}}; t=${t//'\2'/${BASH_REMATCH[2]:-}}; t=${t//'\3'/${BASH_REMATCH[3]:-}}; t=${t//'\4'/${BASH_REMATCH[4]:-}}
      if (( tg > 0 )) && [[ -z "${BASH_REMATCH[tg]:-}" ]]; then
        p=$(( ${#rest} - ${#m} ))   # the match ends the string, so it starts at a known place
      else
        pre=${rest%%"$m"*}; p=${#pre}
      fi
      out+="${rest:0:p}$t"; rest=${rest:p+${#m}}
    done
    _v="$out$rest"
  }
  # kg_hd (G-9, R15, D-1 A): stripped becomes the command without the body of each heredoc that only writes text to one
  # named file. Its start line is exactly `cat > F <<'X'`, `cat <<'X' > F`, `tee F <<'X'` or `tee F <<'X' >/dev/null`
  # ("X" and <<- too), with no leading blank and nothing else on it: F is one plain name that envref doesn't match, not
  # an option and not under /dev or /proc. The body runs to the first line equal to X (under <<-, tabs then X, which
  # bash also takes as the end). The start and closing lines are kept, and so is every other line. Fail-closed: with no
  # closing line nothing more is dropped, and neither is anything after a line, outside a dropped body, that could put
  # the next line outside a command position or end a body where this pass doesn't (a quote, backslash, $, backtick,
  # parenthesis, brace, bracket, < or > (a heredoc of its own, whose closing line could sit in a body dropped here), or a
  # glob), change what cat or tee runs (=, alias, hash, enable, function, source or ., eval, shopt, PATH), or turn on
  # history (history, histexpand: a later !! could rerun a dropped body's words). One pass.
  kg_hd() {
    local b='[[:blank:]]' f='([A-Za-z0-9_.~+,@%:/][A-Za-z0-9_.~+,@%:/-]*)' q="('[A-Za-z0-9_]+'|\"[A-Za-z0-9_]+\")"
    local s1 s2 s3 plain redef cl l t d x n=${#KG_LINES[@]} i=0 j drop=0 tb=$'\t' IFS=$'\n'
    local -a kept=()
    s1="^cat${b}+>${b}+${f}${b}+<<(-?)${q}${b}*\$"
    s2="^cat${b}+<<(-?)${q}${b}+>${b}+${f}${b}*\$"
    s3="^tee${b}+${f}${b}+<<(-?)${q}(${b}+>/dev/null)?${b}*\$"
    plain='^[A-Za-z0-9_.~+,@%:/!#&|;[:blank:]-]*$'
    redef='(^|[^A-Za-z0-9_])(alias|hash|enable|function|source|eval|shopt|PATH|history|histexpand)([^A-Za-z0-9_]|$)|(^|[;&|])[[:blank:]]*\.([[:blank:]]|$)'
    while (( i < n )); do
      l=${KG_LINES[i]}
      if [[ "$l" =~ $s1 ]]; then t=${BASH_REMATCH[1]} d=${BASH_REMATCH[2]} x=${BASH_REMATCH[3]}
      elif [[ "$l" =~ $s2 ]]; then d=${BASH_REMATCH[1]} x=${BASH_REMATCH[2]} t=${BASH_REMATCH[3]}
      elif [[ "$l" =~ $s3 ]]; then t=${BASH_REMATCH[1]} d=${BASH_REMATCH[2]} x=${BASH_REMATCH[3]}
      else
        [[ "$l" =~ $plain && ! "$l" =~ $redef ]] || break
        kept+=("$l"); i=$(( i + 1 )); continue
      fi
      [[ "$t" =~ $envref || "$t" == /dev/* || "$t" == /proc/* ]] && break
      x=${x:1:${#x}-2}; cl="^${x}\$"; [[ -n "$d" ]] && cl="^${tb}*${x}\$"
      kept+=("$l"); i=$(( i + 1 )); j=$i
      while (( j < n )) && [[ ! "${KG_LINES[j]}" =~ $cl ]]; do j=$(( j + 1 )); done
      (( j < n )) || break
      kept+=("${KG_LINES[j]}"); drop=1; i=$(( j + 1 ))
    done
    (( drop )) || return 0
    (( i < n )) && kept+=("${KG_LINES[@]:i}")
    stripped="${kept[*]}"
  }
  stripped=$cmd
  [[ "$cmd" == *'<<'* ]] && kg_hd
  # A template copy (cp <template> <env file>) exempts only its own two operands, not the rest of the command.
  kg_sub stripped '(^|[;&|[:space:]])cp[[:space:]]+[^[:space:]]*\.env\.(example|sample|template)[[:space:]]+[^[:space:]]*\.env(\.local)?([[:space:]]|$)' '\1X\4' 4
  kg_sub stripped '\.env\.(example|sample|template|defaults)([^A-Za-z0-9_-]|$)' 'X\2' 2
  # The kit's own config files (REPO_CONFIG entries ending in .env) hold no secrets.
  for n in "${KR_ENV_EXEMPT[@]}"; do
    [[ "$n" == .env || "$n" == .env.* ]] && continue
    kg_esc "$n" ne
    kg_sub stripped "(^|[^A-Za-z0-9_-])${ne}([^A-Za-z0-9_.-]|\$)" '\1X\2' 2
  done
  # Existence checks don't read the file: [ -f .env ], [[ ! -e x/.env ]], test -s .env
  kg_sub stripped '(\[\[?|test)[[:space:]]+(![[:space:]]+)?-[efrsd][[:space:]]+["'"'"']?[^[:space:]"'"'"';|&]*\.env["'"'"']?' '\1 X' 0
  if [[ "$stripped" =~ $envref ]]; then
    kg_allowed || block "this command touches a real .env file, which holds secrets. Use .env.example for variable names; ask the user for anything else."
  fi
fi

# ---- 4/5. Deny lists ----------------------------------------------------------------------------------------------------
gdir="$HOME/.config/$kn/"
scope=""
for e in "${KR_DENY[@]}"; do
  src=${e%%$'\t'*}; pat=${e#*$'\t'}
  if [[ "$src" != "$gdir"* ]]; then
    [[ -n "$scope" ]] || { if kit_scope "$cwd"; then scope=on; else scope=off; fi; }
    [[ "$scope" == on ]] || continue
  fi
  kg_m "$pat" && block "this command matches the deny list ('$pat' in $src). Ask the user to run it themselves."
done

# ---- 6. Snapshot rewrites -----------------------------------------------------------------------------------------------
if (( ${#KR_SNAP[@]} > 0 )); then
  [[ -n "$scope" ]] || { if kit_scope "$cwd"; then scope=on; else scope=off; fi; }
  if [[ "$scope" == on ]] && ! kit_test_edits_allowed "$KS_ROOT" && { [[ "$KS_CFG" == "$KS_ROOT" ]] || ! kit_test_edits_allowed "$KS_CFG"; }; then
    for r in "${KR_SNAP[@]}"; do
      if kg_m "${r#*|}"; then
        block "${r%%|*}: this rewrites test snapshots. Snapshots encode expected output; fix the code, or explain why the snapshot is wrong and let the user allow it (touch .agent/allow-test-edits)."
      fi
    done
  fi
fi
exit 0
