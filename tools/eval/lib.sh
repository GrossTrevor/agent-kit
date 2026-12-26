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
