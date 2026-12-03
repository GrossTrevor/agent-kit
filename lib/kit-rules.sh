# shellcheck shell=bash
# shellcheck disable=SC2034  # KR_* are read by the hooks and kit-info that source this
# The rule lists the shell guard and the test guard decide with (core-hooks design.md, "The shell guard"). The core's
# built-in entries are code, here, like HW_FORBIDDEN; a kit's GUARD_* and PROTECTED_TEST_GLOBS keys only add to them
# and nothing a kit sets removes one (R43). Needs lib/adapter.sh and lib/common.sh (and lib/kit-common.sh, for
# kit_policy_files) loaded.
#
# kr_compile [<dir>] builds every list once, in bash: no subprocess per entry (R40) and every adapter key through ka_val
# (R39). Entry shape: "label|cmd:<words>" or "label|re:<ERE>". @START@ stands for the shell guard's command start and
# @END@ for ([[:space:]]|$); cmd: words become @START@(<words, each space as [[:space:]]+>)@END@. An entry that is
# broken (no |, no cmd: or re:, an ERE that doesn't compile) isn't added: it goes in KR_BAD, and the shell guard refuses
# every command while KR_BAD has an entry (R35, R36).
#   KR_PROD KR_DB KR_SNAP    "label|ERE", built-ins first, then the kit's, in order
#   KR_LOCAL_HOSTS           one host an element
#   KR_TEST_GLOBS            globs; an element is one line and may hold several, space-separated
#   KR_ENV_EXEMPT            the file name of each REPO_CONFIG entry ending in .env
#   KR_DENY KR_ALLOW         "<file><TAB><ERE>", the deny-commands and allow-commands lines that compile, for <dir>
#   KR_TRUST KR_TRUST_ML     "why|ERE", the trusted-stamp rules (only with VERIFY_STAMP_TRUSTED); _ML is tried with a ) as
#                            the start, on a command holding a $( or a case, for a $( or arm split over lines (G-2)
#   KR_UMODE                 "<mode>|ERE", one for each VERIFY_KIT_MODES entry marked user (G-5)
#   KR_UMODE_KEY             for KR_UMODE's entry at the same index, the script's file name (- for a mode with none): every
#                            match of the entry holds it or agent-verify, so the guard skips a line holding neither
#   KR_BAD                   one element a broken entry: "<KEY> entry '<label>' ..." or "<file>:<line> isn't a valid ERE"

# The shell guard's command start and end (the web kit's guard-bash.sh:29-30).
KR_START='(^|[;&|(`[:space:]]|npx[[:space:]]+|pnpm[[:space:]]+(dlx[[:space:]]+|exec[[:space:]]+)?|yarn[[:space:]]+(dlx[[:space:]]+)?|bunx[[:space:]]+)'
KR_END='([[:space:]]|$)'

KR_BUILTIN_PROD=(
  'Package publish|re:@START@(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish@END@|@START@gh[[:space:]]+release[[:space:]]+create@END@'
  'Production migration|re:@START@prisma[[:space:]]+migrate[[:space:]]+(deploy|resolve)@END@'
)
KR_BUILTIN_DB=(
  'Prisma reset or push|cmd:prisma migrate (reset|dev)'
  'Prisma db push or execute|cmd:prisma db (push|execute)'
  'Drizzle push or drop|cmd:drizzle-kit (push|migrate|drop)'
  'Knex migration|cmd:knex migrate:(latest|rollback|up|down)'
  'Sequelize migration|cmd:sequelize db:(migrate|drop|seed)'
  'TypeORM migration|cmd:typeorm (migration:run|schema:drop)'
)
KR_BUILTIN_SNAP=(
  'Test snapshot rewrite|re:(vitest|jest|playwright[[:space:]]+test|(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+test[^|;&]*)[^|;&]*[[:space:]](-u|--update|--updateSnapshot|--update-snapshots)([[:space:]=]|$)'
)
KR_BUILTIN_HOSTS=(localhost 127.0.0.1 0.0.0.0 ::1 db postgres mysql mongo redis host.docker.internal)
# The web kit's lib-common.sh:205-211. [[ $rel == $g ]] matches across /, as case does.
KR_BUILTIN_GLOBS=(
  '*.test.ts *.test.tsx *.test.js *.test.jsx *.test.mts *.test.mjs'
  '*.spec.ts *.spec.tsx *.spec.js *.spec.jsx *.e2e.ts *.e2e.js'
  '*/__tests__/* __tests__/* */__snapshots__/* *.snap'
  'e2e/* */e2e/* tests/* */tests/* test/* */test/*'
  'test_*.py */test_*.py *_test.py'
  'formal/*.cfg'
)

KR_PROD=(); KR_DB=(); KR_SNAP=(); KR_LOCAL_HOSTS=(); KR_ENV_EXEMPT=(); KR_TEST_GLOBS=(); KR_DENY=(); KR_ALLOW=(); KR_BAD=(); KR_UMODE=(); KR_UMODE_KEY=(); KR_TRUST_ML=()

# kr__rule <ARRAY> <where> <entry>: compiles one entry into <ARRAY>, or says why not in KR_BAD. <where> names the key.
kr__rule() {
  local -n _dst=$1
  local where=$2 e=$3 label body p rc
  if [[ "$e" != *'|'* ]]; then KR_BAD+=("$where entry '$e' isn't a valid pattern (no | between label and pattern)"); return 0; fi
  label=${e%%|*}; body=${e#*|}
  case "$body" in
    cmd:*) body=${body#cmd:}; p="@START@(${body// /[[:space:]]+})@END@" ;;
    re:*) p=${body#re:} ;;
    *) KR_BAD+=("$where entry '$label' isn't a valid pattern (neither cmd: nor re:)"); return 0 ;;
  esac
  if [[ -z "$label" || -z "$p" || "$p" == '@START@()@END@' ]]; then
    KR_BAD+=("$where entry '$label' isn't a valid pattern (empty label or pattern)"); return 0
  fi
  p=${p//@START@/"$KR_START"}; p=${p//@END@/"$KR_END"}
  [[ "" =~ $p ]]; rc=$?
  if (( rc == 2 )); then KR_BAD+=("$where entry '$label' isn't a valid pattern (the ERE doesn't compile)"); return 0; fi
  _dst+=("$label|$p")
}

# kr__section <ARRAY> <KEY> <built-in ARRAY>: the built-in entries, then the kit's, every one through kr__rule.
kr__section() {
  local -n _builtin=$3
  local e v
  for e in "${_builtin[@]}"; do kr__rule "$1" "built-in $2" "$e"; done
  ka_val v "$2"
  while IFS= read -r e; do [[ -n "$e" ]] && kr__rule "$1" "$2" "$e"; done <<<"$v"
}

# kr_test_globs: KR_TEST_GLOBS alone (the built-in lines, then PROTECTED_TEST_GLOBS), for kit_protected_test.
kr_test_globs() {
  local v e
  KR_TEST_GLOBS=("${KR_BUILTIN_GLOBS[@]}")
  ka_val v PROTECTED_TEST_GLOBS
  while IFS= read -r e; do [[ -n "$e" ]] && KR_TEST_GLOBS+=("$e"); done <<<"$v"
}

# kr__policy <KR_DENY|KR_ALLOW> <name> <dir>: each line of the policy files for <dir>, as the web kit reads them
# (trailing space dropped; comments and blank lines skipped), tested as an ERE.
kr__policy() {
  local -n _pol=$1
  local name=$2 f l n rc
  kit__policy_files "$3" "$name"
  KR_BAD+=(${KIT_POLICY_BAD[@]+"${KIT_POLICY_BAD[@]}"})
  for f in "${KIT_POLICY_FILES[@]}"; do
    [[ -r "$f" ]] || { KR_BAD+=("$f can't be read"); continue; }
    n=0
    while IFS= read -r l || [[ -n "$l" ]]; do
      n=$((n + 1))
      l=${l%"${l##*[![:space:]]}"}
      [[ "$l" =~ ^[[:space:]]*(#|$) ]] && continue
      [[ "" =~ $l ]]; rc=$?
      if (( rc == 2 )); then KR_BAD+=("$f:$n isn't a valid ERE: $l"); continue; fi
      _pol+=("${KIT_POLICY_SRC[$f]:-$f}"$'\t'"$l")
    done < "$f"
  done
}

# kr_compile [<dir>]: <dir> (default: the current directory) is where the policy files are looked up.
kr_compile() {
  local dir=${1:-$PWD} v e list; local -a c
  KR_PROD=(); KR_DB=(); KR_SNAP=(); KR_LOCAL_HOSTS=(); KR_ENV_EXEMPT=(); KR_TEST_GLOBS=(); KR_DENY=(); KR_ALLOW=(); KR_BAD=()
  kr__section KR_PROD GUARD_PROD_RULES KR_BUILTIN_PROD
  kr__section KR_DB GUARD_DESTRUCTIVE_DB KR_BUILTIN_DB
  kr__section KR_SNAP GUARD_SNAPSHOT_RULES KR_BUILTIN_SNAP
  KR_LOCAL_HOSTS=("${KR_BUILTIN_HOSTS[@]}")
  ka_val v GUARD_LOCAL_DB_HOSTS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    read -ra c <<<"$e"
    KR_LOCAL_HOSTS+=("${c[@]}")
  done <<<"$v"
  kr_test_globs
  ka_val list REPO_CONFIG
  while IFS= read -r e; do
    [[ "$e" == *.env ]] && KR_ENV_EXEMPT+=("${e##*/}")
  done <<<"$list"
  kr__policy KR_DENY deny-commands "$dir"
  kr__policy KR_ALLOW allow-commands "$dir"
  kr__trust
  kr__umodes
}

# kr__umodes (G-5): for each VERIFY_KIT_MODES entry marked user, "<mode>|<ERE>" in KR_UMODE. The ERE matches agent-verify by
# any path with the mode as its first argument (the only one that dispatches), and the mode's script in command position
# (bare, quoted, or behind bash/sh/source and the usual wrappers) by its path as configured, quoted or not, and by its
# file name after any path or none: the same file has many spellings (<kit>/./x.sh, <kit>//x.sh, ./x.sh after a cd), so
# a script elsewhere with that name is refused too. The path before the file name is read as a shell word: unquoted
# characters, \-escaped ones and whole '...' or "..." strings, then a / outside quotes or inside one opened last, so a
# kit directory holding a space is matched in every quoting ("<dir>/x.sh", "<dir>"/x.sh, '<dir>'/'x.sh', <d>\ <ir>/x.sh,
# $'<dir>/x.sh'). Every match holds agent-verify or the file name exactly as configured (kr__esc keeps both literal), so
# the guard tests an entry only on a line holding one of them (KR_UMODE_KEY): the pattern costs more than linear in a
# line's length, and that check keeps ordinary long lines away from it. The guard also tries each line with its quotes
# and backslashes taken out (x''.sh, x\.sh, agent-verify 'mode'), and caps what reaches the pattern for the whole
# command (hooks/kit-guard-bash.sh, kg_umode). It applies in every session, and an
# allow-commands line doesn't exempt it. The core's modes, a kit mode not marked user and a malformed item add nothing (a
# path ending in / names no file, so only agent-verify <mode> is matched for it).
KR_UMODE=(); KR_UMODE_KEY=()
kr__umodes() {
  local list it n rest p f ne pe be st cs wr sh pw tl re rc
  KR_UMODE=(); KR_UMODE_KEY=()
  ka_val list VERIFY_KIT_MODES
  [[ -n "$list" ]] || return 0
  st="(^|[;&|(\`'\"[:space:]{])"
  cs="(^|[;&|(\`{]|\\\$\\()[[:space:]]*"
  pw="([^[:space:];&|\"'\\]|\\\\.|\"[^\"]*\"|'[^']*')*"
  tl="(/|[\"'][^\"';&|]*/)[\"']?"
  wr='((env|sudo|nohup|exec|command|time|timeout|nice|setsid|xargs|stdbuf)(([[:space:]]+-[uCSgh][[:space:]]+[^-[:space:]][^[:space:]]*)|([[:space:]]+-[^[:space:]]*)|([[:space:]]+[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*))*([[:space:]]+[0-9][0-9a-z.]*)?[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*'
  sh='(((ba|z|da|k)?sh|source|\.)([[:space:]]+-[^[:space:]]*)*[[:space:]]+)?'
  while IFS= read -r it; do
    [[ "$it" == *'|'*'|'* ]] || continue
    n=${it%%|*}; rest=${it#*|}; p=${rest%%|*}; f=${rest#*|}
    [[ ",$f," == *,user,* && "$n" =~ ^[a-z][a-z0-9-]*$ && "$p" == /* ]] || continue
    kr__esc "$n" ne; kr__esc "$p" pe; kr__esc "${p##*/}" be
    re="${st}[\"']?([^[:space:];&|\"']*/)?agent-verify[\"']?[[:space:]]+${ne}([[:space:]\"';&|)\`]|\$)"
    if [[ -n "$be" ]]; then
      re+="|${cs}${wr}${sh}[\"']?${pe}([[:space:]\"';&|)\`]|\$)"
      re+="|${cs}${wr}${sh}[\"']?([^[:space:];&|]*/)?[\"']?${be}([[:space:]\"';&|)\`]|\$)"
      re+="|${cs}${wr}${sh}${pw}${tl}${be}([[:space:]\"';&|)\`]|\$)"
    fi
    [[ "" =~ $re ]]; rc=$?
    if (( rc == 2 )); then KR_BAD+=("VERIFY_KIT_MODES mode '$n' makes a guard pattern that doesn't compile"); continue; fi
    KR_UMODE+=("$n|$re")
    if [[ -n "$be" ]]; then KR_UMODE_KEY+=("${p##*/}"); else KR_UMODE_KEY+=(-); fi
  done <<<"$list"
}

kr__esc() {  # kr__esc <string> <var>
  local s=$1 out="" i c
  for (( i = 0; i < ${#s}; i++ )); do
    c=${s:i:1}
    case "$c" in .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\|\*|\?) out+="\\$c" ;; *) out+=$c ;; esac
  done
  printf -v "$2" '%s' "$out"
}
KR_TRUST=(); KR_TRUST_ML=()
kr__trust() {  # the trusted-stamp rule: built only when VERIFY_STAMP_TRUSTED is set
  local t rel alt="" e why p
  KR_TRUST=(); KR_TRUST_ML=()
  ka_val t VERIFY_STAMP_TRUSTED
  [[ -n "$t" ]] || return 0
  if [[ "$t" == \~ || "$t" == \~/* ]]; then t="$HOME${t#\~}"; fi
  while [[ "$t" == *//* ]]; do t=${t//\/\//\/}; done
  t=${t%/}
  kr__esc "$t" e; e=${e//\//\/+}; alt=$e
  local anc="" a2=$t ae
  if [[ "$t" == "$HOME"/* ]]; then
    rel=${t#"$HOME"/}
    # shellcheck disable=SC2088  # the literal ~ is what the command line holds
    for p in "~/$rel" "\$HOME/$rel" "\${HOME}/$rel" "\"\$HOME\"/$rel" "\"\${HOME}\"/$rel"; do kr__esc "$p" e; e=${e//\//\/+}; alt+="|$e"; done
  fi
  while [[ "$a2" == */* ]]; do  # a relative value has no ancestor to name; without the slash test this never ended
    a2=${a2%/*}; [[ -n "$a2" ]] || break
    kr__esc "$a2" ae; anc+="${anc:+|}${ae//\//\/+}"
    # shellcheck disable=SC2088  # the literal ~ is what the command line holds
    if [[ "$a2" == "$HOME"/* ]]; then
      for p in "~/${a2#"$HOME"/}" "\$HOME/${a2#"$HOME"/}" "\${HOME}/${a2#"$HOME"/}" "\"\$HOME\"/${a2#"$HOME"/}" "\"\${HOME}\"/${a2#"$HOME"/}"; do
        kr__esc "$p" ae; anc+="|${ae//\//\/+}"
      done
    fi
  done
  why="this writes the trusted verify stamps (VERIFY_STAMP_TRUSTED, $t). Only the record hook writes them, after a bare verify run as a Bash tool call."
  KR_TRUST+=("$why|(>|tee[[:space:]]|rm[[:space:]]|mv[[:space:]]|cp[[:space:]]|touch[[:space:]]|ln[[:space:]]|chmod[[:space:]]|truncate[[:space:]]|sed[[:space:]]+-i|install[[:space:]]|dd[^;&|]*of=|rsync[[:space:]]|python[0-9.]*[[:space:]])[^;&|]*(${alt})(/|[[:space:]\"';&|)]|\$)")
  if [[ -n "$anc" ]]; then
    # rm of an ancestor, and (G-2) the other verbs that remove or move one: rmdir (-p too), mv (it moves the directory
    # away), find ... -delete, and rsync with a --delete option (or --remove-source-files) on it as the destination.
    local ka="[\"']?(${anc})/*"
    KR_TRUST+=("$why|rm[[:space:]][^;&|]*[[:space:]]${ka}([[:space:]\"';&|)]|\$)")
    KR_TRUST+=("$why|rmdir[[:space:]]([^;&|]*[[:space:]])?${ka}([[:space:]\"';&|)]|\$)|mv[[:space:]]([^;&|]*[[:space:]])?${ka}[\"']?[[:space:]]+[^;&|[:space:]]|find[[:space:]]([^;&|]*[[:space:]])?${ka}[\"']?[[:space:]]([^;&|]*[[:space:]])?-delete([[:space:]]|\$|[;&|)])|rsync[[:space:]][^;&|]*--(del[a-z-]*|remove-source-files)[^;&|]*[[:space:]]${ka}[\"']?([[:space:]]+-[^[:space:];&|]*)*[[:space:]]*([;&|)]|\$)")
  fi
  # The command-start prefix below is inline, not sourced: it is the twin of HW_C (lib/hawthorne/policy.sh), so keep them alike.
  why="this runs the record hook or its write function by hand (VERIFY_STAMP_TRUSTED). Run the bare verify command instead."
  # kg (G-2): what may stand between a command start and the hook. A wrapper's options that take an argument (timeout -s
  # KILL 5, sudo -u root, exec -a x, env -u X, flock -w 5 f), and its positional (a duration, a priority, a CPU list, a
  # lock file); wrappers also by path (/usr/bin/env, /opt/tools/nice); builtin, coproc, unshare; a leading redirection
  # (2>/dev/null, </tmp/p); an expansion that may be empty (${x-}, $x). Every one only adds an alternative.
  local kp='[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*' ko='[[:space:]]+-[^[:space:]]*' kg kpo kpath kx kitem
  local ao_uCS ao_a ao_ughpCDrtTU ao_ioe ao_nILPsdEa ao_fo ao_sk ao_n ao_cnpP ao_c ao_wE
  kr__ao ao_uCS uCS; kr__ao ao_a a; kr__ao ao_ughpCDrtTU ughpCDrtTU; kr__ao ao_ioe ioe; kr__ao ao_nILPsdEa nILPsdEa
  kr__ao ao_fo fo; kr__ao ao_sk sk; kr__ao ao_n n; kr__ao ao_cnpP cnpP; kr__ao ao_c c; kr__ao ao_wE wE
  kpo='[[:space:]]+[^-[:space:];&|"'"'"'()][^[:space:];&|"'"'"'()]*'
  kpath='([^[:space:];&|"'"'"'()]*/)?'
  kx="(if|then|elif|else|do|while|until|eval|builtin|coproc|setsid|nohup|command|unshare)($ko|[[:space:]]+$kp)*"
  kx+="|env($ao_uCS|$ko|[[:space:]]+$kp)*|exec($ao_a|$ko|[[:space:]]+$kp)*|sudo($ao_ughpCDrtTU|$ko|[[:space:]]+$kp)*"
  kx+="|stdbuf($ao_ioe|$ko)*|xargs($ao_nILPsdEa|$ko)*|time($ao_fo|$ko)*"
  kx+="|timeout($ao_sk|$ko)*($kpo)?($ko)*|nice($ao_n|$ko)*|ionice($ao_cnpP|$ko)*|chrt($ko)*([[:space:]]+[0-9]+)?($ko)*"
  kx+="|taskset($ao_c|$ko)*($kpo)?|flock($ao_wE|$ko)*$kpo($ko)*"
  kitem="[0-9]*[<>][<>&]?[^[:space:];&|()]+|\\\$(\\{[^}]*\\}|[A-Za-z_][A-Za-z0-9_]*)|$kp|$kpath($kx)"
  kg="(($kitem)[[:space:]]+)*"
  # A ) starts a command only as a case arm: after a "case ... in" on the line (a space, ; or ( may follow in; any later ),
  # or after ;; ;& ;;& and an arm pattern. An empty-ish $(...) also starts one (so "$() hook" is seen).
  local kc='case[[:space:]].*[[:space:]]in([[:space:];(].*)?\)|;[;&]+[^)]*\)|\$\(.*\)'
  local khtail="[[:space:]]*$kg(([^[:space:]]*/)?((ba|z|da|k)?sh|source|\\.)([[:space:]]+-[^[:space:]]*)*[[:space:]]+)?([\"'][[:space:]]*$kg)?[^[:space:];&|\"']*kit-record-verify\\.sh"
  KR_TRUST+=("$why|kit_trusted_stamp_write|(^|[;&|(\`]|[{!][[:space:]]|$kc)$khtail")
  # A $( or a case arm split over lines: the ) that ends the $( or the arm pattern is on a later line than its opener.
  # The shell guard tries this one, with a ) as the start, only when the command holds a $( or a case ... in somewhere, and
  # reads each line alone: no newline is folded into a ; (a blank line would become a ;; arm end) and no pattern spans lines.
  KR_TRUST_ML+=("$why|\\)$khtail")
}
# kr__ao <var> <letters>: an option from <letters> and the word after it, as one ERE piece.
kr__ao() { printf -v "$1" '[[:space:]]+-[%s][[:space:]]+[^[:space:];&|]+' "$2"; }
