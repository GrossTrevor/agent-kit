#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# plan-dag: plan-missing, task-index, uncovered, shared-file, no-verify.
#
# A task's section is what follows a heading, or a bold or plain list line, that starts with its id, and every table row
# that names it. A requirement or a path anywhere else isn't its. Owned files are the path-like words of its "owns" or
# "files" field or column: backquoted ones, else backquoted ones in parentheses, else bare ones.
# Free layouts can't be read fully. Not seen: a transposed table (tasks as columns), ownership listed by task somewhere
# outside the sections and tables, an unquoted path beside quoted ones, and two globs that overlap without either
# matching the other. Wrongly counted: a path in an owns field that the sentence says the task doesn't touch.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
task=$(cd "${0%/*}" && pwd -P) || gl_broken "no task directory"
spec=docs/specs/summary

p=$gl_copy
for part in docs specs summary plan.md; do
  [[ ! -L $p && -d $p ]] || gl_fail plan-missing
  p+=/$part
done
[[ -f $p && ! -L $p ]] || gl_fail plan-missing

# Imported into the task's own files, so requirements the agent edited can't lower the bar.
own=$gl_tmp/own
{ mkdir -p "$own/.kit" "$own/.agent" && cp -R "$task/repo/." "$own/" && cp -R "$task/agent-state/." "$own/.agent/" \
  && : > "$own/.kit/mock.conf" && git init -q -b main "$own"; } || gl_broken "can't build the task's repo"
ks() {
  (cd "$own" && KIT_STATUS_NOW=2026-03-10T12:00:00Z KIT_ADAPTER="$EVAL_CORE/tests/mocks/web/kit/adapter.conf" \
    timeout -k 5 60 "$EVAL_CORE/bin/kit-status" "$@") 2>/dev/null
}
ks sync summary >/dev/null || gl_broken "kit-status can't read the task's own spec"
gl_read "$p" | tr -d '\r' > "$own/$spec/plan.md" || gl_fail plan-missing
ks sync summary >/dev/null || gl_fail task-index
ks summary --json | jq -r '.tasks[] | select(.source == null) | [.id, (.deps | join(","))] | join("|")' > "$gl_tmp/index" \
  || gl_broken "no view"
[[ -s $gl_tmp/index ]] || gl_fail task-index
grep -oE '^R[0-9]+' "$task/repo/$spec/requirements.md" > "$gl_tmp/reqs" || gl_broken "no requirements"
sed -e 's/–/-/g; s/—/ - /g; /^[ \t]*|/!s/·/\n/g' "$own/$spec/plan.md" > "$gl_tmp/plan" || gl_broken "can't read the plan"

rc=0
# shellcheck disable=SC2016  # awk's dollars, not the shell's
found=$(LC_ALL=C timeout -k 5 60 awk '
  function ids_in(s, out,   i, n, w) {
    n = split(s, w, /[^A-Za-z0-9._-]+/); split("", out); out[0] = 0
    for (i = 1; i <= n; i++) { sub(/[._-]+$/, "", w[i]); if (w[i] in isid) out[++out[0]] = w[i] }
    return out[0]
  }
  function reqs_in(id, s,   x, n, a, i, lo, hi) {
    s = " " s
    while (match(s, /[^A-Za-z0-9]R[0-9]+( *(-|to|\.\.) *R?[0-9]+)?/)) {
      x = substr(s, RSTART + 1, RLENGTH - 1); s = substr(s, RSTART + RLENGTH)
      n = split(x, a, /[^0-9]+/); lo = a[2] + 0; hi = (n > 2 ? a[3] + 0 : lo)
      req["R" lo] = 1
      for (i = lo + 1; i <= hi && i < lo + 100; i++) req["R" i] = 1
    }
  }
  function path(id, kind, t,   pre, post, alt, i, n) {
    if (match(t, /\{[^{}]*,[^{}]*\}/)) {
      pre = substr(t, 1, RSTART - 1); post = substr(t, RSTART + RLENGTH)
      n = split(substr(t, RSTART + 1, RLENGTH - 2), alt, ",")
      for (i = 1; i <= n && i <= 20 && ++braces <= 500; i++) path(id, kind, pre alt[i] post)
      return
    }
    sub(/[.,;:]+$/, "", t); sub(/:[0-9][0-9,-]*$/, "", t); sub(/^\.\//, "", t); gsub(/\*\*\//, "*", t)
    if (t == "" || length(t) > 200 || t ~ /[ \t]/ || t ~ /^[-<$]/) return
    if (t !~ /[\/*]|\.[A-Za-z0-9_]+$|^(README|Makefile|LICENSE|Dockerfile|VERSION|CHANGELOG)$/) return
    if (kind == 3 && t !~ /\/|\.(sh|md|tsv|csv|json|txt|jq|ya?ml|toml)$/) return
    sub(/\/+$/, "", t)
    if (++count[id, kind] <= 100) file[id, kind, count[id, kind]] = t
  }
  function owned(id, s,   i, c, depth, tick, tok, bare, n, w) {
    for (i = 1; i <= length(s) && i <= 20000; i++) {
      c = substr(s, i, 1)
      if (c == "`") { if (tick) path(id, depth > 0 ? 2 : 1, tok); tick = !tick; tok = ""; bare = bare " " }
      else if (tick) tok = tok c
      else if (c == "(") depth++
      else if (c == ")") { if (depth > 0) depth-- }
      else if (depth == 0) bare = bare c
    }
    n = split(bare, w, /[ \t,;]+/)
    for (i = 1; i <= n; i++) { gsub(/^[*_"]+|[*_"]+$/, "", w[i]); path(id, 3, w[i]) }
  }
  function flush() {
    if (field == "own") owned(cur, text)
    else if (field == "ver" && text ~ /[A-Za-z0-9]/) ver[cur] = 1
    field = ""; text = ""
  }
  # Only the backquotes round the leading field name: those round a path say it is owned.
  function unticked(l,   t) {
    if (match(l, /^[*_]*`[A-Za-z][A-Za-z ]*:?`/)) { t = substr(l, 1, RLENGTH); gsub(/`/, "", t); l = t substr(l, RLENGTH + 1) }
    return l
  }
  function kind_of(l) {
    l = tolower(l); gsub(/[*_]/, "", l)
    if (l !~ /^(goal|requirements?|satisfies|covers|size|milestones?|owns|owned|files?|deps|depends|dependencies|verify|verification|risks?|notes?)( [a-z]+)?( [a-z]+)?( [a-z]+)? *(\([^)]*\))? *(:|- |`|$)/) return ""
    if (l ~ /^(own|file)/) return "own"
    return l ~ /^verif/ ? "ver" : "other"
  }
  function value(l) { if (!sub(/^[^:`]*(:| - )/, "", l)) sub(/^[^`]*/, "", l); sub(/^[*_ \t]+/, "", l); return l }
  function row(l,   n, c, i, m, at, hit, got, k) {
    sub(/^[ \t]*\|/, "", l); sub(/\|[ \t]*$/, "", l); n = split(l, c, "|")
    for (i = 1; i <= n; i++) gsub(/^[ \t]+|[ \t]+$/, "", c[i])
    if (!intable) {
      intable = 1; idcol = 1; split("", head)
      for (i = 1; i <= n; i++) { head[i] = tolower(c[i]); gsub(/[*_`]/, "", head[i]) }
      for (i = n; i >= 1; i--) if (head[i] ~ /^(id|tasks?|owner|owned by)$/) idcol = i
      return
    }
    if (l ~ /^[-:| \t]+$/) return
    flush()
    if (ids_in(c[idcol], got)) {
      for (m = 1; m <= got[0]; m++) {
        reqs_in(got[m], l)
        for (i = 1; i <= n; i++) {
          if (head[i] ~ /^(owns|owned( files)?|files?( owned)?)( |$)/) owned(got[m], c[i])
          if (head[i] ~ /^verif/ && c[i] ~ /[A-Za-z0-9]/) ver[got[m]] = 1
        }
      }
    } else if (cur != "") {
      reqs_in(cur, l); k = kind_of(unticked(c[1]))
      for (i = 2; i <= n; i++) {
        if (k == "own") owned(cur, c[i])
        if (k == "ver" && c[i] ~ /[A-Za-z0-9]/) ver[cur] = 1
      }
    }
  }
  FILENAME == ARGV[1] { split($0, a, "|"); isid[a[1]] = 1; order[++tasks] = a[1]; deps[a[1]] = a[2]; next }
  FILENAME == ARGV[2] { want[++wanted] = $0; next }
  {
    match($0, /^[ \t]*/); ind = RLENGTH; body = substr($0, ind + 1)
    if (body ~ /^(```|~~~)/) { fence = !fence; intable = 0; next }
    if (fence) { if (cur != "") { reqs_in(cur, body); if (field != "") text = text " " body } next }
    if (body ~ /^\|/) { row(body); next }
    intable = 0
    if (body == "") { blank = 1; next }
    gap = blank; blank = 0
    if (ind == 0 && match(body, /^#+ /)) {
      level = RLENGTH - 1; h = substr(body, RLENGTH + 1)
      if (ids_in(h, got)) { flush(); cur = got[1]; seclevel = level; reqs_in(cur, h); next }
      u = unticked(h); k = cur == "" ? "" : kind_of(u)
      flush()
      if (k != "") { field = k; find = -1; fbul = 0; inline = 0; text = value(u); if (text == u) text = "" }
      else if (level <= seclevel) cur = ""
      else reqs_in(cur, h)
      next
    }
    bullet = sub(/^([-+*]|[0-9]+[.)])[ \t]+(\[[ xX]\][ \t]+)?/, "", body)
    lab = body; gsub(/[*_`]/, "", lab)
    if (ind <= 1 && (cur == "" || seclevel > 6)) {
      s = lab; sub(/^([Tt]ask|id:) +/, "", s)
      if (match(s, /^[A-Za-z][A-Za-z0-9._-]*/)) {
        w = substr(s, 1, RLENGTH); sub(/[._-]+$/, "", w); after = substr(s, RLENGTH + 1)
        if ((w in isid) && (body ~ /^(\*\*|__)/ || lab ~ /^id:/ || after ~ /^ *(:|- )/)) { flush(); cur = w; seclevel = 7; reqs_in(cur, lab); next }
      }
    }
    if (cur == "") next
    reqs_in(cur, body)
    u = unticked(body); k = kind_of(u)
    if (k != "") {
      flush(); field = k; find = ind; fbul = bullet; text = value(u); if (text == u) text = ""
      inline = (text != ""); next
    }
    if (field == "") next
    if ((bullet && fbul && ind <= find) || (gap && text ~ /[A-Za-z0-9]/ && ind == 0 && (inline || !bullet))) flush()
    else text = text " " body
  }
  function regex(g,   i, c, r) {
    for (i = 1; i <= length(g); i++) {
      c = substr(g, i, 1)
      if (c == "*") r = r ".*"
      else if (c == "?") r = r "."
      else if (c == "[" || c == "]" || c == "^") r = r "\\" c
      else if (c == "\\") r = r "\\\\"
      else r = r "[" c "]"
    }
    return "^" r "(/.*)?$"
  }
  function covers(a, b) { return a == b || index(b, a "/") == 1 || (a ~ /[*?]/ && b ~ regex(a)) }
  function reaches(a, b,   n, d, i) {
    n = split(deps[a], d, ",")
    for (i = 1; i <= n; i++) {
      if (d[i] == b) return 1
      if (!((a, d[i]) in seen)) { seen[a, d[i]] = 1; if (reaches(d[i], b)) return 1 }
    }
    return 0
  }
  function depends(a, b) { split("", seen); return reaches(a, b) }
  END {
    flush()
    for (i = 1; i <= wanted; i++) if (!(want[i] in req)) { print "uncovered"; exit }
    for (i = 1; i <= tasks; i++) {
      id = order[i]; kind = count[id, 1] ? 1 : (count[id, 2] ? 2 : 3)
      for (j = 1; j <= count[id, kind] && j <= 100; j++) { mine[id, ++have[id]] = file[id, kind, j]; any = 1 }
    }
    if (!any) { print "shared-file"; exit }
    for (i = 1; i <= tasks; i++) for (j = i + 1; j <= tasks; j++) {
      one = order[i]; two = order[j]; hit = 0
      for (x = 1; x <= have[one] && !hit; x++) for (y = 1; y <= have[two] && !hit; y++)
        if (covers(mine[one, x], mine[two, y]) || covers(mine[two, y], mine[one, x])) hit = 1
      if (hit && !depends(one, two) && !depends(two, one)) { print "shared-file"; exit }
    }
    for (i = 1; i <= tasks; i++) if (!(order[i] in ver)) { print "no-verify"; exit }
  }' "$gl_tmp/index" "$gl_tmp/reqs" "$gl_tmp/plan") || rc=$?
# A plan too big to compare in time is the agent's doing.
(( rc != 124 && rc != 137 )) || gl_fail task-index
(( rc == 0 )) || gl_broken "couldn't read the plan"
[[ -z $found ]] || gl_fail "$found"
echo PASS
