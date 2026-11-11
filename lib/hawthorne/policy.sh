# shellcheck shell=bash
# shellcheck disable=SC1003  # a lone backslash in single quotes, on purpose
# Hawthorne's command policy, shared by the run's two hooks and the overlay checks.
# Like guard-bash.sh this reads command text, so it is a tripwire and not a boundary: a script that
# pushes from inside can't be seen here. The sandbox's network rules and the end-of-run ref checks cover that.

# Command position: the start of a command, after a separator or a wrapper, or inside `bash -c '...'`.
# A message that merely mentions a command (git commit -m "before git push") is not in command position.
HW_Q="[\"']?"
HW_C="(^|[;&|(\`{][[:space:]]*|(^|[[:space:]])(sudo|env|command|exec|eval|xargs|time|nohup|timeout[[:space:]]+[0-9a-z.]+|npx|bunx|pnpm[[:space:]]+(dlx|exec)|yarn[[:space:]]+dlx)[[:space:]]+${HW_Q}|(^|[[:space:]])-[a-z]*c[[:space:]]+${HW_Q}|(^|[[:space:]])[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)"
HW_E="([[:space:];&|)\"'\`]|\$)"  # the command ends: a space, a separator, a closing quote from bash -c '...'
# git with its global options: git -C dir, git -c a=b, git --git-dir=x
HW_GIT='git([[:space:]]+(-[cC][[:space:]]+[^[:space:]]+|--[a-z-]+(=[^[:space:]]+)?))*[[:space:]]+'

# What a run must never do, whatever the overlay says. "label|ERE": the ERE may itself contain |.
HW_FORBIDDEN=(
  "pushing|${HW_C}${HW_GIT}push${HW_E}"
  "pulling (it changes the branch from a remote)|${HW_C}${HW_GIT}pull${HW_E}"
  "changing git config, remotes or raw refs|${HW_C}${HW_GIT}(config|remote|update-ref|filter-branch|replace)${HW_E}"
  "skipping git hooks|(^|[[:space:]])--no-verify${HW_E}|core\\.hooksPath|${HW_C}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]-[a-zA-Z]*n[a-zA-Z]*${HW_E}"
  "amending a commit|${HW_C}${HW_GIT}commit([[:space:]]+[^;&|]*)?[[:space:]]--amend${HW_E}"
  "opening or changing a PR or CR|${HW_C}(gh|glab|hub|cr)${HW_E}"
  "changing a Brazil workspace|${HW_C}brazil[[:space:]]+(ws|workspace)${HW_E}"
  "AWS commands|${HW_C}aws${HW_E}"
  "deploying|${HW_C}(vercel|netlify|railway|firebase|fly|flyctl|wrangler|heroku|supabase|serverless|sls|cdk|sam|pulumi|terraform|kubectl|helm|ansible-playbook)${HW_E}"
  "publishing|${HW_C}(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish${HW_E}|${HW_C}(twine|gem[[:space:]]+push|cargo[[:space:]]+publish|docker[[:space:]]+push)${HW_E}"
  "a package script that deploys or publishes|${HW_C}(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+[^[:space:]]*(deploy|publish|release|promote)[^[:space:]]*${HW_E}"
  "starting another Claude session|${HW_C}claude${HW_E}"
  "turning off permissions or the sandbox|--dangerously-skip-permissions|--allow-dangerously-skip-permissions|dangerouslyDisableSandbox"
  "skipping the verify gate or its scanners|AGENT_SKIP_VERIFY_GATE|AGENT_VERIFY_SKIP"
  "the user's own Hawthorne commands|${HW_C}hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)${HW_E}"
  "the user's own status marks|${HW_C}kit-status[[:space:]]+mark${HW_E}"
  "answering a decision as the user (use hawthorne decide)|${HW_C}kit-status[[:space:]]+decision[[:space:]]+answer${HW_E}"
  "changing the run's controls, the kit's config or git hooks|(>|tee[[:space:]]|rm[[:space:]]|mv[[:space:]]|cp[[:space:]]|touch[[:space:]]|ln[[:space:]]|chmod[[:space:]]|truncate[[:space:]]|sed[[:space:]]+-i)[^;&|]*(\\.agent/(hawthorne/|allow-|deny-|verify\\.local)|\\.kit/|\\.githooks/|\\.claude/settings)"
)

hw_forbidden() {  # hw_forbidden <command>: prints why and returns 0 when a run must never do it
  local r ere line
  # In-process, line by line (^ means the start of a line, as in grep): this runs on every Bash call.
  while IFS= read -r line || [[ -n "$line" ]]; do
    for r in "${HW_FORBIDDEN[@]}"; do
      ere=${r#*|}
      if [[ "$line" =~ $ere ]]; then printf '%s\n' "${r%%|*}"; return 0; fi
    done
  done <<<"$1"
  return 1
}

hw_touches_base() {  # hw_touches_base <command> <cwd> <base branch>: prints why when it would change the base branch
  local cmd=$1 cwd=$2 base=$3 dir b
  [[ -n "$base" ]] || return 1
  if grep -Eq -- "${HW_C}${HW_GIT}branch[[:space:]]+[^;&|]*-[a-zA-Z]*[fdDmM][a-zA-Z]*[[:space:]]+([^;&|]*[[:space:]])?${base}${HW_E}|${HW_C}${HW_GIT}(switch|checkout)[[:space:]]+-[CB][[:space:]]+${base}${HW_E}" <<<"$cmd"; then
    printf 'moving or deleting the base branch (%s)\n' "$base"; return 0
  fi
  grep -Eq -- "${HW_C}${HW_GIT}(merge|rebase|commit|cherry-pick|revert|am|reset)${HW_E}" <<<"$cmd" || return 1
  dir=$(sed -nE 's/.*(^|[[:space:]])git[[:space:]]+-C[[:space:]]+([^[:space:]]+).*/\2/p' <<<"$cmd" | head -n1)
  dir=${dir%\"}; dir=${dir#\"}; dir=${dir%\'}; dir=${dir#\'}
  [[ -n "$dir" && "$dir" != /* ]] && dir="$cwd/$dir"
  b=$(git -C "${dir:-$cwd}" symbolic-ref --short -q HEAD 2>/dev/null) || return 1
  if [[ "$b" == "$base" ]]; then printf 'changing the base branch (%s): commit and merge on ship/<slug> or a task branch\n' "$base"; return 0; fi
  return 1
}

# One plain command and nothing else: no separators, substitutions, redirects or globs. Quotes are honoured,
# so a commit message can hold ; and &. Anything unusual is refused: this runs with nobody watching.
hw_simple_command() {
  local s=$1 i c q="" n=${#1}
  [[ -n "$s" ]] || return 1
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
