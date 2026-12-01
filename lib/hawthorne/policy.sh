# shellcheck shell=bash
# shellcheck disable=SC1003  # a lone backslash in single quotes, on purpose
# Hawthorne's command policy, shared by the run's two hooks and the overlay checks. Needs lib/adapter.sh.
# Like a kit's own shell guard this reads command text, so it is a tripwire and not a boundary: a script that
# pushes from inside can't be seen here. The sandbox's network rules and the end-of-run ref checks cover that.

# Command position: the start of a command, after a separator or a wrapper, or inside `bash -c '...'`.
# A message that merely mentions a command (git commit -m "before git push") is not in command position.
HW_Q="[\"']?"
HW_C="(^[[:space:]]*|[;&|(\`{][[:space:]]*|(^|[[:space:]])(sudo|env|command|exec|eval|xargs|time|nohup|timeout[[:space:]]+[0-9a-z.]+|npx|bunx|pnpm[[:space:]]+(dlx|exec)|yarn[[:space:]]+dlx)[[:space:]]+${HW_Q}|(^|[[:space:]])-[a-z]*c[[:space:]]+${HW_Q}|(^|[[:space:]])[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)"
HW_E="([[:space:];&|)\"'\`]|\$)"  # the command ends: a space, a separator, a closing quote from bash -c '...'
# git with its global options: git -C dir, git -c a=b, git --git-dir=x
HW_GIT='git([[:space:]]+(-[cC][[:space:]]+[^[:space:]]+|--[a-z-]+(=[^[:space:]]+)?))*[[:space:]]+'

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

# The hook-skip entry's two parts. hw_forbidden reads the first on the raw line, and the second (the commit -n option) by
# hw_skip_n, outside quoted text, so a message that merely mentions -n isn't refused. The entry's text is unchanged.
HW_SKIP_RAW="(^|[[:space:]])--no-verify${HW_E}|core\\.hooksPath"
HW_SKIP_N="${HW_C}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*${HW_E}"

# What a run must never do, whatever the overlay says. "label|ERE": the ERE may itself contain |.
# The kit's OVERLAY_FORBIDDEN entries are added after these; nothing a kit sets removes one.
HW_FORBIDDEN=(
  "pushing|${HW_C}${HW_GIT}push${HW_E}"
  "pulling (it changes the branch from a remote)|${HW_C}${HW_GIT}pull${HW_E}"
  "changing git config, remotes or raw refs|${HW_C}${HW_GIT}(config|remote|update-ref|filter-branch|replace)${HW_E}"
  "skipping git hooks|${HW_SKIP_RAW}|${HW_SKIP_N}"
  "amending a commit|${HW_C}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]--amend${HW_E}"
  "rewriting history (use hawthorne fold)|${HW_C}${HW_GIT}rebase${HW_E}"
  "opening or changing a PR or CR|${HW_C}(gh|glab|hub)${HW_E}"
  "deploying|${HW_C}(vercel|netlify|railway|firebase|fly|flyctl|wrangler|heroku|supabase|serverless|sls|cdk|sam|pulumi|terraform|kubectl|helm|ansible-playbook)${HW_E}"
  "publishing|${HW_C}(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish${HW_E}|${HW_C}(twine|gem[[:space:]]+push|cargo[[:space:]]+publish|docker[[:space:]]+push)${HW_E}"
  "a package script that deploys or publishes|${HW_C}(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+[^[:space:]]*(deploy|publish|release|promote)[^[:space:]]*${HW_E}"
  "starting another Claude session|${HW_C}claude${HW_E}"
  "turning off permissions or the sandbox|--dangerously-skip-permissions|--allow-dangerously-skip-permissions|dangerouslyDisableSandbox"
  "the user's own Hawthorne commands|${HW_C}hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)${HW_E}"
  "the user's own Moab commands|${HW_C}moab[[:space:]]+(plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin)${HW_E}"
  "the user's own status marks|${HW_C}kit-status[[:space:]]+mark${HW_E}"
  "answering a decision as the user (use hawthorne decide)|${HW_C}kit-status[[:space:]]+decision[[:space:]]+answer${HW_E}"
  "changing the run's controls or the kit's protected files|(>|tee[[:space:]]|rm[[:space:]]|mv[[:space:]]|cp[[:space:]]|touch[[:space:]]|ln[[:space:]]|chmod[[:space:]]|truncate[[:space:]]|sed[[:space:]]+-i)[^;&|]*(${HW_PROTECTED_ERE})"
)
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
HW_SKIP_FULL="${HW_SKIP_RAW}|${HW_SKIP_N}"
# The same option read raw, past HW_SCAN_MAX (hw_skip_n): the word may follow a space, a quote, a separator, a ( , a { or a
# backtick, and ends as HW_E ends it, so the long and the short readings can't drift apart.
HW_SKIP_N_LONG="[[:space:]\"'(;&|\`{]-[a-zA-Z]*n[a-zA-Z]*${HW_E}"
# The kit's own: "label|cmd:<words>" (in command position; a space matches any run of spaces) or "label|re:<ERE>".
# An entry whose ERE doesn't compile would match nothing, so it fails closed instead: every command is refused.
HW_FORBIDDEN_BAD=()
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
  printf 'note: the "skipping git hooks" entry reads its commit option outside quoted text, and each quoted string on its own; a quote it cannot parse is read raw, so it refuses\n'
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

# The longest line (characters) any per-character scan here reads. A longer line is read raw, or refused where there is
# no raw reading (hw_simple_command). 4096 keeps the scan near 0.1 s; a real command line is far shorter.
HW_SCAN_MAX=4096
# The longest whole command hw_forbidden reads. The patterns cost more than linearly (20k chars 0.15 s, 60k 1.1 s, 200k
# 12 s), and a guard that times out lets the call through, so a longer command is refused outright, for its size.
HW_CMD_MAX=32768
# The most lines hw_forbidden reads. Every pattern is compiled again for every line (16384 short lines took 62 s, under
# the character cap), so a command over this many lines is refused unread, for its size, as a longer one is.
HW_LINES_MAX=300

# hw_run_checkout <cwd>: sets HW_ROOT (the root found from the checkout or <cwd>), HW_MAIN (the run's main checkout in
# repo mode, the workspace root in a workspace) and HW_RUN_MAINS (every run's main checkout the base-branch check must
# protect). HW_ROOT and HW_MAIN, which name the overlay and the log, come from CLAUDE_PROJECT_DIR when it names a run and
# the call's cwd is inside it (resolved paths) or shares a git common dir with one of that run's repos (a task worktree
# elsewhere), else from <cwd>. Claude Code sets the variable to the directory the session started in; a cwd inside a
# scratch repo nested in the checkout would otherwise make that scratch repo "the run" (review r1, finding 1).
# HW_RUN_MAINS is the union of two runs (review r3, D-5 A): the one CLAUDE_PROJECT_DIR names (an absolute directory that is
# a git checkout, or inside the kit's workspace, whose main holds .agent/hawthorne), wherever the cwd is, and the one the
# cwd is in, only if its main holds .agent/hawthorne. A wrong variable can only add a run to protect, never take one away.
# With neither, it is the cwd-derived main, as it was before the variable was read.
# shellcheck disable=SC2034  # HW_ROOT, HW_MAIN and HW_RUN_MAINS are read by the two hooks that source this file
hw_run_checkout() {
  local cwd=$1 p="${CLAUDE_PROJECT_DIR:-}" r m="" pr="" rp rc cc c ok="" x
  HW_ROOT="" HW_MAIN="" HW_RUN_MAINS=() HW_RUN_FOUND=0
  if kc_multi; then HW_ROOT=$(kc_find_root "$cwd" || true); HW_MAIN=${HW_ROOT:-$cwd}
  else HW_ROOT=$(repo_root "$cwd" || true); HW_MAIN=$(main_root "${HW_ROOT:-$cwd}"); fi
  [[ -d "$HW_MAIN/.agent/hawthorne" ]] && HW_RUN_MAINS+=("$HW_MAIN")
  if [[ -n "$p" && "$p" == /* && -d "$p" ]]; then
    if kc_multi; then
      r=$(kc_find_root "$p" 2>/dev/null) && [[ -n "$r" && -d "$r/.agent/hawthorne" ]] && { pr=$r; m=$r; }
    else
      r=$(repo_root "$p") && [[ -n "$r" ]] && m=$(main_root "$r") && [[ -n "$m" && -d "$m/.agent/hawthorne" ]] && pr=$r
    fi
    if [[ -n "$pr" ]]; then
      for x in "${HW_RUN_MAINS[@]+"${HW_RUN_MAINS[@]}"}"; do [[ "$x" == "$m" ]] && ok=dup; done
      [[ -n "$ok" ]] || HW_RUN_MAINS+=("$m")
      ok=""
      rp=$(realpath -e -- "$p" 2>/dev/null) && rc=$(realpath -e -- "$cwd" 2>/dev/null) || rp=""
      if [[ -n "$rp" && ( "$rc" == "$rp" || "$rc" == "${rp%/}/"* ) ]]; then ok=1
      else
        cc=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || cc=""
        if [[ -n "$cc" ]]; then
          while IFS= read -r r; do
            c=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ "$c" == "$cc" ]] && ok=1
          done < <(kc_repos "$m")
        fi
      fi
      [[ -n "$ok" ]] && { HW_ROOT=$pr; HW_MAIN=$m; }
    fi
  fi
  HW_RUN_FOUND=1
  (( ${#HW_RUN_MAINS[@]} )) || { HW_RUN_FOUND=0; HW_RUN_MAINS=("$HW_MAIN"); }
  return 0
}

# hw_quote_scan <line>: sets HW_QB (the line with each quoted string's text removed) and HW_QS (those texts). Returns 1
# when the line can't be read with certainty: an unbalanced quote, $'...', a backslash, or a quote glued to other text
# (-"n"). The caller then reads the raw line, which fails closed. One pass, no subshells.
hw_quote_scan() {
  local s=$1 i c q="" n=${#1} cur="" prev=" "
  HW_QB="" HW_QS=()
  for (( i = 0; i < n; i++ )); do
    c=${s:i:1}
    if [[ -z "$q" ]]; then
      case "$c" in
        "'"|'"')
          case "$prev" in [[:space:]\;\&\|\(\`]) ;; *) return 1 ;; esac
          q=$c; cur=""; HW_QB+=$c ;;
        '\') return 1 ;;
        '$') [[ "${s:i+1:1}" == "'" ]] && return 1; HW_QB+=$c ;;
        *) HW_QB+=$c ;;
      esac
      prev=$c
    elif [[ "$c" == "$q" ]]; then
      case "${s:i+1:1}" in ""|[[:space:]\;\&\|\)\`]) ;; *) return 1 ;; esac
      HW_QS+=("$cur"); HW_QB+=$c; q=""; prev=$c
    else
      [[ "$c" == '\' ]] && return 1
      cur+=$c
    fi
  done
  [[ -z "$q" ]]
}
# hw_skip_n <line>: does the line run git commit with a -n option? Quoted text is read as a message, except that each
# quoted string is also read on its own (bash -c 'git commit -n'). A line the scanner can't read is read raw.
hw_skip_n() {
  local t
  # hw_quote_scan walks the line a character at a time and costs more than linearly (a 40k line took ~9 s), and a guard
  # that times out lets the call through. Past HW_SCAN_MAX quotes are not read at all: the line is refused when it holds
  # `commit` anywhere and a word of the -n shape (a dash, letters with an n, then a space, quote, separator or the end),
  # in or out of quotes and whatever runs the command. That is every spelling the short path refuses, and more.
  if (( ${#1} > HW_SCAN_MAX )); then
    [[ "$1" == *commit* && "$1" =~ $HW_SKIP_N_LONG ]]; return
  fi
  if ! hw_quote_scan "$1"; then [[ "$1" =~ $HW_SKIP_N ]]; return; fi
  [[ "$HW_QB" =~ $HW_SKIP_N ]] && return 0
  for t in "${HW_QS[@]+"${HW_QS[@]}"}"; do [[ "$t" =~ $HW_SKIP_N ]] && return 0; done
  return 1
}

hw_forbidden() {  # hw_forbidden <command>: prints why and returns 0 when a run must never do it
  local r ere line
  if (( ${#HW_FORBIDDEN_BAD[@]} )); then printf "the kit's forbidden list has an entry that isn't a valid pattern (%s), so nothing is allowed until the adapter is fixed\n" "${HW_FORBIDDEN_BAD[*]}"; return 0; fi
  if (( ${#1} > HW_CMD_MAX )); then printf 'a command over %s characters is past the guard'"'"'s size limit, so it is refused unread; write it to a file under .agent/tmp/ and run that\n' "$HW_CMD_MAX"; return 0; fi
  if (( ${#1} > HW_LINES_MAX )); then  # a command can't hold more lines than characters
    r=${1//[!$'\n']/}
    if (( ${#r} >= HW_LINES_MAX )); then printf 'a command over %s lines is past the guard'"'"'s size limit, so it is refused unread; write it to a file under .agent/tmp/ and run that\n' "$HW_LINES_MAX"; return 0; fi
  fi
  # In-process, line by line (^ means the start of a line, as in grep): this runs on every Bash call.
  while IFS= read -r line || [[ -n "$line" ]]; do
    for r in "${HW_FORBIDDEN[@]}"; do
      ere=${r#*|}
      if [[ "$ere" == "$HW_SKIP_FULL" ]]; then
        if [[ "$line" =~ $HW_SKIP_RAW ]] || hw_skip_n "$line"; then printf '%s\n' "${r%%|*}"; return 0; fi
        continue
      fi
      if [[ "$line" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
    done
  done <<<"$1"
  # Only the action-script entry also reads the whole command: `cd <dir>` on one line and the script on a later one.
  if [[ -n "${HW_ACT_I:-}" && "$1" == *$'\n'* ]]; then
    r=${HW_FORBIDDEN[HW_ACT_I]}; ere=${r#*|}; line=${1//$'\n'/;}
    if [[ "$line" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
  fi
  return 1
}

hw_touches_base() {  # hw_touches_base <command> <cwd> <base branch> <main checkout>: prints why when it would change the base branch
  local cmd=$1 cwd=$2 base=$3 main=${4:-} dir b c rc r tc=""
  [[ -n "$base" ]] || return 1
  if grep -Eq -- "${HW_C}${HW_GIT}branch[[:space:]]+[^;&|]*-[a-zA-Z]*[fdDmM][a-zA-Z]*[[:space:]]+([^;&|]*[[:space:]])?${base}${HW_E}|${HW_C}${HW_GIT}(switch|checkout)[[:space:]]+-[CB][[:space:]]+${base}${HW_E}" <<<"$cmd"; then
    printf 'moving or deleting the base branch (%s)\n' "$base"; return 0
  fi
  grep -Eq -- "${HW_C}${HW_GIT}(merge|rebase|commit|cherry-pick|revert|am|reset)${HW_E}" <<<"$cmd" || return 1
  dir=$(sed -nE 's/.*(^|[[:space:]])git[[:space:]]+-C[[:space:]]+([^[:space:]]+).*/\2/p' <<<"$cmd" | head -n1)
  dir=${dir%\"}; dir=${dir#\"}; dir=${dir%\'}; dir=${dir#\'}
  [[ -n "$dir" && "$dir" != /* ]] && dir="$cwd/$dir"
  # Only the run's own repos have a base branch to protect: a repo elsewhere (a scratch repo) shares none of their common
  # dirs. A common dir of the run's that can't be read refuses.
  if [[ -n "$main" ]]; then
    rc=$(git -C "${dir:-$cwd}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || rc=""
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue
      c=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n "$c" ]] \
        || { printf "the run's git directory (%s) can't be read, so a commit can't be checked against the base branch (%s)\n" "$r" "$base"; return 0; }
      [[ -n "$rc" && "$rc" == "$c" ]] && tc=1
    done < <(kc_repos "$main")
    [[ -n "$tc" ]] || return 1
  fi
  b=$(git -C "${dir:-$cwd}" symbolic-ref --short -q HEAD 2>/dev/null) || return 1
  if [[ "$b" == "$base" ]]; then printf 'changing the base branch (%s): commit and merge on %s<slug> or a task branch\n' "$base" "$HW_PREFIX"; return 0; fi
  return 1
}

# One plain command and nothing else: no separators, substitutions, redirects or globs. Quotes are honoured,
# so a commit message can hold ; and &. Anything unusual is refused: this runs with nobody watching.
hw_simple_command() {
  local s=$1 i c q="" n=${#1}
  [[ -n "$s" ]] || return 1
  (( n <= HW_SCAN_MAX )) || return 1  # a per-character loop (20k chars took 2 s): past this it is refused, never read
  for (( i = 0; i < n; i++ )); do
    c=${s:i:1}
    case "$q" in
      "'") [[ "$c" == "'" ]] && q="" ;;
      '"') case "$c" in '"') q="" ;; '$'|'`'|'\') return 1 ;; esac ;;
      *) case "$c" in
           "'"|'"') q=$c ;;
           # A newline in quotes is text, such as a commit trailer. Outside them, it starts another command.
           $'\n'|';'|'&'|'|'|'<'|'>'|'`'|'$'|'('|')'|'{'|'}'|'\'|'*'|'?'|'['|']'|'~'|'#'|'!') return 1 ;;
         esac ;;
    esac
  done
  [[ -z "$q" ]]
}

# Subagents in a worktree often write `cd <worktree> && git commit ...`. That's one command run somewhere else, so it
# is split off and judged as the command alone, run in that directory. Only a plain `cd` to a plain or quoted path
# qualifies; the caller checks where the directory is, and whether the rest is simple (hw_simple_command). Sets HW_CD_DIR
# and HW_CD_REST whatever the rest is: the guard needs a cd's target even when the rest is long or not simple.
hw_split_cd() {  # hw_split_cd <command>
  local re='^[[:space:]]*cd[[:space:]]+("[^"$`\\]+"|'"'"'[^'"'"']+'"'"'|[A-Za-z0-9_./@%+=:,-]+)[[:space:]]*(&&|;)[[:space:]]*(.+)$'
  [[ "$1" =~ $re ]] || return 1
  HW_CD_DIR=${BASH_REMATCH[1]}; HW_CD_REST=${BASH_REMATCH[3]}
  HW_CD_DIR=${HW_CD_DIR#[\"\']}; HW_CD_DIR=${HW_CD_DIR%[\"\']}
}
# ---- The base branch, checked in every directory a command could act in (review r3, D-5 A) ---------------------------
# Three rounds of fixes each chose ONE directory to check and left another unchecked. hw_base_verdict instead collects every
# directory the line could act in (the cwd; the target of a cd; each git -C, --git-dir and --work-tree path, and GIT_DIR and
# GIT_WORK_TREE) and refuses when the check in ANY of them refuses. A directory it can't resolve (nonexistent, `cd -`, a
# $VAR, a glob, a ~) refuses when the line holds a branch-changing git command, and so does a line it can't attribute to a
# short list of directories (a second cd-like word, eval, CDPATH, env -C). The checks run against every run that
# hw_run_checkout found (HW_RUN_MAINS). A cd-like command is found in command position (HW_C and the keywords of a
# compound), so a commit message that mentions cd is not read as one. This is a tripwire, as the rest of this file is.
HW_CD_CAP=16  # the most directories one line is checked in: more is refused
# A word of a git option: pieces of plain text and quoted strings, glued (-c user.name="x y"). HW_GITX is git with its global
# options, each taking its argument as a separate word or glued, and a path in front of it (/usr/bin/git): a superset of
# HW_GIT, for this check only.
HW_TOK="([^[:space:];&|\"')]|\"[^\"]*\"|'[^']*')+"
HW_GITX="([^[:space:];&|\"']*/)?git([[:space:]]+(-[cC][[:space:]]+${HW_TOK}|--(git-dir|work-tree|namespace|exec-path|super-prefix|config-env|attr-source)([=[:space:]]+${HW_TOK})|--[a-z-]+(=${HW_TOK})?))*[[:space:]]+"
HW_BR_TIGHT="${HW_C}${HW_GITX}(merge|rebase|commit|cherry-pick|revert|am|reset)${HW_E}"
HW_BR_BROAD="${HW_C}${HW_GITX}(merge|rebase|commit|cherry-pick|revert|am|reset|branch|switch|checkout)${HW_E}"
HW_BR_LOOSE_T='(^|[^[:alnum:]_-])(merge|rebase|commit|cherry-pick|revert|am|reset)([^[:alnum:]_-]|$)'
HW_BR_LOOSE_B='(^|[^[:alnum:]_-])(merge|rebase|commit|cherry-pick|revert|am|reset|branch|switch|checkout)([^[:alnum:]_-]|$)'
HW_CDC="${HW_C%)}|(^|[[:space:]])(then|do|else|elif|if|while|until|!)[[:space:]]+)"
HW_CD_RE="${HW_CDC}(\\\\?(builtin|command)[[:space:]]+(-[a-zA-Z-]+[[:space:]]+)*)*[\"']?\\\\?(cd|pushd|popd)(([^[:alnum:]_./-][^;&|]*)|\$)"
HW_GIT_OPTS_RE="(^|[^[:alnum:]_.-])git([[:space:]]+(-[cC][[:space:]]+${HW_TOK}|--(git-dir|work-tree)([=[:space:]]+${HW_TOK})|--[a-z-]+(=${HW_TOK})?))*"
HW_EVAL_RE="${HW_C}eval([^[:alnum:]_./-]|\$)"
HW_ENVC_RE="${HW_C}(env|sudo)[[:space:]]+([^;&|]*[[:space:]])?(-C|--chdir|-D)([[:space:]=]|\$)"

# hw_words <text>: sets HW_W to the words of <text>, quotes removed. Returns 1 for a quote left open or glued to other text.
# A word ends at a space or a ) ; a ) that starts a word ends the text.
hw_words() {
  local s=$1 w p
  HW_W=()
  while :; do
    s=${s#"${s%%[![:space:]]*}"}
    [[ -n "$s" && "${s:0:1}" != ')' ]] || return 0
    w=""
    while [[ -n "$s" && "${s:0:1}" != [[:space:]\)] ]]; do  # a word: plain text and quoted strings, glued
      case "${s:0:1}" in
        '"') p=${s:1}; [[ "$p" == *'"'* ]] || return 1; p=${p%%'"'*}; s=${s:${#p}+2} ;;
        "'") p=${s:1}; [[ "$p" == *"'"* ]] || return 1; p=${p%%"'"*}; s=${s:${#p}+2} ;;
        *) p=${s%%[[:space:])\"\']*}; s=${s:${#p}} ;;
      esac
      w+=$p
    done
    HW_W+=("$w")
    (( ${#HW_W[@]} <= 32 )) || return 1
  done
}
# hw_mask <line>: sets HW_M to the line with the text of each quoted string that is prose (a commit message) replaced by
# underscores, so that `git commit -m "fix; cd x"` holds no cd and `-m 'use git -C dir'` no -C. A string is kept when it
# is one plain path-like word, when it follows -c or eval (bash -c 'cd x; git commit'), or, in double quotes, when it holds
# $( or a backtick. Returns 1, with HW_M the line itself, when the line can't be read (a backslash, an open quote, or past
# HW_SCAN_MAX): the caller then reads every word.
hw_mask() {
  local s=$1 i c q="" n=${#1} out="" cur="" pre="" keep
  HW_M=$s
  [[ "$s" == *[\"\']* ]] || return 0
  (( n <= HW_SCAN_MAX )) || return 1
  for (( i = 0; i < n; i++ )); do
    c=${s:i:1}
    if [[ -z "$q" ]]; then
      case "$c" in
        '\') return 1 ;;
        "'"|'"') q=$c; cur=""; pre=${s:0:i} ;;
      esac
      out+=$c
    elif [[ "$c" == "$q" ]]; then
      keep=0
      [[ "$cur" =~ ^[A-Za-z0-9_./@%+=:,~-]*$ ]] && keep=1
      # shellcheck disable=SC2016  # the literal $( is the text looked for
      [[ "$q" == '"' && ( "$cur" == *'$('* || "$cur" == *'`'* ) ]] && keep=1
      [[ "$pre" =~ (-[a-z]*c|eval)[[:space:]]+$ ]] && keep=1
      if (( keep )); then out+=$cur; else out+=${cur//?/_}; fi
      out+=$c; q=""
    else
      [[ "$c" == '\' ]] && return 1
      cur+=$c
    fi
  done
  [[ -z "$q" ]] || return 1
  HW_M=$out
}
# hw_views <command>: HW_V is the line as written and, when its quotes can be read, the line with each quoted string's text
# removed (so a message holding `git -C "a b" commit`'s path is read as a path); HW_V_LOOSE is set when they can't be, or
# the line is past HW_SCAN_MAX, and then the words alone decide.
hw_views() {
  HW_V=("$1") HW_V_LOOSE=1
  if (( ${#1} <= HW_SCAN_MAX )) && hw_quote_scan "$1"; then HW_V+=("$HW_QB"); HW_V_LOOSE=0; fi
}
hw_vmatch() {  # hw_vmatch <ERE>: does any view of the line match it?
  local v
  for v in "${HW_V[@]}"; do grep -Eq -- "$1" <<<"$v" && return 0; done
  return 1
}
# hw_git_flags <command>: HW_F_TIGHT: a git command that commits on the checked-out branch (what hw_touches_base reads);
# HW_F_BROAD: any git command that changes a branch (the ones whose directory can't be left unknown).
hw_git_flags() {
  HW_F_TIGHT=0 HW_F_BROAD=0
  [[ "$1" == *git* ]] || return 0
  hw_views "$1"
  if hw_vmatch "$HW_BR_TIGHT"; then HW_F_TIGHT=1 HW_F_BROAD=1; return 0; fi
  hw_vmatch "$HW_BR_BROAD" && HW_F_BROAD=1
  # A line that can't be read, or that runs git under env -C (which no pattern above follows), counts when it holds a word.
  if (( HW_V_LOOSE )) || grep -Eq -- "$HW_ENVC_RE" <<<"$1"; then
    [[ "$1" =~ $HW_BR_LOOSE_T ]] && { HW_F_TIGHT=1 HW_F_BROAD=1; }
    [[ "$1" =~ $HW_BR_LOOSE_B ]] && HW_F_BROAD=1
  fi
  return 0
}
# hw_moves_base <base>: does a view of the line move or delete the base branch?
hw_moves_base() {
  hw_vmatch "${HW_C}${HW_GITX}branch[[:space:]]+[^;&|]*-[a-zA-Z]*[fdDmM][a-zA-Z]*[[:space:]]+([^;&|]*[[:space:]])?${1}${HW_E}|${HW_C}${HW_GITX}(switch|checkout)[[:space:]]+-[CB][[:space:]]+${1}${HW_E}"
}
# hw_cd_targets <command>: HW_CDN is the number of cd-like commands (cd, pushd, popd, with builtin/command/\ in front) in
# command position, HW_CDT their first non-option word, "" when there is none. Returns 1 when the line can't be read.
hw_cd_targets() {
  local ms m x
  HW_CDN=0 HW_CDT=()
  ms=$(grep -oE -- "$HW_CD_RE" <<<"$1"); (( $? <= 1 )) || return 1
  while IFS= read -r m; do
    [[ -n "$m" ]] || continue
    HW_CDN=$((HW_CDN + 1)); (( HW_CDN <= HW_CD_CAP )) || return 1
    if ! [[ "$m" =~ (^|[^[:alnum:]_./-])(cd|pushd|popd)(.*)$ ]]; then HW_CDT+=(""); continue; fi
    if [[ "${BASH_REMATCH[2]}" == popd ]] || ! hw_words "${BASH_REMATCH[3]}"; then HW_CDT+=(""); continue; fi
    x=""
    for m in "${HW_W[@]+"${HW_W[@]}"}"; do case "$m" in --|-[A-Za-z@]*) ;; *) x=$m; break ;; esac; done
    HW_CDT+=("$x")
  done <<<"$ms"
  return 0
}
# hw_git_dirs <command>: HW_GD is "<D|G>|<word>" for each git -C, --work-tree (D: a directory) and --git-dir (G: a git
# directory) word, and GIT_WORK_TREE and GIT_DIR. Returns 1 when the line can't be read, or one git has two -C.
hw_git_dirs() {
  local ms m i w nc gd
  HW_GD=() HW_GN=0 HW_GNDIR=0
  ms=$(grep -oE -- "$HW_GIT_OPTS_RE" <<<"$1"); (( $? <= 1 )) || return 1
  while IFS= read -r m; do
    [[ -n "$m" ]] || continue
    (( ${#m} < 2000 )) || return 1
    [[ "$m" == git* ]] || m=${m#?}
    hw_words "$m" || return 1
    nc=0 gd=0; HW_GN=$((HW_GN + 1))
    for (( i = 1; i < ${#HW_W[@]}; i++ )); do
      w=${HW_W[i]}
      case "$w" in
        -C) nc=$((nc + 1)); HW_GD+=("D|${HW_W[i+1]-}"); i=$((i + 1)) ;;
        -c) i=$((i + 1)) ;;
        --git-dir=*) gd=1; HW_GD+=("G|${w#*=}") ;;
        --git-dir) gd=1; HW_GD+=("G|${HW_W[i+1]-}"); i=$((i + 1)) ;;
        --work-tree=*) HW_GD+=("D|${w#*=}") ;;
        --work-tree) HW_GD+=("D|${HW_W[i+1]-}"); i=$((i + 1)) ;;
      esac
    done
    (( nc < 2 )) || return 1
    (( nc + gd > 0 )) && HW_GNDIR=$((HW_GNDIR + 1))
  done <<<"$ms"
  ms=$(grep -oE -- "GIT_(DIR|WORK_TREE)=(\"[^\"]*\"|'[^']*'|[^[:space:];&|)\"']*)" <<<"$1"); (( $? <= 1 )) || return 1
  while IFS= read -r m; do
    [[ -n "$m" ]] || continue
    hw_words "${m#*=}" || return 1
    if [[ "$m" == GIT_DIR=* ]]; then HW_GD+=("G|${HW_W[0]-}"); else HW_GD+=("D|${HW_W[0]-}"); fi
  done <<<"$ms"
  return 0
}
# hw_cand_path <word> <base dir>: sets HW_P to the existing directory the word names (absolute, or under <base dir>), or
# returns 1: empty, `-`, an option, a glob, a $, a backtick, a ~, a backslash and the like name no one directory.
hw_cand_path() {
  local t=$1
  [[ -n "$t" && "$t" != -* && "$t" != \~* ]] || return 1
  case "$t" in
    *'$'*|*'`'*|*'\'*|*'*'*|*'?'*|*'['*|*'{'*|*'('*|*')'*|*'<'*|*'>'*|*'!'*|*'#'*|*';'*|*'&'*|*'|'*|*$'\n'*) return 1 ;;
  esac
  [[ "$t" == /* ]] || t="$2/$t"
  [[ -d "$t" ]] || return 1
  HW_P=$t
}

# hw_base_verdict <command> <cwd>: prints why and returns 0 when the command could change the base branch of a run
# (HW_RUN_MAINS) in any directory it could act in; returns 1 when it can't.
hw_base_verdict() {
  local cmd=$1 cwd=$2 t e k w b main r c i base exempt=0 found n
  local -a bases=() cands=() ckind=() cpath=() ccd=() chead=() rrepo=() rcd=() rbase=()
  hw_git_flags "$cmd"
  (( HW_F_BROAD )) || return 1
  if (( ${#cmd} > HW_CMD_MAX )); then printf 'a command over %s characters is past the guard'"'"'s size limit\n' "$HW_CMD_MAX"; return 0; fi
  # Where it runs can't be known, or can't be tied to a short list of directories.
  hw_mask "$cmd"  # prose in quotes is not read below; HW_M is the line itself when it can't be masked
  if [[ "$HW_M" == *CDPATH* ]] || grep -Eq -- "$HW_EVAL_RE" <<<"$HW_M" || grep -Eq -- "$HW_ENVC_RE" <<<"$HW_M"; then
    printf "an eval, CDPATH or env -C before a git command that changes a branch: where it runs can't be listed, so it can't be checked against the base branch\n"; return 0
  fi
  if ! hw_cd_targets "$HW_M"; then
    printf "a cd the guard can't read before a git command that changes a branch, so where it runs can't be checked against the base branch\n"; return 0
  fi
  if (( HW_CDN >= 2 )); then
    printf "two or more cd-like commands (cd, pushd, popd) before a git command that changes a branch: where it runs can't be attributed to one directory, so it can't be checked against the base branch\n"; return 0
  fi
  # A line that starts with one plain cd and goes on with one plain command runs it in that directory alone (a cd that fails
  # stops the && and ; reads an existing directory). Anything else runs in the cwd or the cd's target.
  t=${HW_CDT[0]-}
  if (( HW_CDN == 1 )) && hw_split_cd "$cmd" && hw_simple_command "$HW_CD_REST"; then exempt=1; t=$HW_CD_DIR; fi
  (( exempt )) || bases+=("$cwd")
  if (( HW_CDN == 1 )); then
    if ! hw_cand_path "$t" "$cwd"; then
      printf "the directory a cd goes to (%s) can't be resolved to one existing directory, so a git command that changes a branch can't be checked against the base branch\n" "$t"; return 0
    fi
    bases+=("$HW_P")
  fi
  if ! hw_git_dirs "$HW_M"; then
    printf "a git -C, --git-dir or --work-tree the guard can't read (or two -C in one command) before a git command that changes a branch, so where it runs can't be checked against the base branch\n"; return 0
  fi
  # The cwd and the cd's target are where git acts unless every git word in the line names its own directory (-C or
  # --git-dir). A git word that doesn't (or that is prose: a message naming git) keeps them. A relative -C is read from each.
  if (( HW_GN == 0 || HW_GN != HW_GNDIR )); then for b in "${bases[@]}"; do cands+=("D|$b"); done; fi
  for e in "${HW_GD[@]+"${HW_GD[@]}"}"; do
    k=${e%%|*}; w=${e#*|}; found=0
    for b in "${bases[@]}"; do hw_cand_path "$w" "$b" && { cands+=("$k|$HW_P"); found=1; }; done
    if (( ! found )); then
      printf "a directory (%s) named for git can't be resolved to an existing one, so a git command that changes a branch can't be checked against the base branch\n" "$w"; return 0
    fi
    (( ${#cands[@]} <= 4 * HW_CD_CAP )) || break
  done
  # One entry per directory, and not too many.
  for e in "${cands[@]}"; do
    found=0; for k in "${cpath[@]+"${cpath[@]}"}"; do [[ "$k" == "${e#*|}" ]] && found=1; done
    if (( ! found )); then ckind+=("${e%%|*}"); cpath+=("${e#*|}"); fi
  done
  if (( ${#cpath[@]} > HW_CD_CAP )); then
    printf "a command that could act in %s directories (at most %s are checked) before a git command that changes a branch, so it can't be checked against the base branch\n" "${#cpath[@]}" "$HW_CD_CAP"; return 0
  fi
  for i in "${!cpath[@]}"; do
    if [[ "${ckind[i]}" == G ]]; then
      c=$(git --git-dir="${cpath[i]}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || c=""
      b=$(git --git-dir="${cpath[i]}" symbolic-ref --short -q HEAD 2>/dev/null) || b=""
    else
      c=$(git -C "${cpath[i]}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || c=""
      b=$(git -C "${cpath[i]}" symbolic-ref --short -q HEAD 2>/dev/null) || b=""
    fi
    ccd+=("$c"); chead+=("$b")
  done
  # No run found (neither CLAUDE_PROJECT_DIR nor the cwd is in one): as before the run's repos were read, any directory on
  # the base branch of the kit's config, which is the cwd's main checkout's, or in a workspace each repo's, is refused.
  if (( ! ${HW_RUN_FOUND:-1} )); then
    main=${HW_RUN_MAINS[0]}
    if ! kc_multi; then base=$(base_branch "$main"); fi
    for i in "${!cpath[@]}"; do
      if kc_multi; then
        if [[ "${ckind[i]}" == G ]]; then r=${ccd[i]%/.git}; else r=$(repo_root "${cpath[i]}") || r=""; fi
        [[ -n "$r" ]] || continue
        base=$(base_branch "$r" "$main")
      fi
      [[ -n "$base" ]] || continue
      if hw_moves_base "$base"; then printf 'moving or deleting the base branch (%s)\n' "$base"; return 0; fi
      if (( HW_F_TIGHT )) && [[ "${chead[i]}" == "$base" ]]; then
        printf 'changing the base branch (%s): commit and merge on %s<slug> or a task branch\n' "$base" "$HW_PREFIX"; return 0
      fi
    done
    return 1
  fi
  # Each run: its repos' git directories (one that can't be read refuses), and each one's base branch.
  for main in "${HW_RUN_MAINS[@]}"; do
    rrepo=() rcd=() rbase=()
    r=$(kc_repos "$main" 2>/dev/null) || true  # its status is its last glob's: a repo it lists that can't be read refuses below
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      c=$(git -C "$e" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && [[ -n "$c" ]] \
        || { printf "the run's git directory (%s) can't be read, so a commit can't be checked against the base branch\n" "$e"; return 0; }
      if kc_multi; then base=$(base_branch "$e" "$main"); else base=$(base_branch "$main"); fi
      rrepo+=("$e") rcd+=("$c") rbase+=("$base")
      if [[ -n "$base" ]] && hw_moves_base "$base"; then printf 'moving or deleting the base branch (%s)\n' "$base"; return 0; fi
    done <<<"$r"
    (( HW_F_TIGHT )) || continue
    for i in "${!cpath[@]}"; do
      [[ -n "${ccd[i]}" ]] || continue
      for n in "${!rcd[@]}"; do
        [[ "${ccd[i]}" == "${rcd[n]}" && -n "${rbase[n]}" && "${chead[i]}" == "${rbase[n]}" ]] || continue
        printf 'changing the base branch (%s): commit and merge on %s<slug> or a task branch\n' "${rbase[n]}" "$HW_PREFIX"; return 0
      done
    done
  done
  return 1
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
