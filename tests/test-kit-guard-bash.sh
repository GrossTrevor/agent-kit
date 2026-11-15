#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and literal commands
# core-hooks T6 (R3, R26-R31a, R32-R36, R38): the shell guard, hooks/kit-guard-bash.sh, driven as Claude Code drives a
# PreToolUse Bash hook: a JSON payload on stdin (built with jq -n --arg from lines read here), then its exit code (0 lets
# the command go ahead, 2 blocks it) and its stderr.
# - Parity (R3): a $WORK copy of the web mock with design.md's eight GUARD_PROD_RULES lines appended decides a fixed
#   table of synthetic commands exactly as the web kit's guard-bash.sh:18-109 does. The answers below were pinned by
#   reading that file; the test never runs the web kit.
# - On both mocks (tests/mocks/web, tests/mocks/workspace), tasks.md T6's list: built-in and kit production rules,
#   databases (URLs, -h, destructive tools against DATABASE_URL from the env or a synthetic env file), env-file reads and
#   their exceptions (KR_ENV_EXEMPT from REPO_CONFIG), deny and allow lists (global, repo, workspace root, worktree's main
#   checkout), the snapshot rule and its override, and the action-script rule (D-3: running one refuses everywhere and
#   no allow line exempts it; cat, less and ls are allowed).
# - Fail closed (R33-R36, R38): not JSON, jq or git missing, no adapter, a bad adapter line, a library that won't load,
#   a bash error, a broken GUARD_* entry, a broken policy line: each turns the allowed case into a block.
# Every command lives in a here-document in this file; nothing here is ever run, only handed to the hook as text.
# Synthetic data only: made-up hosts (db.example.invalid, mockhost, wsctl), URLs with a user and no password, and env
# files created under $WORK at test time. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
HOOK="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
# The guard reads these from the environment (DATABASE_URL) or lets them win in cfg_get: keep the caller's out of it.
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
cd "$WORK" || exit 2

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out="$HOOK"; bad "hooks/kit-guard-bash.sh exists and is executable"; fi

# ---- Driving the hook ----------------------------------------------------------------------------------------------
# Globals: A (KIT_ADAPTER), H (the hook script), HENV (extra environment), PCWD (the payload's cwd and the hook's dir).
A="$WEB_A" H="$HOOK" PCWD="$WORK" hrc=0 sout=""
HENV=()
hook() {  # hook <dir> <raw stdin>: stderr in $out, stdout in $sout, exit in $hrc
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "${HENV[@]}" "$H" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n%s\n' "$2" "$hrc" "$out" "$sout"; fi
  return 0
}
bpay() {  # bpay <command> <cwd>: the PreToolUse payload Claude Code sends for Bash
  jq -n --arg c "$1" --arg cwd "$2" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
try() {  # try <label> <exit code> <command> [cwd]
  local d=${4:-$PCWD}
  hook "$d" "$(bpay "$3" "$d")"; hcode "$1: $3" "$2"
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasi() { if grep -qiF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text, any case: $2)"; fi; }
ends_health() {  # the refusal names its cause and ends with kit-info health (R33)
  local last=${out##*$'\n'}
  if [[ "$last" == *"kit-info health" ]]; then ok; else bad "$1: the message ends with kit-info health"; fi
}
# table <tag> [cwd]: runs every "<exit> <command>" line on stdin.
table() {
  local tag=$1 d=${2:-$PCWD} want cmd n=0
  while read -r want cmd; do
    [[ -z "$want" || "$want" == '#'* ]] && continue
    n=$((n + 1))
    hook "$d" "$(bpay "$cmd" "$d")"; hcode "$tag #$n: $cmd" "$want"
    if [[ "$want" == 2 ]]; then
      if [[ "$out" == "Blocked by $KN guard: "* ]]; then ok; else bad "$tag #$n: the message starts 'Blocked by $KN guard: '"; fi
    elif [[ -n "$sout" ]]; then out="stdout: $sout"; bad "$tag #$n: an allowed command prints nothing on stdout"
    else ok
    fi
  done
  TABLE_N=$n
}

# ==== Parity with the web kit (R3) ===================================================================================
# The eight lines design.md says MIGRATION.md carries, appended to a copy of the web mock.
PA="$WORK/kits/parity/kit/adapter.conf"
mkdir -p "${PA%/*}"; cp "$WEB_A" "$PA"
cat >>"$PA" <<'EIGHT'
GUARD_PROD_RULES=Vercel production deploy|re:@START@vercel([[:space:]][^|;&]*)?[[:space:]](--prod|--production|promote|rollback|alias|remove|rm)@END@
GUARD_PROD_RULES=Netlify production deploy|re:@START@netlify[[:space:]]+deploy[^|;&]*--prod
GUARD_PROD_RULES=Railway deploy or change|re:@START@railway[[:space:]]+(up|redeploy|down|delete|variables[[:space:]]+(set|delete)|volume[[:space:]]+delete)@END@
GUARD_PROD_RULES=Firebase deploy|re:@START@firebase[[:space:]]+(deploy|functions:delete|firestore:delete|database:remove)@END@
GUARD_PROD_RULES=Fly.io deploy or change|re:@START@(fly|flyctl)[[:space:]]+(deploy|destroy|apps[[:space:]]+destroy|secrets[[:space:]]+(set|unset)|scale|releases[[:space:]]+rollback)@END@
GUARD_PROD_RULES=Cloudflare deploy|re:@START@wrangler[[:space:]]+(deploy|publish|delete|rollback|versions[[:space:]]+deploy|secret[[:space:]]+(put|delete))@END@
GUARD_PROD_RULES=Heroku change|re:@START@heroku[[:space:]]+(releases:rollback|ps:scale|config:(set|unset)|pg:reset|apps:destroy)@END@|git[[:space:]]+push[^|;&]*[[:space:]]heroku@END@
GUARD_PROD_RULES=Supabase remote change|re:@START@supabase[[:space:]]+(db[[:space:]]+push|db[[:space:]]+reset[^|;&]*--linked|functions[[:space:]]+deploy|secrets[[:space:]]+(set|unset)|projects[[:space:]]+delete)@END@
EIGHT
PR="$WORK/parity/repo"
new_git "$PR" main; mkdir -p "$PR/.kit"; printf 'BASE_BRANCH=main\n' >"$PR/.kit/mock.conf"
A="$PA" PCWD="$PR" KN=mock-web-kit
# Run in a kit-enabled repo with no policy files, no env files, no override and DATABASE_URL unset: only the rules the
# web kit and the core share decide. Each answer is what guard-bash.sh:18-109 gives (section in brackets).
table parity <<'PARITY'
# [1] production rules
2 vercel --prod
0 vercel deploy
2 npx vercel deploy --prod
2 pnpm dlx vercel --prod
2 vercel promote https://preview.example.invalid
2 netlify deploy --prod --dir dist
0 netlify deploy --dir dist
2 railway up
0 railway status
2 firebase deploy --only hosting
0 firebase emulators:start
2 fly deploy
2 flyctl secrets set KEY=synthetic
0 fly status
2 wrangler deploy
2 bunx wrangler publish
0 wrangler dev
2 heroku config:set KEY=synthetic
2 git push heroku main
0 git push origin main
2 supabase db push
0 supabase db reset
2 supabase db reset --linked
2 npx prisma migrate deploy
0 prisma migrate status
2 npm publish
2 pnpm publish --access public
2 yarn npm publish
0 npm pack
2 gh release create v1.0.0
0 gh release list
2 echo done && npm publish
0 git commit -m "docs: explain npm publish"
2 git commit -m "run vercel --prod later"
0 echo vercel
# [2] databases
2 psql postgres://app@db.example.invalid/app -c 'select 1'
0 psql postgres://app@localhost:5432/app
0 psql postgresql://app@db/app
2 psql -h db.example.invalid -U app app
0 psql -h localhost -U app app
0 pg_dump --host=127.0.0.1 app
2 mysql -h mysql.example.invalid app
0 redis-cli -h 127.0.0.1 ping
2 DATABASE_URL=postgres://app@example.invalid/app npx prisma migrate reset
0 npx prisma migrate reset --force
0 npx prisma db push
2 mongosh mongodb+srv://app@cluster.example.invalid/app
2 redis-cli -u rediss://app@cache.example.invalid:6380
0 curl https://example.invalid/postgres
# [3] env files
2 cat .env
2 cat .env.local
0 cat .env.example
2 grep DATABASE_URL apps/web/.env.production
2 cat keys.env
2 cat config/prod.env
0 test -f .env && echo present
0 [ -f .env ] || cp .env.example .env
0 cp .env.example .env
2 cp .env .env.backup
2 source .env
0 echo "see .env.sample"
0 ls -la .envrc
# [6] snapshot rewrites (kit-enabled, no override)
2 npx vitest run -u
0 npx vitest run
2 pnpm test -- -u
2 npx playwright test --update-snapshots
2 jest --updateSnapshot
0 npx jest --coverage
0 npm run test
# plain commands
0 ls -la
0 git status
0 npm run build
PARITY
if (( TABLE_N >= 40 )); then ok; else out="$TABLE_N commands"; bad "parity: the pinned table has at least 40 commands"; fi
hook "$PR" "$(bpay 'vercel --prod' "$PR")"
hasf "parity R26: the message is the web kit's, with the rule's label" "Blocked by mock-web-kit guard: Vercel production deploy — agents never deploy, promote, publish or migrate production."
hook "$PR" "$(bpay 'npm publish' "$PR")"; hasf "parity R26: the built-in publish rule's label" "guard: Package publish — "
hook "$PR" "$(bpay 'npx prisma migrate deploy' "$PR")"; hasf "parity R26: the built-in migration rule's label" "guard: Production migration — "
hook "$PR" "$(bpay 'psql -h db.example.invalid app' "$PR")"; hasf "parity R27: names the host" "db.example.invalid"
# The web mock alone (without the eight lines) has no hosting rules: they are the kit's, not the core's (D-10).
A="$WEB_A"; try "web mock R26: without the eight lines the core has no hosting rule" 0 'vercel --prod'
A="$PA"
# The web kit hard-codes verify(.local).env; the core takes those names from REPO_CONFIG (design.md, shell guard 6).
PE="$WORK/kits/parity-env/kit/adapter.conf"
mkdir -p "${PE%/*}"; cp "$PA" "$PE"
printf 'REPO_CONFIG=.kit/verify.env\nREPO_CONFIG=.agent/verify.local.env\n' >>"$PE"
A="$PE"
try "parity R29: a REPO_CONFIG file ending in .env is the kit's config, not a secret" 0 'cat .kit/verify.env'
try "parity R29: and the local one" 0 'grep BASE_BRANCH .agent/verify.local.env'
try "parity R29: KR_ENV_EXEMPT is file names, so another directory's copy counts too" 0 'cat apps/web/.kit/verify.env'
try "parity R29: another named env file still blocks" 2 'cat .kit/other.env'
try "parity R29: a real env file next to it still blocks" 2 'cat .kit/verify.env .env'
A="$WEB_A"
try "web mock R29: the web mock's REPO_CONFIG has no .env names, so verify.env isn't exempt" 2 'cat .kit/verify.env'
try "web mock R29: the mock's own config file is allowed" 0 'cat .kit/mock.conf'

# ==== The cases every mock shares ====================================================================================
# common <tag>: needs A, KN, PCWD (a dir in the kit-enabled repo), R (that repo), CR (where config and policy files live:
# the repo, or the workspace root), C (the config dir under it), CFGTXT, PRODCMD (this mock's GUARD_PROD_RULES entry),
# OTHERPROD (the other mock's), AD (this mock's ACTIONS_DIR), OAD (the other mock's).
common() {
  local tag=$1 al="$CR/$C/allow-commands" dl="$CR/$C/deny-commands" s
  # R26: built-in production rules and the mock's own entry; the other mock's entry isn't a rule here.
  try "$tag R26: built-in publish" 2 'npm publish'
  try "$tag R26: built-in release" 2 'gh release create v2'
  try "$tag R26: built-in production migration" 2 'npx prisma migrate deploy'
  try "$tag R26: the mock's GUARD_PROD_RULES entry" 2 "$PRODCMD"
  try "$tag R26: the other mock's entry isn't a rule here" 0 "$OTHERPROD"
  try "$tag R26: no hosting rule unless the kit adds it" 0 'vercel --prod'
  try "$tag R26: a mention inside a quoted message is allowed where the web kit allows it" 0 'git commit -m "note: npm publish"'
  hook "$PCWD" "$(bpay 'npm publish' "$PCWD")"
  hasf "$tag R26: the message names the kit and the label" "Blocked by $KN guard: Package publish — "

  # R27/R28: databases.
  try "$tag R27: a non-local database URL" 2 'psql postgres://app@db.example.invalid/app'
  try "$tag R27: a local one" 0 'psql postgres://app@127.0.0.1/app'
  try "$tag R27: a built-in local name" 0 'psql postgres://app@host.docker.internal/app'
  try "$tag R27: psql -h with a non-local host" 2 'psql -h db.example.invalid app'
  try "$tag R27: --host= form" 2 'pg_dump --host=db.example.invalid app'
  for s in 'npx prisma migrate reset' 'npx prisma migrate dev' 'npx prisma db push' 'npx prisma db execute --file x.sql' \
           'npx drizzle-kit push' 'npx drizzle-kit drop' 'npx knex migrate:latest' 'npx sequelize db:seed' \
           'npx typeorm schema:drop'; do
    HENV=(DATABASE_URL=postgres://app@db.example.invalid/app); try "$tag R28: built-in destructive tool, DATABASE_URL non-local" 2 "$s"
    HENV=(DATABASE_URL=postgres://app@localhost/app); try "$tag R28: built-in destructive tool, DATABASE_URL local" 0 "$s"
  done
  HENV=(DATABASE_URL=postgres://app@db.example.invalid/app)
  hook "$PCWD" "$(bpay 'npx drizzle-kit push' "$PCWD")"; hasf "$tag R28: the message names the host" "db.example.invalid"
  try "$tag R28: a non-destructive command with the same DATABASE_URL" 0 'npx drizzle-kit studio'
  HENV=()
  try "$tag R28: no database anywhere" 0 'npx prisma migrate reset'
  # A synthetic env file in the repo root gives the database (R28: the first URL line of .env.local or .env).
  printf 'DATABASE_URL=postgres://app@db.example.invalid/app\n' >"$R/.env"
  try "$tag R28: DATABASE_URL from a synthetic env file, non-local" 2 'npx prisma migrate reset'
  printf 'export DIRECT_URL=postgres://app@localhost/app\n' >"$R/.env.local"
  try "$tag R28: .env.local comes first, and it is local" 0 'npx prisma migrate reset'
  rm -f "$R/.env" "$R/.env.local"

  # R29: env files.
  try "$tag R29: cat .env" 2 'cat .env'
  try "$tag R29: .env.example" 0 'cat .env.example'
  try "$tag R29: .env.template" 0 'cat .env.template'
  try "$tag R29: .env.defaults" 0 'diff .env.defaults .env.sample'
  try "$tag R29: an existence test" 0 'test -f .env'
  try "$tag R29: [[ ! -e ]]" 0 '[[ ! -e app/.env ]] && echo missing'
  try "$tag R29: cp <template> .env" 0 'cp .env.example .env'
  try "$tag R29: cp <template> .env.local" 0 'cp .env.sample .env.local'
  try "$tag R29: the mock's own config file" 0 "cat $C/${CFGNAME}"

  # R30, R32: deny lists; allow lists exempt production, database and env rules but not deny lines.
  mkdir -p "$HOME/.config/$KN" "$CR/$C"
  printf '^mockctl[[:space:]]+wipe\n' >"$HOME/.config/$KN/deny-commands"
  try "$tag R30: a global deny line blocks in the repo" 2 'mockctl wipe all'
  hasf "$tag R30: the message names the deny list" "deny list"
  try "$tag R30: a global deny line blocks outside any repo" 2 'mockctl wipe all' "$WORK/nowhere"
  try "$tag R30: and in a repo the kit isn't on in" 2 'mockctl wipe all' "$PLAIN"
  printf '^mockctl[[:space:]]+drop\n' >"$dl"
  try "$tag R30: a repo deny line ($C/deny-commands) blocks in the kit-enabled repo" 2 'mockctl drop x'
  try "$tag R30: but not outside it" 0 'mockctl drop x' "$WORK/nowhere"
  mkdir -p "$PLAIN/$C"; printf '^mockctl[[:space:]]+drop\n' >"$PLAIN/$C/deny-commands"
  try "$tag R30: a repo the kit isn't on in doesn't apply its deny list" 0 'mockctl drop x' "$PLAIN"
  rm -f "$dl"; mkdir -p "$R/.agent"; printf '^mockctl[[:space:]]+drop\n' >"$R/.agent/deny-commands"
  try "$tag R30: .agent/deny-commands in the repo" 2 'mockctl drop x'
  rm -f "$R/.agent/deny-commands"
  try "$tag R30: with the repo lines gone it passes" 0 'mockctl drop x'
  printf '^mockctl[[:space:]]+drop\n' >"$dl"; printf 'mockctl\n' >"$al"
  try "$tag R30: an allow-commands line doesn't exempt a deny line" 2 'mockctl drop x'
  rm -f "$dl"
  printf -- '--dry-run$\n' >"$al"
  try "$tag R26: an allow-commands line exempts a production rule" 0 'npm publish --dry-run'
  try "$tag R26: and the mock's entry" 0 "$PRODCMD --dry-run"
  try "$tag R26: only where it matches" 2 'npm publish'
  printf '^cat \\.env$\n^psql -h db\\.example\\.invalid\n' >"$al"
  try "$tag R29: an allow-commands line exempts an env read" 0 'cat .env'
  try "$tag R27: and a database host" 0 'psql -h db.example.invalid app'
  printf 'vitest\n' >"$al"
  try "$tag R31: an allow-commands line doesn't exempt the snapshot rule" 2 'npx vitest -u'
  rm -f "$al" "$HOME/.config/$KN/deny-commands" "$PLAIN/$C/deny-commands"

  # R31: snapshot rewrites, in the kit-enabled repo only, unless the override exists.
  try "$tag R31: the built-in snapshot rule" 2 'npx vitest run -u'
  try "$tag R31: --update-snapshots" 2 'npx playwright test --update-snapshots'
  try "$tag R31: not in a repo the kit isn't on in" 0 'npx vitest run -u' "$PLAIN"
  try "$tag R31: not outside any repo" 0 'npx vitest run -u' "$WORK/nowhere"
  mkdir -p "$CR/.agent"; : >"$CR/.agent/allow-test-edits"
  try "$tag R31: .agent/allow-test-edits allows it" 0 'npx vitest run -u'
  rm -f "$CR/.agent/allow-test-edits"

  # R31a (D-3): running an action script refuses everywhere; reading one is allowed; no allow line exempts it.
  mkdir -p "$R/$AD" "$R/$OAD" "$WORK/nowhere/$AD"
  printf '#!/bin/sh\necho synthetic\n' >"$R/$AD/01-x.sh"; printf '#!/bin/sh\n' >"$R/$OAD/01-x.sh"
  for s in "bash $AD/01-x.sh" "sh $AD/01-x.sh" "source $AD/01-x.sh" ". $AD/01-x.sh" "$AD/01-x.sh" "./$AD/01-x.sh" \
           "$R/$AD/01-x.sh" "bash $R/$AD/01-x.sh" "sh -x $AD/01-x.sh" "echo go && bash $AD/01-x.sh" \
           "cd /; $R/$AD/01-x.sh" "true | sh $AD/02-y.sh"; do
    try "$tag R31a: running an action script" 2 "$s"
  done
  hook "$PCWD" "$(bpay "bash $AD/01-x.sh" "$PCWD")"
  hasf "$tag R31a: the message names the kit's guard" "Blocked by $KN guard: "
  hasi "$tag R31a: and says it is an action script" "action script"
  for s in "cat $AD/01-x.sh" "less $AD/01-x.sh" "ls $AD" "ls -l $AD/01-x.sh" "ls $AD/" "cat $R/$AD/01-x.sh" \
           "head -n 5 ./$AD/01-x.sh"; do
    try "$tag R31a: reading an action script is allowed" 0 "$s"
  done
  try "$tag R31a: the other mock's directory isn't this kit's ACTIONS_DIR" 0 "bash $OAD/01-x.sh"
  try "$tag R31a: everywhere, outside any repo too" 2 "bash $AD/01-x.sh" "$WORK/nowhere"
  try "$tag R31a: and in a repo the kit isn't on in" 2 "sh $AD/01-x.sh" "$PLAIN"
  mkdir -p "$CR/$C"; printf '01-x\\.sh\n%s\n' "$AD" >"$al"
  try "$tag R31a: an allow-commands line can't exempt it" 2 "bash $AD/01-x.sh"
  try "$tag R31a: nor the bare path" 2 "$AD/01-x.sh"
  mkdir -p "$HOME/.config/$KN"; printf '.*\n' >"$HOME/.config/$KN/allow-commands"
  try "$tag R31a: nor a global allow-everything line" 2 "source $AD/01-x.sh"
  rm -f "$al" "$HOME/.config/$KN/allow-commands"

  # R34: payloads.
  try "$tag: a plain command passes" 0 'ls -la'
  hook "$PCWD" '{"tool_name":"Edit","cwd":"/","tool_input":{"file_path":"/x.js","old_string":"a","new_string":"b"}}'
  hcode "$tag R34: a JSON payload with no command (another tool) passes" 0
  hook "$PCWD" 'not json at all'; hcode "$tag R34: a payload that isn't JSON blocks" 2
  hook "$PCWD" '{"tool_name":"Bash","tool_input":{"command":'; hcode "$tag R34: truncated JSON blocks" 2
}

# ---- Can't run, and broken patterns: each turns the allowed case into a block (R33-R36, R38) ------------------------
NOJQ="$WORK/path-nojq" NOGIT="$WORK/path-nogit"
mkpath() {  # mkpath <dir> <tool>: a PATH directory of symlinks to everything on PATH but <tool>
  local d f n; local -a ds fs; local -A seen=()
  mkdir -p "$1"; IFS=: read -ra ds <<<"$PATH"
  for d in "${ds[@]}"; do
    [[ -d "$d" ]] || continue
    fs=()
    for f in "$d"/*; do
      n=${f##*/}
      [[ "$n" == "$2" || -n "${seen[$n]:-}" || -d "$f" || ! -x "$f" ]] && continue
      seen[$n]=1; fs+=("$f")
    done
    (( ${#fs[@]} == 0 )) || ln -s -t "$1" "${fs[@]}"
  done
}
mkpath "$NOJQ" jq; mkpath "$NOGIT" git
run env PATH="$NOJQ" bash -c 'command -v jq || echo none'; eq "jq is hidden in the jq-less PATH" "$out" none
run env PATH="$NOGIT" bash -c 'command -v git || echo none'; eq "git is hidden in the git-less PATH" "$out" none
# Copies of the core, each broken one way: a library that won't load, and two bash errors in code every command runs.
for c in nolib exit3 unbound; do mkdir -p "$WORK/core-$c"; cp -r "$CORE/hooks" "$CORE/lib" "$WORK/core-$c/"; done
rm -f "$WORK/core-nolib/lib/kit-rules.sh"
printf '\nkr_compile() { exit 3; }\n' >>"$WORK/core-exit3/lib/kit-rules.sh"
printf '\nkr_compile() { : "$T6_NEVER_SET_ANYWHERE"; }\n' >>"$WORK/core-unbound/lib/kit-rules.sh"

# cant_run <tag>: `true` passes as it is, from PCWD and outside any repo; each cause below refuses it.
cant_run() {
  local tag=$1 good=$A k e f d="$WORK/kits/broken-$1/kit" p po
  mkdir -p "$d"
  p=$(bpay true "$PCWD") po=$(bpay true "$WORK/nowhere")
  hook "$PCWD" "$p"; hcode "$tag R38: the allowed case passes as it is" 0
  hook "$WORK/nowhere" "$po"; hcode "$tag R38: and outside any repo" 0
  HENV=(PATH="$NOJQ"); hook "$PCWD" "$p"; hcode "$tag R33: jq missing blocks" 2
  hasf "$tag: the jq refusal names jq" "jq"; ends_health "$tag: jq missing"
  hook "$WORK/nowhere" "$po"; hcode "$tag R33: jq missing blocks outside a repo too" 2
  HENV=(PATH="$NOGIT"); hook "$PCWD" "$p"; hcode "$tag R33: git missing blocks" 2
  hasf "$tag: the git refusal names git" "git"; ends_health "$tag: git missing"
  HENV=()
  A="$WORK/none/adapter.conf"; hook "$PCWD" "$p"; hcode "$tag R33: no adapter blocks" 2
  hasf "$tag: the refusal names the adapter" "adapter"; ends_health "$tag: no adapter"
  cp "$good" "$d/adapter.conf"; printf 'this line is not KEY=value\n' >>"$d/adapter.conf"
  A="$d/adapter.conf"; hook "$PCWD" "$p"; hcode "$tag R33: a bad adapter line blocks" 2
  hasf "$tag: the refusal quotes the bad line" "this line is not KEY=value"; ends_health "$tag: bad adapter line"
  A=$good
  H="$WORK/core-nolib/hooks/kit-guard-bash.sh"; hook "$PCWD" "$p"; hcode "$tag R33: a library that won't load blocks" 2
  hasf "$tag: the refusal names the library" "kit-rules.sh"; ends_health "$tag: library missing"
  H="$WORK/core-exit3/hooks/kit-guard-bash.sh"; hook "$PCWD" "$p"; hcode "$tag R33: a bash error (exit 3) inside the hook blocks" 2
  hasf "$tag: the trap names the exit code" "exit 3"; ends_health "$tag: exit 3"
  H="$WORK/core-unbound/hooks/kit-guard-bash.sh"; hook "$PCWD" "$p"; hcode "$tag R33: an unbound variable inside the hook blocks" 2
  ends_health "$tag: unbound variable"
  H=$HOOK
  # R35: a broken entry in each GUARD_* pattern key refuses every command, naming the key and the label.
  for k in 'GUARD_PROD_RULES=t6 broken prod|re:mockctl (unclosed' 'GUARD_SNAPSHOT_RULES=t6 no pipe here' \
           'GUARD_DESTRUCTIVE_DB=t6 bad kind|glob:mockorm*' 'GUARD_PROD_RULES=t6 bad cmd|cmd:mockctl (open'; do
    cp "$good" "$d/adapter.conf"; printf '%s\n' "$k" >>"$d/adapter.conf"
    A="$d/adapter.conf"; hook "$PCWD" "$p"; hcode "$tag R35: a broken entry refuses true ($k)" 2
    hasf "$tag R35: the message names the key" "${k%%=*}"
    e=${k#*=}; e=${e%%|*}; [[ "$k" == *'no pipe'* ]] || hasf "$tag R35: and the label" "$e"
    hook "$WORK/nowhere" "$po"; hcode "$tag R35: outside any repo too ($k)" 2
    A=$good
  done
  # R36: a line that isn't a valid ERE in any policy file the guard reads refuses every command, naming file and line.
  mkdir -p "$CR/$C" "$R/.agent" "$HOME/.config/$KN"
  for f in "$CR/$C/allow-commands" "$CR/$C/deny-commands" "$R/.agent/deny-commands" "$HOME/.config/$KN/deny-commands" \
           "$HOME/.config/$KN/allow-commands"; do
    printf '^mockctl[[:space:]]+fine\nmockctl (unclosed\n' >"$f"
    hook "$PCWD" "$p"; hcode "$tag R36: a broken line in $f refuses true" 2
    hasf "$tag R36: the message names the file and line" "$f:2"
    rm -f "$f"
  done
  printf 'mockctl [unclosed\n' >"$HOME/.config/$KN/deny-commands"
  hook "$WORK/nowhere" "$po"; hcode "$tag R36: a broken global line refuses outside any repo too" 2
  rm -f "$HOME/.config/$KN/deny-commands"
  hook "$PCWD" "$p"; hcode "$tag R38: and the allowed case passes again" 0
}

# ==== The web mock: one repo ========================================================================================
mkdir -p "$WORK/nowhere"
PLAIN="$WORK/plain"; new_git "$PLAIN" main
REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; CFGTXT='BASE_BRANCH=main'; printf '%s\n' "$CFGTXT" >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit  # so the linked worktree below has the marker too
A="$WEB_A" KN=mock-web-kit PCWD="$REPO" R="$REPO" CR="$REPO" C=.kit CFGNAME=mock.conf
PRODCMD='mockhost deploy --prod' OTHERPROD='wsctl release v1' AD=.agent/actions OAD=.agent/for-you
common web
try "web R26: mockhost deploy without --prod" 0 'mockhost deploy'
try "web R27: the mock's GUARD_LOCAL_DB_HOSTS name is local" 0 'psql postgres://app@devdb.mock/app'
try "web R27: and with -h" 0 'psql -h devdb.mock app'
printf '%s\nLOCAL_DB_HOSTS=dbbox.mock\n' "$CFGTXT" >"$REPO/.kit/mock.conf"
try "web R27: the repo's LOCAL_DB_HOSTS name is local" 0 'psql -h dbbox.mock app'
printf '%s\n' "$CFGTXT" >"$REPO/.kit/mock.conf"
try "web R27: without it, not" 2 'psql -h dbbox.mock app'
HENV=(DATABASE_URL=postgres://app@db.example.invalid/app)
try "web R28: the mock's GUARD_DESTRUCTIVE_DB entry" 2 'mockorm reset'
try "web R28: another mockorm subcommand isn't destructive" 0 'mockorm status'
HENV=()
try "web R31: the mock's GUARD_SNAPSHOT_RULES entry" 2 'mocktest --rebaseline'
try "web R31: the mock's entry only in the kit-enabled repo" 0 'mocktest --rebaseline' "$PLAIN"
# Outside any kit repo (design.md, shell guard 7-8): production, databases, env files and action scripts still apply.
try "web outside: production rules apply everywhere" 2 'npm publish' "$WORK/nowhere"
try "web outside: databases too" 2 'psql -h db.example.invalid app' "$WORK/nowhere"
try "web outside: env files too" 2 'cat .env' "$WORK/nowhere"
try "web outside: a plain command passes" 0 'ls' "$WORK/nowhere"
# A linked worktree: the main checkout's repo deny list applies (kit_policy_files' <m>).
WT="$WORK/web/wt"; git -C "$REPO" worktree add -q -b ship/wt "$WT" main
printf '^mockctl[[:space:]]+drop\n' >"$REPO/.kit/deny-commands"
try "web worktree R30: the main checkout's deny list applies" 2 'mockctl drop x' "$WT"
rm -f "$REPO/.kit/deny-commands"
try "web worktree R31a: action scripts relative to the worktree" 2 "bash $AD/01-x.sh" "$WT"
cant_run web

# ==== The workspace mock: several repos under src/, config at the workspace root ===================================
W="$WORK/ws"
mkdir -p "$W/.wskit"; CFGTXT='BASE_BRANCH=main'; printf '%s\n' "$CFGTXT" >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; new_git "$W/src/b" main
A="$WS_A" KN=mock-workspace-kit PCWD="$W/src/a" R="$W/src/a" CR="$W" C=.wskit CFGNAME=kit.conf
PRODCMD='wsctl release v1' OTHERPROD='mockhost deploy --prod' AD=.agent/for-you OAD=.agent/actions
common ws
try "ws R26: the mock's cmd: entry, second word" 2 'wsctl publish'
try "ws R26: wsctl's other words pass" 0 'wsctl status'
try "ws R27: the web mock's local host isn't local here" 2 'psql postgres://app@devdb.mock/app'
try "ws R31: the web mock's snapshot entry isn't a rule here" 0 'mocktest --rebaseline'
# R32: deny lists from the workspace root and the repo; kit-enabled is the workspace root's.
mkdir -p "$W/.agent" "$W/src/b/.agent"
printf '^mockctl[[:space:]]+drop\n' >"$W/.agent/deny-commands"
try "ws R32: the workspace root's .agent/deny-commands applies in a repo" 2 'mockctl drop x'
try "ws R32: and in another repo" 2 'mockctl drop x' "$W/src/b"
try "ws R32: and at the root" 2 'mockctl drop x' "$W"
rm -f "$W/.agent/deny-commands"
printf '^mockctl[[:space:]]+drop\n' >"$W/src/b/.agent/deny-commands"
try "ws R32: a repo's own deny list applies in that repo" 2 'mockctl drop x' "$W/src/b"
try "ws R32: not in its sibling" 0 'mockctl drop x' "$W/src/a"
rm -f "$W/src/b/.agent/deny-commands"
try "ws R31: the snapshot rule at the workspace root" 2 'npx vitest -u' "$W"
try "ws R31a: the absolute path under the workspace root" 2 "$W/$AD/01-x.sh" "$W/src/a"
mkdir -p "$W/$AD"; printf '#!/bin/sh\n' >"$W/$AD/02-y.sh"
try "ws R31a: the workspace root's action script, relative to the root" 2 "bash $AD/02-y.sh" "$W"
try "ws R31a: reading it" 0 "cat $W/$AD/02-y.sh" "$W/src/a"
# A workspace repo's worktree: the workspace root's deny list and kit applies.
WWT="$W/src/a/.claude/worktrees/wt"; git -C "$W/src/a" worktree add -q -b feature/wt "$WWT" main
printf '^mockctl[[:space:]]+drop\n' >"$W/.wskit/deny-commands"
try "ws worktree R32: the workspace root's deny list" 2 'mockctl drop x' "$WWT"
rm -f "$W/.wskit/deny-commands"
try "ws worktree R31: the snapshot rule" 2 'npx vitest -u' "$WWT"
try "ws worktree: a plain command" 0 'git status' "$WWT"
cant_run ws

finish
