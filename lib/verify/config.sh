# shellcheck shell=bash
# The repo config for agent-verify (core-verify D-1): KEY=value lines, read as data. Sourced; defines functions only.
#   av_load_config <root>  reads each REPO_CONFIG file (config_files), later files winning, then keeps any non-empty
#                          environment value of the same name. Sets and exports each key in the calling shell.
#                          Nothing is expanded or run. A reserved name, or a line that isn't blank, a comment or
#                          KEY=value, is a warning naming <file>:<line>, and is ignored. Needs run.sh's warn.

av_reserved() {  # av_reserved <KEY>: names a config file may never set (R7): programs, bash's own variables, driver state
  case "$1" in
    PATH|HOME|ENV|BASH_ENV|CDPATH|SHELLOPTS|GLOBIGNORE|EXECIGNORE|BASH*|LD_*|GIT_*) return 0 ;;
    IFS|FUNCNEST|POSIXLY_CORRECT|TMOUT|OPTIND|OPTERR|OPTARG|FIGNORE|SHELL|TMPDIR|LANG|LC_*|TIMEFORMAT) return 0 ;;
    PROMPT_*|PS[0-4]|HIST*|COMP_*|COMPREPLY|READLINE_*|EPOCH*|MAIL*|RANDOM|SRANDOM|SECONDS|LINENO|REPLY) return 0 ;;
    PWD|OLDPWD|UID|EUID|PPID|SHLVL|LINES|COLUMNS|IGNOREEOF|INPUTRC|FCEDIT|FUNCNAME|PIPESTATUS|GROUPS|DIRSTACK) return 0 ;;
    ROOT|MODE|VERBOSE|ALL|ACCEPT|ARG|LOGDIR|CORE_HOME|KIT_DIR|AV_*|KA_*|KIT_*|KS_*|KH_*) return 0 ;;
    UNTESTED_*|TEST_LOGS|OPTIONAL_TEST_LOGS|LAST_LOG|ENABLED|STEPS|IN_STEP|WARN_FILE|SKIP_WARNED) return 0 ;;
    EXCLUDE_FILE|TEST_EVIDENCE_DEFAULT) return 0 ;;
  esac
  return 1
}

av_cfg_value() {  # av_cfg_value <text after KEY=>: sets AV_V; "..." or '...' kept whole, else a trailing " # comment" dropped
  local v=$1 dq='^"(.*)"[[:space:]]*(#.*)?$' sq="^'(.*)'[[:space:]]*(#.*)?\$"
  v=${v#"${v%%[![:space:]]*}"}
  if [[ "$v" =~ $dq ]]; then v=${BASH_REMATCH[1]}
  elif [[ "$v" =~ $sq ]]; then v=${BASH_REMATCH[1]}
  else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  AV_V=$v
}

av_env_fallback() {  # av_env_fallback <root>: ENV_FALLBACK_FROM (R31), run once the config has loaded
  # Each entry is a template (.example, .sample or .template). When the real file beside it (the template's path
  # without its last suffix) isn't a regular file, the template's values are exported, never over a variable that is
  # already set. The real file is never opened: only its type is tested.
  local root=$1 e t real line key re='^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$'
  for e in ${ENV_FALLBACK_FROM:-}; do
    if [[ ! "$e" =~ \.(example|sample|template)$ || "$e" == /* || "/$e/" == *"/../"* ]]; then
      warn "ENV_FALLBACK_FROM: '$e' isn't a template (a relative path ending in .example, .sample or .template); not read"
      continue
    fi
    t="$root/$e"; real="${t%.*}"
    [[ -f "$t" && ! -f "$real" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      line=${line%$'\r'}
      [[ "$line" =~ $re ]] || continue
      key=${BASH_REMATCH[2]}
      av_reserved "$key" && continue
      [[ -z "${!key+x}" ]] || continue
      av_cfg_value "${BASH_REMATCH[3]}"
      printf -v "$key" '%s' "$AV_V"
      export "${key?}"
    done < "$t"
  done
  return 0
}

av_guard_env_init() {  # once a run, before the first av_load_config: which guard keys (run.sh) the environment held
  [[ -z "${AV_GUARD_INHERITED+x}" ]] || return 0
  AV_GUARD_INHERITED=" "; local k
  for k in "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"; do [[ -z "${!k:-}" ]] || AV_GUARD_INHERITED+="$k "; done
}

av_guard_m() {  # av_guard_m <text> <ERE>: 0 on a match, 1 on none; a pattern bash can't compile exits 2 (never "no match")
  local r
  [[ "$1" =~ $2 ]]; r=$?
  (( r == 0 )) && return 0
  (( r == 1 )) && return 1
  echo "agent-verify: EXTRA_FAST_CMD guard could not read the line (internal error): refused" >&2
  exit 2
}

av_guard_strip() {  # av_guard_strip <text> <key>: AV_U is <text> with every expansion directly after <key> removed, repeatedly
  local rest=$1 k=$2 out="" o c ch i d len
  local re_name='^\$[A-Za-z_][A-Za-z0-9_]*'
  while [[ "$rest" == *"$k"* ]]; do
    out+=${rest%%"$k"*}$k
    rest=${rest#*"$k"}
    while :; do
      case $rest in
        "\${"*|"\$("*)  # nested braces or parentheses counted; an unterminated one is left alone
          if [[ "$rest" == "\${"* ]]; then o='{' c='}'; else o='(' c=')'; fi
          len=${#rest} i=2 d=1
          while (( i < len && d > 0 )); do
            ch=${rest:i:1}
            if [[ "$ch" == "$o" ]]; then d=$((d + 1)); elif [[ "$ch" == "$c" ]]; then d=$((d - 1)); fi
            i=$((i + 1))
          done
          (( d == 0 )) || break
          rest=${rest:i} ;;
        '`'*)
          ch=${rest:1}
          [[ "$ch" == *'`'* ]] || break
          rest=${ch#*'`'} ;;
        '$'[A-Za-z_]*)
          av_guard_m "$rest" "$re_name" || break
          rest=${rest:${#BASH_REMATCH[0]}} ;;
        '$'[0-9@*#?'$'!-]*) rest=${rest:2} ;;
        *) break ;;
      esac
    done
  done
  AV_U=$out$rest
}

AV_GUARD_MAX=1024  # the longest EXTRA_FAST_CMD the guard reads; a longer one is refused unread

av_guard_count() {  # av_guard_count <text> <key>: AV_N is how many times <key> occurs in <text>
  local r=$1; AV_N=0
  while [[ "$r" == *"$2"* ]]; do AV_N=$((AV_N + 1)); r=${r#*"$2"}; done
}

av_guard_dq_() {  # av_guard_dq <text>: <text> starts with ": AV_END is the length of the double-quoted string (backslashes and
  # nested ${ } and $( ) skipped); 1 when it has no end
  local r=$1 ch nx len=${#1} j=1 bs=$'\\' sub
  while (( j < len )); do
    ch=${r:j:1}; nx=${r:j+1:1}
    if [[ "$ch" == "$bs" ]]; then j=$((j + 2)); continue; fi
    if [[ "$ch" == '"' ]]; then AV_END=$((j + 1)); return 0; fi
    if [[ "$ch" == '$' && ( "$nx" == '{' || "$nx" == '(' ) ]]; then
      sub=${r:j}
      av_guard_end "$sub" || return 1
      j=$((j + AV_END)); continue
    fi
    j=$((j + 1))
  done
  return 1
}

av_guard_end_() {  # av_guard_end <text>: <text> starts with ${, $(, a backquote, $' or $": AV_END is the length of that expansion,
  # found the way bash reads it (quotes, backslashes, nested expansions); 1 when the end isn't found with confidence
  # (unbalanced, or a case pattern's ) inside $( ))
  local r=$1 ch nx len=${#1} i=2 d=1 o="" c="" q="" j sub body bs=$'\\' sq="'" bq='`'
  case $r in
    "\${"*) o='{' c='}' ;;
    "\$("*) o='(' c=')' ;;
    "$bq"*) i=1 q=$bq ;;
    "\$$sq"*) q=$sq ;;
    "\$\""*)  # $"...": a double-quoted string, nested expansions and all
      av_guard_dq "${r:1}" || return 1
      AV_END=$((AV_END + 1)); return 0 ;;
    *) return 1 ;;
  esac
  if [[ -n "$q" ]]; then  # backquote and $'...': the first unescaped closing mark
    while (( i < len )); do
      ch=${r:i:1}
      if [[ "$ch" == "$bs" ]]; then i=$((i + 2)); continue; fi
      if [[ "$ch" == "$q" ]]; then AV_END=$((i + 1)); return 0; fi
      i=$((i + 1))
    done
    return 1
  fi
  while (( i < len )); do
    ch=${r:i:1}; nx=${r:i+1:1}
    case $ch in
      "$bs") i=$((i + 2)); continue ;;
      "$sq")  # no escapes inside
        sub=${r:i+1}
        [[ "$sub" == *"$sq"* ]] || return 1
        sub=${sub%%"$sq"*}; i=$((i + ${#sub} + 2)); continue ;;
      '"')  # escapes and nested expansions inside
        sub=${r:i}
        av_guard_dq "$sub" || return 1
        i=$((i + AV_END)); continue ;;
      "$bq")
        j=$((i + 1))
        while (( j < len )); do
          ch=${r:j:1}
          if [[ "$ch" == "$bs" ]]; then j=$((j + 2)); continue; fi
          [[ "$ch" == "$bq" ]] && break
          j=$((j + 1))
        done
        (( j < len )) || return 1
        i=$((j + 1)); continue ;;
      '$')
        case $nx in
          "$sq"|'{'|'(')  # $'...' (escapes count) and a nested ${ } or $( ): read whole, whatever delimiters it holds
            sub=${r:i}
            av_guard_end "$sub" || return 1
            i=$((i + AV_END)); continue ;;
          '"')  # $"...": a double-quoted string
            sub=${r:i+1}
            av_guard_dq "$sub" || return 1
            i=$((i + AV_END + 1)); continue ;;
        esac ;;
    esac
    if [[ "$ch" == "$o" ]]; then d=$((d + 1))
    elif [[ "$ch" == "$c" ]]; then
      d=$((d - 1))
      if (( d == 0 )); then
        AV_END=$((i + 1)); body=${r:0:AV_END}
        [[ "$o" == '(' ]] && av_guard_m "$body" '(^|[^A-Za-z0-9_])case([^A-Za-z0-9_]|$)' && return 1
        return 0
      fi
    fi
    i=$((i + 1))
  done
  return 1
}

AV_GD=0  # the depth counter starts at 0 whatever the caller's environment held
AV_DEEP=0  # 1 once a scan has stopped at the depth limit; av_guard_strip_raw clears it before each scan
AV_GUARD_DEPTH=32  # the deepest nesting av_guard_end and av_guard_dq read; deeper is "no confident end" (returns 1)
av_guard_end() {  # the depth counter AV_GD is restored on every return; the top level reads it as ${AV_GD:-0} (set -u)
  local d=${AV_GD:-0} r
  (( d < AV_GUARD_DEPTH )) || { AV_DEEP=1; return 1; }
  AV_GD=$((d + 1)); av_guard_end_ "$@"; r=$?; AV_GD=$d
  return "$r"
}
av_guard_dq() {
  local d=${AV_GD:-0} r
  (( d < AV_GUARD_DEPTH )) || { AV_DEEP=1; return 1; }
  AV_GD=$((d + 1)); av_guard_dq_ "$@"; r=$?; AV_GD=$d
  return "$r"
}

av_guard_struct() {  # av_guard_struct <s> <t> <key> <arith>: refuses (av_guard_refuse) a key followed directly by an expansion
  # start, after any quote marks or backslashes, or after + (and then quotes), or on an arithmetic line after blanks; and a
  # key followed by $'..' or $".." that has a confident end. The key is read plain and split (quote marks or backslashes
  # between its letters) in s, and in t, which has dropped the $ of $' and $".
  local s=$1 t=$2 k=$3 arith=$4 i
  local pre2="(^|[^A-Za-z0-9_\${]|\\\$[0-9])" xr='(\$[{(A-Za-z_0-9@*#?$!-]|`)' qr="[\"'\\\\]*" ksp rest m xs xq
  # A NUL escape makes bash drop the rest of its $'..', so s isn't what runs: refused wherever it follows a $', without
  # working out where that string ends. One right before a ' cuts nothing (read -d $'\0'). The alternatives, in order:
  # octal, \x, \x{ (no digits, or a low byte of 0), \u, \U, and \c before a byte whose low five bits are 0.
  local nul="(000[^']|400[^']|00?[^0-7']|x00[^']|x0[^0-9A-Fa-f']|x\\{([0-9A-Fa-f]*00|0)?(\\}[^']|[^0-9A-Fa-f}'])"
  nul+="|u(0000[^']|0{1,3}[^0-9A-Fa-f'])|U(0{8}[^']|0{1,7}[^0-9A-Fa-f'])|c["$' @`\x80\xa0\xc0\xe0'"][^'])"
  if av_guard_m "$s" "\\\$'.*\\\\$nul"; then av_guard_refuse "$k"; fi
  if av_guard_m "$s" "${pre2}${k}${qr}${xr}" || av_guard_m "$t" "${pre2}${k}${xr}" \
    || av_guard_m "$s" "${pre2}${k}\\+${qr}${xr}" || av_guard_m "$t" "${pre2}${k}\\+${xr}" \
    || { (( arith )) && av_guard_m "$t" "${pre2}${k}[[:blank:]]+${xr}"; }; then
    av_guard_refuse "$k"
  fi
  ksp=${k:0:1}
  for ((i = 1; i < ${#k}; i++)); do ksp+="(\\\$?[\"'\\\\])*${k:i:1}"; done  # between letters: quote marks, backslashes, $' and $"
  rest=$s
  while av_guard_m "$rest" "${pre2}${ksp}"; do
    m=${BASH_REMATCH[0]}
    rest=${rest#*"$m"}
    xs=$rest rest=_$rest  # the _ keeps what follows from reading as the start of a line: a key right after a key isn't read
    xq=${xs%%[!\"\'\\]*}; xs=${xs:${#xq}}
    xs=${xs#+}
    xq=${xs%%[!\"\'\\]*}; xs=${xs:${#xq}}
    case $xs in
      "\$'"*|"\$\""*)
        if av_guard_end "$xs" || [[ "$xs" == *=* || "$xs" == *"++"* || "$xs" == *--* ]]; then av_guard_refuse "$k"; fi ;;
    esac
  done
  if av_guard_in_braces "$s" "$ksp"; then av_guard_refuse "$k"; fi
  # any expansion between the operator and the key (D-4 A): where it ends isn't worth reading, so the rest of the line may hold it
  # The key's own $ is not an expansion before it (-- "$SPECS_DIR"); a backquote directly before it still counts.
  if (( arith )) && av_guard_m "$t" "(\\+\\+|--)[[:blank:]+-]*(\`|[\$\`].*([^A-Za-z0-9_\${]|\\\$[0-9]))$k([^A-Za-z0-9_]|\$)"; then
    av_guard_refuse "$k"
  fi
}

av_guard_in_braces() {  # av_guard_in_braces <s> <split-key pattern>: 0 when the key follows a brace-expansion { in the same word
  # A blank ends the word only while every quote and expansion before it is one these patterns read exactly. Anything
  # nested or unterminated makes the rest of the line one word: a misread end must refuse, never split a group.
  local r=$1 w="" tok re q="\"'\`\$\\\\" in sub dq
  av_guard_m "$r" '\{.*(,|\.\.)' && av_guard_m "$r" "$2" || return 1
  in="[^$q{}()]*"
  sub="\\\$(\\{$in\\}|\\($in\\)|\\[[^][$q{}()]*\\])"  # in $[ ] a [ or ] ends nothing the pattern can find
  dq="\"([^\"\`\$\\\\]|\\\\.|$sub|\\\$[^{([\"\`\\\\])*\\\$?\""
  while [[ -n "$r" ]]; do
    case $r in
      [[:blank:]]*) w="" r=${r:1}; continue ;;
      "\$'"*) re="^\\\$'([^'\\\\]|\\\\.)*'" ;;
      "'"*) re="^'[^']*'" ;;
      '"'*) re="^$dq" ;;
      "\${"*|"\$("*|"\$["*) re="^$sub" ;;
      "<("*|">("*) re="^[<>]\\($in\\)" ;;
      "\`"*) re="^\`([^\`\\\\]|\\\\.)*\`" ;;
      \\*) re="^\\\\.?" ;;
      '$'*) re="^\\\$(\\\$|[^{([<>${q}[:blank:]])?" ;;  # $$ whole, or its second $ would open a $'..'; not the < of <(
      *) re="^.[^[:blank:]$q<>]*" ;;
    esac
    # a `case` pattern's ) ends a $( ) early
    if av_guard_m "$r" "$re" && [[ "${BASH_REMATCH[0]}" != [\$\"\<\>]*"("*case* ]]; then tok=${BASH_REMATCH[0]}; else tok=$r; fi
    w+=$tok r=${r:${#tok}}
    [[ -z "$r" || "$r" == [[:blank:]]* ]] || continue
    [[ "$w" == *"{"* ]] || continue
    av_guard_m "$w" "(^|[^\$])\\{(.*([^A-Za-z0-9_\${]|\\\$[0-9]|[^\$]\\{))?$2" \
      && av_guard_m "$w$r" '(^|[^$])\{.*(,|\.\.)' && return 0
  done
  return 1
}

av_guard_bound() {  # av_guard_bound <s>: AV_W is <s> read as t is, but with a ; where quote marks or backslashes ended a
  # $name, so the name can't swallow the key after them; empty when there is no such place
  local r=$1 w="" m re="(\\\$[A-Za-z_][A-Za-z0-9_]*)(\\\$?[\"'\\\\])+"
  AV_W=""
  while av_guard_m "$r" "$re"; do
    m=${BASH_REMATCH[0]}
    w+=${r%%"$m"*}${BASH_REMATCH[1]}\;
    r=${r#*"$m"}
  done
  [[ -n "$w" ]] || return 0
  w+=$r
  w=${w//\$[\'\"]/}; AV_W=${w//[\'\"\\]/}
}

av_guard_escapes() {  # av_guard_escapes <s>: two readings of <s> from the first $' on, each then read as w is, else as t is;
  # both empty when there is no escape. AV_E has every backslash escape as a blank. AV_E2 blanks only those that may make a
  # blank or a newline, so a backslash that splits a key (KEY\S) goes as in t; it must stay until av_guard_bound has run,
  # or $e\KEY glues into $eKEY. \U and hex digits is read as an escape: no guard key holds a U, and one that did would need
  # another look. Where each $'..' ends isn't worked out: a wrong end would leave an escape in.
  local r=$1 w w2 r2 hit=0
  local re='^([^\\]*)\\(x\{[0-9A-Fa-f]*\}?|x[0-9A-Fa-f]{1,2}|[0-7]{1,3}|u[0-9A-Fa-f]{1,4}|U[0-9A-Fa-f]{1,8}|c.|.)(.*)$'
  AV_E="" AV_E2=""
  [[ "$r" == *"\$'"* ]] || return 0
  w=${r%%"\$'"*} r=${r#"$w"} w2=$w
  local bs=$'\\'
  r2=${r//"${bs}c$bs$bs"/"${bs}c_"}  # bash takes both backslashes of \c\\, so the second starts no escape
  while av_guard_m "$r" "$re"; do w+="${BASH_REMATCH[1]} " r=${BASH_REMATCH[3]} hit=1; done
  (( hit )) || return 0
  av_guard_plain "$w$r"; AV_E=$AV_P
  while av_guard_m "$r2" "$re"; do
    w2+=${BASH_REMATCH[1]} r2=${BASH_REMATCH[3]}
    case ${BASH_REMATCH[2]} in  # \c makes a tab or newline of any byte whose low five bits are 9 or 10
      [tn]|c[IiJj\)\*$'\x89\x8a\xa9\xaa\xc9\xca\xe9\xea']|[0-7]*|[xuU]?*) w2+=' ' ;;
      *) w2+=\\${BASH_REMATCH[2]} ;;
    esac
  done
  av_guard_plain "$w2$r2"; AV_E2=$AV_P
}

av_guard_plain() {  # av_guard_plain <text>: AV_P is <text> read as w is, else as t is
  local v=$1
  av_guard_bound "$v"
  if [[ -n "$AV_W" ]]; then AV_P=$AV_W; else v=${v//\$[\'\"]/}; AV_P=${v//[\'\"\\]/}; fi
}

av_guard_mark() {  # av_guard_mark <s>: AV_MK is <s> with a % where quote marks or a backslash end a $name, so $e"declare"
  # isn't read as $edeclare; unlike av_guard_bound's ; it ends no word. Read it beside <s>, never instead: the % hides
  # the word in "$declare" and $dec"lare", which may hold it.
  local r=$1 p="" m
  while av_guard_m "$r" "(\\\$[A-Za-z_][A-Za-z0-9_]*)(\\\$?[\"'\\\\])"; do
    m=${BASH_REMATCH[0]}
    p+=${r%%"$m"*}${BASH_REMATCH[1]}%
    r=${BASH_REMATCH[2]}${r#*"$m"}
  done
  AV_MK=$p$r
}

av_guard_unsep() {  # av_guard_unsep <s>: AV_Z is <s> read as t is, less any ; & | ( ) that a quote or backslash made
  # literal, so zz=*';' stays one word
  # AV_Z2 is the same less the literal blanks too, so zz=" "* stays one word
  local r=$1 z="" z2="" q re="^([^\\\\'\"]*)(\\\\.|'[^']*'|\"([^\"\\\\]|\\\\.)*\")(.*)\$"
  while av_guard_m "$r" "$re"; do
    q=${BASH_REMATCH[2]}
    z+=${BASH_REMATCH[1]}${q//[;&|()]/} z2+=${BASH_REMATCH[1]}${q//[;&|()[:blank:]]/} r=${BASH_REMATCH[4]}
  done
  z+=$r z2+=$r
  z=${z//\$[\'\"]/}; AV_Z=${z//[\'\"\\]/}
  z2=${z2//\$[\'\"]/}; AV_Z2=${z2//[\'\"\\]/}
}

av_guard_assigns() {  # av_guard_assigns <text> <key> <arith>: 0 when <text> assigns, increments or brace-expands <key>
  local v=$1 k=$2 op='([-+*/%&|^?!]|<<|>>|:{1,3})?=' pre='(^|[^A-Za-z0-9_]|\$[0-9])' pre2="(^|[^A-Za-z0-9_\${]|\\\$[0-9])" post='([^A-Za-z0-9_]|$)' pos='(\$[0-9])*'
  av_guard_m "$v" "$pre$k$op" \
    || av_guard_m "$v" "${pre2}${k}[[:blank:]]+(<<|>>|[-+*/%&|^])?=([^=]|\$)" \
    || av_guard_m "$v" "${pre}${k}(\\+\\+|--)" \
    || av_guard_m "$v" "${pre}${k}[[:blank:]]*(\\+\\+|--)([^A-Za-z0-9_-]|\$)" \
    || av_guard_m "$v" "(\\+\\+|--)$pos$k$post" \
    || av_guard_m "$v" "\\+\\+[[:blank:]]+$pos$k$post" \
    || av_guard_m "$v" "${pre}${k}\\{[^}]*([,=]|\\.\\.)" \
    || { (( $3 )) && av_guard_m "$v" "--[[:blank:]]+$pos$k$post"; }
}

av_guard_brace() {  # av_guard_brace <text>: 0 when <text>, read as u2t is read (no $' or $", quote marks or backslashes),
  # holds a { followed anywhere later by , or .. ({a,b}, {1..3}, $${a,b}, {1.\.3}, {1'.'.3}, and an unclosed {a,). Callers pass
  # the whole line read so far plus the rest ("$out$rest"): main's u2t reading deletes expansions after every key occurrence,
  # so a group may open before the deep key or hold one, and a closing } may be hidden in an expansion. Past the depth
  # limit the guard can't tell a group from other text, so it doesn't try: any { then , or .. refuses.
  local r=${1//\$[\'\"]/}
  r=${r//[\'\"\\]/}
  av_guard_m "$r" '\{.*(,|\.\.)'
}

av_guard_ops() {  # av_guard_ops <text>: 0 when <text>, read as u2t is read (no $' or $", quote marks or backslashes),
  # holds ++ or -- (`+"+"`, `-'-'`, `+\+`, `+$'+'`). Past the depth limit main's u2t reads the deep expansion whole, drops
  # the quote marks, and so joins a split ++ or -- to the key; the raw test on the rest can't see it.
  local r=${1//\$[\'\"]/}
  r=${r//[\'\"\\]/}
  [[ "$r" == *"++"* || "$r" == *--* ]]
}

av_guard_strip_raw() {  # av_guard_strip_raw <text> <key>: AV_U2 is <text> with every expansion directly after <key> removed,
  # read the way bash reads them (av_guard_end), repeatedly: ${ }, $( ), a backquote, $'..', $name, $1. A " or $" right
  # after the key or an expansion is dropped, not its string (the text and any = inside stay next to the key); one that
  # starts with an expansion or $" must have a confident end. AV_UNSURE=1 when an expansion or such a string has no
  # confident end and an = or a ++ or -- follows on the line: the caller refuses (fail closed). A scan that stopped at the
  # depth limit (AV_DEEP) also sets it when a { followed later by , or .. is on the line (av_guard_brace, read over
  # "$out$rest"), quoted or not, closed or not: bash may expand that group into a name. It also sets it when a ++ or --
  # follows once quote marks and backslashes are read out (av_guard_ops, over "$rest", `+"+"`). Any other failure to find an
  # end is read by main's guard the same way, so no brace check is needed there. False refusals, accepted: past 32 levels of
  # nesting after a key, a { anywhere on the line followed later by , or .. refuses it (`; echo {a,`), and so does a ++ or
  # -- spelled with quote marks or backslashes inside it (`; echo +"+"`).
  # LIMIT: past the depth limit the guard reads only =, ++, -- and a { followed later by , or ..; a new rule goes in the
  # structural check (av_guard_struct), which reads the line itself, never in the u2/u2t loop of av_extra_fast_guard,
  # where it would need a past-depth twin here (core-0-9-1 D-1).
  local rest=$1 k=$2 out="" re_name='^\$[A-Za-z_][A-Za-z0-9_]*' bq='`' sq="'" dq='"'
  while [[ "$rest" == *"$k"* ]]; do
    out+=${rest%%"$k"*}$k
    rest=${rest#*"$k"}
    while :; do
      AV_DEEP=0
      case $rest in
        "\${"*|"\$("*|"$bq"*|"\$$sq"*)
          av_guard_end "$rest" || {
            # no confident end: unsure when an = or ++ or -- follows, or, past the depth limit, a brace expansion does
            { [[ "$rest" == *=* || "$rest" == *"++"* || "$rest" == *--* ]] || { (( AV_DEEP )) && { av_guard_brace "$out$rest" || av_guard_ops "$rest"; }; }; } && AV_UNSURE=1
            break
          }
          rest=${rest:AV_END} ;;
        "\$$dq"*|"$dq\$"*)  # $"..." or a string that starts with an expansion: it must end with confidence, then only its
          # opening quote is dropped, so an = inside stays next to the key and the text after an expansion stays text
          if [[ "$rest" == "$dq"* ]]; then av_guard_dq "$rest"; else av_guard_dq "${rest:1}"; fi || {
            { [[ "$rest" == *=* || "$rest" == *"++"* || "$rest" == *--* ]] || { (( AV_DEEP )) && { av_guard_brace "$out$rest" || av_guard_ops "$rest"; }; }; } && AV_UNSURE=1
            break
          }
          if [[ "$rest" == "$dq"* ]]; then rest=${rest:1}; else rest=${rest:2}; fi ;;
        "$dq"*) rest=${rest:1} ;;  # a quote right after the key or an expansion is transparent
        "$sq$sq"*) rest=${rest:2} ;;
        '$'[A-Za-z_]*)
          av_guard_m "$rest" "$re_name" || break
          rest=${rest:${#BASH_REMATCH[0]}} ;;
        '$'[0-9@*#?'$'!-]*) rest=${rest:2} ;;
        *) break ;;
      esac
    done
  done
  AV_U2=$out$rest
}

av_extra_fast_guard() {  # R17, D-13 A, core-0-8-0 R1-R5 (B-68): an EXTRA_FAST_CMD that sets a guard key exits 2 naming it
  # Anywhere, not only before the command: env, make, export, a second command after && and a wrapper all set a
  # variable for the step, and telling an argument from an assignment needs knowing the command (D-13). The line is
  # read five ways: raw (s); with its quote marks, the `$` of `$'...'` and `$"..."`, and backslashes taken out (t:
  # `env PROTECTED_'TESTS'=x`, `PROTECTED_TEST\S=x`); t with every expansion that directly follows a key name taken out,
  # repeatedly (u: `env PROTECTED_TESTS${e}=x`, `$e`, `$(:)`, a backquote, `$1`, `$@`); s with the same expansions taken
  # out, read the way bash reads them (u2, and u2 with its quotes gone, u2t: a quoted or escaped delimiter inside,
  # `${e:+'}'}`, `$(: ')')`, `$(: \))`, a backquote holding \`, `${e//x/\}}`, and `$'..'` or `$".."` after a key). A key
  # is refused when, in any of them, it is followed by:
  #  - an operator ending in `=` (make's `:=`, `::=`, `:::=`, `?=`, `!=`, bash's `+=`, `|=` and the like);
  #  - blanks and then `=` or an assigning operator (`(( KEY = 1 ))`, `let "KEY += 1"`), never `==`, `!=`, `<=`, `>=`;
  #  - `++` or `--` directly, whatever follows (`((KEY++))`, `((KEY++1))`, `((KEY--1))`), or after blanks and then not a
  #    name character or `-` (`KEY ++`); or has `++` or `--` before it (`((++KEY))`, `++ KEY`); `-- KEY` with a blank
  #    counts only on a line with `((`, `$[`, `[[`, `:(` or the word let, so `grep -- KEY f` and `grep KEY --count f`
  #    still run;
  #  - a brace group holding `,`, `..` or `=` (`export KEY{=x,}`, `env KEY{,}=x`);
  #  - a backslash, on the raw line only (`$'PROTECTED_TESTS\075x'`).
  # When an expansion right after a key has no end the scan can find with confidence (unbalanced, or a `case` pattern's
  # `)` inside `$( )`), the line is refused if an `=`, `++` or `--` appears anywhere after the key (fail closed). A key
  # spelled with quote marks or a backslash and then an expansion (the quote-free line t holds the key more often than
  # s does, whatever else s names) is refused when the line holds an `=` anywhere. A line over AV_GUARD_MAX (1024) bytes is
  # refused before any scan (cost); the two scanners read at most 32 levels of nesting (AV_GUARD_DEPTH), deeper is "no
  # confident end". Past that limit only, the rule below on `{` (a `{` followed later by `,` or `..`) and a `++` or `--`
  # spelled with quote marks or backslashes inside it also refuse the line, each read as u2t is.
  # Structure (av_guard_struct, core-0-8-0 R1-R3): a key not after a name character, `$` or `{`, followed directly, after any
  # quote marks or backslashes (the key itself may be split by them), by `${`, `$(`, `$name`, `$1`, `$@` and the like or a
  # backquote, is refused with no `=` needed; so is a key after `+` then one, a key after blanks then one on an arithmetic
  # line, and a key followed by `$'..'` or `$".."` when the scan finds that string's end with confidence.
  # New false refusals, accepted (fail closed): `grep "PROTECTED_TESTS$x" f`, `printf '%s\n' PROTECTED_TESTS"$x-tail"=value`,
  # `echo SPECS_DIR$1`, and `grep -q '^BASE_BRANCH$' f && echo 'done'` (an anchor before a closing quote, then another quote
  # mark later on the line). A step that needs one belongs in a script file. Also accepted: past 32 levels of nesting
  # after a key, a `{` anywhere on the line followed later by `,` or `..`, quoted or not, closed or not, refuses the line
  # (`echo $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo {a,`), and so does a `++` or `--` spelled with quote
  # marks or backslashes inside it (the same, then `; echo +"+"`): past the limit the guard can't tell quoting.
  # Also refused (core-0-9-1 R1-R4): a key inside a brace group, at any position or nesting, with no `=` needed
  # (`env {X,PROTECTED_TESTS}=x`), unless a blank outside quotes and expansions stands between the `{` and the key; after a
  # nested expansion (in quotes or not) or an unclosed quote the guard no longer looks for that blank. A key right after a
  # positional parameter is read as if alone (`env $1PROTECTED_TESTS=x`, `((++$1PROTECTED_TESTS))`). On an arithmetic
  # line, so is a key after `++` or `--` and expansions (`((++${e}PROTECTED_TESTS))`). A subscript (`${a[KEY $OP 5]}`, `a=([KEY $OP 5]=1)`), a
  # substring offset or length (`${x: KEY $OP 1}`) and a declaration with the integer attribute
  # (`declare +x -i y; y="KEY $OP 5"`) make a line arithmetic. A split key, then a `$'` or `$"` string with no confident
  # end, then `=`, `++` or `--`, is refused. New false refusals, accepted (fail closed): a key in braces that sets nothing
  # (`grep -E '{PROTECTED_TESTS,x}' f`, `jq '{a, SPECS_DIR}' f`); a key, a blank and an expansion, or `-- KEY`, on a line
  # with a subscript, a glob like one, a substring or `]=` (`ls x[0-9]; echo PROTECTED_TESTS $e`,
  # `ls x[0-9]; grep -- PROTECTED_TESTS f`, `${x:0:3}`, `a=([0]=1); echo PROTECTED_TESTS $e`); a split key's anchor with an
  # `=` later (`grep -q '^BASE_'BRANCH'$' f || X=1`); and on a line with arithmetic, `++` or `--` before an expansion and
  # later a key (`((n = 1)); echo --${e}PROTECTED_TESTS`).
  # Also read (R1-R3): a key after `$name` and then quote marks or backslashes, as if it stood alone
  # (`((++$e"PROTECTED_TESTS"))`); a `$[ ]` holding a `[` or `]` as a nested expansion; the `<(` in `$<(`; a substring
  # offset that starts with a quote mark or backslash (`${x:""-1}`); and, as one with the integer attribute, a declaration
  # with an expansion, brace group or redirection among its option words (`declare $e -i y`) or touching the word itself
  # (`declare$e -i y`, `declare>f -i y`); and, after `$name` and quote marks, a declaration (`$e"declare" -i y`) or `let`
  # (`$e"let" "++${e}PROTECTED_TESTS"`). The structure and the operators are also read with each backslash escape from
  # the first `$'` on as a blank (`let ++$'\t'${e}PROTECTED_TESTS`). As one with the integer attribute, too: a
  # declaration whose first non-option word isn't plain (letters, digits, `_-+./:@%,`, or a name before `=`), since a
  # glob or tilde there may be -i. A second escape reading keeps a splitting backslash (`KEY\S`), and `let` and the
  # declaration words are read on both. As one with the integer attribute, too: a declaration with a glob or expansion in a
  # `name=` word and then an `-i`, or a word that may be it (`command declare zz=* -i y`). A quoted or escaped blank in
  # such a word isn't read inside an eval string (`eval 'command declare zz=" "* -i y'`), nor after a quote nested in a
  # quoted expansion (`"$(: '"')"`) or a `\'` in `$'..'`, on 0.9.0 too; after either quote, nor is a quoted `;`. The
  # key's own `$` isn't an expansion before it (`-- "$SPECS_DIR"`). That refuses falsely
  # `export A=* B=$x; echo PROTECTED_TESTS $e`,
  # `export A="a b*" B=$x; echo PROTECTED_TESTS $e` and `printf $'\nlet\n'; echo PROTECTED_TESTS $e`. A quoted declaration
  # word in plain text is read the same way, less the quoted or escaped blanks and separators in and after it, which
  # refuses falsely `grep "export;" *.ts; echo PROTECTED_TESTS $e`,
  # `grep "declare" "my dir"/*; echo PROTECTED_TESTS $e` and `echo $a"export" A=" "* -i; echo PROTECTED_TESTS $e`.
  # New false refusals, accepted (fail closed): `printf $'\nPROTECTED_TESTS=x\n' >f`,
  # `export "A=1"; echo PROTECTED_TESTS $e`, `export ~x; echo PROTECTED_TESTS $e`,
  # `declare -p zz?; echo PROTECTED_TESTS $e`, `grep 'export ' f; echo PROTECTED_TESTS $e`.
  # False refusals, accepted (fail closed): a `${ }` holding a colon that reads as a
  # substring, in a default or a trim (`echo ${URL:-http://x}; echo PROTECTED_TESTS $e`, or with
  # `grep -- PROTECTED_TESTS f`; `echo ${x##*:}; echo PROTECTED_TESTS $e`, `${x%%:*}`, `${x/:/-}`); a declaration word
  # touching an expansion, brace group or redirection in plain text (`echo export$X; echo PROTECTED_TESTS $e`,
  # `echo readonly>out; echo PROTECTED_TESTS $e`), or `let` after `$name` and quote marks there
  # (`echo $e"let"; echo PROTECTED_TESTS $e`); a key after a closed
  # group in the same word (`ls {a,b}/PROTECTED_TESTS`); an integer declaration, then a harmless key, a blank and an
  # expansion (`declare -i n=1; echo PROTECTED_TESTS $e`); the same after `export $e; echo PROTECTED_TESTS $e`; on a line
  # with arithmetic, a key after `$name` and quote marks (`((n = 1)); echo "$e"PROTECTED_TESTS $e`); and a group and a
  # key after a nested expansion (`echo "$(dirname "$0")"; echo {a,b} PROTECTED_TESTS`,
  # `echo $[a[0] + 1] {a,b} PROTECTED_TESTS`).
  # A declaration word directly before a `,` or `}` counts as one with the integer attribute, since a brace group around
  # it hides its -i (`{declare,-i} y`). False refusals, accepted (fail closed): `cp {local,x} d; echo PROTECTED_TESTS $e`,
  # `echo ${readonly}; echo PROTECTED_TESTS $e`.
  # A NUL escape after a `$'` (`\0`, `\x0`, `\u0`, `\c@` and the like, not right before a `'`) refuses a line with a key,
  # since bash drops the rest of that string; falsely too (`printf $'a\0b'; echo PROTECTED_TESTS`).
  # A name character, `$` or `{` before the key means it isn't read as the key. So the guard also refuses lines that
  # only read a key: one with the key before a backslash (`grep 'KEY\s' f`); one with the key, an expansion and `=` in a
  # plain argument (`grep "PROTECTED_TESTS${s}=x" f`); a spaced `KEY = x` or `KEY ++` argument, make's spaced form
  # included; `KEY++x`, `KEY--x` or `KEY{a,b}` as an argument; and a line with an unreadable expansion after a key and
  # an `=` later. A step that takes such a word as an argument has to be written another way.
  # Not read: a name built by an expansion; a name, operator or word spelled with an ANSI-C escape; a key set without `=` (read,
  # printf -v, a nameref): ADAPTER.md names them. Any internal error exits 2.
  local AV_GD=0  # the caller's environment never sets the depth counter
  local AV_DEEP=0  # nor the flag for a scan that stopped at the depth limit
  local LC_ALL=C  # bytes, not characters: indexing a UTF-8 string is linear per character
  local s=${EXTRA_FAST_CMD:-} t u u2 u2t k v arith=0 ns
  local pre='(^|[^A-Za-z0-9_]|\$[0-9])' post='([^A-Za-z0-9_]|$)'
  if (( ${#s} > AV_GUARD_MAX )); then  # before any scan: the scan's cost grows with the line (review r2)
    echo "agent-verify: EXTRA_FAST_CMD is over $AV_GUARD_MAX bytes (${#s}): refused; a step that long belongs in a script file"
    exit 2
  fi
  t=${s//\$[\'\"]/}; t=${t//[\'\"\\]/}
  av_guard_bound "$s"; local w=$AV_W
  av_guard_escapes "$s"; local x=$AV_E y=$AV_E2 r
  av_guard_unsep "$s"; local z=$AV_Z z2=$AV_Z2
  av_guard_mark "$s"; av_guard_unsep "$AV_MK"; local mz=$AV_Z mz2=$AV_Z2
  # an expansion, brace group or redirection among a declaration's option words, or touching the word itself (no blank
  # is needed there), may be or hide its -i; so may a brace group around the word (`,` or `}` after it). So may a first
  # other word that isn't plain (a glob, a tilde). Before an = only a name is plain: bash globs `zz-=*`.
  local ch='-A-Za-z0-9_+./:@%,' name='[A-Za-z_][A-Za-z0-9_]*'
  local odd="[${ch}]*[^${ch}[:blank:]=;&|)]|(([-0-9+./:@%,]|${name}([-./:@%,]|\\+[${ch}]))[${ch}]*)?="
  local decl="${pre}(declare|typeset|local|readonly|export)(([<>\$\`{,}]|&>)|[[:blank:]]+([-+][A-Za-z]+[[:blank:]]+)*(-[A-Za-z]*i|([-+][A-Za-z]*)?([0-9]*[<>]|&>|[\$\`{])|${odd}))"
  if av_guard_m "$s" '\(\(|\$\[|\[\[|:\(' || av_guard_m "$t" '\(\(|\$\[|\[\[|:\(' \
    || av_guard_m "$t" "${pre}let$post" || av_guard_m "$w" "${pre}let$post" \
    || av_guard_m "$t" '[A-Za-z0-9_]\[|\]\+?=' || av_guard_m "$t" '\$\{[^}]*:[^-+=?]' \
    || av_guard_m "$s" "\\\$\\{[^}]*:(\\\$?[\"'\\\\])+[-+=?]" \
    || av_guard_m "$s" "$decl" || av_guard_m "$t" "$decl" || av_guard_m "$w" "$decl" \
    || av_guard_m "$z2" "$decl" || av_guard_m "$mz2" "$decl"; then arith=1; fi  # s keeps the quote that makes zz"="* a glob; t drops the one in ${x:""-1}, a substring
  # Where bash doesn't read name=.. as an assignment (command declare zz=*), a glob or an empty expansion there drops the
  # word, and a later -i, or a word that may be it, is then an option. After a value that is only an expansion, a later word
  # holding = isn't one, so export A=$x B=$y stays. A unit is part of a word: a redirection's & or a ( ) group ends none.
  local bq='`'
  local quoted="${bq}[^${bq}]*${bq}"
  local unit='[^[:blank:];&|]|[<>]&|&>|>\||\(([^()]|\([^()]*\))*\)|\{[^{}]*\}'"|$quoted"
  local any="($unit)*" gap="([[:blank:]]+($unit)+)*[[:blank:]]+"
  local value="${pre}(declare|typeset|local|readonly|export)${gap}${any}=${any}"
  local globbed='[*?[]|[@+!]\(([^()]|\([^()]*\))*\)' expanded="\\\$|$quoted"
  local iopt='-[A-Za-z]*i' meta='[]*?~[$`{]' noeq='[^[:blank:];&|<>=]*'
  local after_glob="${value}(${globbed})${any}${gap}(${iopt}|${any}${meta})"
  local after_exp="${value}(${expanded})${any}${gap}(${iopt}|\\\$[({]|${bq}|${noeq}${meta}${noeq}([[:blank:];&|<>]|\$))"
  for r in "$t" "$z" "$z2" "$mz" "$mz2" "$w" "$x" "$y"; do
    if av_guard_m "$r" "$after_glob" || av_guard_m "$r" "$after_exp"; then arith=1; fi
  done
  for r in "$x" "$y"; do  # a declaration word or let next to an escape
    if av_guard_m "$r" "$decl" || av_guard_m "$r" "${pre}let$post"; then arith=1; fi
  done
  for k in "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"; do
    [[ "$s" == *"$k"* || "$t" == *"$k"* ]] || continue
    av_guard_struct "$s" "$t" "$k" "$arith"
    for r in "$w" "$x" "$y"; do  # the structural check's further readings, beside t
      [[ -n "$r" ]] || continue
      av_guard_struct "$s" "$r" "$k" "$arith"
      if av_guard_assigns "$r" "$k" "$arith"; then av_guard_refuse "$k"; fi
    done
    u=$t u2=$s u2t=$t AV_UNSURE=0
    if [[ "$t" == *"$k"* ]]; then av_guard_strip "$t" "$k"; u=$AV_U; fi
    if [[ "$s" == *"$k"* ]]; then
      av_guard_strip_raw "$s" "$k"; u2=$AV_U2
      u2t=${u2//\$[\'\"]/}; u2t=${u2t//[\'\"\\]/}
    fi
    if [[ "$t" == *=* ]] && av_guard_m "$t" "$k"'(\$[{(]|`)'; then  # independent of s: the key may be named plainly elsewhere
      av_guard_count "$s" "$k"; ns=$AV_N; av_guard_count "$t" "$k"
      (( AV_N > ns )) && AV_UNSURE=1  # a key spelled with quote marks, then an expansion, then an = somewhere
    fi
    (( ! AV_UNSURE )) || av_guard_refuse "$k"
    for v in "$s" "$t" "$u" "$u2" "$u2t"; do
      [[ "$v" == *"$k"* ]] || continue
      if av_guard_assigns "$v" "$k" "$arith"; then av_guard_refuse "$k"; fi
    done
    if av_guard_m "$s" "$pre$k\\\\"; then av_guard_refuse "$k"; fi
  done
  return 0
}

av_guard_refuse() {  # av_guard_refuse <key>
  echo "agent-verify: EXTRA_FAST_CMD sets $1: a guard key is the repo's own config, not a step's to set"
  exit 2
}

av_load_config() {  # av_load_config <root>
  local root=$1 f n line key re='^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$'
  local -A cfg=()
  local order=() files
  # The copies kit_config_file says to read (lib/common.sh). The driver primes and refuses before this; a caller that
  # didn't gets a warning naming the file, and nothing is loaded.
  if ! kc_trust_prime "$root" || ! files=$(config_files "$root"); then warn "$KC_TRUST_WHY"; return 2; fi
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    n=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      n=$((n + 1)); line=${line%$'\r'}
      [[ -z "${line//[[:space:]]/}" || "$line" =~ ^[[:space:]]*# ]] && continue
      if [[ "$line" =~ $re ]]; then
        key=${BASH_REMATCH[2]}
        if av_reserved "$key"; then warn "$f:$n: $key is reserved; line ignored"; continue; fi
        av_cfg_value "${BASH_REMATCH[3]}"
        [[ -n "${cfg[$key]+x}" ]] || order+=("$key")
        cfg[$key]=$AV_V
      else
        warn "$f:$n: not KEY=value (nothing in config is run or expanded); line ignored"
      fi
    done < "$f"
  done <<<"$files"
  for key in "${order[@]}"; do
    [[ -z "${!key:-}" ]] || continue
    printf -v "$key" '%s' "${cfg[$key]}"
    export "${key?}"
  done
  av_env_fallback "$root"
  case "${MODE:-}" in fast|full) av_extra_fast_guard ;; esac
  return 0
}
