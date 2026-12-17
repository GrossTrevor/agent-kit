#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stub bodies: nothing may expand here
# Review r1 of core-0-8-3, finding 1: when xargs itself fails (exit 1, 124, 125, 126, 127, or not on PATH) the file list
# is lost, and the fingerprint must not be the hash of no input. Only 0 and 123 (sha256sum failed on an unreadable file,
# left out on purpose) are accepted. On a web repo and on a workspace of two repos (src/a, src/b), where the workspace
# also fails in one repo only:
#   - kit_fingerprint prints nothing and fails; kit_stamp_write fails and writes nothing; a stamp that was good before
#     doesn't let an unverified edit past the Stop hook.
#   - The green twins: a working xargs gives 0.8.2's value; a mode-000 file (not run as root) leaves a fingerprint that
#     still covers the other files.
# Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE KIT_DIR CORE_HOME HAWTHORNE_RUN \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export LC_ALL=C
cd "$WORK" || exit 2
bail() { echo "test-core-0-8-3-review-r1: $*" >&2; exit 2; }

for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# A PATH with every command but xargs, for the "not on PATH" case.
FARM="$WORK/farm"; mkdir -p "$FARM"
IFS=: read -ra dirs <<<"$PATH"
for d in "${dirs[@]}"; do
  [[ -d "$d" ]] || continue
  for f in "$d"/*; do [[ -x "$f" && ! -e "$FARM/${f##*/}" ]] && ln -s "$f" "$FARM/${f##*/}"; done
done
rm -f "$FARM/xargs"
# A stub that fails like a broken xargs. With STUB_ONLY set it fails only in the repo whose path ends so, and is the real
# xargs elsewhere, so a workspace can lose the file list of one repo.
STUBS="$WORK/stubs"; mkdir -p "$STUBS"
REAL_XARGS=$(command -v xargs) || bail "no xargs"
export REAL_XARGS
cat > "$STUBS/xargs" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${STUB_ONLY:-}" && "$PWD" != *"$STUB_ONLY" ]]; then exec "$REAL_XARGS" "$@"; fi
cat >/dev/null
exit "${STUB_EXIT:-1}"
EOF
chmod +x "$STUBS/xargs"

GPATH=$PATH
HEX64='^[0-9a-f]{64}$'
DEFAULT_EX='^(\.agent/|docs/|\.claude/worktrees/)|\.md$'
M="" A="" TOP="" REPOS=() UNIQ=0
put() { UNIQ=$((UNIQ + 1)); printf 'synthetic line %d\n' "$UNIQ" > "$1/$2" || bail "write $2"; }
mk() {  # mk <web|workspace> <name>: a checkout with two source files per repo and a stamp-capable adapter
  local r
  M=$1 TOP="$WORK/trees/$1-$2"
  if [[ "$M" == web ]]; then
    REPOS=("$TOP"); new_git "$TOP"; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=main\n' > "$TOP/.kit/mock.conf"
  else
    REPOS=("$TOP/src/a" "$TOP/src/b")
    mkdir -p "$TOP/.wskit"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf"
    new_git "$TOP/src/a"; new_git "$TOP/src/b"
  fi
  for r in "${REPOS[@]}"; do printf '/.agent/\n' >> "$r/.git/info/exclude"; put "$r" one.ts; put "$r" two.ts; done
  mkdir -p "$WORK/kits/$M/kit"; cp -R "$CORE/tests/mocks/$M/kit/." "$WORK/kits/$M/kit/" || bail "kit copy"
  A="$WORK/kits/$M/kit/adapter.conf"
  grep -vE '^(VERIFY_STAMP|FINGERPRINT_EXCLUDE)=' "$CORE/tests/mocks/$M/kit/adapter.conf" > "$A"
  printf 'VERIFY_STAMP=.agent/verify-stamp\n' >> "$A"
}
lib() {  # lib <function> <args...>: stdout in $out, exit in $rc; PATH is $GPATH
  env KIT_ADAPTER="$A" PATH="$GPATH" bash -c 'set -uo pipefail
    . "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
    shift; "$@"' _ "$CORE" "$@" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o")
  (( rc != 99 )) || bail "can't load the libraries"
}
gate() {  # gate: the Stop hook at $TOP; exit in $rc
  local p
  p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  ( cd "$TOP" && env KIT_ADAPTER="$A" PATH="$GPATH" "$CORE/hooks/kit-require-verify.sh" <<<"$p" >/dev/null 2>"$WORK/e" ); rc=$?
  out=$(<"$WORK/e")
}
want_fp() {  # want_fp: WANT is 0.8.2's fingerprint of $TOP, from a PATH with the real xargs
  local r p
  WANT=$(
    for r in "${REPOS[@]}"; do
      p=${r#"$TOP"/}; [[ "$p" != "$r" ]] || p=""
      ( cd "$r" || exit 2
        git ls-files -co --exclude-standard -z | grep -zEv -e "$DEFAULT_EX" | xargs -0 -r sha256sum 2>/dev/null |
          if [[ -n "$p" ]]; then sed "s|  |  $p/|"; else cat; fi )
    done | sha256sum | cut -d' ' -f1)
}

# Each fault: <label>|<PATH>|<STUB_EXIT>|<STUB_ONLY>. The stub dir goes first on PATH, so the real tools stay behind it.
faults=()
for c in 1 124 125 126 127; do faults+=("xargs exits $c|$STUBS:$PATH|$c|"); done
faults+=("xargs is not on PATH|$FARM||")

for m in web workspace; do
  rows=("${faults[@]}")
  [[ "$m" == web ]] || rows+=("xargs exits 126 in src/b only|$STUBS:$PATH|126|/src/b" "xargs exits 127 in src/a only|$STUBS:$PATH|127|/src/a")
  mk "$m" fault
  GPATH=$PATH; want_fp
  lib kit_fingerprint "$TOP"; code "$m, control: kit_fingerprint exits 0" 0; eq "$m, control: it is 0.8.2's value" "$out" "$WANT"
  lib kit_stamp_write "$TOP"; code "$m, control: the stamp is written" 0; good=$(<"$TOP/.agent/verify-stamp")
  gate; code "$m, control: the stamped tree passes the Stop hook" 0
  for row in "${rows[@]}"; do
    IFS='|' read -r label fpath sexit only <<<"$row"
    GPATH=$fpath; export STUB_EXIT=${sexit:-1} STUB_ONLY=$only
    lib kit_fingerprint "$TOP"
    if (( rc != 0 )); then ok; else out="stdout: $out"; bad "$m, $label: kit_fingerprint fails (exit 0)"; fi
    if [[ ! -s "$WORK/o" ]]; then ok; else out="stdout: $out"; bad "$m, $label: kit_fingerprint prints nothing"; fi
    rm -f "$TOP/.agent/verify-stamp"
    lib kit_stamp_write "$TOP"
    if (( rc != 0 )); then ok; else out="stdout: $out"; bad "$m, $label: kit_stamp_write fails (exit 0)"; fi
    if [[ ! -e "$TOP/.agent/verify-stamp" ]]; then ok; else out=$(<"$TOP/.agent/verify-stamp"); bad "$m, $label: no stamp is written"; fi
    # A stamp that was good for the tree before the edit must not cover the edited tree.
    printf '%s' "$good" > "$TOP/.agent/verify-stamp"; put "${REPOS[-1]}" two.ts
    gate; code "$m, $label: an unverified edit doesn't pass the Stop hook" 2
    # What 0.8.2 stamped when verify ran under the fault: the hash of no input.
    sha256sum </dev/null | cut -d' ' -f1 > "$TOP/.agent/verify-stamp"
    gate; code "$m, $label: a stamp of no input doesn't pass the Stop hook" 2
    GPATH=$PATH; unset STUB_EXIT STUB_ONLY
    lib kit_stamp_write "$TOP"; good=$(<"$TOP/.agent/verify-stamp")
  done

  # The green twins. The stub is first on PATH but set to the real xargs, so a scoped stub changes nothing.
  GPATH="$STUBS:$PATH"; export STUB_ONLY=/nowhere STUB_EXIT=127
  want_fp; lib kit_fingerprint "$TOP"; code "$m, a working xargs behind the stub: exit 0" 0; eq "$m, and 0.8.2's value" "$out" "$WANT"
  GPATH=$PATH; unset STUB_ONLY STUB_EXIT
  if (( EUID == 0 )); then echo "# running as root, who can read any file: the mode-000 cases are NOT RUN"
  else
    R=${REPOS[-1]}; chmod 000 "$R/two.ts"
    lib kit_fingerprint "$TOP"; code "$m, a mode-000 file: exit 0" 0
    if [[ "$out" =~ $HEX64 ]]; then ok; else bad "$m, a mode-000 file: one line of 64 hex digits"; fi
    f0=$out; put "${REPOS[0]}" one.ts
    lib kit_fingerprint "$TOP"; code "$m, a mode-000 file, then an edit to another file: exit 0" 0
    if [[ "$out" =~ $HEX64 && "$out" != "$f0" ]]; then ok; else out="before: $f0"$'\n'"after:  $out"; bad "$m, an edit to another file moves the fingerprint"; fi
    chmod 644 "$R/two.ts"
  fi
done

finish
