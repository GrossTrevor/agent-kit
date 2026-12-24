# shellcheck shell=bash
# kit-status backlog: work found but not done (core-0-7-0-backlog design §2 and §3). One markdown file,
# <SPECS_DIR>/backlog.md in the main checkout, written only by add and set (append-only; set rewrites one line).
# bl_parse is the one reader: list, show and the id counter all start from it, so they can't disagree.
# Writers take the lock (require_writable) and read the file again under it.

BL_KINDS="follow-up idea kit-issue limit"
BL_SIZES="S M L ?"
BL_HEADER="Work found but not done. Managed by \`kit-status backlog\`: add with \`kit-status backlog add\`, never by hand."

bl_rel() { echo "$SPECS_DIR/backlog.md"; }
bl_path() { echo "$MAIN/$(bl_rel)"; }
bl_in() {  # bl_in <word> <list>: the word is one of the list's, exactly
  local w ws
  read -ra ws <<<"$2"  # read -a never globs, so the ? in BL_SIZES stays a ?
  for w in "${ws[@]}"; do [[ "$w" == "$1" ]] && return 0; done
  return 1
}
bl_one_line() { [[ "$1" != *$'\n'* && "$1" != *$'\r'* ]]; }
bl_blank() { [[ -z "${1//[[:space:]]/}" ]]; }

# bl_parse [<file>] → a JSON array, oldest first: the eleven public fields plus line (the heading's line) and end (the
# entry's last line). An entry runs from its `### B-<n>: ` heading to the next one; its first three lines are the
# kind, status and (after any labelled lines) source and revisit blocks, read by label up to the first blank line.
bl_parse() {
  local f=${1:-$(bl_path)}
  [[ -f "$f" ]] || { echo '[]'; return 0; }
  jq -Rn '
    def lab($b; $p): ([$b[] | select(startswith($p))][0] // "") | .[($p | length):];
    [inputs] as $L
    | [range(0; $L | length) | select($L[.] | test("^### B-[0-9]+: "))] as $h
    | [ range(0; $h | length) as $k
        | $h[$k] as $i
        | ($h[$k + 1] // ($L | length)) as $e
        | ($L[$i] | capture("^### B-(?<n>[0-9]+): (?<t>.*)$")) as $m
        | ($L[$i + 1:$e]) as $rest
        | ($rest | map(. == "") | index(true)) as $z
        | (if $z == null then $rest else $rest[:$z] end) as $b
        | (($b[0] // "") | capture("^- \\*\\*Kind:\\*\\* (?<kind>.*?) · \\*\\*Size:\\*\\* (?<size>.*?) · \\*\\*Target:\\*\\* (?<target>.*)$")? // {kind: "", size: "", target: ""}) as $kl
        | (($b[1] // "") | capture("^- \\*\\*Status:\\*\\* (?<status>.*) · \\*\\*Filed:\\*\\* ?(?<filed>[^ ]*)(?: by (?<by>.*))?$")? // {status: "", filed: "", by: ""}) as $sl
        | {id: "B-\($m.n)", num: ($m.n | tonumber), title: $m.t, kind: $kl.kind, status: $sl.status, filed: $sl.filed,
           by: ($sl.by // ""), source: lab($b; "- **Source:** "), target: $kl.target, size: $kl.size,
           revisit: lab($b; "- **Revisit when:** "), line: ($i + 1), end: $e,
           # A status line where the kind belongs is one misplacement, unless it is also empty with no kind line at all.
           ks: (($b[0] // "") | startswith("- **Status:**")
                and ((test("^- \\*\\*Status:\\*\\*\\s*(·|$)") | not) or any($b[]; startswith("- **Kind:**"))))} ]' < "$f"
}
bl_public() { jq -c 'map(del(.line, .end, .ks))'; }  # stdin: bl_parse's array

bl_entries() {  # bl_entries → the parsed file in $BL_JSON, or die
  BL_JSON=$(bl_parse) || die "can't read $(bl_rel): it isn't text kit-status can parse. Nothing was changed."
}
bl_id() {  # bl_id <arg> → B-<n> checked for shape; dies otherwise
  [[ "$1" =~ ^B-[1-9][0-9]*$ ]] || die "'$1' isn't a backlog id (B-<n>)"
}
bl_find() {  # bl_find <id> → that entry's JSON from $BL_JSON, or fails
  local e; e=$(jq -c --arg id "$1" 'map(select(.id == $id))[0] // empty' <<<"$BL_JSON") && [[ -n "$e" ]] || return 1
  printf '%s\n' "$e"
}
bl_need_main() {  # a writer's first check: the main checkout only, and the way out for an agent worktree
  is_linked_worktree "$ROOT" && die "this is an agent worktree: the backlog is written from the main checkout. List the entry in your final message (kind, size, title, text); the lead files it with kit-status backlog add."
  return 0
}

cmd_backlog() {
  local v=${1:-}
  [[ -n "$v" ]] || die "usage: kit-status backlog add|set|list|show|export (see kit-status --help)"
  shift
  case "$v" in
    add) bl_add "$@" ;;
    set) bl_set "$@" ;;
    list) bl_list "$@" ;;
    show) bl_show "$@" ;;
    export) bl_export "$@" ;;
    *) die "unknown backlog verb: $v (add, set, list, show, export; see kit-status --help)" ;;
  esac
}

redact_fail() {
  echo "kit-status: not added: the kit-issue couldn't be redacted, so nothing was written. Check IDENTIFIER_PATTERNS in $(kc_config_name)." >&2
  exit 2
}
redact_fail_empty() {
  echo "kit-status: not added: the title is empty after redaction. Nothing was written." >&2
  exit 2
}

bl_add() {
  local kind="" size="?" title="" text="" tfile="" source=none target=none revisit=none by="" have_text=0 problems=() p
  while (( $# )); do
    case "$1" in
      --kind) kind=${2-}; shift 2 || die "--kind needs a value" ;;
      --size) size=${2-}; shift 2 || die "--size needs a value" ;;
      --title) title=${2-}; shift 2 || die "--title needs a value" ;;
      --text) text=${2-}; have_text=1; shift 2 || die "--text needs a value" ;;
      --text-file) tfile=${2-}; shift 2 || die "--text-file needs a path" ;;
      --source) source=${2-}; shift 2 || die "--source needs a value" ;;
      --target) target=${2-}; shift 2 || die "--target needs a value" ;;
      --revisit) revisit=${2-}; shift 2 || die "--revisit needs a value" ;;
      --by) by=${2-}; shift 2 || die "--by needs a value" ;;
      *) die "unknown argument: $1 (see kit-status --help)" ;;
    esac
  done
  bl_need_main
  bl_in "$kind" "$BL_KINDS" && [[ -n "$kind" ]] || problems+=("kind: '$kind' isn't one of: ${BL_KINDS// /, }")
  bl_in "$size" "$BL_SIZES" && [[ -n "$size" ]] || problems+=("size: '$size' isn't one of: S, M, L, ?")
  if bl_blank "$title"; then problems+=("title: needed (one line, at most 120 characters)")
  elif ! bl_one_line "$title"; then problems+=("title: must be one line")
  elif (( ${#title} > 120 )); then problems+=("title: ${#title} characters; at most 120")
  fi
  bl_one_line "$source" && ! bl_blank "$source" || problems+=("source: needed, on one line (none when there isn't one)")
  bl_one_line "$target" && ! bl_blank "$target" || problems+=("target: needed, on one line (none when there isn't one)")
  bl_one_line "$revisit" && ! bl_blank "$revisit" || problems+=("revisit: needed, on one line (none when there isn't one)")
  bl_one_line "$by" || problems+=("by: must be one line")
  for p in title source target revisit by; do  # the entry's own line separator would split a field
    [[ "${!p}" != *' · **'* ]] || problems+=("$p: can't hold ' · **' (it separates the fields of a line)")
  done
  local tf="$CTX/text.md"
  if [[ -n "$tfile" && $have_text == 1 ]]; then problems+=("text: give --text or --text-file, not both")
  elif [[ -n "$tfile" ]]; then
    if [[ -f "$tfile" ]]; then cat "$tfile" > "$tf" || problems+=("text: can't read $tfile"); else problems+=("text: no such file: $tfile"); fi
  elif (( have_text )); then printf '%s\n' "$text" > "$tf"
  else problems+=("text: needed (--text <text> or --text-file <f>)"); fi
  if [[ -f "$tf" ]]; then
    if ! grep -q '[^[:space:]]' "$tf"; then problems+=("text: is empty")
    elif grep -q '^### ' "$tf"; then problems+=("text: a line starts with '### ', which would split the entry; indent it or reword it")
    fi
    [[ -z "$(tail -c1 "$tf")" ]] || printf '\n' >> "$tf"
  fi
  if (( ${#problems[@]} )); then
    printf 'kit-status: not added:\n' >&2
    for p in "${problems[@]}"; do printf '  - %s\n' "$p" >&2; done
    exit 2
  fi

  if [[ "$kind" == kit-issue ]]; then  # R12, R13: a kit issue may leave the repo, so title and text are redacted first
    local rt rx
    rt=$(printf '%s\n' "$title" | redact_ids "$MAIN"; r=$?; printf x; exit "$r") && [[ "$rt" == *x ]] || redact_fail
    rx=$(redact_ids "$MAIN" < "$tf"; r=$?; printf x; exit "$r") && [[ "$rx" == *x ]] || redact_fail
    rt=${rt%x}; rx=${rx%x}
    title=${rt%$'\n'}
    if bl_blank "$title"; then redact_fail_empty; fi
    printf '%s' "$rx" > "$tf"
  fi

  require_writable
  local path n qn id cand dup="" entries; path=$(bl_path)
  bl_entries
  entries=$BL_JSON
  n=$(jq -r '(map(.num) | max // 0) + 1' <<<"$entries")
  qn=$(normalize_q "$title")
  while IFS=$'\t' read -r id cand; do
    [[ -n "$id" && "$(normalize_q "$cand")" == "$qn" ]] || continue
    dup=$id; break
  done < <(jq -r '.[] | select(.status | startswith("dropped") | not) | "\(.id)\t\(.title)"' <<<"$entries")
  [[ -z "$dup" ]] || die "title: $dup already has this title and isn't dropped. Set it dropped first, or reword the new one."

  local out="$CTX/backlog.new"
  if [[ -s "$path" ]]; then
    cp "$path" "$out" || die "can't read $path"
    [[ -z "$(tail -c1 "$out")" ]] || printf '\n' >> "$out"
    printf '\n' >> "$out"
  else
    printf '# Backlog\n\n%s\n\n' "$BL_HEADER" > "$out"
  fi
  {
    printf '### B-%s: %s\n' "$n" "$title"
    printf -- '- **Kind:** %s · **Size:** %s · **Target:** %s\n' "$kind" "$size" "$target"
    printf -- '- **Status:** open · **Filed:** %s%s\n' "$(today)" "${by:+ by $by}"
    [[ "$kind" != kit-issue ]] || printf -- '- **Versions:** core %s, %s %s\n' "$CORE_VERSION" "$(ka_get KIT_NAME)" "$(ka_get KIT_VERSION)"
    printf -- '- **Source:** %s\n' "$source"
    printf -- '- **Revisit when:** %s\n\n' "$revisit"
    cat "$tf"
  } >> "$out"
  mkdir -p "$(dirname "$path")"
  cp "$out" "$path" || die "can't write $path"
  echo "B-$n added to $(bl_rel)"
}

bl_set() {
  local id=${1:-} what=${2:-} entry new="" line k=2 reason="" rfile="" a
  [[ -n "$id" ]] || die "usage: kit-status backlog set B-<n> open|specced <slug>|done <where>|merged B-<m>|dropped --reason <text>|target <milestone>"
  shift
  bl_id "$id"
  [[ -n "$what" ]] || die "backlog set $id needs a status: open, specced <slug>, done <where>, merged B-<m>, dropped --reason <text>, or target <milestone>"
  shift
  bl_need_main
  case "$what" in
    open) (( $# == 0 )) || die "backlog set $id open takes nothing more"; new=open ;;
    specced)
      (( $# == 1 )) || die "backlog set $id specced <slug>"
      check_slug "$1"; new="specced $1" ;;
    done)
      if (( $# < 1 )) || bl_blank "$*" || ! bl_one_line "$*"; then die "backlog set $id done <where>: say where (a version, a spec, a commit), on one line"; fi
      new="done $*" ;;
    merged)
      (( $# == 1 )) || die "backlog set $id merged B-<m>"
      bl_id "$1"; [[ "$1" != "$id" ]] || die "$id can't be merged into itself"
      new="merged into $1" ;;
    dropped)
      while (( $# )); do
        case "$1" in
          --reason) reason=${2-}; shift 2 || die "--reason needs a value" ;;
          --reason-file) rfile=${2-}; shift 2 || die "--reason-file needs a path" ;;
          *) die "unknown argument: $1" ;;
        esac
      done
      if [[ -n "$rfile" ]]; then
        [[ -f "$rfile" ]] || die "reason: no such file: $rfile"
        reason=$(head -n1 "$rfile")
      fi
      reason=${reason%%$'\n'*}
      bl_blank "$reason" && die "reason: backlog set $id dropped needs one (--reason <text> or --reason-file <f>)"
      new="dropped: $reason" ;;
    target)
      if (( $# != 1 )) || bl_blank "$1" || ! bl_one_line "$1"; then die "backlog set $id target <milestone>|none"; fi
      new=$1; k=1 ;;
    *) die "'$what' isn't a status (open, specced <slug>, done <where>, merged B-<m>, dropped --reason <text>) or target" ;;
  esac
  if [[ "$new" == *' · **'* ]]; then
    echo "kit-status: not set: ${what/dropped/reason}: can't hold ' · **' (it separates the fields of a line). Nothing was written." >&2
    exit 2
  fi
  require_writable
  local path; path=$(bl_path)
  bl_entries
  entry=$(bl_find "$id") || die "$id isn't in $(bl_rel)"
  if [[ "$what" == merged ]]; then bl_find "${1}" >/dev/null || die "merged: ${1} isn't in $(bl_rel)"; fi
  local ln; ln=$(( $(jq -r '.line' <<<"$entry") + k ))
  line=$(sed -n "${ln}p" "$path")
  if (( k == 1 )); then
    [[ "$line" == '- **Kind:** '*' · **Target:** '* ]] || die "$id's kind line isn't in the form kit-status writes; nothing was changed. Fix $(bl_rel) by hand, then retry."
    a=" · **Target:** "; line="${line%"$a"*}$a$new"
  else
    [[ "$line" == '- **Status:** '*' · **Filed:**'* ]] || die "$id's status line isn't in the form kit-status writes; nothing was changed. Fix $(bl_rel) by hand, then retry."
    a=" · **Filed:**"; line="- **Status:** $new$a${line##*"$a"}"
  fi
  local out="$CTX/backlog.new"
  { head -n $(( ln - 1 )) "$path"; printf '%s\n' "$line"; tail -n +$(( ln + 1 )) "$path"; } > "$out" || die "can't read $path"
  cp "$out" "$path" || die "can't write $path"
  echo "$id set in $(bl_rel)"
}

bl_list() {
  local kind="" target="" status=open json=0 e
  while (( $# )); do
    case "$1" in
      --kind) kind=${2-}; shift 2 || die "--kind needs a value" ;;
      --target) target=${2-}; shift 2 || die "--target needs a value" ;;
      --status) status=${2-}; shift 2 || die "--status needs a value" ;;
      --json) json=1; shift ;;
      *) die "unknown argument: $1 (see kit-status --help)" ;;
    esac
  done
  [[ -z "$kind" ]] || bl_in "$kind" "$BL_KINDS" || die "kind: '$kind' isn't one of: ${BL_KINDS// /, }"
  case "$status" in open|all|specced|done|merged|dropped) ;; *) die "status: '$status' isn't one of: open, all, specced, done, merged, dropped" ;; esac
  bl_entries
  e=$(jq -c --arg kind "$kind" --arg target "$target" --arg st "$status" '
    map(select(($kind == "" or .kind == $kind) and ($target == "" or .target == $target)
      and ($st == "all" or (if $st == "open" then .status == "open" else .status | startswith($st) end))))' <<<"$BL_JSON")
  if (( json )); then bl_public <<<"$e"; return 0; fi
  if [[ "$(jq 'length' <<<"$e")" == 0 ]]; then
    if [[ "$status" == all ]]; then echo "No entries."; else echo "No $status entries."; fi
    return 0
  fi
  jq -r '.[] | "\(.id)  \(.kind)  \(.size)  \(.target)  \(.title)"' <<<"$e"
}

bl_show() {
  local id=${1:-} entry s e path
  [[ -n "$id" && $# == 1 ]] || die "usage: kit-status backlog show B-<n>"
  bl_id "$id"
  bl_entries
  entry=$(bl_find "$id") || die "$id isn't in $(bl_rel)"
  s=$(jq -r '.line' <<<"$entry"); e=$(jq -r '.end' <<<"$entry"); path=$(bl_path)
  sed -n "${s},${e}p" "$path" | awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }'
}

# export (design §3): scrubbed markdown for a bug report. Source lines are dropped (they name repo paths).
bl_export() {
  local kind="" status=open n out="$CTX/backlog.export" raw="$CTX/backlog.export.raw" path e i s en lbl
  while (( $# )); do
    case "$1" in
      --kind) kind=${2-}; shift 2 || die "--kind needs a value" ;;
      --status) status=${2-}; shift 2 || die "--status needs a value" ;;
      *) die "unknown argument: $1 (kit-status backlog export [--kind <k>] [--status open|all|specced|done|merged|dropped])" ;;
    esac
  done
  [[ -z "$kind" ]] || bl_in "$kind" "$BL_KINDS" || die "kind: '$kind' isn't one of: ${BL_KINDS// /, }"
  case "$status" in open|all|specced|done|merged|dropped) ;; *) die "status: '$status' isn't one of: open, all, specced, done, merged, dropped" ;; esac
  bl_entries
  e=$(jq -c --arg kind "$kind" --arg st "$status" '
    map(select(($kind == "" or .kind == $kind)
      and ($st == "all" or (if $st == "open" then .status == "open" else .status | startswith($st) end))))' <<<"$BL_JSON") || exit 2
  n=$(jq 'length' <<<"$e") || exit 2
  path=$(bl_path)
  lbl=$status; [[ -z "$kind" ]] || lbl="$lbl, kind $kind"
  {
    printf '# Backlog export, %s\n' "$(today)"
    printf 'core %s · %s (%s). Scrubbed: links, paths, hosts, emails, file names and ids.\n' "$CORE_VERSION" "$(count_of "$n" entry entries)" "$lbl"
    for (( i = 0; i < n; i++ )); do
      s=$(jq -r ".[$i].line" <<<"$e"); en=$(jq -r ".[$i].end" <<<"$e")
      printf '\n'
      jq -r ".[$i] | \"### \\(.id): \\(.title)\\n- \\(.kind) · \\(.size) · target \\(.target) · \\(.status) · filed \\(.filed)\\(if .by != \"\" then \" by \\(.by)\" else \"\" end)\"" <<<"$e"
      sed -n "${s},${en}p" "$path" | awk '
        NR == 1 { next }
        !past && $0 == "" { past = 1; if (v != "") print v; print ""; next }
        !past { if (index($0, "- **Versions:** ") == 1) v = "- Versions: " substr($0, 17); next }
        { l[++m] = $0 }
        END { while (m > 0 && l[m] == "") m--; for (k = 1; k <= m; k++) print l[k] }'
    done
  } > "$raw" || die "couldn't build the export"
  # report_scrub misses a path after = or : (its rules need a space or quote first); this pass takes them, pipefail keeps a scrub failure fatal.
  report_scrub < "$raw" | sed -E 's#(^|[^A-Za-z0-9._-])(~?/)[A-Za-z0-9._-][A-Za-z0-9._/*-]*#\1[path]#g' > "$out" || { echo "kit-status: no export was printed: IDENTIFIER_PATTERNS couldn't be applied. Check that value in $(kc_config_name)." >&2; exit 2; }
  cat "$out"
}

# bl_check: R20, one MISMATCH line per problem. Kind and status come from bl_parse, so --check accepts what list shows.
# A status line sitting where the kind belongs (ks) is one problem (one misplaced line, one problem). Otherwise kind and
# status are checked apart, so an unknown or empty kind and a bad status each give their own line (review r3, R3-1). The parsed backlog goes to jq on stdin:
# as an argument it would hit the 128 KiB limit on one argument (review r2, R2-1).
# The caller sets CHECK_SLUG=backlog. No file: nothing printed.
bl_check() {
  local f p P; f=$(bl_path)
  [[ -f "$f" ]] || return 0
  P=$(bl_parse "$f") || { mismatch "$(bl_rel) can't be read"; return 0; }
  p=$(jq -r --arg kinds "$BL_KINDS" '
    . as $P
    | ($P | map(.id)) as $ids
    | ($kinds | split(" ")) as $K
    | reduce range(0; $P | length) as $x ({seen: [], max: 0, out: []};
        $P[$x] as $en
        | (if (.seen | index($en.id)) then .out += ["\($en.id): duplicate id"]
           elif $en.num < .max then .out += ["\($en.id): id out of order (after B-\(.max))"] else . end)
        | (if $en.kind == "" then .out += ["\($en.id): no kind line (it must be the first line after the heading)"]
           elif ($K | index($en.kind)) == null then .out += ["\($en.id): unknown kind \"\($en.kind)\""] else . end)
        | (if $en.kind == "" and $en.ks then .
           elif $en.status == "" then .out += ["\($en.id): no status line (it must be the second line after the heading)"]
           elif ($en.status | test("^(open|specced .+|done .+|dropped: .+)$")) then .
           elif ($en.status | test("^merged into B-[0-9]+$")) then
             (if ($ids | index($en.status[12:])) then . else .out += ["\($en.id): merged into \($en.status[12:]), which isn'"'"'t in the file"] end)
           else .out += ["\($en.id): unknown status \"\($en.status)\""] end)
        | .seen += [$en.id] | .max = ([.max, $en.num] | max))
    | .out[]' <<<"$P") || { mismatch "$(bl_rel) can't be read"; return 0; }
  [[ -z "$p" ]] || while IFS= read -r line; do mismatch "$line"; done <<<"$p"
  return 0
}
