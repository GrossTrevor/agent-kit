#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, stub bodies and literal {{KEY}}s
# core-install T13 (R38's templates, R41's hook template, R42): templates/repo/AGENTS.md, templates/repo/CLAUDE.md and
# templates/repo/pre-commit render with the core's `kit-info render` (called by path) for both mocks, and the rendered
# hook, with __CONFIG_ENV_FILES__ filled by this test, guards a scratch repo's commits (design.md, "Enable"). Every
# gitleaks here is a stub first on PATH, or none at all (a PATH with every directory that holds one swapped for a copy
# without it). Env files are written at run time under $WORK and never leave it. Synthetic data only. Needs no git
# history.
#
# The contract (T14's kit-enable.sh installs these):
#   templates/repo/AGENTS.md: renders (exit 0, no "{{" left); names the kit's onboard skill as /{{SKILL_ONBOARD}} and
#     no other "/...onboard..." command; keeps __PROJECT__ and __SPECS__ for kit-enable to fill; says "the kit's
#     rules"; keeps the sections ## What this is, ## Layout, ## Stack and conventions, ## Data and environments,
#     ## Deploy, ## Never, ## Known traps.
#   templates/repo/CLAUDE.md: renders; holds a line that is exactly @AGENTS.md.
#   templates/repo/pre-commit: renders; holds __CONFIG_ENV_FILES__, which kit-enable replaces with the REPO_CONFIG
#     paths ending .env, space-separated (possibly none). Run from the repo root as the pre-commit hook:
#     - exit non-zero, naming the file, for a staged (added, copied, modified or renamed) real env file: .env, .env.*,
#       *.env, in any directory;
#     - the exceptions are *.example, *.sample and *.template, and each __CONFIG_ENV_FILES__ path compared as a fixed
#       string with the whole staged path (no regex, no glob, no prefix or suffix match);
#     - then gitleaks on what's staged (`gitleaks git --staged ...`): its finding (non-zero exit) refuses;
#     - gitleaks missing from PATH: a warning naming gitleaks, exit 0;
#     - gitleaks too old (no `gitleaks git` subcommand): exit non-zero, with "<KIT_NAME>: kit-info tools --install";
#     - shellcheck -S style is clean on the rendered, filled hook.
#
# T13_TEMPLATES points the test at another templates directory (default: <core>/templates/repo).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset SKILL_ONBOARD KIT_NAME GL_LOG
TPL=${T13_TEMPLATES:-$CORE/templates/repo}
KI="$CORE/bin/kit-info"
MOCKS=(web workspace)
mkdir -p "$WORK/scratch" "$WORK/out" "$WORK/repos" "$WORK/gl" || exit 2
cd "$WORK/scratch" || exit 2

nz() { if (( rc != 0 )); then ok; else bad "$1 (exit 0, wanted non-zero)"; fi; }
content() { out=$(cat -- "$1" 2>/dev/null) || out=""; }  # a rendered file, or nothing when it wasn't written
# kit_copy <mock> <onboard skill>: the mock's kit/ copied under $WORK with SKILL_ONBOARD set; prints its adapter.conf
kit_copy() {
  local d="$WORK/kits/$1"
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$1/kit" "$d/" || exit 2
  printf 'SKILL_ONBOARD=%s\n' "$2" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# ---- the templates render for both mocks ----------------------------------------------------------------------------
for m in "${MOCKS[@]}"; do
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  kitname=$(KIT_ADAPTER="$A" "$KI" get KIT_NAME) || exit 2
  onboard=$(KIT_ADAPTER="$A" "$KI" get SKILL_ONBOARD) || exit 2
  [[ -n "$kitname" && -n "$onboard" ]] || { echo "the $m mock has no KIT_NAME or SKILL_ONBOARD"; exit 2; }
  for t in AGENTS.md CLAUDE.md pre-commit; do
    run env KIT_ADAPTER="$A" "$KI" render "$TPL/$t" "$WORK/out/$m-$t"
    code "$m: $t renders" 0
    content "$WORK/out/$m-$t"
    has "$m: $t renders to something" '[^[:space:]]'
    hasnt "$m: $t has no {{ left" '\{\{'
  done
  content "$WORK/out/$m-AGENTS.md"
  has "$m: AGENTS.md names the mock's onboard skill" "/$onboard\\b"
  has "$m: AGENTS.md keeps __PROJECT__ for kit-enable" '__PROJECT__'
  has "$m: AGENTS.md keeps __SPECS__ for kit-enable" '__SPECS__'
  has "$m: AGENTS.md points at the kit's rules" "the kit's rules"
  for s in 'What this is' 'Layout' 'Stack and conventions' 'Data and environments' 'Deploy' 'Never' 'Known traps'; do
    has "$m: AGENTS.md keeps the section $s" "^## $s\$"
  done
  content "$WORK/out/$m-CLAUDE.md"
  has "$m: CLAUDE.md holds @AGENTS.md" '^@AGENTS\.md$'
  content "$WORK/out/$m-pre-commit"
  has "$m: the hook keeps __CONFIG_ENV_FILES__ for kit-enable" '__CONFIG_ENV_FILES__'
  hasnt "$m: the hook keeps no other __KEY__ placeholder" '__(PROJECT|SPECS)__'
  has "$m: the hook starts with a bash shebang" '^#!/usr/bin/env bash'

  # The onboard skill comes from the key, not the text: a kit with its own SKILL_ONBOARD gets it, and only it.
  own="t13-$m-onboarding"
  C=$(kit_copy "$m" "$own")
  run env KIT_ADAPTER="$C" "$KI" render "$TPL/AGENTS.md"
  code "$m with its own onboard skill: AGENTS.md renders" 0
  has "$m with its own onboard skill: AGENTS.md names /$own" "/$own\\b"
  named=$(grep -oE '/[A-Za-z0-9_.-]*onboard[A-Za-z0-9_.-]*' <<<"$out" | sort -u)
  eq "$m with its own onboard skill: no other onboard command is named" "$named" "/$own"
  printf '%s\n' "$kitname" > "$WORK/out/$m-kitname"
done

# ---- the hook ----------------------------------------------------------------------------------------------------------
# A PATH with no gitleaks at all: each PATH directory that holds one becomes a copy of links without it.
nogl="" i=0
IFS=: read -r -a dirs <<<"$PATH"
for d in "${dirs[@]}"; do
  if [[ -n "$d" && -e "$d/gitleaks" ]]; then
    i=$((i + 1)); mkdir -p "$WORK/nogl/$i" || exit 2
    ln -s "$d"/* "$WORK/nogl/$i/" 2>/dev/null; rm -f "$WORK/nogl/$i/gitleaks"; d="$WORK/nogl/$i"
  fi
  nogl+="${nogl:+:}$d"
done
PATH="$nogl" type -P gitleaks >/dev/null && { echo "could not build a PATH without gitleaks"; exit 2; }
PATH="$nogl" type -P git >/dev/null || { echo "the PATH without gitleaks lost git"; exit 2; }

# The stubs. ok: a current gitleaks that finds nothing. finding: one that finds a leak. old: one with no `git`
# subcommand (an older protect-style one, whose protect finds nothing). Each logs its arguments to $GL_LOG.
stub() {  # stub <mode> <version> <git --help exit> <scan exit> <scan message>
  mkdir -p "$WORK/gl/$1" || exit 2
  printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\n" "$*" >> "${GL_LOG:-/dev/null}"' \
    'case "${1:-}" in' \
    "  version|--version) echo $2 ;;" \
    "  git) if [[ \"\${2:-}\" == --help ]]; then exit $3; fi" \
    "       if (( $3 != 0 )); then echo 'Error: unknown command \"git\" for \"gitleaks\"' >&2; exit 1; fi" \
    "       echo '$5' >&2; exit $4 ;;" \
    "  protect|detect) echo 'no leaks found' >&2; exit 0 ;;" \
    "  *) exit 0 ;;" 'esac' > "$WORK/gl/$1/gitleaks"
  chmod +x "$WORK/gl/$1/gitleaks"
}
stub ok 8.21.2 0 0 'no leaks found'
stub finding 8.21.2 0 1 'leaks found: 1'
stub old 8.18.0 1 0 'no leaks found'

# hook_for <mock> <fill> <name>: the mock's rendered hook with __CONFIG_ENV_FILES__ replaced by <fill>; prints its path
hook_for() {
  local f="$WORK/out/hook-$3"
  sed "s|__CONFIG_ENV_FILES__|$2|g" "$WORK/out/$1-pre-commit" > "$f" 2>/dev/null
  chmod +x "$f" 2>/dev/null
  printf '%s\n' "$f"
}
FILL='conf/kit.env cfg/a.b.env glob/*.env'
HOOK=$(hook_for web "$FILL" web-filled)
n=0
# hook_case <hook> <gitleaks mode|none> <path>...: a fresh repo with the hook at .githooks/pre-commit and each path
# written and staged, then the hook run from the repo's root. Sets out and rc; $glog is the stub's log.
hook_case() {
  local hook=$1 mode=$2 r p path; shift 2
  n=$((n + 1)); r="$WORK/repos/r$n"; glog="$WORK/gl/log-$n"; : > "$glog"
  new_git "$r"
  mkdir -p "$r/.githooks"; cp "$hook" "$r/.githooks/pre-commit" 2>/dev/null; chmod +x "$r/.githooks/pre-commit" 2>/dev/null
  for p in "$@"; do
    mkdir -p "$(dirname "$r/$p")"; printf 'SYNTHETIC_SETTING=t13-%s\n' "$n" > "$r/$p"
  done
  if (( $# )); then git -C "$r" add -- "$@"; fi
  if [[ "$mode" == none ]]; then path=$nogl; else path="$WORK/gl/$mode:$nogl"; fi
  run env PATH="$path" GL_LOG="$glog" bash -c 'cd "$1" && ./.githooks/pre-commit' _ "$r"
}
scanned() { local o=$out; out=$(cat "$glog"); has "$1" '(^|[[:space:]])git([[:space:]].*)?--staged'; out=$o; }

# Refused: real env files, wherever they are. gitleaks would pass, so the env rule is what refuses.
for p in .env keys.env .env.local apps/web/.env services/api/prod.env; do
  hook_case "$HOOK" ok "$p"
  nz "a staged $p is refused"; has "the refusal names $p" "${p//./\\.}"
done
hook_case "$HOOK" ok notes.md .env
nz "a staged .env beside an ordinary file is refused"
# A file renamed to .env is staged too.
n=$((n + 1)); r="$WORK/repos/r$n"; glog="$WORK/gl/log-$n"; : > "$glog"
new_git "$r"; printf 'SYNTHETIC_SETTING=t13-rename\n' > "$r/settings.txt"
git -C "$r" add settings.txt; git -C "$r" commit -qm 'a settings file'
mkdir -p "$r/.githooks"; cp "$HOOK" "$r/.githooks/pre-commit" 2>/dev/null; chmod +x "$r/.githooks/pre-commit" 2>/dev/null
git -C "$r" mv settings.txt .env
run env PATH="$WORK/gl/ok:$nogl" GL_LOG="$glog" bash -c 'cd "$1" && ./.githooks/pre-commit' _ "$r"
nz "a file renamed to .env is refused"

# Allowed: templates, ordinary files, and the filled config paths, each then scanned by gitleaks.
for p in .env.example .env.sample x.template config/keys.env.template src/env.ts conf/kit.env cfg/a.b.env; do
  hook_case "$HOOK" ok "$p"
  code "a staged $p is allowed" 0; scanned "a staged $p still gets the gitleaks scan"
done
# The config paths are fixed strings, matched against the whole path: no regex, no glob, no prefix or suffix.
for p in cfg/aXb.env sub/conf/kit.env glob/keys.env; do
  hook_case "$HOOK" ok "$p"
  nz "$p is not a config path (fixed-string match), so it is refused"
done
# With no config paths at all (kit-enable fills the placeholder with nothing).
EMPTY=$(hook_for web '' web-empty)
hook_case "$EMPTY" ok .env
nz "no config paths: a staged .env is refused"
hook_case "$EMPTY" ok notes.md
code "no config paths: an ordinary file is allowed" 0

# gitleaks: missing warns and passes; too old refuses with the install hint; a finding refuses.
hook_case "$HOOK" none notes.md
code "gitleaks missing: the commit goes through" 0; has "gitleaks missing: a warning names gitleaks" 'gitleaks'
hook_case "$HOOK" none .env
nz "gitleaks missing: a staged .env is still refused"
hook_case "$HOOK" finding notes.md
nz "a gitleaks finding refuses"; has "the finding is shown" 'leaks found: 1'; scanned "the finding came from the staged scan"
for m in "${MOCKS[@]}"; do
  kitname=$(cat "$WORK/out/$m-kitname")
  h=$(hook_for "$m" '' "$m-old")
  hook_case "$h" old notes.md
  nz "$m: gitleaks too old refuses"
  has "$m: the too-old message gives the install hint" "$kitname: kit-info tools --install"
  has "$m: the too-old message names gitleaks" 'gitleaks'
done

# As the installed hook: git runs it through core.hooksPath on a real commit (never skipped).
n=$((n + 1)); r="$WORK/repos/r$n"; new_git "$r"
mkdir -p "$r/.githooks"; cp "$HOOK" "$r/.githooks/pre-commit" 2>/dev/null; chmod +x "$r/.githooks/pre-commit" 2>/dev/null
git -C "$r" config core.hooksPath .githooks
printf 'SYNTHETIC_SETTING=t13-commit\n' > "$r/.env"; git -C "$r" add .env
before=$(git -C "$r" rev-parse HEAD)
run env PATH="$WORK/gl/ok:$nogl" git -C "$r" commit -qm 'an env file'
nz "git commit with a staged .env is refused by the installed hook"
eq "and nothing was committed" "$(git -C "$r" rev-parse HEAD)" "$before"
git -C "$r" rm -q --cached .env; rm -f "$r/.env"
printf 'synthetic notes\n' > "$r/notes.md"; git -C "$r" add notes.md
run env PATH="$WORK/gl/ok:$nogl" git -C "$r" commit -qm 'notes'
code "git commit of an ordinary file goes through the installed hook" 0
out=$(git -C "$r" log --format=%s -1); has "and it is committed" '^notes$'

# Lint the rendered, filled hook with shellcheck (tests/run.sh doesn't cover templates/).
if type -P shellcheck >/dev/null; then
  for h in "$HOOK" "$EMPTY"; do
    run shellcheck -S style "$h"
    code "shellcheck -S style is clean on $(basename "$h")" 0
  done
else
  echo "# shellcheck not on PATH: the rendered hook was not linted"
fi

finish
