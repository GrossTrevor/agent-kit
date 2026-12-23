# shellcheck shell=bash
# shellcheck disable=SC1003  # a lone backslash in single quotes, on purpose
# Hawthorne's command policy, shared by the run's two hooks and the overlay checks. Needs lib/adapter.sh.
# Like a kit's own shell guard this reads command text, so it is a tripwire and not a boundary: a script that
# pushes from inside can't be seen here. The sandbox's network rules and the end-of-run ref checks cover that.

# Command position: the start of a command, after a separator or a wrapper, or inside `bash -c '...'`.
# A message that merely mentions a command (git commit -m "before git push") is not in command position.
HW_Q="[\"']?"
# R5 (G-2): what may stand between a command start and the command is the shell guard's record-hook prefix, kg, in
# lib/kit-rules.sh (kr__trust), copied here as T6 left it: keep the two alike. Wrappers with their options and
# positionals (timeout -s KILL 5, nice -n 5, env -u X, flock -w 1 f, taskset 0x1), wrappers by path (/usr/bin/env), the
# keywords (if, then, elif, else, do, while, until), builtin, coproc, unshare, a leading redirection (2>/dev/null) and
# an expansion that may be empty (${x-}, $x). It counts only at a command start (the line's, or after a separator, a
# `! `, a case arm's `)` or a `$(...)`), so a message that merely mentions a wrapper stays a mention.
hw_kp='[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*' hw_ko='[[:space:]]+-[^[:space:]]*'
# kr__ao's pieces: an option from the letters between them, and the word after it.
hw_a1='[[:space:]]+-[' hw_a2='][[:space:]]+[^[:space:];&|]+'
hw_uCS="${hw_a1}uCS${hw_a2}" hw_a="${hw_a1}a${hw_a2}" hw_ughp="${hw_a1}ughpCDrtTU${hw_a2}" hw_ioe="${hw_a1}ioe${hw_a2}"
hw_nIL="${hw_a1}nILPsdEa${hw_a2}" hw_fo="${hw_a1}fo${hw_a2}" hw_sk="${hw_a1}sk${hw_a2}" hw_n="${hw_a1}n${hw_a2}"
hw_cnpP="${hw_a1}cnpP${hw_a2}" hw_c="${hw_a1}c${hw_a2}" hw_wE="${hw_a1}wE${hw_a2}"
hw_kpo='[[:space:]]+[^-[:space:];&|"'"'"'()][^[:space:];&|"'"'"'()]*'
hw_kpath='([^[:space:];&|"'"'"'()]*/)?'
hw_kx="(if|then|elif|else|do|while|until|eval|builtin|coproc|setsid|nohup|command|unshare)($hw_ko|[[:space:]]+$hw_kp)*"
hw_kx+="|env($hw_uCS|$hw_ko|[[:space:]]+$hw_kp)*|exec($hw_a|$hw_ko|[[:space:]]+$hw_kp)*|sudo($hw_ughp|$hw_ko|[[:space:]]+$hw_kp)*"
hw_kx+="|stdbuf($hw_ioe|$hw_ko)*|xargs($hw_nIL|$hw_ko)*|time($hw_fo|$hw_ko)*"
hw_kx+="|timeout($hw_sk|$hw_ko)*($hw_kpo)?($hw_ko)*|nice($hw_n|$hw_ko)*|ionice($hw_cnpP|$hw_ko)*|chrt($hw_ko)*([[:space:]]+[0-9]+)?($hw_ko)*"
hw_kx+="|taskset($hw_c|$hw_ko)*($hw_kpo)?|flock($hw_wE|$hw_ko)*$hw_kpo($hw_ko)*"
hw_kitem="[0-9]*[<>][<>&]?[^[:space:];&|()]+|\\\$(\\{[^}]*\\}|[A-Za-z_][A-Za-z0-9_]*)|$hw_kp|$hw_kpath($hw_kx)"
HW_KG="(($hw_kitem)[[:space:]]+)*"
# The starts kg follows: kit-rules' own, written so each stays linear (no .*): a case arm's ) after `case ... in` or
# after ;; ;& ;;&, one at the start of a line (a case arm on its own line), and a $(...) that may expand to nothing.
# A case arm's patterns (a|b, a | b), up to its ): each part is one word, so a scan stops at a space or a separator.
hw_arm="\\(?[^;&|()[:space:]]*([[:space:]]*\\|[[:space:]]*[^;&|()[:space:]]*)*\\)"
hw_kst="(^|[;&|(\`{]|![[:space:]]|case[[:space:]]+[^[:space:];&|]+[[:space:]]+in[[:space:]]+${hw_arm}|;[;&][[:space:]]*${hw_arm}|^[[:space:]]*\\(?[^;&|()[:space:]\"']*\\)|\\\$\\([^()]*\\))"
HW_C="(^[[:space:]]*|[;&|(\`{][[:space:]]*|(^|[[:space:]])(sudo|env|command|exec|eval|xargs|time|nohup|timeout[[:space:]]+[0-9a-z.]+|npx|bunx|pnpm[[:space:]]+(dlx|exec)|yarn[[:space:]]+dlx)[[:space:]]+${HW_Q}|(^|[[:space:]])-[a-z]*c[[:space:]]+${HW_Q}|(^|[[:space:]])[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+|${hw_kst}[[:space:]]*${HW_KG}${HW_Q})"
unset hw_arm hw_a1 hw_a2 hw_kp hw_ko hw_uCS hw_a hw_ughp hw_ioe hw_nIL hw_fo hw_sk hw_n hw_cnpP hw_c hw_wE hw_kpo hw_kpath hw_kx hw_kitem hw_kst
HW_E="([[:space:];&|)\"'\`<>]|\$)"  # the command ends: a space, a separator, a closing quote from bash -c '...', a redirection
# git with its global options: git -C dir, git -c a=b, git --git-dir=x; and (R6) a quoted or glued git ('git', "git",
# g''it, g\it), a path ending in /git, -p, -P and any one-letter option, --git-dir, --work-tree or --namespace with a
# space before the value, and a quoted value (-C "a b").
# Review round 2: git's global options, from git(1) and git.c as of git 2.53. Those that take the next word as their
# value (HW_GO_VAL: git reads `git --attr-source status p` as the tree-ish status, then the subcommand p), those that
# take one only after = (HW_GO_EQ), and those that take none (HW_GO_NONE; -v, -h, --version and --help also end the
# options, as the commands version and help). HW_GOPT reads any other long option as one without a value, which only
# widens HW_GIT, so the entries below refuse more. HW_GOPT_K knows only these, for R6's subcommand check: there an
# option git may know and the guard doesn't is read as the subcommand, and refused.
HW_GO_VAL="git-dir|work-tree|namespace|attr-source|shallow-file|config-env"
HW_GO_EQ="git-dir|work-tree|namespace|attr-source|config-env|exec-path|list-cmds"
HW_GO_NONE="paginate|no-pager|bare|no-replace-objects|no-lazy-fetch|literal-pathspecs|no-literal-pathspecs|glob-pathspecs"
HW_GO_NONE+="|noglob-pathspecs|icase-pathspecs|no-optional-locks|no-advice|exec-path|html-path|man-path|info-path|version|help"
HW_GW="([^[:space:];&|<>()\`]*/)?[\\\"']*g[\\\"']*i[\\\"']*t[\\\"']*"
hw_gv="(\"[^\"]*\"|'[^']*'|[^[:space:]])+"
HW_GOPT="(-[cC][[:space:]]+${hw_gv}|--(${HW_GO_VAL})[[:space:]]+${hw_gv}|-[A-Za-z]|--[a-z-]+(=${hw_gv})?)"
HW_GOPT_K="(-[cC][[:space:]]+${hw_gv}|--(${HW_GO_VAL})[[:space:]]+${hw_gv}|--(${HW_GO_EQ})=${hw_gv}|-[pPvh]|--(${HW_GO_NONE}))"
HW_GIT="${HW_GW}([[:space:]]+${HW_GOPT})*[[:space:]]+"
unset hw_gv

# PROTECTED_PATHS globs as one ERE alternative each, matched anywhere in a command: .kit/* → \.kit/
hw_glob_ere() {  # hw_glob_ere <glob> <var>
  local g=${1%\*} out="" i c
  for (( i = 0; i < ${#g}; i++ )); do
    c=${g:i:1}
    case "$c" in
      '*') out+='[^[:space:];&|]*' ;;
      '?') out+='[^[:space:];&|/]' ;;
      .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\) out+="\\$c" ;;
      *) out+=$c ;;
    esac
  done
  printf -v "$2" '%s' "$out"
}
hw_protected_globs() {
  local t
  printf '%s\n' '.agent/hawthorne/*' '.agent/moab/*' '.claude/settings*'
  ka_val t VERIFY_STAMP_TRUSTED
  if [[ -n "$t" ]]; then
    if [[ "$t" == \~ || "$t" == \~/* ]]; then t="$HOME${t#\~}"; fi
    local o=${t%/}
    while [[ "$t" == *//* ]]; do t=${t//\/\//\/}; done
    t=${t%/}
    if [[ "$o" != "$t" ]]; then  # a value holding //: the spelling as configured is refused too
      printf '%s\n' "$o/*"
      # shellcheck disable=SC2088  # the literal ~ is the output
      [[ "$o" == "$HOME"/* ]] && printf '~/%s\n' "${o#"$HOME"/}/*"
    fi
    printf '%s\n' "$t/*"
    # shellcheck disable=SC2088  # the literal ~ is the output
    [[ "$t" == "$HOME"/* ]] && printf '~/%s\n' "${t#"$HOME"/}/*"
  fi
  ka_get PROTECTED_PATHS
}
HW_PROTECTED_ERE=""
while IFS= read -r g; do
  [[ -n "$g" ]] && hw_glob_ere "$g" HW_GLOB && HW_PROTECTED_ERE+="${HW_PROTECTED_ERE:+|}$HW_GLOB"
done < <(hw_protected_globs)
unset g HW_GLOB
ka_val HW_PREFIX BRANCH_PREFIX

# What a run must never do, whatever the overlay says. "label|ERE": the ERE may itself contain |.
# The kit's OVERLAY_FORBIDDEN entries are added after these; nothing a kit sets removes one.
# The hook-skip entry's raw-line alternatives, which also read a shape-S line (see hw_shape_commit).
HW_SKIP_RAW="(^|[[:space:]])--no-verify${HW_E}|core\\.hooksPath"
# Review round 4: find's -execdir, -ok and -okdir run a command as -exec does (whose -[a-z]*c matches HW_C), so the
# entries below also read one after them, and so do 0.6.1's branch checks (hw__moving, hw__changing). Review round 5:
# the predicate may be quoted ("-execdir") and followed by the shell guard's wrappers (nice, stdbuf -o0, flock <f>).
# Only these: R6's git-word rules still don't read behind find, where R4 reads branch changes.
HW_CF="(${HW_C}|(^|[[:space:]])[\"']?-(exec|execdir|okdir|ok)[\"']?[[:space:]]+${HW_KG}${HW_Q})"
HW_FORBIDDEN=(
  "pushing|${HW_CF}${HW_GIT}push${HW_E}"
  "pulling (it changes the branch from a remote)|${HW_CF}${HW_GIT}pull${HW_E}"
  "changing git config, remotes or raw refs|${HW_CF}${HW_GIT}(config|remote|update-ref|filter-branch|replace)${HW_E}"
  "skipping git hooks|${HW_SKIP_RAW}|${HW_CF}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*${HW_E}"
  "amending a commit|${HW_CF}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]--amend${HW_E}"
  "rewriting history (use hawthorne fold)|${HW_CF}${HW_GIT}rebase${HW_E}"
  "opening or changing a PR or CR|${HW_CF}(gh|glab|hub)${HW_E}"
  "deploying|${HW_CF}(vercel|netlify|railway|firebase|fly|flyctl|wrangler|heroku|supabase|serverless|sls|cdk|sam|pulumi|terraform|kubectl|helm|ansible-playbook)${HW_E}"
  "publishing|${HW_CF}(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish${HW_E}|${HW_CF}(twine|gem[[:space:]]+push|cargo[[:space:]]+publish|docker[[:space:]]+push)${HW_E}"
  "a package script that deploys or publishes|${HW_CF}(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+[^[:space:]]*(deploy|publish|release|promote)[^[:space:]]*${HW_E}"
  "starting another Claude session|${HW_CF}claude${HW_E}"
  "turning off permissions or the sandbox|--dangerously-skip-permissions|--allow-dangerously-skip-permissions|dangerouslyDisableSandbox"
  "the user's own Hawthorne commands|${HW_CF}hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)${HW_E}"
  "the user's own Moab commands|${HW_CF}moab[[:space:]]+(plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin)${HW_E}"
  "the user's own status marks|${HW_CF}kit-status[[:space:]]+mark${HW_E}"
  "answering a decision as the user (use hawthorne decide)|${HW_CF}kit-status[[:space:]]+decision[[:space:]]+answer${HW_E}"
  "changing the run's controls or the kit's protected files|(>|tee[[:space:]]|rm[[:space:]]|mv[[:space:]]|cp[[:space:]]|touch[[:space:]]|ln[[:space:]]|chmod[[:space:]]|truncate[[:space:]]|sed[[:space:]]+-i)[^;&|]*(${HW_PROTECTED_ERE})"
)
# R6 (G-1): an inline alias that rebases (git -c alias.<x>='rebase -i' <x>). The user's own aliases, and inline ones
# that push, pull or skip hooks, are read by hw__aliases.
HW_FORBIDDEN+=("rewriting history (use hawthorne fold)|${HW_C}${HW_GW}([[:space:]]+${HW_GOPT})*[[:space:]]+-c[[:space:]]*${HW_Q}[aA][lL][iI][aA][sS]\\.[^=[:space:]]*=[^;&|]*rebase")
# R7 (G-8): the user's own Hawthorne or Moab commands behind a scheduler (systemd-run, at, batch, crontab) in command
# position, in either order on the line. Also read on the whole command with newlines folded, since at and batch read
# a heredoc. Keep the verb lists like the two entries above, and like hooks/kit-guard-bash.sh's G-8 copy.
hw_sv="(^|[^A-Za-z0-9_.-])(hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)|moab[[:space:]]+(plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin))${HW_E}"
hw_ss="${HW_C}([^[:space:];&|\"'()]*/)?${HW_Q}(systemd-run|at|batch|crontab)${HW_E}"
HW_SCHED_I=${#HW_FORBIDDEN[@]}
HW_FORBIDDEN+=("the user's own Hawthorne or Moab commands, behind a scheduler|${hw_ss}.*${hw_sv}|${hw_sv}.*${hw_ss}")
unset hw_sv hw_ss
# R8 (G-5): each kit verify mode marked user is the user's: agent-verify <mode> (agent-verify by any path) and the
# mode's script, run by path, in command position. A pattern that doesn't compile refuses everything, as a kit's does.
# The script is matched by its path as configured and by its base name after any path or none (review round, finding
# 6): `<kit>/./mode-x.sh`, `<kit>//mode-x.sh`, `cd <kit> && bash ./mode-x.sh` and `"$K"/mode-x.sh` are the same file.
# hw__forbidden also reads these entries on each line with its quote marks and backslashes taken out (HW_UM_ENTRIES),
# so `bash ./mode-x".sh"` is too. Both reads only add refusals.
HW_UMODE_BAD=() HW_UM_ENTRIES=() HW_UM_KEYS=()
ka_val HW_UMODES VERIFY_KIT_MODES
while IFS= read -r hw_it; do
  [[ "$hw_it" == *'|'*'|'* ]] || continue
  hw_n=${hw_it%%|*} hw_r=${hw_it#*|}; hw_p=${hw_r%%|*} hw_f=${hw_r#*|}
  [[ ",${hw_f//[[:space:]]/}," == *,user,* && -n "$hw_n" ]] || continue
  hw_ne="" hw_pe=""
  for (( hw_i = 0; hw_i < ${#hw_n}; hw_i++ )); do
    hw_ch=${hw_n:hw_i:1}
    case "$hw_ch" in .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\|\*|\?) hw_ne+="\\$hw_ch" ;; *) hw_ne+=$hw_ch ;; esac
  done
  hw_re="${HW_C}([^[:space:];&|\"'()]*/)?agent-verify${HW_Q}[[:space:]]+${HW_Q}${hw_ne}${HW_E}"
  # hw_key: text every match of the script part holds, so the second read can skip a line without it ("" when the
  # base name holds a glob: always read; "-" when the mode has no script: only agent-verify).
  hw_key=-
  if [[ -n "$hw_p" ]]; then
    hw_key=${hw_p##*/}; [[ "$hw_key" != *[*?[]* ]] || hw_key=""
    hw_glob_ere "$hw_p" hw_pe
    hw_re+="|${HW_C}(((ba|z|da|k)?sh|source|\\.)([[:space:]]+-[^[:space:]]*)*[[:space:]]+)?${HW_Q}${hw_pe}${HW_E}"
    # The base name, after any path (quotes in it too) or none. A base name that is only a glob would match every
    # command, so it adds nothing: the full path above still refuses.
    hw_be=""
    hw_glob_ere "${hw_p##*/}" hw_be
    if [[ -n "${hw_p##*/}" && "${hw_p##*/}" == *[!*?]* ]]; then
      hw_re+="|${HW_C}(((ba|z|da|k)?sh|source|\\.)([[:space:]]+-[^[:space:]]*)*[[:space:]]+)?${HW_Q}([^[:space:];&|()]*/)?${hw_be}${HW_E}"
    fi
  fi
  [[ "" =~ $hw_re ]]; (( $? == 2 )) && { HW_UMODE_BAD+=("VERIFY_KIT_MODES mode $hw_n"); continue; }
  HW_UM_ENTRIES+=("${#HW_FORBIDDEN[@]}") HW_UM_KEYS+=("$hw_key")
  HW_FORBIDDEN+=("the user's own verify mode $hw_n (give the user the command)|$hw_re")
done <<<"$HW_UMODES"
unset HW_UMODES hw_it hw_n hw_r hw_p hw_f hw_ne hw_pe hw_be hw_i hw_ch hw_re hw_key
# Running one of the user's action scripts (ACTIONS_DIR): bash/sh/source/. on it, or its bare path. Reading one is fine.
ka_val HW_ACTIONS_DIR ACTIONS_DIR
if [[ -n "$HW_ACTIONS_DIR" ]]; then
  hw_glob_ere "${HW_ACTIONS_DIR%/}" HW_ACTIONS_ERE
  # Its own command position: only a shell's -c counts, so `ls -lc <dir>/` and `wc -c <file>` are reads.
  hw_c_act=${HW_C//'(^|[[:space:]])-[a-z]*c[[:space:]]+'/'(bash|sh)[[:space:]]+-[a-z]*c[[:space:]]+'}
  # The cd form's own prefix: not a ( (that group is read apart), where a ) ends the form.
  hw_c_cd=${hw_c_act//'[;&|(`{]'/'[;&|`{]'}
  # hw_kw: wrappers with their options (env -i, timeout -s KILL 5, exec -a x, nohup --), as the shell guard reads them.
  hw_ko='(-[aksuU][[:space:]]+[^[:space:];&|-][^[:space:];&|]*[[:space:]]+|-[^[:space:];&|]*[[:space:]]+)'
  hw_kw="((env|exec|nohup|sudo|command|time|timeout)[[:space:]]+(${hw_ko}|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+|[0-9][0-9a-z.]*[[:space:]]+)*)*"
  # hw_mkseg <chars a segment's text excludes> <var>: the text between two separators that doesn't start a cd or pushd
  # that can leave the directory (a target starting with /, ~, - or .., or a bare cd). `cd sub`, `cd .` and `cd ./x`
  # stay inside, so the cd form runs on past them.
  hw_mkseg() {
    local x=$1 t="[^$1]*" rel
    rel="[[:blank:]]+[\"']?([^-/~.'\"${x}[:space:]]${t}|\\.(([^.${x}]|\\.[^/${x}[:space:]'\"])${t})?)"
    printf -v "$2" '%s' "[[:space:]]*([^cp${x}[:space:]]${t}|c|c[^d${x}]${t}|cd[^[:space:]${x}]${t}|cd${rel}|p|pu|pus|push|p[^u${x}]${t}|pu[^s${x}]${t}|pus[^h${x}]${t}|push[^d${x}]${t}|pushd[^[:space:]${x}]${t}|pushd${rel})?"
  }
  # In a ( group the cd's own ) ends the form, so its segments hold none; elsewhere a ) is only text.
  hw_mkseg ';&|)' hw_segp
  hw_mkseg ';&|' hw_seg
  # hw_kx: a script run by name (bash/sh/source/. <file>, quoted or not, or ./<file>), the file not absolute, ~, $ or an option.
  hw_kx='((bash|sh|source|\.)[[:space:]]+(((--[^[:space:];&|]*|-|-[^[:space:];&|c-][^[:space:];&|c]*)[[:space:]]+)*[^[:space:];&|"'"'"'/$~-][^[:space:];&|]*|(-[^[:space:];&|c]*[[:space:]]+)*["'"'"'][^[:space:];&|"'"'"'/$~-][^[:space:];&|"'"'"']*)|["'"'"']?\./[^[:space:];&|]+|(bash|sh)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*c[^[:space:];&|]*([[:space:]]+-[^[:space:];&|]*)*[[:space:]]+([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_-]+([^A-Za-z0-9_[:space:];&|)-]|[[:blank:]]+[^[:space:];&|)])|["'"'"']([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_.+-]+([\\=$<>`{(]|["'"'"'][^[:space:];&|)]))|["'"'"']?(bash|sh|source|exec|env|eval|command|builtin|nohup|time|timeout|sudo|xargs|[A-Za-z0-9_-]*sh[0-9]*|busybox|toybox|batch|parallel)([[:space:];&|<>)"'"'"']|$))|(export[[:space:]]+)?(BASH_ENV|ENV)=[^[:space:];&|]|(bash|sh)[[:space:]]+([+-][^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*[il])'
  HW_ACT_I=${#HW_FORBIDDEN[@]}  # hw_forbidden also tries this entry on the whole command (newlines folded to ;)
  # hw_seg and hw_segp are assigned by name in hw_mkseg (printf -v), which shellcheck 0.11 can't follow (campaign D-6 A).
  # shellcheck disable=SC2154
  HW_FORBIDDEN+=("running a user action script|${hw_c_act}${hw_kw}((bash|sh|source|\\.)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*)?${HW_Q}[^[:space:];&|\"']*${HW_ACTIONS_ERE}/|${hw_c_cd}cd[[:space:]]+${HW_Q}([^[:space:];&|\"']*/)?${HW_ACTIONS_ERE}(/[^[:space:];&|\"']*)?${HW_Q}[[:space:]]*[;&|](${hw_seg}[;&|])*[[:space:]]*([({][[:space:]]*)?${hw_kw}${hw_kx}|\\([[:space:]]*cd[[:space:]]+${HW_Q}([^[:space:];&|\"']*/)?${HW_ACTIONS_ERE}(/[^[:space:];&|\"']*)?${HW_Q}[[:space:]]*[;&|](${hw_segp}[;&|])*[[:space:]]*([({][[:space:]]*)?${hw_kw}${hw_kx}")
  unset HW_ACTIONS_ERE hw_c_act hw_c_cd hw_ko hw_kw hw_seg hw_segp hw_kx
  unset -f hw_mkseg
fi
unset HW_ACTIONS_DIR
HW_CORE_N=${#HW_FORBIDDEN[@]}
# The two core entries a shape-S line reads word by word instead (R1): found by label among the core entries only.
HW_SKIP_I=-1 HW_AMEND_I=-1
for (( hw_i = 0; hw_i < HW_CORE_N; hw_i++ )); do
  case "${HW_FORBIDDEN[hw_i]%%|*}" in
    "skipping git hooks") HW_SKIP_I=$hw_i ;;
    "amending a commit") HW_AMEND_I=$hw_i ;;
  esac
done
unset hw_i
# The kit's own: "label|cmd:<words>" (in command position; a space matches any run of spaces) or "label|re:<ERE>".
# An entry whose ERE doesn't compile would match nothing, so it fails closed instead: every command is refused.
HW_FORBIDDEN_BAD=("${HW_UMODE_BAD[@]+"${HW_UMODE_BAD[@]}"}")
unset HW_UMODE_BAD
ka_val HW_KIT_FORBIDDEN OVERLAY_FORBIDDEN
while IFS= read -r e; do
  [[ -n "$e" ]] || continue
  [[ "$e" == *"|"* ]] || { [[ -z "$e" ]] || HW_FORBIDDEN_BAD+=("$e"); continue; }
  l=${e%%|*}; p=${e#*|}
  case "$p" in
    cmd:*) p=${p#cmd:}; read -ra w <<<"$p"; printf -v p '%s ' "${w[@]}"; p=${p% }; p="${HW_C}(${p// /[[:space:]]+})${HW_E}" ;;
    *) p=${p#re:} ;;
  esac
  [[ "" =~ $p ]]; (( $? == 2 )) && { HW_FORBIDDEN_BAD+=("$l"); continue; }
  HW_FORBIDDEN+=("$l|$p")
done <<<"$HW_KIT_FORBIDDEN"
unset e l p w HW_KIT_FORBIDDEN

hw_forbidden_list() {  # for kit-info forbidden: core|kit, the label, then the ERE
  local i r
  for i in "${!HW_FORBIDDEN[@]}"; do
    r=${HW_FORBIDDEN[$i]}; printf '%s\t%s\t%s\n' "$( (( i < HW_CORE_N )) && echo core || echo kit)" "${r%%|*}" "${r#*|}"
  done
  for r in "${HW_FORBIDDEN_BAD[@]+"${HW_FORBIDDEN_BAD[@]}"}"; do printf 'BROKEN\t%s\t(not a valid ERE, so every command is refused)\n' "$r"; done
}
hw_protected_path() {  # hw_protected_path <path relative to a root>: does an edit there change the run's controls?
  local g
  while IFS= read -r g; do
    # shellcheck disable=SC2053  # unquoted on purpose: glob match
    [[ -n "$g" && "$1" == $g ]] && return 0
  done < <(hw_protected_globs)
  return 1
}

# ---- Shape S (K-3, D-2 A) ------------------------------------------------------------------------------------------
# 0.6.2 narrows two readings, and only for one exact shape recognized on the raw line: a line hw_simple_command
# accepts (or `cd <plain path> &&` or `;` and such a line, as hw_split_cd reads it), whose words are an unquoted `git`,
# nothing or an unquoted `-C` and one path, then an unquoted `commit` and its words. Nothing in it runs quoted text:
# the shell expands nothing (no $, backtick, backslash, glob, redirect or separator outside quotes, and no $, backtick
# or backslash inside double quotes), and git runs no alias, -c or --exec-path. Every other line is read as 0.6.1 read
# it, plus additions. Nothing here blanks, chooses or folds a copy of a line to allow it.
# These patterns are matched byte by byte (LC_ALL=C). In UTF-8 that reads every ASCII byte as 0.6.1's character loop
# did, since no multibyte character holds one.
hw_t=$'\t'
HW_SIMPLE_RE=$'^([^]\'"\n;&|<>`$(){}\\*?[~#!]|\'[^\']*\'|"[^"$`\\]*")+$'   # hw_simple_command's accept set
HW_OC=$'[^]\'"\n;&|<>`$(){}\\*?[~#! \t]'  # a character of an unquoted word, in a line HW_SIMPLE_RE accepts
HW_WORD="(${HW_OC}|'[^']*'|\"[^\"]*\")+"  # one word: its unquoted runs and quoted parts
HW_S_RE="^[ ${hw_t}]*git[ ${hw_t}]+(-C[ ${hw_t}]+(${HW_WORD})[ ${hw_t}]+)?commit([ ${hw_t}]+${HW_WORD})*[ ${hw_t}]*\$"
hw_pre="^[ ${hw_t}]*git[ ${hw_t}]+(-C[ ${hw_t}]+${HW_WORD}[ ${hw_t}]+)?commit([ ${hw_t}]+${HW_WORD})*[ ${hw_t}]+"
hw_end="([ ${hw_t}]+${HW_WORD})*[ ${hw_t}]*\$"  # the rest of the line is whole words, so the word before it ended
hw_l='[A-Za-z]' hw_q="['\"]*"
# R1's hook-skip bundle (design §1(b), ^-[A-Za-z]*n): a word whose text, quotes removed, starts with -, letters, then n.
# Written over the quoting itself (empty quotes, a quoted or unquoted -, quoted or unquoted letters, then an n), so
# it reads exactly what the shell passes git.
hw_to="(${hw_l}|'${hw_l}*'|\"${hw_l}*\")"
HW_S_SKIP_RE="${hw_pre}(''|\"\")*((-|'-${hw_l}*'|\"-${hw_l}*\")${hw_to}*(n|'${hw_l}*n|\"${hw_l}*n)|'-${hw_l}*n|\"-${hw_l}*n)"
# R1's whole words: a prefix of --no-verify from --no-v, or of --amend from --a, its quote marks read as transparent.
# A word whose quote marks open a quote that runs past it can't be followed by whole words, so hw_end rules it out.
HW_S_NV_RE="${hw_pre}${hw_q}-${hw_q}-${hw_q}n${hw_q}o${hw_q}-${hw_q}v(${hw_q}e(${hw_q}r(${hw_q}i(${hw_q}f(${hw_q}y)?)?)?)?)?${hw_q}${hw_end}"
HW_S_AMEND_RE="${hw_pre}${hw_q}-${hw_q}-${hw_q}a(${hw_q}m(${hw_q}e(${hw_q}n(${hw_q}d)?)?)?)?${hw_q}${hw_end}"
# hw_split_cd's form: `cd <plain or quoted path>` then && or ; then the rest.
HW_CD_RE='^[[:space:]]*cd[[:space:]]+("[^"$`\\]+"|'"'"'[^'"'"']+'"'"'|[A-Za-z0-9_./@%+=:,-]+)[[:space:]]*(&&|;)[[:space:]]*(.+)$'
# R4: a branch-changing git subcommand anywhere on a line (not only in command position), and the directories a line
# names literally: each cd or pushd target, each -C, --git-dir and --work-tree value, a plain or quoted word.
# A word is its quoted and unquoted pieces, glued (-C "$p"/b, --attr-source x"y"): review round 2. An option word may be
# written with quote marks or backslashes (hw_go: "--no-pager", \--attr-source), which the shell drops.
hw_dw="(\"[^\"]*\"|'[^']*'|[^[:space:];&|<>()\"'\`])+"
hw_oq="[\"'\\\\]*"
hw_go="${hw_oq}-${hw_oq}-?${hw_oq}[A-Za-z][A-Za-z\"'\\\\-]*(=${hw_dw})?"
# Such an option word can't be told from one that takes a value ("-C" b, \--attr-source x), so HW_R4_GIT reads it both
# ways: a line is read as changing a branch when either reading finds the subcommand. hw__git_runs refuses it.
hw_goq="([\"'\\\\]+-[^[:space:]]*|-[^[:space:]\"'\\\\]*[\"'\\\\][^[:space:]]*)[[:space:]]+${hw_dw}"
HW_R4_GIT="(^|[^A-Za-z0-9_.-])git[\"']?([[:space:]]+(-[cC][[:space:]]+${hw_dw}|${hw_go}|${hw_goq}|--(${HW_GO_VAL}|exec-path)[[:space:]]+${hw_dw}))*[[:space:]]+[\"']?(merge|rebase|commit|cherry-pick|revert|am|reset)${HW_E}"
HW_R4_DIRS="(^|[^A-Za-z0-9_.-])((cd|pushd)([[:space:]]+-[A-Za-z-]*)*[[:space:]]+|-C[[:space:]]+|--(git-dir|work-tree)(=|[[:space:]]+))${hw_dw}"
HW_R4_ONE="^[^A-Za-z0-9_.-]?((cd|pushd)([[:space:]]+-[A-Za-z-]*)*[[:space:]]+|-C[[:space:]]+|--(git-dir|work-tree)(=|[[:space:]]+))(${hw_dw})\$"  # the word: group 6
HW_R4_MAX=32
# hw__git_runs' patterns (the review round's finding 3): a git and its run of options, and one option of that run.
HW_R4_RUN="(^|[^A-Za-z0-9_.-])git[\"']?([[:space:]]+(-[cC][[:space:]]+${hw_dw}|--(${HW_GO_VAL}|exec-path)(=|[[:space:]]+)${hw_dw}|${hw_go}))+"
HW_R4_OC="^[[:space:]]+-C[[:space:]]+(${hw_dw})"
HW_R4_OD="^[[:space:]]+--(git-dir|work-tree)(=|[[:space:]]+)(${hw_dw})"
# Review round 2: an option's value never ends the scan. HW_R4_OX is a known option with its value, HW_R4_ON a known
# option without one; any other option may take the next word as its value, which would hide a later -C: refused.
# Review round 3: an = value is read as quoted pieces too (--attr-source='x y').
HW_R4_OX="^[[:space:]]+(-c[[:space:]]+${hw_dw}|--(namespace|attr-source|shallow-file|config-env|exec-path)[[:space:]]+${hw_dw}|--(namespace|attr-source|config-env|exec-path|list-cmds)=${hw_dw})"
HW_R4_ON="^[[:space:]]+(-[pPvh]|--(${HW_GO_NONE}))([[:space:]]|\$)"
HW_R4_OU="^[[:space:]]+(${hw_oq}-[^[:space:]]*)"
# Review round 3 (hw__r4_stops): a line that may change a branch, read with its newlines folded: a git word, spelled
# with quote marks or backslashes too, and a branch-changing word anywhere after it. A superset of HW_R4_GIT.
# Review round 4: the git word's quote marks may open ANSI-C or locale quoting too (g$'i't, g$"i"t), which the shell
# also reads as git (hw_oqs). hw__literal_dirs also reads the line with its quoting taken out (me''rge).
hw_oqs="(\\\$?[\"'\\\\])*"
HW_R4_LOOSE="(^|[^A-Za-z0-9_.-])${hw_oqs}g${hw_oqs}i${hw_oqs}t${hw_oqs}([[:space:]]|[[:space:]].*[^A-Za-z0-9_.-])(merge|rebase|commit|cherry-pick|revert|am|reset)([^A-Za-z0-9_.-]|\$)"
HW_R4_GWORD="(^|[^A-Za-z0-9_.-])(${hw_oqs}g${hw_oqs}i${hw_oqs}t${hw_oqs})([[:space:]].*|\$)"  # a git word, then the rest
HW_GITQ="g${hw_oqs}i${hw_oqs}t"
# Review round 4: the word after git's options (its subcommand), as the shell reads it, and the branch-changing ones.
HW_R4_SW="^[[:space:]]+(${hw_dw})"
HW_R4_BR="^(merge|rebase|commit|cherry-pick|revert|am|reset)\$"
# Review round 4 (finding 6): the options git knows, as one exact word. An unknown-option word that is one of these
# followed by a quote mark that closes an earlier quote ends the git's text (git --version' in a message).
HW_R4_KNOWN="^(-[cCpPvh]|--(${HW_GO_NONE}|${HW_GO_VAL}|exec-path))\$"
# Review round 4 (finding 1): ANSI-C quoting with an escape that can spell a letter ($'\x69', $'\151', $'\u0069'): the
# guard can't read the word it spells, so a line holding one is refused. $'\n', $'\t' and $'\0' spell no letter.
HW_ANSI_ESC="\\\$'([^'\\\\]|\\\\.)*\\\\[1-7xuU]"
# Where an option scan may stop: a word starting with a letter (quoted too), the subcommand, after which every word is
# its own; the command's end (& but not &>); or anything else the shell can't turn into an option (git (R6), git 2.53).
# HW_R4_RISKY is what it can: an expansion, a backslash, a quote not followed by a letter, a redirection, a glob, a brace.
HW_R4_SUBW="^[[:space:]]+[\"']?[A-Za-z]"
HW_R4_END="^[[:space:]]*(;|\\||\\)|&([^>]|\$)|\$)"
HW_R4_RISKY="^[[:space:]]+([0-9]*[<>]|&>|[\$\`\\\\{*?[]|[\"'][^A-Za-z])"
# The time bound (R10). Some entries take time that grows with the square of a line's length, so a big command (past
# HW_BIG characters or HW_BIG_LINES lines) is read in a child bash under `timeout`, in the time the hook has left
# (HW_DEADLINE, epoch seconds, set by each hook; else 8 s). One that can't be read in that time is refused, never
# allowed. hw_forbidden also refuses at once what it couldn't read in time even unloaded: past HW_COST_MAX characters
# of regex work (each distinct line's length plus HW_COST_LINE, times the number of entries).
HW_BIG=16384 HW_BIG_LINES=200 HW_COST_MAX=20000000 HW_COST_LINE=320
# A dense command is read under the bound too (R5's kg): from each command start, kg's VAR=value, -option and ${...}
# may scan on to the end of the line, so the time grows with the starts times the length. Past HW_DENSE it goes to the
# child, which answers in time or refuses.
HW_DENSE=4000000 HW_STARTS='[!;&|(`{$!]'
hw_src=${BASH_SOURCE[0]}
[[ "$hw_src" == /* ]] || hw_src="$PWD/$hw_src"
HW_POLICY_FILE=$hw_src HW_LIB=${hw_src%/*}/..
HW_DEADLINE="" HW_BOUNDED=""  # never from the environment: a hook sets the first, the bounded child the second
unset hw_t hw_pre hw_end hw_l hw_q hw_to hw_dw hw_oq hw_oqs hw_go hw_goq hw_src

hw__big() {  # hw__big <command>: is it read under the time bound?
  local nl st x y
  [[ -z "$HW_BOUNDED" ]] || return 1
  (( ${#1} <= HW_BIG )) || return 0
  nl=${1//[!$'\n']/}
  (( ${#nl} < HW_BIG_LINES )) || return 0
  # shellcheck disable=SC2295  # unquoted on purpose: HW_STARTS is a bracket pattern
  st=${1//$HW_STARTS/}
  # Review round 6: a find predicate (-ok, -okdir, -exec, -execdir) starts a command for HW_CF too, so each counts.
  x=${1//-ok/} y=${1//-exec/}
  (( (${#st} + (${#1} - ${#x}) / 3 + (${#1} - ${#y}) / 5) * ${#1} > HW_DENSE ))
}
hw__bounded() {  # hw__bounded <function> <command> [<args>...]: runs it in a child bash in the time left; refuses past it
  local fn=$1 cmd=$2 left out rc
  shift 2
  left=$(( ${HW_DEADLINE:-$((EPOCHSECONDS + 8))} - EPOCHSECONDS ))
  if (( left < 1 )); then printf "the guard ran out of time to read this command: run each step on its own\n"; return 0; fi
  # The command goes on stdin: an argument or a variable that long can't be passed to a new process.
  # shellcheck disable=SC2016  # the child's script
  out=$(printf '%s' "$cmd" | timeout -k 1 "$left" bash -c '
    . "$1/adapter.sh" && . "$1/common.sh" && . "$2" || exit 3
    HW_BOUNDED=1
    c=$(cat; printf x) || exit 3
    f=$3; shift 3
    set -u
    hw__decide "$f" "${c%x}" "$@"' _ "$HW_LIB" "$HW_POLICY_FILE" "$fn" "$@" 2>/dev/null); rc=$?
  case "$rc" in
    0) printf '%s\n' "$out"; return 0 ;;
    1) return 1 ;;
    124|137) printf "the guard couldn't read this command in the %s s it had left: run each step on its own\n" "$left"; return 0 ;;
    *) printf "the guard couldn't read this command (exit %s), so it is refused\n" "$rc"; return 0 ;;
  esac
}

hw__decide() {  # hw__decide <function> <args>...: the function's answer, 0 (printing why) to refuse or 1 to allow
  # Review round 4: a check that crashes (a set -u error ends its shell) or answers anything else used to read as 1,
  # allowed. It runs in a subshell that prints its exit code last: a missing code is a crash, and both are refused.
  local out rc
  out=$("$@"; printf '\037%s' "$?")
  if [[ "$out" != *$'\037'* ]]; then printf "the guard failed while reading this command, so it is refused\n"; return 0; fi
  rc=${out##*$'\037'} out=${out%$'\037'*}
  case "$rc" in
    0) printf '%s\n' "${out%$'\n'}"; return 0 ;;
    1) return 1 ;;
    *) printf "the guard couldn't read this command (exit %s), so it is refused\n" "$rc"; return 0 ;;
  esac
}
hw_forbidden() {  # hw_forbidden <command>: prints why and returns 0 when a run must never do it
  if hw__big "$1"; then hw__bounded hw__forbidden "$1"; return; fi
  hw__decide hw__forbidden "$1"
}
hw__forbidden() {
  local r ere line i s=0 first=1 cost=0 n=0 g=0 st
  local -a lines=()
  local -A seen=()
  if (( ${#HW_FORBIDDEN_BAD[@]} )); then printf "the kit's forbidden list has an entry that isn't a valid pattern (%s), so nothing is allowed until the adapter is fixed\n" "${HW_FORBIDDEN_BAD[*]}"; return 0; fi
  # A shape-S line: the hook-skip and amend entries read its words (R1); every other entry reads the raw line.
  if hw_shape_commit "$1"; then s=1; hw_shape_options; fi
  # In-process, line by line (^ means the start of a line, as in grep): this runs on every Bash call. A line seen
  # before gets the same answer, so it is read once. Past HW_COST_MAX the answer can't come in time: refused (R10).
  mapfile -t lines <<<"$1"
  # Review round 3: the shell joins a backslash-newline (gi\<newline>t pu\<newline>sh), so every entry also reads the
  # lines with them joined. Only adds readings.
  [[ "$1" != *$'\\\n'* ]] || mapfile -t -O "${#lines[@]}" lines <<<"${1//$'\\\n'/}"
  for line in "${lines[@]}"; do
    [[ -z "${seen["x$line"]+x}" ]] || continue
    seen["x$line"]=1; n=$((n + 1)); cost=$((cost + ${#line} + HW_COST_LINE))
  done
  if (( cost * ${#HW_FORBIDDEN[@]} > HW_COST_MAX )); then
    printf 'a command too long to check in time (%s different lines, %s characters): run each step on its own\n' "$n" "${#1}"; return 0
  fi
  seen=()
  for line in "${lines[@]}"; do
    [[ -z "${seen["x$line"]+x}" ]] || continue
    seen["x$line"]=1
    for i in "${!HW_FORBIDDEN[@]}"; do
      r=${HW_FORBIDDEN[i]}; ere=${r#*|}
      if (( s )); then
        if (( i == HW_AMEND_I )); then
          if (( first && HW_S_AMEND )); then printf '%s\n' "${r%%|*}"; return 0; fi
          continue
        fi
        if (( i == HW_SKIP_I )); then
          if (( first && HW_S_SKIP )); then printf '%s\n' "${r%%|*}"; return 0; fi
          ere=$HW_SKIP_RAW
        fi
      fi
      if [[ "$line" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
    done
    first=0
    # R8's entries again with quote marks and backslashes taken out, which only adds refusals (bash ./mode-x".sh").
    if [[ "$line" == *[\'\"\\]* ]] && (( ${#HW_UM_ENTRIES[@]} )); then
      st=${line//[\'\"\\]/}
      for i in "${!HW_UM_ENTRIES[@]}"; do
        r=${HW_UM_KEYS[i]}
        [[ "$st" == *agent-verify* || -z "$r" || ( "$r" != - && "$st" == *"$r"* ) ]] || continue
        r=${HW_FORBIDDEN[HW_UM_ENTRIES[i]]}; ere=${r#*|}
        if [[ "$st" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
      done
    fi
    # git in command position: hw__aliases reads git's aliases below. A shape-S line runs commit, which no alias hides.
    # Also with quote marks and backslashes taken out, where quoting hides the command position (env "X"_Y=1 git p).
    if (( ! s && ! g )) && [[ "$line" == *g* ]]; then
      if [[ "$line" =~ $HW_GITANY ]]; then g=1
      elif [[ "$line" == *[\'\"\\]* ]]; then st=${line//[\'\"\\]/}; [[ "$st" != *git* || ! "$st" =~ $HW_GITANY ]] || g=1; fi
    fi
  done
  # Only the action-script and scheduler entries also read the whole command: `cd <dir>` on one line and the script on
  # a later one; `at now <<EOF` on one line and the user's command in the heredoc.
  if [[ "$1" == *$'\n'* ]]; then
    for st in "$1" "${1//$'\\\n'/}"; do  # as written, and with backslash-newlines joined (review round 3)
      line=${st//$'\n'/;}
      for i in ${HW_ACT_I:-} "$HW_SCHED_I"; do
        r=${HW_FORBIDDEN[i]}; ere=${r#*|}
        if [[ "$line" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
      done
    done
  fi
  # git's config keys ignore case and the shell drops quote marks, so core.hooksPath is read once more that way too:
  # `-c CORE.HOOKSPATH=...` or `-c core.hooks""Path=...` (review round), and core.hooks\<newline>Path (review round 3).
  # Only adds refusals.
  st=${1//$'\\\n'/}; st=${st//[\'\"\\]/}; st=${st,,}
  if [[ "$st" == *core.hookspath* && HW_SKIP_I -ge 0 ]]; then printf '%s\n' "${HW_FORBIDDEN[HW_SKIP_I]%%|*}"; return 0; fi
  if (( g )); then
    hw__gitwords "$1" && return 0
    hw__aliases "$1"; return
  fi
  return 1
}

# ---- git's aliases (R6, G-1) ---------------------------------------------------------------------------------------
# A line with git in command position may name an alias. The user's own come from git config, read once per call (from
# the hook's directory, GIT_CONFIG_GLOBAL and the rest as git reads them); inline ones (-c alias.<x>=<v>) from the line.
# Each alias the line names in command position is read again with its expansion in its place (a ! alias: its shell
# command, newlines folded to ;), up to 4 deep, against every entry. That only adds refusals; git config failing refuses.
HW_GITPOS="${HW_C}${HW_GIT}"
HW_IA_RE="-c[[:space:]]*([\"']?)[aA][lL][iI][aA][sS]\\.([^=[:space:]\"';&|]+)="
HW_IA_VAL="^(\"[^\"]*\"|'[^']*'|[^[:space:];&|\"'])*"
HW_ALIAS_DEPTH=4 HW_ALIAS_MAX=64

# ---- git words the guard can't resolve (R6, G-1: the review round's finding 2) ---------------------------------------
# An alias can come from anywhere git reads config: the line's -c, git's environment (GIT_CONFIG_COUNT, _KEY_<n>,
# _VALUE_<n>, GIT_CONFIG_PARAMETERS, GIT_CONFIG_GLOBAL, _SYSTEM), --config-env, a -c include.path, and the config of
# whatever repo -C, --git-dir, a cd, GIT_DIR or HOME points git at. hw__aliases reads only the guard's own config and
# the line's -c. So, on a line with git in command position that isn't shape S:
# - setting git config through the environment or --config-env, or including a file with -c include..., is refused;
# - a subcommand is resolved against the aliases only on a plain line: the whole command is `git`, then only -p, -P,
#   --paginate, --no-pager or -c <word>, then an unquoted word. git reads there the config the guard reads, plus the
#   line's -c, which hw__plain reads word by word (`-c 'alias.p'=push` too);
# - on every other line, each word after git in command position must be one of git's built-in commands, which no
#   alias can hide (git --list-cmds=builtins). Anything else is refused: an alias, an external command (git lfs, git
#   submodule), a quoted, escaped or expanded word (git 'push', git pu\sh, git $x), and git behind xargs or parallel,
#   which supply the subcommand. Trailing quote marks are dropped first: in `bash -c 'git status'` the ' closes the -c.
#   The word is the one after git's global options as git reads them (HW_GOPT_K, with each value: review round 2's
#   --attr-source and --shallow-file); a global option the guard doesn't know is refused, since its value may be next.
HW_GITSUB="${HW_C}${HW_GW}([[:space:]]+${HW_GOPT_K})*([[:space:]]+([^[:space:];&|<>()\`]*))?"
HW_GITANY="${HW_C}${HW_GW}${HW_E}"  # git in command position, with or without a word after it (xargs git)
HW_GITSUB_MAX=64
# Review round 3 (finding 1), a blunt rule that fails closed. HW_GOPT_K reads a value as one run of non-space characters
# and quoted strings; the shell reads more into a word: `--attr-source $(echo status) p` is one value, then p. So on a
# line that isn't plain, the text between git and its subcommand (HW_GITHEAD's group 2) is refused when it holds a $,
# a backtick or a backslash (anywhere, quoted too: `"$(echo " status ")"` is one word), a quote that runs past it
# (HW_GV_BAL), or an unquoted glob or brace (HW_GV_GLOB). A subcommand position holding a redirection or a
# substitution (`git >/dev/null p`) is refused too, and so is a line where only the copy without quote marks puts git
# in command position and the line holds a backslash or a quoted space (HW_QSP), which that copy splits differently.
HW_GITHEAD="${HW_GW}(([[:space:]]+${HW_GOPT_K})*)[[:space:]]*\$"
HW_GV_BAL=$'^([^\'"]|\'[^\']*\'|"[^"]*")*$'
HW_GV_GLOB=$'^([^\'"]|\'[^\']*\'|"[^"]*")*[][{}*?]'
HW_QSP=$'\'[^\']*[[:space:]][^\']*\'|"[^"]*[[:space:]][^"]*"'
HW_INC_RE="(^|[[:space:]])-c[[:space:]]*include"
HW_PLAIN_GIT=$'^[ \t]*git[ \t]'
HW_PLAIN_OPT=$'^([ \t]+(-p|-P|--paginate|--no-pager))([ \t]|$)'
HW_PLAIN_C=$'^[ \t]+-c[ \t]+'"(${HW_WORD})"
HW_PLAIN_W=$'^[ \t]+[A-Za-z0-9][A-Za-z0-9_.-]*([ \t]|$)'
HW_PA_N=() HW_PA_V=()  # the plain line's -c aliases, read exactly, for hw__aliases
HW_BUILTIN_READ=0
declare -gA HW_BUILTIN=()
hw__builtins() {  # git's built-in commands into HW_BUILTIN, once; 1 when git can't list them
  local out w
  (( HW_BUILTIN_READ )) && return 0
  out=$(git --list-cmds=builtins 2>/dev/null) && [[ -n "$out" ]] || return 1
  while IFS= read -r w; do [[ -z "$w" ]] || HW_BUILTIN["x$w"]=1; done <<<"$out"
  HW_BUILTIN_READ=1
}
hw__unq() {  # hw__unq <word of a line hw_simple_command accepts> <var>: its text as the shell passes it; 1 past 64 parts
  local w=$1 o="" n=0
  while [[ -n "$w" ]]; do
    (( ++n <= 64 )) || return 1
    if [[ "$w" =~ ^\'([^\']*)\' || "$w" =~ ^\"([^\"]*)\" || "$w" =~ ^([^\'\"]+) ]]; then
      o+=${BASH_REMATCH[1]}; w=${w:${#BASH_REMATCH[0]}}
    else return 1; fi
  done
  printf -v "$2" '%s' "$o"
}
hw__plain() {  # hw__plain <command>: is it a plain git line? Sets HW_PA_N and HW_PA_V from its -c alias.<x>=<v> words
  local LC_ALL=C s=$1 w v k
  HW_PA_N=() HW_PA_V=()
  hw_simple_command "$s" && [[ "$s" =~ $HW_PLAIN_GIT ]] || return 1
  s=${s:${#BASH_REMATCH[0]}-1}
  while :; do
    if [[ "$s" =~ $HW_PLAIN_OPT ]]; then s=${s:${#BASH_REMATCH[1]}}
    elif [[ "$s" =~ $HW_PLAIN_C ]]; then
      w=${BASH_REMATCH[1]}; s=${s:${#BASH_REMATCH[0]}}
      # Review round 4 (finding 2): a value holding a newline isn't plain. The entries read a line at a time, so they
      # would see `git -c 'x.y=a` and then `b' push`; hw__gitwords refuses the quote that runs past the line.
      [[ "$w" != *$'\n'* ]] || return 1
      (( ${#HW_PA_N[@]} < HW_ALIAS_MAX )) && hw__unq "$w" v || return 1
      k=${v%%=*}; k=${k,,}
      [[ "$k" != include* ]] || return 1
      if [[ "$k" == alias.* && "$v" == *=* ]]; then HW_PA_N+=("${k#alias.}"); HW_PA_V+=("${v#*=}"); fi
    elif [[ "$s" =~ $HW_PLAIN_W ]]; then return 0
    else return 1; fi
  done
}
hw__gitwords() {  # hw__gitwords <command>: prints why and returns 0 when git may read config or a subcommand unseen
  local c=$1 st line s m tok hd v n=0
  local -a lines=()
  HW_PA_N=() HW_PA_V=()
  st=${c//[\'\"\\]/}
  if [[ "$st" == *GIT_CONFIG_* || "$st" == *--config-env* ]]; then
    printf "setting git config for one command (GIT_CONFIG_*, --config-env): it can define an alias or a hook path the guard can't read\n"; return 0
  fi
  st=${st,,}
  if [[ "$st" == *include* && "$st" =~ $HW_INC_RE ]]; then
    printf "including a config file into git with -c include...: it can define an alias or a hook path the guard can't read\n"; return 0
  fi
  hw__plain "$c" && return 1
  mapfile -t lines <<<"$c"
  # Review round 3: the shell joins a backslash-newline, so the lines are read with them joined too (g\<newline>it p).
  [[ "$c" != *$'\\\n'* ]] || mapfile -t -O "${#lines[@]}" lines <<<"${c//$'\\\n'/}"
  for line in "${lines[@]}"; do
    s=$line
    # A line where only its copy without quote marks puts git in command position is read that way (env "X"_Y=1 git p).
    if [[ "$s" == *[\'\"\\]* && ! "$s" =~ $HW_GITANY ]]; then
      st=${s//[\'\"\\]/}
      if [[ "$st" =~ $HW_GITANY ]]; then
        if [[ "$s" == *\\* || "$s" =~ $HW_QSP ]]; then
          printf "quoting before git that the guard can't follow (a backslash or a quoted space, where only the line without quote marks has git in command position): write the line plainly\n"; return 0
        fi
        s=$st
      fi
    fi
    while [[ "$s" == *[gG]* && "$s" =~ $HW_GITSUB ]]; do
      if (( ++n > HW_GITSUB_MAX )); then printf 'more than %s git commands in one command: run each step on its own\n' "$HW_GITSUB_MAX"; return 0; fi
      m=${BASH_REMATCH[0]} tok=${BASH_REMATCH[-1]}
      s=${s#*"$m"}
      hd=${m:0:${#m}-${#tok}}
      if [[ ! "$hd" =~ $HW_GITHEAD ]]; then printf "the guard couldn't read git's global options here, so this command is refused\n"; return 0; fi
      v=${BASH_REMATCH[2]}
      if [[ "$v" == *[\$\`\\]* || ! "$v" =~ $HW_GV_BAL || "$v" =~ $HW_GV_GLOB ]]; then
        v=${v#"${v%%[![:space:]]*}"}
        printf "a git global option's value that the shell may read as other words than the guard does (%s): write each value as a plain or quoted word, without \$, a backtick, a backslash, a glob or braces\n" "${v:0:80}"; return 0
      fi
      while [[ "$tok" == *[\'\"] ]]; do tok=${tok%[\'\"]}; done
      if [[ -z "$tok" ]]; then
        case "$c" in
          *xargs*|*parallel*) printf "git behind xargs or parallel, which supply its subcommand: the guard can't read it\n"; return 0 ;;
        esac
        if [[ "$s" == [\<\>\`]* ]]; then  # a ( there is a syntax error, so nothing runs
          printf "between git and its subcommand, a redirection or substitution (%s): the guard can't read which word git runs; put redirections at the end\n" "${s:0:20}"; return 0
        fi
        continue
      fi
      if [[ "$tok" == -* ]]; then
        printf "a git option the guard doesn't know (%s): it may take the next word as its value, so the word after it can't be read as the subcommand\n" "$tok"; return 0
      fi
      if [[ "$tok" == *[!A-Za-z0-9_.-]* ]]; then
        printf "a git subcommand the guard can't read (%s): write it as a plain word\n" "$tok"; return 0
      fi
      hw__builtins || { printf "the guard couldn't list git's built-in commands, so only a plain git command is allowed\n"; return 0; }
      [[ -z "${HW_BUILTIN["x$tok"]+x}" ]] || continue
      printf "git %s isn't one of git's built-in commands, and on any line but a plain git %s ... it may be an alias defined where the guard can't see it: run it as a plain git command on its own\n" "$tok" "$tok"
      return 0
    done
  done
  return 1
}
hw__ci() {  # hw__ci <name> <var>: the name as a literal in an ERE, its letters in either case (git's keys ignore case)
  local s=$1 o="" i c
  for (( i = 0; i < ${#s}; i++ )); do
    c=${s:i:1}
    case "$c" in
      [a-z]) o+="[$c${c^^}]" ;;
      .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\|\*|\?) o+="\\$c" ;;
      *) o+=$c ;;
    esac
  done
  printf -v "$2" '%s' "$o"
}
hw__aliases() {  # hw__aliases <command>: prints why and returns 0 when an alias it runs expands to what a run never does
  local cfg rc rec k v s q n=0 w t lt nm e all="" m tail a pre post ec r ere
  local -a names=() vals=() work=() depth=()
  # -z: a value may hold newlines. A NUL can't sit in a variable, so tr turns each record's two separators into \1 and \2.
  cfg=$(git config -z --get-regexp '^alias\.' 2>/dev/null | tr '\0\n' '\1\2'; exit "${PIPESTATUS[0]}"); rc=$?
  if (( rc != 0 && rc != 1 )); then
    printf "the guard couldn't read git's aliases (git config exit %s), so no git command is allowed\n" "$rc"; return 0
  fi
  while [[ -n "$cfg" ]]; do
    rec=${cfg%%$'\1'*}
    if [[ "$cfg" == *$'\1'* ]]; then cfg=${cfg#*$'\1'}; else cfg=""; fi
    k=${rec%%$'\2'*} v=""
    [[ "$rec" != *$'\2'* ]] || v=${rec#*$'\2'}
    k=${k#alias.}
    [[ -n "$k" ]] || continue
    names+=("${k,,}"); vals+=("${v//$'\2'/$'\n'}")
  done
  s=$1
  while [[ "$s" == *[aA][lL][iI][aA][sS].* && "$s" =~ $HW_IA_RE ]]; do
    if (( ++n > HW_ALIAS_MAX )); then printf 'more than %s inline git aliases: run each step on its own\n' "$HW_ALIAS_MAX"; return 0; fi
    q=${BASH_REMATCH[1]} k=${BASH_REMATCH[2],,}
    s=${s#*"${BASH_REMATCH[0]}"}
    case "$q" in
      "'") v=${s%%"'"*} ;;
      '"') v=${s%%'"'*} ;;
      *) [[ "$s" =~ $HW_IA_VAL ]]; v=${BASH_REMATCH[0]}; v=${v//[\"\']/} ;;
    esac
    names+=("$k"); vals+=("$v")
  done
  # A plain line's -c aliases, read word by word by hw__plain: -c 'alias.p'=push and -c al""ias.p=push too.
  for k in "${!HW_PA_N[@]}"; do names+=("${HW_PA_N[k]}"); vals+=("${HW_PA_V[k]}"); done
  (( ${#names[@]} )) || return 1
  mapfile -t work <<<"$1"
  n=${#work[@]}
  for (( w = 0; w < n; w++ )); do depth[w]=0; done
  for (( w = 0; w < ${#work[@]}; w++ )); do
    if (( ${#work[@]} - n > HW_ALIAS_MAX * HW_ALIAS_DEPTH )); then
      printf 'too many git aliases to read in one command: run each step on its own\n'; return 0
    fi
    t=${work[w]}
    if (( depth[w] > 0 )); then  # an expansion: every entry reads it
      for r in "${HW_FORBIDDEN[@]}"; do
        ere=${r#*|}
        if [[ "$t" =~ $ere ]]; then printf '%s (through a git alias)\n' "${r%%|*}"; return 0; fi
      done
    fi
    (( depth[w] < HW_ALIAS_DEPTH )) && [[ "$t" == *g* ]] || continue
    # The names this text holds, then (one pattern) is any of them in command position after git?
    lt=${t,,} all=""
    for k in "${!names[@]}"; do
      [[ "$lt" == *"${names[k]}"* ]] || continue
      hw__ci "${names[k]}" e; all+="${all:+|}$e"
    done
    [[ -n "$all" ]] || continue
    [[ "$t" =~ ${HW_GITPOS}(${all})${HW_E} ]]; rc=$?
    (( rc != 2 )) || { printf "the guard couldn't read the git aliases this command names, so it is refused\n"; return 0; }
    (( rc == 0 )) || continue
    for k in "${!names[@]}"; do
      nm=${names[k]}
      [[ "$lt" == *"$nm"* ]] || continue
      hw__ci "$nm" e
      [[ "$t" =~ ${HW_GITPOS}${e}${HW_E} ]]; rc=$?
      (( rc != 2 )) || { printf "the guard couldn't read the git alias %s, so this command is refused\n" "$nm"; return 0; }
      (( rc == 0 )) || continue
      # The match ends with the name and one character that ends the command, or with the name at the end of the text.
      m=${BASH_REMATCH[0]}; tail=${m: -${#nm}}
      if [[ "${tail,,}" == "$nm" ]]; then a=${m:0:${#m}-${#nm}} ec=""
      else a=${m:0:${#m}-${#nm}-1} ec=${m: -1}; fi
      pre=${t%%"$m"*} post=${t#*"$m"}
      v=${vals[k]}
      if [[ "$v" == '!'* ]]; then v=${v#!}; work+=("${v//$'\n'/;}")
      else v="$pre$a$v$ec$post"; work+=("${v//$'\n'/;}"); fi
      depth+=($(( depth[w] + 1 )))
    done
  done
  return 1
}

# ---- The base check ------------------------------------------------------------------------------------------------
hw__common() {  # hw__common <dir>: prints the physical path of its git common dir; 1 when git can't read one
  local c
  c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n "$c" ]] || return 1
  cd -P -- "$c" 2>/dev/null && pwd -P
}
hw__in_git() {  # hw__in_git <dir>: does it, or a directory above it, hold a .git (readable or not)?
  local d=$1
  [[ "$d" == /* ]] || d="$PWD/$d"
  while :; do
    [[ -e "$d/.git" ]] && return 0
    [[ -n "$d" && "$d" != / ]] || return 1
    d=${d%/*}
  done
}
# hw__run_repos <cwd> <main checkout>: HW_RUN, the common dirs of the run's repos (R2's terms): the main checkout's
# repos found from the cwd and, when CLAUDE_PROJECT_DIR is set, from it (in a workspace, what kc_repos lists for
# each, and the cwd's own repo, as 0.6.0 counted it). Returns 1, naming it in HW_RUN_BAD, when one can't be read.
hw__run_repos() {
  local cwd=$1 main=$2 d c out pd=${CLAUDE_PROJECT_DIR:-}
  local -a dirs=()
  local -A seen=()
  HW_RUN=() HW_RUN_BAD=""
  if kc_multi; then
    # A non-zero kc_repos status is a failed list (D-1): whatever it did list still counts.
    out=$(kc_repos "${main:-$cwd}" 2>/dev/null) || true
    [[ -z "$out" ]] || mapfile -t -O "${#dirs[@]}" dirs <<<"$out"
    dirs+=("$cwd")
    if [[ -n "$pd" ]]; then
      d=$(kc_find_root "$pd") || d=$pd
      out=$(kc_repos "$d" 2>/dev/null) || true
      [[ -z "$out" ]] || mapfile -t -O "${#dirs[@]}" dirs <<<"$out"
      dirs+=("$pd")
    fi
  else
    # Any directory of a repo has that repo's common dir, so the main checkout and the project dir are read as they are.
    dirs+=("${main:-$cwd}")
    [[ -z "$pd" ]] || dirs+=("$pd")
  fi
  for d in "${dirs[@]}"; do
    [[ -n "$d" && -z "${seen["x$d"]+x}" ]] || continue
    seen["x$d"]=1
    if c=$(hw__common "$d"); then HW_RUN+=("$c")
    elif hw__in_git "$d"; then HW_RUN_BAD=$d; return 1
    fi
  done
  return 0
}
hw__is_run() {  # hw__is_run <common dir>: is it one of HW_RUN?
  local c
  for c in "${HW_RUN[@]+"${HW_RUN[@]}"}"; do [[ "$c" == "$1" ]] && return 0; done
  return 1
}
hw__own_base() {  # hw__own_base <dir> <main checkout>: the base branch of the repo <dir> is in
  local r
  if kc_multi; then r=$(repo_root "$1") && base_branch "$r" "$2"
  else r=$(repo_root "$1") && base_branch "$(main_root "$r")"; fi
}
hw__on_base() {  # hw__on_base <dir> <base> <main checkout>: prints why when <dir> is on <base> or its own repo's base
  local b o
  b=$(git -C "$1" symbolic-ref --short -q HEAD 2>/dev/null) && [[ -n "$b" ]] || return 1
  [[ "$b" == "$2" ]] || o=$(hw__own_base "$1" "$3" 2>/dev/null) || o=""
  if [[ "$b" == "$2" || "$b" == "${o:-}" ]]; then
    printf 'changing the base branch (%s): commit and merge on %s<slug> or a task branch\n' "$b" "$HW_PREFIX"; return 0
  fi
  return 1
}
hw__moving() {  # hw__moving <command> <base>: 0.6.1's check for a command that moves or deletes the base branch
  [[ -n "$2" ]] || return 1
  if grep -Eq -- "${HW_CF}${HW_GIT}branch[[:space:]]+[^;&|]*-[a-zA-Z]*[fdDmM][a-zA-Z]*[[:space:]]+([^;&|]*[[:space:]])?${2}${HW_E}|${HW_CF}${HW_GIT}(switch|checkout)[[:space:]]+-[CB][[:space:]]+${2}${HW_E}" <<<"$1"; then
    printf 'moving or deleting the base branch (%s)\n' "$2"; return 0
  fi
  return 1
}
hw__changing() {  # hw__changing <command> <dir it runs in> <base>: 0.6.1's check, unchanged
  local cmd=$1 cwd=$2 base=$3 dir b
  [[ -n "$base" ]] || return 1
  grep -Eq -- "${HW_CF}${HW_GIT}(merge|rebase|commit|cherry-pick|revert|am|reset)${HW_E}" <<<"$cmd" || return 1
  dir=$(sed -nE 's/.*(^|[[:space:]])git[[:space:]]+-C[[:space:]]+([^[:space:]]+).*/\2/p' <<<"$cmd" | head -n1)
  dir=${dir%\"}; dir=${dir#\"}; dir=${dir%\'}; dir=${dir#\'}
  [[ -n "$dir" && "$dir" != /* ]] && dir="$cwd/$dir"
  b=$(git -C "${dir:-$cwd}" symbolic-ref --short -q HEAD 2>/dev/null) || return 1
  if [[ "$b" == "$base" ]]; then printf 'changing the base branch (%s): commit and merge on %s<slug> or a task branch\n' "$base" "$HW_PREFIX"; return 0; fi
  return 1
}
hw__shape_base() {  # hw__shape_base <cwd> <base> <main checkout>: R2, for the shape-S line hw_shape_commit just read
  local cwd=$1 base=$2 main=$3 bd=$1 t tc
  if (( HW_S_CDNL )) || [[ "$HW_S_CD" == -* ]]; then
    printf "a commit after a cd the guard can't place (cd %s): run git -C <path> commit instead\n" "$HW_S_CD"; return 0
  fi
  if [[ -n "$HW_S_CD" ]]; then
    bd=$HW_S_CD; [[ "$bd" == /* ]] || bd="$cwd/$bd"
    [[ -d "$bd" && -x "$bd" ]] || bd=$cwd  # the cd fails: after a ; the commit runs in the cwd
  fi
  t=$bd
  if (( HW_S_C )); then
    (( ! HW_S_CBAD )) || { printf "a commit in a directory the guard can't read (-C with %s quoted parts)\n" "$HW_S_CBAD"; return 0; }
    t=$HW_S_CPATH; [[ "$t" == /* ]] || t="$bd/$t"
  fi
  if ! hw__run_repos "$cwd" "$main"; then
    printf "the base check can't read one of the run's repos (%s), so no commit is allowed\n" "$HW_RUN_BAD"; return 0
  fi
  # The target's own repo: only one of the run's is checked. One git can't read gets 0.6.0's check, which finds no branch.
  if tc=$(hw__common "$t"); then hw__is_run "$tc" || return 1; fi
  hw__on_base "$t" "$base" "$main"
}
hw__literal_dirs() {  # hw__literal_dirs <command> <cwd> <base> <main checkout>: R4, for a line that isn't shape S
  local cmd=${1//$'\\\n'/} rc fc dq
  # Review round 3: on a line that may change a branch (newlines folded), the directories it names are checked first,
  # so a directory on the base is named as such; then every git word on it must have options the guard can read
  # through to its subcommand (hw__r4_stops).
  fc=${cmd//$'\n'/ }
  # Review round 4: also with its quoting taken out ($' and $" opening quotes, quote marks, backslashes), where a quote
  # splits the subcommand (git -C <b> me''rge behind find -execdir). Only adds lines that hw__r4_stops reads.
  dq=${fc//\$\'/\'}; dq=${dq//\$\"/\"}; dq=${dq//[\'\"\\]/}
  LC_ALL=C grep -Eq -- "$HW_R4_LOOSE" <<<"$fc"$'\n'"$dq"; rc=$?
  (( rc == 0 )) || { (( rc == 1 )) && return 1; printf "the guard couldn't read the command's directories\n"; return 0; }
  hw__r4_named "$cmd" "$2" "$3" "$4"; rc=$?
  (( rc == 1 )) || return 0
  LC_ALL=C hw__r4_stops "$fc"
}
hw__r4_named() {  # hw__r4_named <command, backslash-newlines joined> <cwd> <base> <main checkout>: 0 (printing why) to refuse
  local cmd=$1 cwd=$2 base=$3 main=$4 out rc m v t cur=$2 k tc
  local -a found=() cands=()
  local -A tried=()
  LC_ALL=C grep -Eq -- "$HW_R4_GIT" <<<"$cmd"; rc=$?
  (( rc == 0 )) || { (( rc == 1 )) && return 1; printf "the guard couldn't read the command's directories\n"; return 0; }
  out=$(LC_ALL=C grep -aoE -- "$HW_R4_DIRS" <<<"$cmd"); rc=$?
  (( rc == 0 )) || { (( rc == 1 )) && return 1; printf "the guard couldn't read the command's directories\n"; return 0; }
  mapfile -t found <<<"$out"
  if (( ${#found[@]} > HW_R4_MAX )); then
    printf 'more than %s directories named on a line that changes a branch: run each step on its own\n' "$HW_R4_MAX"; return 0
  fi
  if ! hw__run_repos "$cwd" "$main"; then
    printf "the base check can't read one of the run's repos (%s)\n" "$HW_RUN_BAD"; return 0
  fi
  for m in "${found[@]}"; do
    [[ "$m" =~ $HW_R4_ONE ]] || continue
    k=${BASH_REMATCH[2]}
    hw__r4_val "${BASH_REMATCH[6]}" v || continue  # not resolved; 0.6.1's check still covers the cwd
    if [[ "$v" == /* ]]; then cands=("$v"); else cands=("$cwd/$v" "$cur/$v"); fi
    for t in "${cands[@]}"; do
      [[ -z "${tried["x$t"]+x}" ]] || continue
      tried["x$t"]=1
      if tc=$(hw__common "$t") && hw__is_run "$tc" && hw__on_base "$t" "$base" "$main"; then return 0; fi
    done
    [[ -n "$k" ]] && cur=${cands[${#cands[@]}-1]}  # a cd or pushd: later relative paths may start there
  done
  hw__git_runs "$cmd" "$cwd" "$base" "$main"
}
# The review round's finding 3: git applies each -C relative to the one before (`git -C <p> -C b` runs in <p>/b), and
# a relative --git-dir or --work-tree relative to them. The loop above resolves each value on its own; this reads each
# git and its run of options (HW_R4_RUN) and composes them as git does, from the cwd and from the cd or pushd
# directory before it, then checks the composed directories too. It only adds directories to check.
hw__r4_val() {  # hw__r4_val <word> <var>: the word as the shell passes it, its quoted pieces joined (review round 2); 1
  local hw_rv  # when it can't be resolved (an expansion, a glob, more than 64 pieces, a word starting with -)
  case "$1" in *[\$\`*?[]*) return 1 ;; esac
  hw__unq "$1" hw_rv || return 1
  [[ -n "$hw_rv" && "$hw_rv" != -* ]] || return 1
  [[ "$1" == \~ || "$1" == \~/* ]] && hw_rv="$HOME${hw_rv#\~}"
  printf -v "$2" '%s' "$hw_rv"
}
# Review round 3 (finding 2), a blunt rule that fails closed: a git option's value the shell reads as more or other
# words than the scan does (an expansion, a backslash, a glob) can stop the scan before a later -C, or expand to one.
hw__r4_closes() {  # hw__r4_closes <option word>: does it end the git's text, a known option and then a quote mark that
  # closes an earlier quote (`-m 'explain git --attr-source'`: review round 4, finding 6)? Its quote marks don't pair up
  # within the word, so if one opens a quote instead, the shell glues the text after it, whitespace too, into the word,
  # and git refuses it as an unknown option (`--attr-source HEAD`, git 2.53).
  local o=$1
  [[ "$o" == *[\'\"] && ! "$o" =~ $HW_GV_BAL ]] || return 1
  while [[ "$o" == *[\'\"] ]]; do o=${o%[\'\"]}; done
  [[ "$o" =~ $HW_R4_KNOWN ]]
}
hw__r4_stops() {  # hw__r4_stops <command, newlines folded>: prints why when a git's options can't be read through
  local s=$1 w rest v n=0 st cl
  while [[ "$s" == *g* && "$s" =~ $HW_R4_GWORD ]]; do
    if (( ++n > HW_GITSUB_MAX )); then printf 'more than %s git words on a line that changes a branch: run each step on its own\n' "$HW_GITSUB_MAX"; return 0; fi
    w=${BASH_REMATCH[2]} rest=${BASH_REMATCH[-1]}  # hw_oqs' groups sit between them
    s=$rest
    # A backslash before a quote mark (\"git\" in a message) leaves a quote mark or a backslash in the name: not git.
    [[ "$w" != *\\[\"\']* ]] || continue
    v=${w#[\"\']}; v=${v%[\"\']}
    # `"git"`, `'git` (bash -c 'git ...') and /usr/bin/git are plain; g\it, g''it and "g"it are not.
    if [[ "$v" != git ]]; then
      # One whose quote marks the shell removes to git, followed straight by a plain subcommand, has no options that
      # could hide a -C (g''it commit, 0.6.1's tighten twin): R6 reads its subcommand, and the cwd checks cover it.
      if hw__unq "$w" v && [[ "$v" == git && "$rest" =~ $HW_R4_SUBW ]]; then continue; fi
      printf 'a git spelled with quote marks or backslashes on a line that changes a branch (%s): write it as git\n' "$w"; return 0
    fi
    cl=0
    while :; do
      if [[ "$rest" =~ $HW_R4_OC ]]; then v=${BASH_REMATCH[1]}
      elif [[ "$rest" =~ $HW_R4_OD ]]; then v=${BASH_REMATCH[3]}
      elif [[ "$rest" =~ $HW_R4_OX ]]; then v=${BASH_REMATCH[0]}
      elif [[ "$rest" =~ $HW_R4_ON ]]; then rest=${rest:${#BASH_REMATCH[0]}-${#BASH_REMATCH[-1]}}; continue
      elif [[ "$rest" =~ $HW_R4_OU ]]; then
        v=${BASH_REMATCH[1]}
        if hw__r4_closes "$v"; then cl=1; break; fi
        printf "a git option the guard doesn't know (%s) on a line that changes a branch: it may take the next word as its value and hide a later -C\n" "$v"; return 0
      else break; fi
      rest=${rest:${#BASH_REMATCH[0]}}
      # The value, and any piece glued to it that the scan doesn't read ($(, a backtick): the shell expands it, and an
      # unquoted expansion may split into more words (-c x=$v with v='y -C b').
      if [[ "$v" == *[\$\`\\]* || "$rest" == [\$\`\(\\]* ]]; then
        v=${v#"${v%%[![:space:]]*}"}
        printf "with an expansion on a line that changes a branch, a git option value the guard can't resolve (%s): write it as a plain path or word\n" "${v:0:80}"; return 0
      fi
      # Review round 4 (finding 4): an unquoted glob or brace in the value, which the shell may turn into more words
      # than the scan reads (--attr-source {HEAD,-C} is HEAD, then -C).
      if [[ "$v" =~ $HW_GV_GLOB ]]; then
        v=${v#"${v%%[![:space:]]*}"}
        printf "with a glob or a brace on a line that changes a branch, a git option value the shell may read as more words (%s): write it as a plain or quoted word\n" "${v:0:80}"; return 0
      fi
    done
    (( ! cl )) || continue
    # Review round 4: a subcommand spelled with quote marks, backslashes or $'...' inside it (me''rge, m$'e'rge), which
    # git reads as the subcommand it spells, is refused: the directory checks read it only as a plain word, or as one
    # in a pair of quotes ('merge'). A quote mark only around it is that pair, or a message's (-m "use git 'merge'").
    if [[ "$rest" =~ $HW_R4_SW ]]; then
      v=${BASH_REMATCH[1]}
      st=${v#[\'\"]}
      while [[ "$st" == *[\'\"] ]]; do st=${st%[\'\"]}; done
      if [[ "$st" == *[\'\"\\\$]* ]]; then
        v=${v//\$\'/\'}; v=${v//\$\"/\"}; v=${v//[\'\"\\]/}
        if [[ "$v" =~ $HW_R4_BR ]]; then
          printf "a git subcommand spelled with quote marks or backslashes on a line that changes a branch (%s): write it as %s\n" "${BASH_REMATCH[0]}" "${BASH_REMATCH[0]}"; return 0
        fi
      fi
    fi
    [[ "$rest" =~ $HW_R4_SUBW || "$rest" =~ $HW_R4_END || ! "$rest" =~ $HW_R4_RISKY ]] && continue
    # The scan stopped before the subcommand, at text the shell may turn into more words: it may hold or make a -C.
    st=${rest//[\'\"\\]/}
    st=${st#"${st%%[![:space:]]*}"}
    if [[ "$st" == *-C* || "$st" == *--git-dir* || "$st" == *--work-tree* ]]; then
      printf "before a later -C, --git-dir or --work-tree on a line that changes a branch, git's options can't be read through to the subcommand (%s)\n" "${st:0:40}"; return 0
    fi
    if [[ "$st" == [\$\`]* ]]; then
      printf "with an expansion on a line that changes a branch, a word after git's options (%s): it may expand to a -C\n" "${st:0:40}"; return 0
    fi
    printf "git's options aren't followed by a plain subcommand (%s) on a line that changes a branch: write git, its options, then the subcommand\n" "${st:0:40}"; return 0
  done
  return 1
}
hw__git_runs() {  # hw__git_runs <command> <cwd> <base> <main checkout>: prints why when a composed directory is on its base
  local cmd=$1 cwd=$2 base=$3 main=$4 out rc m v k cur=$2 root d rest t tc
  local -a found=() cands=() roots=()
  local -A tried=()
  out=$(LC_ALL=C grep -aoE -- "$HW_R4_RUN|$HW_R4_DIRS" <<<"$cmd"); rc=$?
  (( rc == 0 )) || { (( rc == 1 )) && return 1; printf "the guard couldn't read the command's directories\n"; return 0; }
  mapfile -t found <<<"$out"
  # hw__literal_dirs counted the directories (at most HW_R4_MAX), so the runs that hold one are as few.
  for m in "${found[@]}"; do
    if [[ "$m" =~ $HW_R4_ONE ]]; then  # a lone directory: only a cd or pushd matters here, as the start of what follows
      k=${BASH_REMATCH[2]}
      if [[ -z "$k" ]] || ! hw__r4_val "${BASH_REMATCH[6]}" v; then continue; fi
      if [[ "$v" == /* ]]; then cur=$v; else cur="$cur/$v"; fi
      continue
    fi
    [[ "$m" == *-C* || "$m" == *--git-dir* || "$m" == *--work-tree* ]] || continue
    roots=("$cwd")
    [[ "$cur" == "$cwd" ]] || roots+=("$cur")
    for root in "${roots[@]}"; do
      d=$root cands=()
      rest=${m#*git}; rest=${rest#[\"\']}
      while [[ -n "$rest" ]]; do
        if [[ "$rest" =~ $HW_R4_OC ]]; then
          rest=${rest:${#BASH_REMATCH[0]}}
          hw__r4_val "${BASH_REMATCH[1]}" v || break  # not resolved: what follows can't be placed; 0.6.1's check covers the cwd
          if [[ "$v" == /* ]]; then d=$v; else d="$d/$v"; fi
          cands+=("$d")
        elif [[ "$rest" =~ $HW_R4_OD ]]; then
          rest=${rest:${#BASH_REMATCH[0]}}
          hw__r4_val "${BASH_REMATCH[3]}" v || continue
          if [[ "$v" == /* ]]; then cands+=("$v"); else cands+=("$d/$v"); fi
        elif [[ "$rest" =~ $HW_R4_OX ]]; then rest=${rest:${#BASH_REMATCH[0]}}
        elif [[ "$rest" =~ $HW_R4_ON ]]; then rest=${rest:${#BASH_REMATCH[0]}-${#BASH_REMATCH[-1]}}
        elif [[ "$rest" =~ $HW_R4_OU ]]; then
          v=${BASH_REMATCH[1]}
          hw__r4_closes "$v" && break  # the git's text ends there (review round 4)
          printf "a git option the guard doesn't know (%s) on a line that changes a branch: it may take the next word as its value and hide a later -C\n" "$v"; return 0
        else break; fi
      done
      for t in "${cands[@]+"${cands[@]}"}"; do
        [[ -z "${tried["x$t"]+x}" ]] || continue
        tried["x$t"]=1
        if tc=$(hw__common "$t") && hw__is_run "$tc" && hw__on_base "$t" "$base" "$main"; then return 0; fi
      done
    done
  done
  return 1
}

hw_touches_base() {  # hw_touches_base <command> <cwd> <base branch> <main checkout>: prints why when it would change the base branch
  if hw__big "$1"; then hw__bounded hw__touches_base "$@"; return; fi
  hw__decide hw__touches_base "$@"
}
hw__touches_base() {
  local j=$1 c rc
  # Review round 4 (finding 1), blunt rules that fail closed. A $'...' escape that can spell a letter (g$'\x69't) hides
  # the word from every check: refused. The shell joins a backslash-newline (g\<newline>it), so every check reads the
  # line as written and, when it holds one, once more with them joined. That only adds readings. Review round 5: the
  # escape rule reads the joined line too (g$\<newline>'\x69't), and an answer that is neither 0 nor 1 is passed on
  # for hw__decide to refuse, not read as allowed.
  [[ "$1" != *$'\\\n'* ]] || j=${1//$'\\\n'/}
  for c in "$1" "$j"; do
    if [[ "$c" == *\$\'* && "$c" =~ $HW_ANSI_ESC ]]; then
      printf "ANSI-C quoting with an escape that can spell a letter (\$'\\\\x..', \$'\\\\1..', \$'\\\\u..'): the guard can't read the word it spells, so write the text plainly\n"; return 0
    fi
  done
  hw__touches_base1 "$@"; rc=$?
  (( rc == 1 )) || return "$rc"
  [[ "$j" != "$1" ]] || return 1
  hw__touches_base1 "$j" "${@:2}"
}
hw__touches_base1() {
  local cmd=$1 cwd=$2 base=$3 main=${4:-} at="" rest="" b
  local -a bases=()
  # Every check below needs the word git, spelled with quote marks, backslashes or $'...' pieces too (g\it: review
  # round 3; g$'i't: round 4).
  [[ "$cmd" == *git* || "$cmd" =~ $HW_GITQ ]] || return 1
  # The cd form, as 0.6.1's guard split it (here also when the rest isn't one plain command): the rest runs in <dir>.
  if [[ "$cmd" =~ $HW_CD_RE ]]; then
    at=${BASH_REMATCH[1]} rest=${BASH_REMATCH[3]}
    at=${at#[\"\']}; at=${at%[\"\']}; [[ "$at" == /* ]] || at="$cwd/$at"
  fi
  [[ -z "$base" ]] || bases+=("$base")
  if [[ -n "$at" ]] && kc_multi; then b=$(r=$(repo_root "$at") && base_branch "$r" "$main") && [[ -n "$b" ]] && bases+=("$b"); fi
  for b in "${bases[@]+"${bases[@]}"}"; do
    hw__moving "$cmd" "$b" && return 0
    if [[ -n "$at" ]]; then hw__moving "$rest" "$b" && return 0; fi
  done
  # Shape S: the repo it commits in, if it is one of the run's, on its base (R2).
  if hw_shape_commit "$cmd"; then hw__shape_base "$cwd" "$base" "$main"; return; fi
  # Any other line: 0.6.1's check on the whole line in the cwd, and on the cd form's rest in its directory (R3) ...
  if [[ -n "$base" ]]; then hw__changing "$cmd" "$cwd" "$base" && return 0; fi
  if [[ -n "$at" ]]; then
    for b in "${bases[@]+"${bases[@]}"}"; do hw__changing "$rest" "$at" "$b" && return 0; done
  fi
  # ... and every directory it names, if one is the run's on its base (R4).
  hw__literal_dirs "$cmd" "$cwd" "$base" "$main"
}

# One plain command and nothing else: no separators, substitutions, redirects or globs. Quotes are honoured,
# so a commit message can hold ; and &. Anything unusual is refused: this runs with nobody watching.
# A newline in quotes is text, such as a commit trailer; outside them, it starts another command. One regex, so the
# time grows with the line's length only (R10).
hw_simple_command() {
  local LC_ALL=C
  [[ "$1" =~ $HW_SIMPLE_RE ]]
}

# Subagents in a worktree often write `cd <worktree> && git commit ...`. That's one command run somewhere else, so it
# is split off and judged as the command alone, run in that directory. Only a plain `cd` to a plain or quoted path
# qualifies; the caller checks where the directory is. Sets HW_CD_DIR and HW_CD_REST.
hw_split_cd() {  # hw_split_cd <command>
  [[ "$1" =~ $HW_CD_RE ]] || return 1
  HW_CD_DIR=${BASH_REMATCH[1]}; HW_CD_REST=${BASH_REMATCH[3]}
  HW_CD_DIR=${HW_CD_DIR#[\"\']}; HW_CD_DIR=${HW_CD_DIR%[\"\']}
  hw_simple_command "$HW_CD_REST"
}

# hw_shape_commit <command>: is it shape S? Sets HW_S_REST (the git command), HW_S_CD (the cd path, or empty),
# HW_S_CDNL (1 when a newline splits `cd` from its path, so the shell runs a bare cd), HW_S_C (1 with -C),
# HW_S_CPATH (its path, quotes removed) and HW_S_CBAD (non-zero when that path has too many quoted parts to read).
hw_shape_commit() {
  local line=$1 rest w p
  HW_S_REST="" HW_S_CD="" HW_S_CDNL=0 HW_S_C=0 HW_S_CPATH="" HW_S_CBAD=0
  [[ "$line" =~ ^[[:space:]]*(git|cd)[[:space:]] ]] || return 1
  if hw_simple_command "$line"; then rest=$line
  elif hw_split_cd "$line"; then
    rest=$HW_CD_REST HW_S_CD=$HW_CD_DIR
    [[ "${line:0:${#line}-${#rest}}" =~ ^[[:space:]]*cd[[:space:]]*$'\n' ]] && HW_S_CDNL=1
  else return 1
  fi
  local LC_ALL=C
  [[ "$rest" =~ $HW_S_RE ]] || return 1
  HW_S_REST=$rest
  if [[ -n "${BASH_REMATCH[1]}" ]]; then
    HW_S_C=1 w=${BASH_REMATCH[2]}
    p=${w//[!\'\"]/}
    if [[ "$p" =~ ^(\'\'|\"\")*$ ]]; then HW_S_CPATH=${w//[\'\"]/}  # every quote mark is markup
    else
      # A quote mark inside the other kind of quote is text: read the parts one by one, up to 64 of them.
      while [[ -n "$w" ]] && (( HW_S_CBAD < 64 )); do
        HW_S_CBAD=$((HW_S_CBAD + 1))
        if [[ "$w" =~ ^\'([^\']*)\' || "$w" =~ ^\"([^\"]*)\" || "$w" =~ ^([^\'\"]+) ]]; then
          HW_S_CPATH+=${BASH_REMATCH[1]}; w=${w:${#BASH_REMATCH[0]}}
        else break; fi
      done
      if [[ -z "$w" ]]; then HW_S_CBAD=0; fi
    fi
  fi
  return 0
}
hw_shape_options() {  # after hw_shape_commit: HW_S_SKIP and HW_S_AMEND from the words after commit (R1)
  local LC_ALL=C
  HW_S_SKIP=0 HW_S_AMEND=0
  if [[ "$HW_S_REST" =~ $HW_S_SKIP_RE || "$HW_S_REST" =~ $HW_S_NV_RE ]]; then HW_S_SKIP=1; fi
  if [[ "$HW_S_REST" =~ $HW_S_AMEND_RE ]]; then HW_S_AMEND=1; fi
  return 0
}

# Does a Bash(...) permission rule match this one command? Same reading as Claude Code's docs: a trailing " *" or
# ":*" means the prefix alone or the prefix plus arguments; any other * is a glob; no * is an exact match.
hw_rule_matches() {  # hw_rule_matches <rule> <command>
  local rule=$1 cmd=$2 body
  [[ "$rule" == Bash ]] && return 0
  [[ "$rule" == Bash\(*\) ]] || return 1
  body=${rule#Bash(}; body=${body%)}
  [[ "$body" == *":*" ]] && body="${body%:\*} *"
  if [[ "$body" == *" *" && "${body% \*}" != *"*"* ]]; then
    [[ "$cmd" == "${body% \*}" || "$cmd" == "${body% \*} "* ]]; return
  fi
  # shellcheck disable=SC2053  # unquoted on purpose: glob match
  [[ "$cmd" == $body ]]
}
