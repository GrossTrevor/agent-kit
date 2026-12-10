# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, LOGDIR, ACCEPT are set by the driver
# agent-verify audit (core-verify R33; design.md "diff, audit, paths, formal, e2e"). Sourced; defines functions only.
# A read-only scan of the whole repo's EXISTING code: semgrep (or each applied module's `scan all`), gitleaks dir,
# tracked dotenv files and client-exposed secret names. Nothing outside .agent/ is written and the verify stamp is never
# touched (R10). Findings go to .agent/audit/findings.tsv as <tool> TAB <rule> TAB <file> TAB <line>, and a report to
# .agent/audit/report.md. A matched value is never written anywhere (R30): tool output goes to a temporary file that is
# removed once its rows are read. --accept makes the current findings the baseline; a finding is accepted when its
# tool, rule and file are in it (the line may move).

av_audit_tmp() { mktemp "${TMPDIR:-/tmp}/av-audit.XXXXXX"; }

av_audit_semgrep() {  # step: semgrep --json over the whole repo, no baseline; appends rows to $AV_AUDIT_TSV
  local tmp rc=0
  if av_repo_vendored; then echo "the whole repo is in VENDORED_PATHS: nothing to scan"; av_warn_vendored; return 0; fi
  tmp=$(av_audit_tmp) || return 1
  av_semgrep_args
  semgrep scan "${AV_SG_ARGS[@]}" --json -o "$tmp" . || rc=$?
  if (( rc == 0 )) && [[ -s "$tmp" ]]; then
    jq -r --arg root "$ROOT/" \
      '.results[]? | ["semgrep", .check_id, (.path | ltrimstr("./") | ltrimstr($root)), (.start.line | tostring)] | @tsv' \
      "$tmp" >> "$AV_AUDIT_TSV" || rc=1
  fi
  rm -f "$tmp"
  return $rc
}

av_audit_fallback() {  # semgrep doesn't work: each applied module's `scan all`; sets AV_FB_RAN
  local mod name
  AV_FB_RAN=0
  for mod in "${AV_MODS[@]}"; do
    name=${mod##*/}; name=${name%.sh}
    av_call "$mod" "$name" scan all "$AV_AUDIT_TSV"
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name scan all" "$AV_ERR" "$name scan all exited $AV_RC"
    [[ "$AV_RC" == 3 ]] || AV_FB_RAN=1
  done
}

av_audit_code() {
  local probe
  if skipped semgrep; then note "code audit skipped (semgrep is in SKIP): no fallback scanner runs either"; return 0; fi
  av_applied_modules
  if probe=$(av_semgrep_works); then
    av_collect_packs
    step extra "rule packs exist" av_packs_exist
    step extra "audit semgrep" av_audit_semgrep
    return 0
  fi
  av_audit_fallback
  if (( AV_FB_RAN )); then
    warn "semgrep isn't working ($probe): audit used only the modules' fallback rules; semgrep's own rules did NOT run"
  else
    warn "semgrep isn't working ($probe) and no stack module offers a fallback: audit skips code rules ($(reinstall_hint semgrep))"
  fi
}

av_audit_gitleaks() {  # step: gitleaks dir over the files, redacted; appends rows to $AV_AUDIT_TSV
  local tmp cfg="$LOGDIR/audit-gitleaks.toml" rc=0
  tmp=$(av_audit_tmp) || return 1
  av_gitleaks_config "$cfg" dir
  gitleaks dir --no-banner --redact --exit-code 0 --config "$cfg" --report-format json --report-path "$tmp" . || rc=$?
  if (( rc == 0 )) && [[ -s "$tmp" ]]; then
    jq -r --arg root "$ROOT/" \
      '.[]? | ["gitleaks", .RuleID, (.File | ltrimstr($root) | ltrimstr("./")), (.StartLine | tostring)] | @tsv' \
      "$tmp" >> "$AV_AUDIT_TSV" || rc=1
  fi
  rm -f "$tmp"
  return $rc
}

av_tsv_esc() {  # av_tsv_esc <text>: sets AV_ESC, with \, tab, newline and CR as C-style escapes so a row keeps its columns
  local t=$1
  t=${t//\\/\\\\}; t=${t//$'\t'/\\t}; t=${t//$'\n'/\\n}; t=${t//$'\r'/\\r}
  AV_ESC=$t
}

av_audit_values() {  # step: tracked dotenv files, and client-exposed secret names in tracked files
  local f path ln
  while IFS= read -r -d '' f; do
    if av_is_real_envfile "$f"; then av_tsv_esc "$f"; printf 'values\tenv-file-tracked\t%s\t1\n' "$AV_ESC" >> "$AV_AUDIT_TSV"; fi
  done < <(git -C "$ROOT" ls-files -z)
  av_exposed_re
  if [[ -n "$AV_EXPOSED_RE" ]]; then
    while IFS=: read -r path ln _; do
      [[ -n "$path" ]] || continue
      av_tsv_esc "$path"; printf 'values\tpublic-env-secret-name\t%s\t%s\n' "$AV_ESC" "$ln" >> "$AV_AUDIT_TSV"
    done < <(git -C "$ROOT" -c grep.column=false -c color.grep=never -c color.ui=never grep --no-color -nIE -e "$AV_EXPOSED_RE" -- . ':!*.md' 2>/dev/null)
  fi
  local audit_values
  ka_val audit_values AUDIT_VALUES
  if [[ "$audit_values" == on ]]; then av_audit_value_rules || return 1; fi
  echo "value scan done"
}

av_audit_value_rules() {  # AUDIT_VALUES=on (R21): tracked lines against VALUE_RULES and IDENTIFIER_PATTERNS, redacted
  local re path ln text cand rc=0 s i c q
  local -a args=()
  local -A skip=() seen=()
  av_values_init
  for re in "${AV_VR_RES[@]}"; do args+=(-e "$re"); done
  [[ -z "$AV_IDENT_RE" ]] || args+=(-e "$AV_IDENT_RE")
  (( ${#args[@]} )) || return 0
  # The candidates are chosen on the raw line, but VALUE_ALLOW and FAKE_IDS strings are removed before a rule is tried
  # (as full does), so a line holding one of them must reach av_value_kind_v too: each, as a literal ERE (review S3 F9).
  if (( ${#AV_VR_RES[@]} )); then
    for s in ${AV_STRIP[@]+"${AV_STRIP[@]}"}; do
      q=""
      for ((i = 0; i < ${#s}; i++)); do
        c=${s:i:1}
        [[ "$c" =~ [][\\.*^\$|{}()+?] ]] && q+=\\
        q+=$c
      done
      args+=(-e "$q")
    done
  fi
  cand=$(av_audit_tmp) || return 1
  # -z: NUL after the path and after the line number, so a path holding a colon splits right (review S3 F10)
  git -C "$ROOT" -c grep.column=false -c color.grep=never -c color.ui=never grep --no-color -nIEz "${args[@]}" -- . > "$cand" 2>/dev/null || rc=$?
  if (( rc > 1 )); then rm -f "$cand"; echo "git grep failed (exit $rc)"; return 1; fi
  while IFS= read -r -d '' path && IFS= read -r -d '' ln && IFS= read -r text; do
    [[ -n "$path" && -z "${seen[$path:$ln]+x}" ]] || continue
    seen[$path:$ln]=1
    if [[ -z "${skip[$path]+x}" ]]; then
      if [[ "$path" == .agent/* ]] || av_is_vendored "$path"; then skip[$path]=1; else skip[$path]=0; fi
    fi
    [[ "${skip[$path]}" == 0 ]] || continue
    av_value_kind_v "$path" "$text"
    [[ -z "$AV_VK" ]] || { av_tsv_esc "$path"; printf 'values\t%s\t%s\t%s\n' "$AV_VK" "$AV_ESC" "$ln" >> "$AV_AUDIT_TSV"; }
  done < "$cand"
  rm -f "$cand"
  return 0
}

av_audit_repo() {  # scan one checkout (ROOT and the cwd) and append its table to the report; a workspace repo gets a section
  local tool rule file line key status vend v pre="" lab=${AV_REPO_LABEL:-} tsv
  local -a vlist=()
  while IFS= read -r v; do [[ -z "$v" ]] || vlist+=("$v"); done < <(av_vendored_list)
  if [[ -n "$lab" ]]; then tsv="$adir/.repo.tsv"; pre="$lab/"; else tsv="$adir/findings.tsv"; fi
  AV_AUDIT_TSV=$tsv
  : > "$tsv"
  av_audit_code
  if skipped gitleaks; then note "secret audit skipped (gitleaks is in SKIP)"
  elif av_gitleaks_ok >/dev/null 2>&1; then step extra "audit gitleaks (files)" av_audit_gitleaks
  else warn "gitleaks isn't working: audit skips secrets ($(reinstall_hint gitleaks))"; fi
  step extra "audit risky values (tracked files)" av_audit_values

  {
    [[ -z "$lab" ]] || printf '## %s\n\n' "$lab"
    echo "| status | tool | rule | file:line | vendored |"; echo "|---|---|---|---|---|"
  } >> "$out"
  while IFS=$'\t' read -r tool rule file line; do
    [[ -n "$tool" ]] || continue
    key="$tool|$rule|$pre$file"; vend=""
    for v in "${vlist[@]}"; do
      if [[ "$file" == "$v" || "$file" == "$v"/* ]]; then vend="yes"; n_v=$((n_v + 1)); break; fi
    done
    if [[ -n "${baseline[$key]+x}" ]]; then status=accepted; n_acc=$((n_acc + 1))
    else status=NEW; n_new=$((n_new + 1)); fi
    echo "| $status | $tool | $rule | $file:$line | $vend |" >> "$out"
  done < "$tsv"
  [[ -z "$lab" ]] || { echo >> "$out"; awk -F'\t' -v OFS='\t' -v p="$pre" '{ $3 = p $3; print }' "$tsv" >> "$adir/findings.tsv"; rm -f "$tsv"; }
  return 0
}

mode_audit() {
  local adir="$ROOT/.agent/audit" out acc tool rule file
  local n_new=0 n_acc=0 n_v=0
  local -A baseline=()
  AV_AUDIT_TSV="$adir/findings.tsv"; out="$adir/report.md"; acc="$adir/accepted.tsv"
  mkdir -p "$adir" || fail_now 'at "audit directory"'
  : > "$AV_AUDIT_TSV"
  need jq "not installed" >/dev/null 2>&1 || { warn "jq isn't installed: audit can't read the scanners' output"; fail_now 'at "audit needs jq"'; }
  if [[ -f "$acc" ]]; then
    while IFS=$'\t' read -r tool rule file _; do baseline["$tool|$rule|$file"]=1; done < "$acc"
  fi
  {
    echo "# Audit of existing code"; echo
    echo "Read-only scan of the whole repo. Matched values are never shown."; echo
  } > "$out"
  # In a workspace every repo is scanned from inside (ROOT and the cwd are the repo) and gets a section; findings.tsv
  # and the baseline name a file as <repo>/<path>.
  if av_ws_active; then ALL=1 av_ws_each av_audit_repo; else av_audit_repo; fi
  printf '\nAUDIT: %d new, %d accepted, %d in vendored code. Report: %s\n' "$n_new" "$n_acc" "$n_v" ".agent/audit/report.md"
  if (( ACCEPT )); then
    cp "$adir/findings.tsv" "$acc" || fail_now 'at "record the baseline"'
    note "accepted all $(wc -l < "$adir/findings.tsv") current findings; later audits show only new ones"
  else
    note "Review the report, then 'agent-verify audit --accept' to accept what's there as the baseline."
  fi
}
