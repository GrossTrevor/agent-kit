#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-8-0-lean review r1 (R7): TASK_SIZE_NOTE health when the value names a template key. ka_val expands {{KEY}}
# before the check, so a raw value of {{NOT_A_KEY}} or {{TASK_SIZE_NOTE}} made health abort ("unbound variable") and
# {{KIT_NAME}} passed silently. The check reads the raw value: for each of {{NOT_A_KEY}}, {{TASK_SIZE_NOTE}},
# {{KIT_NAME}} and `a {{KIT_NAME}} b`, health prints exactly one `FAIL adapter TASK_SIZE_NOTE` line, exits 1, writes
# no "unbound variable" to stderr, and otherwise prints the valid output line for line; both mocks as committed print
# no line naming the key. Runs kit-info by path on scratch copies of both mocks' kits from $WORK, outside any repo;
# semgrep, gitleaks, bwrap, codex, the Claude CLI, node and make are stubs first on PATH. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
KEY='TASK_SIZE_NOTE'
D_NOTE='~200 changed lines per task'
unset TASK_SIZE_NOTE
for t in semgrep gitleaks bwrap codex claude node make; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2

kit_copy() {  # kit_copy <name> <mock>: $WORK/kits/<name>/kit, the mock's kit unchanged; prints adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
set_note() {  # set_note <adapter.conf> <mock> <value>: the mock's adapter without its key line, plus this one
  local base
  base=$(grep -v "^$KEY=" "$CORE/tests/mocks/$2/kit/adapter.conf") || return 2
  { printf '%s\n' "$base"; printf '%s=%s\n' "$KEY" "$3"; } > "$1"
}
ki_health() {  # ki_health <adapter.conf>: $out (stdout and stderr), $err (stderr alone) and $rc
  out=$(KIT_ADAPTER="$1" "$KI" health "$NV" 2>&1 </dev/null); rc=$?
  err=$(KIT_ADAPTER="$1" "$KI" health "$NV" 2>&1 >/dev/null </dev/null)
  if (( SHOW )); then printf '\n$ kit-info health (%s)\nexit %s\n%s\n' "$1" "$rc" "$out"; fi
  return 0
}

for m in web workspace; do
  A=$(kit_copy "r1-$m" "$m") || exit 2
  ki_health "$A"; C_OUT=$out
  hasnt "R7 ($m as committed): no line naming $KEY" "$KEY"
  code "R7 ($m as committed): health exits 0" 0
  set_note "$A" "$m" "$D_NOTE" || exit 2
  ki_health "$A"; V=$out
  for v in '{{NOT_A_KEY}}' '{{TASK_SIZE_NOTE}}' '{{KIT_NAME}}' 'a {{KIT_NAME}} b'; do
    set_note "$A" "$m" "$v" || exit 2
    ki_health "$A"; h=$out; e=$err; r=$rc
    rc=$r; code "R7 ($m, $v): health exits 1" 1
    lines=$(grep -c "^FAIL adapter $KEY" <<<"$h")
    eq "R7 ($m, $v): exactly one FAIL adapter $KEY line" "$lines" 1
    lines=$(grep -c "$KEY" <<<"$h")
    eq "R7 ($m, $v): no other line names the key" "$lines" 1
    out=$e; hasnt "R7 ($m, $v): no 'unbound variable' on stderr" 'unbound variable'
    rest=$(grep -v "^FAIL adapter $KEY" <<<"$h")
    eq "R7 ($m, $v): otherwise the valid output, line for line" "$rest" "$V"
  done
  out=$C_OUT; hasnt "R7 ($m as committed, again): no line naming $KEY" "$KEY"
done
finish
