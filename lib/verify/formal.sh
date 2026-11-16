# shellcheck shell=bash
# shellcheck disable=SC2154  # ROOT is set by the driver; FORMAL_MODEL by the driver or the config
# agent-verify formal (core-verify R35, R10). Sourced; defines functions only. Never touches the verify stamp.
#   mode_formal   every formal/<model>/<M>.cfg needs <M>.tla and must pass TLC; <M>.mutant.cfg must FAIL with a violation.
#                 FORMAL_MODEL limits the run to formal/<model>/. No formal/ directory: a note, and a pass.
# Needs run.sh (step, note, fail_now) and tools.sh (need).

formal_tlc_expect() {  # formal_tlc_expect pass|fail <dir> <spec.tla> <cfg>
  local want=$1 dir=$2 spec=$3 cfg=$4 out rc
  out=$(cd "$dir" && tlc -workers auto -cleanup -metadir "$ROOT/.agent/tlc/$(basename "$cfg" .cfg)" \
        -config "$(basename "$cfg")" "$(basename "$spec")" 2>&1); rc=$?
  if [[ $want == pass ]]; then (( rc == 0 )) && return 0; echo "$out" | tail -n 40; return 1; fi
  if (( rc != 0 )) && grep -qiE 'is violated|violated\.|deadlock reached' <<<"$out"; then return 0; fi
  echo "Mutant config $cfg did NOT produce a violation (rc=$rc). The invariants are likely vacuous."
  echo "$out" | tail -n 20; return 1
}

mode_formal() {
  [[ -d "$ROOT/formal" ]] || { note "no formal/ directory"; return 0; }
  step extra "TLA+ tools work" need tlc
  local dirs=() d cfg spec found=0
  shopt -s nullglob
  if [[ -n "${FORMAL_MODEL:-}" ]]; then dirs=("$ROOT/formal/$FORMAL_MODEL/"); else dirs=("$ROOT"/formal/*/); fi
  for d in "${dirs[@]}"; do
    for cfg in "$d"*.cfg; do
      [[ "$cfg" == *.mutant.cfg ]] && continue
      spec="${cfg%.cfg}.tla"; [[ -f "$spec" ]] || fail_now "no spec for ${cfg#"$ROOT"/}"
      found=1
      step extra "TLC $(basename "$spec") must pass" formal_tlc_expect pass "$d" "$spec" "$cfg"
      [[ -f "${cfg%.cfg}.mutant.cfg" ]] || fail_now "missing ${cfg%.cfg}.mutant.cfg: every model needs a mutant config that must fail"
      step extra "TLC $(basename "${cfg%.cfg}.mutant.cfg") must FAIL" formal_tlc_expect fail "$d" "$spec" "${cfg%.cfg}.mutant.cfg"
    done
  done
  shopt -u nullglob
  (( found )) || fail_now "formal/${FORMAL_MODEL:-*} has no <Model>.cfg + <Model>.tla pairs"
}
