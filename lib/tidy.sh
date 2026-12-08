#!/usr/bin/env bash
# lib/tidy.sh — kit-info tidy: what is stale in each repo's linked worktrees and branches. Sourced by bin/kit-info only.
# Read-only: it writes nothing in any repo. Every git call is `git --no-optional-locks`, and GIT_OPTIONAL_LOCKS=0 is
# exported, so even a `status` never refreshes an index. Every list comes from git (never a glob); the worktree list is
# read with an exit sentinel, so a failing git can't pass for an empty repo. Design: docs/specs/core-0-7-0-tidy/design.md
# sections 2 and 3. A later task adds sessions (T4), --script (T6) and the health count (T8) to this file.
export GIT_OPTIONAL_LOCKS=0

TIDY_DAY=86400

# tidy_now: epoch seconds. KIT_TIDY_NOW is a test hook, never an adapter key.
tidy_now() { if [[ "${KIT_TIDY_NOW:-}" =~ ^[0-9]+$ ]]; then printf '%s' "$KIT_TIDY_NOW"; else date +%s; fi; }

# tidy_q <var> <text>: <var> = <text> as printf %q prints it, so an odd name can't break a line.
tidy_q() { local _tq; printf -v _tq "%q" "$2"; printf -v "$1" "%s" "$_tq"; }
# tidy_plain <var> <text>: <text> with control characters shown as ?, for free text such as a lock reason.
tidy_plain() { printf -v "$1" '%s' "${2//[[:cntrl:]]/?}"; }

# tidy_ancestor <sha> <ref>: 0 only when git says <sha> is in <ref>'s history. An error counts as "no": keep, don't delete.
tidy_ancestor() { git --no-optional-locks -C "$TIDY_REPO" merge-base --is-ancestor "$1" "$2" 2>/dev/null; }

# tidy_holder <sha> <allow_prefix 0|1> <self branch>: TIDY_HOLD is what holds <sha>, or "" for unmerged. In R2's order:
# the base branch, a remote-tracking branch of the base, then (D-4 A: only for a branch that isn't itself a
# BRANCH_PREFIX one) each other BRANCH_PREFIX branch, by name.
tidy_holder() {
  local sha=$1 allow=$2 self=$3 x
  TIDY_HOLD=""
  if (( TIDY_BASE_OK )) && tidy_ancestor "$sha" "refs/heads/$TIDY_BASE"; then TIDY_HOLD=$TIDY_BASE; return 0; fi
  for x in ${TIDY_REMOTES[@]+"${TIDY_REMOTES[@]}"}; do
    if tidy_ancestor "$sha" "$x"; then TIDY_HOLD=${x#refs/remotes/}; return 0; fi
  done
  (( allow )) || return 0
  for x in ${TIDY_PFX[@]+"${TIDY_PFX[@]}"}; do
    [[ "$x" == "$self" ]] && continue
    if tidy_ancestor "$sha" "refs/heads/$x"; then TIDY_HOLD=$x; return 0; fi
  done
  return 0
}

# tidy_scan <repo> <main> <days> <now> <here>: reads one repo into the TW_* (linked worktrees) and TB_* (branches)
# arrays, with each entry's verdict. Returns 1, with TIDY_WHY, when the repo can't be read.
tidy_scan() {
  local repo=$1 main=$2 days=$3 now=$4 here=$5
  local f p="" h="" b="" lk=0 lr="" pr=0 st=1 i n out line name sha ts rem x top gd ma mi age
  TIDY_REPO=$repo TIDY_WHY=""
  TW_P=() TW_H=() TW_B=() TW_LK=() TW_LR=() TW_PR=()
  TW_AGE=() TW_DIRTY=() TW_HOLD=() TW_REASONS=() TW_CLEAN=() TW_STALE=() TW_UNRD=() TW_SUB=()
  TB_N=() TB_SHA=() TB_AGE=() TB_HOLD=() TB_REASONS=() TB_CLEAN=() TB_STALE=()
  TIDY_REMOTES=() TIDY_PFX=()
  declare -gA TIDY_KEPT_WT=()
  top=$(git --no-optional-locks -C "$repo" rev-parse --show-toplevel 2>/dev/null) || { TIDY_WHY="git doesn't see a repository here"; return 1; }
  [[ "$(realpath -m -- "$top")" == "$(realpath -m -- "$repo")" ]] || { TIDY_WHY="git doesn't see a repository here"; return 1; }
  TIDY_BASE=$(base_branch "$repo" "$main")
  TIDY_BASE_OK=0
  git --no-optional-locks -C "$repo" rev-parse --verify -q "refs/heads/$TIDY_BASE^{commit}" >/dev/null 2>&1 && TIDY_BASE_OK=1

  # 1. The worktree list, with an exit sentinel. Entry 0 is the main checkout.
  while IFS= read -r -d '' f; do
    case $f in
      'worktree '*|'@@tidy-exit '*)
        if [[ -n $p ]]; then TW_P+=("$p"); TW_H+=("$h"); TW_B+=("$b"); TW_LK+=("$lk"); TW_LR+=("$lr"); TW_PR+=("$pr"); fi
        p="" h="" b="" lk=0 lr="" pr=0
        if [[ $f == '@@tidy-exit '* ]]; then st=${f#@@tidy-exit }; else p=${f#worktree }; fi ;;
      'HEAD '*) h=${f#HEAD } ;;
      'branch refs/heads/'*) b=${f#branch refs/heads/} ;;
      locked) lk=1 ;;
      'locked '*) lk=1; lr=${f#locked } ;;
      prunable|'prunable '*) pr=1 ;;
    esac
  done < <(git --no-optional-locks -C "$repo" worktree list --porcelain -z 2>/dev/null; printf '@@tidy-exit %d\0' $?)
  if [[ "$st" != 0 ]] || (( ${#TW_P[@]} == 0 )); then TIDY_WHY="git worktree list failed"; return 1; fi

  # 2. Branches, refs and the remote-tracking branches of the base.
  out=$(git --no-optional-locks -C "$repo" for-each-ref --format='%(refname)%09%(objectname)%09%(committerdate:unix)' refs/heads/ 2>/dev/null) \
    || { TIDY_WHY="git for-each-ref failed"; return 1; }
  rem=$(git --no-optional-locks -C "$repo" for-each-ref --format='%(refname)' refs/remotes/ 2>/dev/null) \
    || { TIDY_WHY="git for-each-ref failed"; return 1; }
  while IFS= read -r x; do
    [[ "$x" == refs/remotes/?*/"$TIDY_BASE" ]] && TIDY_REMOTES+=("$x")
  done <<<"$rem"
  local pfx; ka_val pfx BRANCH_PREFIX
  local -a bn=() bs=() bt=()
  while IFS=$'\t' read -r line sha ts; do
    [[ -n "$line" ]] || continue
    name=${line#refs/heads/}
    bn+=("$name"); bs+=("$sha"); bt+=("$ts")
    if [[ -n "$pfx" && "$name" == "$pfx"* && "$name" != "$TIDY_BASE" ]]; then TIDY_PFX+=("$name"); fi
  done <<<"$out"

  # 3. Each linked worktree (index 0 is the main checkout and never a candidate).
  for (( i = 1; i < ${#TW_P[@]}; i++ )); do
    p=${TW_P[i]}; b=${TW_B[i]}
    age="?"; TW_DIRTY[i]="" TW_UNRD[i]=0 TW_SUB[i]=0
    if (( ! TW_PR[i] )) && [[ -d "$p" ]]; then
      gd=$(git --no-optional-locks -C "$p" rev-parse --absolute-git-dir 2>/dev/null) || gd=""
      if [[ -n "$gd" ]]; then
        ma=$(stat -c %Y -- "$gd/HEAD" 2>/dev/null) || ma=""
        mi=$(stat -c %Y -- "$gd/index" 2>/dev/null) || mi=""
        # Under a fixed clock (KIT_TIDY_NOW, the test hook) a modification time after it is the real clock showing
        # through, not an edit "in the future", so it is left out. With the real clock, a later time counts as now.
        if [[ "${KIT_TIDY_NOW:-}" =~ ^[0-9]+$ ]]; then
          [[ "$ma" =~ ^[0-9]+$ ]] && (( ma > now )) && ma=""
          [[ "$mi" =~ ^[0-9]+$ ]] && (( mi > now )) && mi=""
        fi
        [[ "$ma" =~ ^[0-9]+$ ]] || { ma=$mi; mi=""; }
        if [[ "$ma" =~ ^[0-9]+$ ]]; then
          [[ "$mi" =~ ^[0-9]+$ ]] && (( mi > ma )) && ma=$mi
          age=$(( now > ma ? now - ma : 0 ))
        fi
      fi
      TW_DIRTY[i]=$(tidy_dirty "$p") || { TW_DIRTY[i]=""; TW_UNRD[i]=1; }
      # git refuses `worktree remove` (and the script never forces) for a worktree with a populated submodule.
      if [[ -n "$gd" ]] && tidy_submodules "$p" "$gd"; then TW_SUB[i]=1; fi
    fi
    TW_AGE[i]=$age
    TW_STALE[i]=0
    [[ "$age" != "?" ]] && (( age >= days * TIDY_DAY )) && TW_STALE[i]=1
    n=1; [[ -n "$pfx" && -n "$b" && "$b" == "$pfx"* ]] && n=0
    tidy_holder "${TW_H[i]}" "$n" "$b"; TW_HOLD[i]=$TIDY_HOLD
    local -a rs=()
    if (( TW_PR[i] )); then
      TW_STALE[i]=1
      [[ "$(realpath -m -- "$p")" == "$here" ]] && rs+=("this checkout")
    else
      [[ "$age" == "?" ]] && rs+=("age unknown")
      (( TW_STALE[i] )) || { [[ "$age" == "?" ]] || rs+=("fresh"); }
      [[ -z "${TW_HOLD[i]}" ]] && rs+=("unmerged")
      [[ -n "${TW_DIRTY[i]}" ]] && rs+=("dirty")
      (( TW_UNRD[i] )) && rs+=("status unreadable")
      (( TW_SUB[i] )) && rs+=("submodules")
      (( TW_LK[i] )) && rs+=("locked")
      [[ "$(realpath -m -- "$p")" == "$here" ]] && rs+=("this checkout")
    fi
    TW_REASONS[i]=$(IFS=,; printf '%s' "${rs[*]}" | sed 's/,/, /g')
    TW_CLEAN[i]=0; (( ${#rs[@]} )) || TW_CLEAN[i]=1
    if (( ! TW_CLEAN[i] )) && [[ -n "$b" ]]; then TIDY_KEPT_WT[$b]=1; fi
  done

  # 4. Branches: worktree-*, BRANCH_PREFIX*, or checked out in a linked worktree; never the base.
  local -A inwt=()
  for (( i = 1; i < ${#TW_P[@]}; i++ )); do [[ -n "${TW_B[i]}" ]] && inwt[${TW_B[i]}]=1; done
  for (( i = 0; i < ${#bn[@]}; i++ )); do
    name=${bn[i]}
    [[ "$name" == "$TIDY_BASE" ]] && continue
    if [[ "$name" != worktree-* && -z "${inwt[$name]:-}" && ! ( -n "$pfx" && "$name" == "$pfx"* ) ]]; then continue; fi
    local bage bstale
    n=1; [[ -n "$pfx" && "$name" == "$pfx"* ]] && n=0
    tidy_holder "${bs[i]}" "$n" "$name"
    ts=${bt[i]}; bage=$(( now > ts ? now - ts : 0 ))
    bstale=0; (( bage >= days * TIDY_DAY )) && bstale=1
    local -a rs=()
    (( bstale )) || rs+=("fresh")
    [[ -z "$TIDY_HOLD" ]] && rs+=("unmerged")
    [[ -n "${TIDY_KEPT_WT[$name]:-}" ]] && rs+=("checked out in a kept worktree")
    if [[ -n "${TW_B[0]}" && "${TW_B[0]}" == "$name" ]]; then
      if [[ "$(realpath -m -- "${TW_P[0]}")" == "$here" ]]; then rs+=("this checkout"); else rs+=("checked out in the main checkout"); fi
    fi
    TB_N+=("$name"); TB_SHA+=("${bs[i]}"); TB_AGE+=("$bage"); TB_HOLD+=("$TIDY_HOLD"); TB_STALE+=("$bstale")
    TB_REASONS+=("$(IFS=,; printf '%s' "${rs[*]}" | sed 's/,/, /g')")
    if (( ${#rs[@]} )); then TB_CLEAN+=(0); else TB_CLEAN+=(1); fi
  done
  return 0
}

# tidy_dirty <worktree>: the first three paths git doesn't have there (modified, staged or untracked), then ... Returns 1
# when git status fails or can't be read (read with an exit sentinel), so an unreadable worktree never reads as clean.
tidy_dirty() {
  local f skip=0 cnt=0 names="" nm sts st=1
  while IFS= read -r -d '' f; do
    if (( skip )); then skip=0; continue; fi
    if [[ "$f" == '@@tidy-exit '* ]]; then st=${f#@@tidy-exit }; continue; fi
    [[ ${#f} -gt 3 ]] || continue
    sts=${f:0:2}; nm=${f:3}
    [[ "$sts" == [RC]* || "$sts" == ?[RC] ]] && skip=1
    cnt=$(( cnt + 1 ))
    if (( cnt <= 3 )); then tidy_q nm "$nm"; names+="${names:+ }$nm"; fi
  done < <(git --no-optional-locks -C "$1" status --porcelain -z --untracked-files=all 2>/dev/null; printf '@@tidy-exit %d\0' $?)
  (( cnt > 3 )) && names+=" ..."
  printf '%s' "$names"
  [[ "$st" == 0 ]]
}

# tidy_submodules <worktree> <git dir>: 0 when the worktree holds a populated submodule, or when that can't be told (keep
# it: git refuses to remove one, and the script never forces). git's own two signs: a modules/ directory in the
# worktree's git dir, or a gitlink in its index whose directory is a repository.
tidy_submodules() {
  local p=$1 gd=$2 f st=1 mode path
  [[ -d "$gd/modules" ]] && return 0
  while IFS= read -r -d '' f; do
    if [[ "$f" == '@@tidy-exit '* ]]; then st=${f#@@tidy-exit }; continue; fi
    mode=${f%% *}
    [[ "$mode" == 160000 ]] || continue
    path=${f#*$'\t'}
    [[ -e "$p/$path/.git" ]] && return 0
  done < <(git --no-optional-locks -C "$p" ls-files -z --stage 2>/dev/null; printf '@@tidy-exit %d\0' $?)
  [[ "$st" == 0 ]] || return 0
  return 1
}

# tidy_health_count <repo> <main>: prints how many linked worktrees R8 step 1 would clean up at 7 days (stale by R3, held
# by R2, clean, unlocked, not the checkout you're in). Cheap checks first: age and lock from the list, then the
# ancestor checks, and git status only for what's left. Branches without a worktree are never looked at, and nothing
# is printed (rc 1) when git can't be read. It never calls claude.
tidy_health_count() {
  local repo=$1 main=$2 now here top f p="" h="" b="" lk=0 pr=0 st=1 i n=0 out line pfx name
  local gd ma mi age x d
  local -a P=() H=() B=() LK=() PR=() GD=()
  now=$(tidy_now)
  TIDY_REPO=$repo
  top=$(git --no-optional-locks -C "$repo" rev-parse --show-toplevel 2>/dev/null) || return 1
  [[ "$(realpath -m -- "$top")" == "$(realpath -m -- "$repo")" ]] || return 1
  here=$(git --no-optional-locks rev-parse --show-toplevel 2>/dev/null) && here=$(realpath -m -- "$here") || here=""
  while IFS= read -r -d '' f; do
    case $f in
      'worktree '*|'@@tidy-exit '*)
        if [[ -n $p ]]; then P+=("$p"); H+=("$h"); B+=("$b"); LK+=("$lk"); PR+=("$pr"); fi
        p="" h="" b="" lk=0 pr=0
        if [[ $f == '@@tidy-exit '* ]]; then st=${f#@@tidy-exit }; else p=${f#worktree }; fi ;;
      'HEAD '*) h=${f#HEAD } ;;
      'branch refs/heads/'*) b=${f#branch refs/heads/} ;;
      locked|'locked '*) lk=1 ;;
      prunable|'prunable '*) pr=1 ;;
    esac
  done < <(git --no-optional-locks -C "$repo" worktree list --porcelain -z 2>/dev/null; printf '@@tidy-exit %d\0' $?)
  [[ "$st" == 0 ]] || return 1
  (( ${#P[@]} > 1 )) || { printf '0\n'; return 0; }
  # The cheap pass: a linked, unlocked, present worktree whose age is known and at least 7 days.
  local -a cand=()
  for (( i = 1; i < ${#P[@]}; i++ )); do
    (( LK[i] || PR[i] )) && continue
    [[ -d "${P[i]}" ]] || continue
    [[ "$(realpath -m -- "${P[i]}")" == "$here" ]] && continue
    gd=$(git --no-optional-locks -C "${P[i]}" rev-parse --absolute-git-dir 2>/dev/null) || continue
    ma=$(stat -c %Y -- "$gd/HEAD" 2>/dev/null) || ma=""
    mi=$(stat -c %Y -- "$gd/index" 2>/dev/null) || mi=""
    if [[ "${KIT_TIDY_NOW:-}" =~ ^[0-9]+$ ]]; then
      [[ "$ma" =~ ^[0-9]+$ ]] && (( ma > now )) && ma=""
      [[ "$mi" =~ ^[0-9]+$ ]] && (( mi > now )) && mi=""
    fi
    [[ "$ma" =~ ^[0-9]+$ ]] || { ma=$mi; mi=""; }
    [[ "$ma" =~ ^[0-9]+$ ]] || continue
    [[ "$mi" =~ ^[0-9]+$ ]] && (( mi > ma )) && ma=$mi
    age=$(( now > ma ? now - ma : 0 ))
    (( age >= 7 * TIDY_DAY )) && { cand+=("$i"); GD[i]=$gd; }
  done
  (( ${#cand[@]} )) || { printf '0\n'; return 0; }
  # Held (R2): the base, a remote-tracking base, then other BRANCH_PREFIX branches (not for a prefixed branch itself).
  TIDY_BASE=$(base_branch "$repo" "$main")
  TIDY_BASE_OK=0
  git --no-optional-locks -C "$repo" rev-parse --verify -q "refs/heads/$TIDY_BASE^{commit}" >/dev/null 2>&1 && TIDY_BASE_OK=1
  TIDY_REMOTES=() TIDY_PFX=()
  out=$(git --no-optional-locks -C "$repo" for-each-ref --format='%(refname)' refs/remotes/ refs/heads/) || return 1
  ka_val pfx BRANCH_PREFIX
  while IFS= read -r line; do
    [[ "$line" == refs/remotes/?*/"$TIDY_BASE" ]] && TIDY_REMOTES+=("$line")
    if [[ "$line" == refs/heads/* ]]; then
      name=${line#refs/heads/}
      [[ -n "$pfx" && "$name" == "$pfx"* && "$name" != "$TIDY_BASE" ]] && TIDY_PFX+=("$name")
    fi
  done <<<"$out"
  for i in "${cand[@]}"; do
    b=${B[i]}
    x=1; [[ -n "$pfx" && -n "$b" && "$b" == "$pfx"* ]] && x=0
    tidy_holder "${H[i]}" "$x" "$b"
    [[ -n "$TIDY_HOLD" ]] || continue
    d=$(tidy_dirty "${P[i]}") || continue
    [[ -z "$d" ]] || continue
    ! tidy_submodules "${P[i]}" "${GD[i]}" || continue
    n=$(( n + 1 ))
  done
  printf '%s\n' "$n"
}

# tidy_days <seconds>: an age as <n>d.
tidy_days() { printf '%sd' "$(( $1 / TIDY_DAY ))"; }

# tidy_verdict <clean 0|1> <reasons>: the verdict text a row ends with.
tidy_verdict() { if (( $1 )); then printf 'clean up'; else printf 'kept: %s' "$2"; fi; }

# tidy_print_repo <name>: the repo's section, and TIDY_STALE_W / _B / TIDY_CLEAN counts added to.
tidy_print_repo() {
  local name=$1 i q hold age row lr br
  printf '%s  (base branch: %s)\n' "$name" "$TIDY_BASE"
  for (( i = 1; i < ${#TW_P[@]}; i++ )); do
    tidy_q q "${TW_P[i]}"
    hold=${TW_HOLD[i]:-unmerged}; [[ "$hold" == unmerged ]] || hold="held by $hold"
    age=${TW_AGE[i]}; [[ "$age" == "?" ]] || age=$(tidy_days "$age")
    br="(detached)"; [[ -z "${TW_B[i]}" ]] || tidy_q br "${TW_B[i]}"
    row="  $q  $br  $age  $hold"
    [[ -n "${TW_DIRTY[i]}" ]] && row+="  dirty: ${TW_DIRTY[i]}"
    if (( TW_LK[i] )); then tidy_plain lr "${TW_LR[i]}"; row+="  locked${lr:+: $lr}"; fi
    (( TW_PR[i] )) && row+="  prunable"
    printf '%s  %s\n' "$row" "$(tidy_verdict "${TW_CLEAN[i]}" "${TW_REASONS[i]}")"
    (( TW_STALE[i] )) && TIDY_STALE_W=$(( TIDY_STALE_W + 1 ))
    (( TW_CLEAN[i] )) && TIDY_CLEAN=$(( TIDY_CLEAN + 1 ))
  done
  for (( i = 0; i < ${#TB_N[@]}; i++ )); do
    tidy_q q "${TB_N[i]}"
    hold=${TB_HOLD[i]:-unmerged}; [[ "$hold" == unmerged ]] || hold="held by $hold"
    printf '  %s  %s  %s  %s\n' "$q" "$(tidy_days "${TB_AGE[i]}")" "$hold" "$(tidy_verdict "${TB_CLEAN[i]}" "${TB_REASONS[i]}")"
    (( TB_STALE[i] )) && TIDY_STALE_B=$(( TIDY_STALE_B + 1 ))
    (( TB_CLEAN[i] )) && TIDY_CLEAN=$(( TIDY_CLEAN + 1 ))
  done
}

# tidy_sessions <days> <now>: the sessions the claude CLI lists for this kit (its `agents --json --all --cwd <kit root>`),
# or one line saying why they weren't checked (design section 5, D-1 A). That command is the only source: nothing under
# ~/.claude/ is read. Sets TIDY_STALE_S to the stale count (0 when not checked). A session is never cleaned up, so none
# counts to clean up.
tidy_sessions() {
  local days=$1 now=$2 root secs raw rc=0 rows id nm st ep age verdict q1 q2 q3
  TIDY_STALE_S=0 TIDY_SESS_CMT=()
  secs=${KIT_TIDY_SESSIONS_SECS:-20}
  [[ "$secs" =~ ^[0-9]+$ ]] && (( secs > 0 )) || secs=20
  if ! command -v claude >/dev/null 2>&1; then echo "sessions: not checked: claude isn't installed"; return 0; fi
  root=$(kc_find_root "$PWD") || { echo "sessions: not checked: the kit root isn't known"; return 0; }
  raw=$(timeout -k 2 "$secs" claude agents --json --all --cwd "$root" </dev/null 2>/dev/null) || rc=$?
  if (( rc == 124 || rc == 137 )); then echo "sessions: not checked: claude took too long"; return 0; fi
  if (( rc != 0 )); then echo "sessions: not checked: claude exited with an error"; return 0; fi
  if ! jq -e 'type == "array" and all(.[]; type == "object")' >/dev/null 2>&1 <<<"$raw"; then
    echo "sessions: not checked: claude printed something unexpected"; return 0
  fi
  # startedAt: ISO 8601 (fraction dropped, which fromdateiso8601 refuses) or epoch milliseconds; else empty (age ?).
  rows=$(jq -r '.[] | [ (.id // "" | tostring), (.name // "" | tostring), (.state // "" | tostring),
      ( .startedAt | if type == "number" then (. / 1000 | floor)
          elif type == "string" then (sub("\\.[0-9]+"; "") | try fromdateiso8601 catch "")
          else "" end | tostring ) ] | map(gsub("[[:cntrl:]]"; "?")) | join("\u001f")' 2>/dev/null <<<"$raw") \
    || { echo "sessions: not checked: claude printed something unexpected"; return 0; }
  echo "sessions (from claude agents --json --all, for this kit; Claude Code's own files aren't read):"
  if [[ -z "$rows" ]]; then echo "  none listed"; return 0; fi
  while IFS=$'\x1f' read -r id nm st ep; do
    tidy_plain id "$id"; tidy_plain nm "$nm"; tidy_plain st "$st"
    tidy_q q1 "$id"; tidy_q q2 "$nm"; tidy_q q3 "$st"
    age="?" verdict="age unknown"
    if [[ "$ep" =~ ^[0-9]+$ ]]; then
      age=$(( now > ep ? now - ep : 0 ))
      if (( age >= days * TIDY_DAY )); then verdict="stale"; TIDY_STALE_S=$(( TIDY_STALE_S + 1 ))
        TIDY_SESS_CMT+=("# stale session $id ($st, $(( age / TIDY_DAY )) days): claude rm $q1")
      else verdict="fresh"; fi
      age=$(tidy_days "$age")
    fi
    printf '  session %s  %s  %s  %s  %s\n' "$q1" "$q2" "$q3" "$age" "$verdict"
  done <<<"$rows"
  return 0
}

# tidy_script_repo <body var>: appends one repo's commands (R8's order: remove, prune, delete) to <body var>, for the
# repo tidy_scan just read. Every word is printf %q'd; the repo and worktree paths are absolute as git lists them.
tidy_script_repo() {
  local -n _body=$1
  local i repo qr qp prune=0 msg
  repo=${TW_P[0]}; tidy_q qr "$repo"
  for (( i = 1; i < ${#TW_P[@]}; i++ )); do
    (( TW_CLEAN[i] )) || continue
    if (( TW_PR[i] )); then prune=1; continue; fi
    prune=1  # a removal is followed by the prune, so no stale record of it is left
    tidy_q qp "${TW_P[i]}"
    printf -v msg 'echo %q\n' "Removing worktree ${TW_P[i]} in $repo"
    _body+="$msg"
    _body+="rm_worktree $qr $qp ${TW_H[i]}"$'\n'  # D-6 A: stops if its HEAD moved since the listing
  done
  if (( prune )); then
    printf -v msg 'echo %q\n' "Pruning worktrees in $repo"
    _body+="$msg"
    _body+="git -C $qr worktree prune"$'\n'
  fi
  for (( i = 0; i < ${#TB_N[@]}; i++ )); do
    (( TB_CLEAN[i] )) || continue
    tidy_q qp "${TB_N[i]}"
    printf -v msg 'echo %q\n' "Deleting branch ${TB_N[i]} in $repo"
    _body+="$msg"
    _body+="del_branch $qr $qp ${TB_SHA[i]}"$'\n'
  done
}

# tidy_script <main> <days> <sessions 0|1> <now> <here>: --script (design section 4). It only prints text; nothing here
# changes a repo. A repo that can't be read is named on stderr and left out (exit 1).
tidy_script() {
  local main=$1 days=$2 sessions=$3 now=$4 here=$5 repos repo name rc=0 body="" c cmts=""
  repos=$(kc_repos "$main") || { echo "kit-info: couldn't list the kit's repos" >&2; return 2; }
  while IFS= read -r repo; do
    [[ -n "$repo" ]] || continue
    name=$(kc_repo_name "$repo" "$main")
    if tidy_scan "$repo" "$main" "$days" "$now" "$here"; then
      tidy_script_repo body
    else
      printf '%s: cannot read: %s; the script leaves it out\n' "$name" "$TIDY_WHY" >&2
      rc=1
    fi
  done <<<"$repos"
  TIDY_SESS_CMT=()
  if (( sessions )); then tidy_sessions "$days" "$now" >/dev/null; fi
  for c in ${TIDY_SESS_CMT[@]+"${TIDY_SESS_CMT[@]}"}; do cmts+="$c"$'\n'; done
  printf '#!/usr/bin/env bash\nset -euo pipefail\n'
  printf '# kit-info tidy --script, %s, --days %s: removes the merged, idle, clean worktrees and branches it listed.\n' \
    "$(date -u -d "@$now" +%F 2>/dev/null || echo unknown)" "$days"
  echo '# Success: it ends with "Done.", and kit-info tidy lists none of them.'
  if [[ -z "$body" ]]; then
    printf '%s' "$cmts"
    echo 'echo "Nothing to clean up."'
    return "$rc"
  fi
  cat <<'FN'
del_branch() {  # del_branch <repo> <branch> <sha>: deletes it only while it's still at <sha>
  local now; now=$(git -C "$1" rev-parse --verify -q "refs/heads/$2") || { echo "$2 is already gone in $1"; return 0; }
  [[ "$now" == "$3" ]] || { echo "STOP: $2 in $1 moved from $3 to $now since kit-info tidy listed it" >&2; exit 1; }
  git -C "$1" branch -D -- "$2"
}
FN
  # rm_worktree only when a line uses it, so a script that removes no worktree never says `worktree remove`.
  if [[ $'\n'"$body" == *$'\n'"rm_worktree "* ]]; then
    cat <<'FN'
rm_worktree() {  # rm_worktree <repo> <path> <sha>: removes it only while its HEAD is still at <sha>
  local now="" f p=""; local -a wl=()
  if [[ -e "$2" ]]; then
    now=$(git -C "$2" rev-parse --verify -q HEAD) || { echo "STOP: can't read the HEAD of $2 in $1" >&2; exit 1; }
  else  # no directory: the HEAD git still records for it, which the prune after this would drop
    mapfile -t -d '' wl < <(git -C "$1" worktree list --porcelain -z; printf '@@exit %d\0' $?)
    [[ "${wl[${#wl[@]}-1]:-}" == "@@exit 0" ]] || { echo "STOP: can't list the worktrees of $1" >&2; exit 1; }
    for f in "${wl[@]}"; do
      case $f in 'worktree '*) p=${f#worktree } ;; 'HEAD '*) [[ "$p" == "$2" ]] && now=${f#HEAD } ;; esac
    done
    [[ -z "$now" || "$now" == "$3" ]] && { echo "$2 is already gone in $1"; return 0; }
  fi
  [[ "$now" == "$3" ]] || { echo "STOP: worktree $2 in $1 moved from $3 to $now since kit-info tidy listed it" >&2; exit 1; }
  git -C "$1" worktree remove "$2"
}
FN
  fi
  printf '%s%s' "$body" "$cmts"
  echo 'echo Done.'
  return "$rc"
}

# tidy_run <main> <days> <sessions 0|1> <script 0|1>: the listing for every repo of the kit. Exit 0, or 1 when a repo
# couldn't be read.
tidy_run() {
  local main=$1 days=$2 sessions=$3 script=$4 now repo name here rc=0 first=1 s=0 n repos
  now=$(tidy_now)
  here=$(git rev-parse --show-toplevel 2>/dev/null) && here=$(realpath -m -- "$here") || here=""
  TIDY_STALE_W=0 TIDY_STALE_B=0 TIDY_CLEAN=0
  if (( script )); then tidy_script "$main" "$days" "$sessions" "$now" "$here"; return; fi
  repos=$(kc_repos "$main") || { echo "kit-info: couldn't list the kit's repos" >&2; return 2; }
  while IFS= read -r repo; do
    [[ -n "$repo" ]] || continue
    name=$(kc_repo_name "$repo" "$main")
    (( first )) || echo
    first=0
    if tidy_scan "$repo" "$main" "$days" "$now" "$here"; then
      tidy_print_repo "$name"
    else
      printf '%s: cannot read: %s; the script leaves it out\n' "$name" "$TIDY_WHY"
      rc=1
    fi
  done <<<"$repos"
  if (( sessions )); then tidy_sessions "$days" "$now"; s=$TIDY_STALE_S; fi
  n=$(( TIDY_STALE_W + TIDY_STALE_B + s ))
  if (( n == 0 )); then echo "Nothing stale."
  else printf '%s stale: %s worktrees, %s branches, %s sessions; %s to clean up: kit-info tidy --script prints the script.\n' \
    "$n" "$TIDY_STALE_W" "$TIDY_STALE_B" "$s" "$TIDY_CLEAN"; fi
  return "$rc"
}
