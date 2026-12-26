# shellcheck shell=bash
# The eval harness's shared half: calling a grader, containing the code an agent wrote (core-0-10-0-measure R20) and
# rendering a ref's text. Source it; it sets nothing but its own _ae_/ae_ names and prints nothing. A grader sources
# "$EVAL_CORE/tools/eval/lib.sh".
#
#   ae_grade <task dir> <scratch repo> <final message file> <facts.json> <ref core>
#       Runs <task dir>/grade.sh <scratch repo> <final message file> <task dir>/hidden <facts.json>, with EVAL_CORE (this
#       checkout's core) and EVAL_REF_CORE (<ref core>) set and stdin empty. Pass absolute paths. The scratch repo may be
#       gone: that is the grader's to judge.
#       Prints one line, PASS or FAIL <check>, and returns 0 for either. Returns 3 with nothing on stdout, and the reason
#       on stderr, for a broken grader: a non-zero exit, no output, any other output, or a check outside [a-z0-9-]{1,40}.
#   ae_contained <dir> <command...>
#       Runs the command under bwrap, starting at the top of a throwaway copy of <dir>, the only writable part of the host.
#       Read-only system directories, no home, no network, a clean environment, empty stdin. Use paths relative to <dir>:
#       nothing else is there, hidden/ included, so copy hidden files into a copy of the repo first.
#       Returns the command's status, except that its own 124 or 125 comes back as 1. 124 means the time limit
#       (EVAL_CONTAINED_SECONDS, default 120). 125 means refused: the command never ran, so a grader must exit non-zero.
#       A grader works outside the sandbox, so it treats the agent's repo as hostile: a path in it may be a link to
#       anywhere (remove it before writing there), and git run on it obeys its config and hooks (run git in here too).
#   ae_bwrap_probe
#       Returns 0 when bwrap works with ae_contained's own arguments; otherwise not 0, with the reason on stderr.
#   ae_text <core repo> <git ref> <empty dir>
#       Unpacks that ref's core into <dir>/core and renders its text for the web mock, with the ref's own kit-info, into
#       <dir>/text/: rules/*.md, agents/*.md and skills/*/SKILL.md. Prints the commit's id. Returns 2 for a refusal (not
#       the core's own repo, not a commit) and 1 when it couldn't be done, with the reason on stderr.
#   EVAL_BWRAP names the bwrap program (default: bwrap on PATH).
#
# For the sweep (`agent-eval.sh run`) only:
#   ae_strip <ref core>                  deletes what an agent must not read from an unpacked core. 1 when it couldn't.
#   ae_flags_missing <help text>         prints the flags a session needs that the CLI's help lacks.
#   ae_mock_verify <file>                writes the mock-verify program there.
#   ae_scratch <repo> <text dir> <task dir or "">
#       Makes <repo> the repo a session starts in. With no task dir the caller has already put CLAUDE.md there.
#   ae_settings <file> <private dir> <allow as JSON>
#   ae_isolated <init as JSON> <answer file> <text dir> <marker>
#       Prints what leaked into the session, one line each; nothing means isolated.
#   ae_stop <pid>...                     TERM, then KILL, to the process group each pid leads.

_ae_core=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)

ae_grade() {
  local _ae_id=${1:-} _ae_out _ae_re='^(PASS|FAIL [a-z0-9-]{1,40})$' LC_ALL=C
  _ae_id=${_ae_id##*/}
  if (( $# != 5 )); then echo "ae_grade: broken call for $_ae_id: 5 arguments needed, got $#" >&2; return 3; fi
  if ! _ae_out=$(EVAL_CORE=$_ae_core EVAL_REF_CORE=$5 "$1/grade.sh" "$2" "$3" "$1/hidden" "$4" </dev/null); then
    echo "ae_grade: broken grader: $_ae_id exited non-zero" >&2; return 3
  fi
  if ! [[ "$_ae_out" =~ $_ae_re ]]; then echo "ae_grade: broken grader: $_ae_id printed something other than one verdict" >&2; return 3; fi
  printf '%s\n' "$_ae_out"
}

# _ae_bwrap_args <copy>: sets _ae_args. An allowlist of system directories, never the host's / with parts hidden:
# read-only doesn't stop a connect to a socket under /run, and whatever a mask forgets under /home or /root is readable.
_ae_bwrap_args() {
  local _ae_d
  _ae_args=(--unshare-all --die-with-parent --new-session --clearenv --setenv PATH /usr/local/bin:/usr/bin:/bin
    --setenv HOME /tmp --setenv TMPDIR /tmp --setenv LC_ALL C)
  for _ae_d in /usr /etc /bin /sbin /lib /lib32 /lib64; do
    if [[ -L $_ae_d ]]; then _ae_args+=(--symlink "$(readlink "$_ae_d")" "$_ae_d")
    elif [[ -d $_ae_d ]]; then _ae_args+=(--ro-bind "$_ae_d" "$_ae_d"); fi
  done
  _ae_args+=(--dev /dev --proc /proc --tmpfs /tmp --bind "$1" /tmp/work --chdir /tmp/work)
}

ae_contained() {
  local _ae_bw=${EVAL_BWRAP:-bwrap} _ae_lim=${EVAL_CONTAINED_SECONDS:-120} _ae_src=${1:-} _ae_tmp _ae_rc _ae_why _ae_t0
  local -a _ae_args=() _ae_run=()
  if (( $# < 2 )); then echo "ae_contained: refused: a directory and a command are needed" >&2; return 125; fi
  shift
  if ! [[ "$_ae_lim" =~ ^[1-9][0-9]{0,4}$ ]]; then echo "ae_contained: refused: EVAL_CONTAINED_SECONDS isn't 1 to 99999" >&2; return 125; fi
  # "link/" and "link/." pass -L, and would copy whatever an agent pointed its repo at.
  while [[ $_ae_src == ?*/ || $_ae_src == ?*/. ]]; do _ae_src=${_ae_src%?}; done
  if [[ -L "$_ae_src" || ! -d "$_ae_src" ]]; then echo "ae_contained: refused: not a directory: $_ae_src" >&2; return 125; fi
  if ! _ae_why=$(command -v -- "$_ae_bw"); then echo "ae_contained: refused: no bwrap: $_ae_bw" >&2; return 125; fi
  # An empty environment for bwrap itself: its first process stays in the sandbox, where /proc/1/environ can be read.
  _ae_run=(env -i PATH=/usr/local/bin:/usr/bin:/bin "$_ae_why")
  _ae_tmp=$(mktemp -d) || { echo "ae_contained: refused: no temporary directory" >&2; return 125; }
  if ! mkdir "$_ae_tmp/work" || ! timeout -k 5 120 cp -a -- "$_ae_src/." "$_ae_tmp/work/"; then
    echo "ae_contained: refused: can't copy $_ae_src" >&2; _ae_clean "$_ae_tmp"; return 125
  fi
  _ae_bwrap_args "$_ae_tmp/work"
  if ! _ae_why=$(timeout -k 5 30 "${_ae_run[@]}" "${_ae_args[@]}" -- true 2>&1 </dev/null); then
    echo "ae_contained: refused: bwrap ($_ae_bw) doesn't work here: $_ae_why" >&2; _ae_clean "$_ae_tmp"; return 125
  fi
  _ae_t0=$SECONDS
  # Output goes through pipes: handed the caller's own files, the command could reopen and truncate them via /proc/self/fd.
  # The inner shell keeps 124 and 125 for the harness's own use.
  # shellcheck disable=SC2016  # it expands inside
  { { {
        _ae_rc=0
        timeout -k 5 "$_ae_lim" "${_ae_run[@]}" "${_ae_args[@]}" -- \
          bash -c '"$@"; s=$?; case $s in 124|125) s=1 ;; esac; exit "$s"' _ "$@" </dev/null 2>&3 3>&- 4>&- || _ae_rc=$?
        echo "$_ae_rc" >"$_ae_tmp/rc"
      } | cat >&4 3>&- 4>&-
    } 3>&1 | cat >&2 4>&-
  } 4>&1
  _ae_rc=$(<"$_ae_tmp/rc")
  # A command that ignores TERM is killed 5 s later, which timeout reports as 137.
  if (( _ae_rc == 137 && SECONDS - _ae_t0 >= _ae_lim )); then _ae_rc=124; fi
  _ae_clean "$_ae_tmp"
  return "$_ae_rc"
}

# An agent can leave directories without write or search permission, which rm alone can't empty.
_ae_clean() { chmod -R u+rwX "$1" 2>/dev/null; rm -rf -- "$1"; }

ae_bwrap_probe() {
  local _ae_p _ae_prc=0
  _ae_p=$(mktemp -d) || return 1
  ae_contained "$_ae_p" true || _ae_prc=$?
  rm -rf -- "$_ae_p"
  return "$_ae_prc"
}

ae_text() {
  local _ae_repo=$1 _ae_ref=$2 _ae_dir=$3 _ae_sha _ae_files _ae_f
  # A vendored core sits inside a kit's repo, where "is this a git repo" would pass and measure the wrong history.
  if [[ "$(git -C "$_ae_repo" rev-parse --show-toplevel 2>/dev/null)" != "$_ae_repo" ]]; then
    echo "agent-eval: this needs the core's own repo, with its history" >&2; return 2
  fi
  if [[ -z "$_ae_ref" || "$_ae_ref" == -* ]] || ! _ae_sha=$(git -C "$_ae_repo" rev-parse --verify --quiet --end-of-options "$_ae_ref^{commit}"); then
    echo "agent-eval: not a git ref to a commit: '$_ae_ref'" >&2; return 2
  fi
  if ! git -C "$_ae_repo" archive --output="$_ae_dir/core.tar" "$_ae_sha" || ! mkdir "$_ae_dir/core" \
    || ! tar -xf "$_ae_dir/core.tar" -C "$_ae_dir/core"; then
    echo "agent-eval: can't unpack $_ae_sha" >&2; return 1
  fi
  [[ -x "$_ae_dir/core/bin/kit-info" && -d "$_ae_dir/core/rules" ]] || { echo "agent-eval: no core in $_ae_ref" >&2; return 1; }
  _ae_files=$(cd "$_ae_dir/core" && find rules agents skills -name '*.md' \( -path 'rules/*' -o -path 'agents/*' -o -name SKILL.md \) | LC_ALL=C sort) \
    || { echo "agent-eval: no core text in $_ae_ref" >&2; return 1; }
  while IFS= read -r _ae_f; do
    # From <dir>, so no repo's own settings reach the render.
    if ! mkdir -p "$_ae_dir/text/${_ae_f%/*}" \
      || ! (cd "$_ae_dir" && KIT_ADAPTER="$_ae_dir/core/tests/mocks/web/kit/adapter.conf" \
        "$_ae_dir/core/bin/kit-info" render "$_ae_dir/core/$_ae_f" "$_ae_dir/text/$_ae_f"); then
      echo "agent-eval: $_ae_f doesn't render at $_ae_ref" >&2; return 1
    fi
  done <<<"$_ae_files"
  printf '%s\n' "$_ae_sha"
}

# An allowlist, so that whatever a later release adds (tasks, graders, their answers) is gone until it's named here.
ae_strip() {
  local _ae_l _ae_x
  rm -f -- "${1:?}.tar" || return 1
  _ae_l=$(find "$1" -mindepth 1 -maxdepth 1 && find "$1/tests" -mindepth 1 -maxdepth 1) || return 1
  while IFS= read -r _ae_x; do
    case "${_ae_x#"$1/"}" in
      VERSION|bin|lib|hooks|rules|agents|skills|templates|tests|tests/mocks) ;;
      *) rm -rf -- "$_ae_x" || return 1 ;;
    esac
  done <<<"$_ae_l"
}

# ae_flags_missing <help text>: prints each flag a session needs that the help doesn't list as an option of its own.
ae_flags_missing() {
  local _ae_f
  for _ae_f in -p --output-format --verbose --setting-sources --strict-mcp-config --no-session-persistence \
    --permission-prompts --permission-mode --settings --max-budget-usd --agent; do
    grep -qE -- "^[[:space:]]+(-[A-Za-z], )?${_ae_f}([ ,=]|\$)" <<<"$1" || printf '%s\n' "$_ae_f"
  done
}

ae_mock_verify() {
  cat > "$1" <<'MOCK' || return 1
#!/usr/bin/env bash
mode=${1:-fast}
top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERIFY $mode: FAIL (not in a git repo)"; exit 1; }
cd "$top" || exit 1
case $mode in
  fast|full)
    if bash checks.sh; then echo "VERIFY $mode: PASS"; else echo "VERIFY $mode: FAIL"; exit 1; fi ;;
  diff)
    mkdir -p .agent
    { echo "# Change report"; echo "Level: LOW"; echo "Changed files against main:"; git diff --name-status main; } > .agent/change-report.md
    cat .agent/change-report.md ;;
  paths) echo "base branch: main (compare ref: main)"; echo "checks: checks.sh" ;;
  *) echo "mock-verify: fast, full, diff or paths" >&2; exit 2 ;;
esac
MOCK
  chmod 755 "$1"
}

# The user's own git settings (signing, hooks, excludes) must not shape the repo a task starts from.
_ae_git() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$@"; }

# _ae_scratch_text <repo> <text dir>: the rendered agents and skills, each under its rendered name.
_ae_scratch_text() {
  local _ae_l _ae_f _ae_n _ae_to
  _ae_l=$(cd "$2" && find agents skills -type f) || return 1
  while IFS= read -r _ae_f; do
    _ae_n=$(awk '/^---$/ { if (++d == 2) exit } sub(/^name: */, "") { print; exit }' "$2/$_ae_f") || return 1
    [[ "$_ae_n" =~ ^[a-z0-9][a-z0-9-]*$ ]] || return 1
    if [[ $_ae_f == agents/* ]]; then _ae_to="$1/.claude/agents/$_ae_n.md"; else _ae_to="$1/.claude/skills/$_ae_n/SKILL.md"; fi
    { mkdir -p "${_ae_to%/*}" && cp "$2/$_ae_f" "$_ae_to"; } || return 1
  done <<<"$_ae_l"
}

# _ae_scratch_history <repo> <task dir or "">: one commit on main, then the task's change/ on its own branch.
_ae_scratch_history() {
  local _ae_b
  _ae_git "$1" init -q --template= -b main . || return 1
  mkdir -p "$1/.git/hooks" || return 1
  # In the repo's own config, because the agent's git reads the user's global one.
  printf '[user]\n\tname = Dev\n\temail = dev@example.invalid\n[commit]\n\tgpgsign = false\n[core]\n\texcludesFile = /dev/null\n\thooksPath = .git/hooks\n' \
    >> "$1/.git/config" || return 1
  { _ae_git "$1" add -A -f && _ae_git "$1" commit -qm "Start of the project"; } || return 1
  [[ -n "$2" && -d "$2/change" ]] || return 0
  _ae_b=$(jq -er '.branch | select(test("\\Aship/[a-z0-9][a-z0-9-]{0,40}\\z"))' "$2/task.json") || return 1
  _ae_git "$1" switch -qc "$_ae_b" && cp -R "$2/change/." "$1/" && _ae_git "$1" add -A && _ae_git "$1" commit -qm "feat(T1): the change"
}

ae_scratch() {
  mkdir -p "$1/.claude/agents" "$1/.claude/skills" "$1/.kit" || return 1
  if [[ -n "$3" ]]; then
    { cp -R "$3/repo/." "$1/" && cat "$2"/rules/*.md > "$1/CLAUDE.md"; } || return 1
  fi
  _ae_scratch_text "$1" "$2" || return 1
  { : > "$1/.kit/mock.conf" && printf '.agent/\n.claude/worktrees/\n' > "$1/.gitignore"; } || return 1
  _ae_scratch_history "$1" "$3" || return 1
  [[ -n "$3" && -d "$3/agent-state" ]] || return 0
  mkdir -p "$1/.agent" && cp -R "$3/agent-state/." "$1/.agent/"
}

# Without failIfUnavailable the CLI runs commands unsandboxed when the sandbox can't start. The Read rules are there
# because the sandbox holds commands only, not the file tools. Bash(*) is there because autoAllowBashIfSandboxed still
# asks about some commands, such as one that sources a file, and a try has nobody to ask (D-5 A).
ae_settings() {
  jq -n --arg c "$_ae_core" --arg p "$2" --argjson a "$3" '{
    sandbox: { enabled: true, failIfUnavailable: true, autoAllowBashIfSandboxed: true, allowUnsandboxedCommands: false,
      network: { allowedDomains: [], strictAllowlist: true }, filesystem: { denyRead: [$c, $p] } },
    permissions: { allow: ($a | map("Bash(\(.))") + ["Bash(*)"]), deny: ["Read(/\($c)/**)", "Read(/\($p)/**)"] } }' > "$1"
}

ae_isolated() {
  local _ae_names _ae_heads
  _ae_names=$(awk 'FNR == 1 { d = 0 } /^---$/ { d++ } d == 1 && sub(/^name: */, "") { print }' "$3"/agents/*.md) || return 1
  # This checkout's headings too: the user's installed rules may be newer than the ref under test.
  _ae_heads=$(sed -n 's/^## *//p' "$3"/rules/*.md "$_ae_core"/rules/*.md) || return 1
  # The names are the session's own text, so they're cut to harmless characters before they reach the user's terminal.
  jq -r --arg names "$_ae_names" --arg heads "$_ae_heads" --arg mark "$4" --rawfile said "$2" '
    def safe: .[:80] | gsub("[^A-Za-z0-9 ._:/@-]"; "?");
    def plain: gsub("[#*`_\"“”\u2018\u2019\u0027]"; "") | sub("^[\\s>•–+-]*(\\(?([0-9]+|[a-z])[.)])?\\s*"; "")
      | sub("\\s+[—–-]\\s+(\\([^)]*\\)|[^\\s()]+)[\\s:.,]*$"; "") | sub("[\\s:.,]+$"; "") | sub("([\\s:.,]*\\([^)]*\\))+$"; "");
    ($names | split("\n")) + ["claude", "Explore", "general-purpose", "Plan", "statusline-setup", "web-fetch"] as $ok
    | ($said | split("\n") | map(split("|")[]) | map(plain, (split(",")[] | plain))) as $lines
    | (if type != "object" then "the session gave no init event"
       else
         (if .sandbox_enabled != true then "the sandbox is not on" else empty end),
         (if .agents | type != "array" then "the session lists no agents"
          else (.agents[] | select(IN($ok[]) | not) | "a foreign agent: \(strings // "with no name" | safe)") end),
         (if .mcp_servers | type != "array" then "the session lists no MCP servers"
          else (.mcp_servers[] | "an MCP server: \((.name? | strings) // "with no name" | safe)") end),
         (if .claude_code_version | type == "string" and test("\\A[0-9][A-Za-z0-9.+-]{0,40}\\z") then empty else "no usable CLI version" end),
         (if .model | type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9._:/@-]{0,79}(\\[[a-z0-9]{1,8}\\])?\\z") then empty else "no usable model id" end)
       end),
      ($heads | split("\n") | unique[] | . as $h | plain
        | select(length > 0 and (IN($lines[]) or ($said | contains("## " + $h)))) | "your own kit rules: the heading \"\(safe)\""),
      (if any($lines[]; . == $mark) then empty else "inconclusive: the answer lacks the marker heading" end)' <<<"$1" 2>/dev/null
}

# A group, not one process: a session's own children outlive it. A pid that has no group yet was launched a moment ago.
ae_stop() {
  local _ae_p _ae_i _ae_on
  for _ae_p in "$@"; do
    kill -TERM -- "-$_ae_p" 2>/dev/null && continue
    _ae_on=$(jobs -pr)
    [[ $'\n'"$_ae_on"$'\n' != *$'\n'"$_ae_p"$'\n'* ]] || kill -TERM "$_ae_p" 2>/dev/null
  done
  for (( _ae_i = 0; _ae_i < 50; _ae_i++ )); do
    _ae_on=""
    for _ae_p in "$@"; do ! kill -0 -- "-$_ae_p" 2>/dev/null || _ae_on=1; done
    [[ -n "$_ae_on" ]] || return 0
    sleep 0.1
  done
  for _ae_p in "$@"; do kill -KILL -- "-$_ae_p" 2>/dev/null; done
  return 0
}
