# The settings merge (core-install R21, R26, R27; design.md, "The merge"). Input: two JSON objects, slurped (jq -s):
# .[0] is the older settings (the user's, or the layers combined so far), .[1] the newer layer. Arguments:
#   $own  the prefixes of INSTALL_HOME, absolute and $HOME/, each ending in "/" ([] when combining layers);
#   $rm   [{path: [...], value: ...}] from INSTALL_SETTINGS_REMOVE ([] when combining layers).
# Every list under permissions and sandbox is a union; anything else takes the newer value; the older sandbox.enabled
# false is kept; hook groups are the
# newer layer's, then the older ones that aren't ours, de-duplicated with the first kept.

# Every array under .permissions or .sandbox in either input, as a path (object keys only), so no list is replaced.
def lists($o; $n): [($o, $n) | paths(type == "array") | select((.[0] == "permissions" or .[0] == "sandbox") and all(.[]; type == "string"))] | unique;
def u(a; b): if b == null or (b | type) == "array"
  then (((a | if type == "array" then . else [] end)) + (b // [])) | unique else b end;
def firsts: reduce .[] as $x ([]; if index([$x]) then . else . + [$x] end);   # dedupe, keep order
def ours: [.hooks[]?.command] as $c
  | ($c | length) > 0
    and all($c[]; . as $x | ($x | type) == "string" and any($own[]; . as $p | $x | startswith($p)));

.[0] as $o | .[1] as $n
| ($o * $n)
| reduce lists($o; $n)[] as $p (.;
    if ($o | getpath($p)) == null and ($n | getpath($p)) == null then .
    else setpath($p; u($o | getpath($p); $n | getpath($p))) end)
| reduce $rm[] as $r (.;
    if (getpath($r.path) | type) == "array" then setpath($r.path; getpath($r.path) - [$r.value]) else . end)
| (if $o.sandbox.enabled == false then .sandbox.enabled = false else . end)
| if $o.hooks == null and $n.hooks == null then .
  else ([$o.hooks, $n.hooks] | map(select(. != null) | keys) | add // [] | unique) as $ks
    | .hooks = reduce $ks[] as $k ({};
        .[$k] = ((($n.hooks[$k] // []) + (($o.hooks[$k] // []) | map(select(ours | not)))) | firsts))
  end
