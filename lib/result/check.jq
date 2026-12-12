# check.jq: validate a document against lib/result/schema.json, the schema itself (kit-info result-check, ADAPTER.md
# "Results"). Run as `cat <schema> <document> | jq -n -r -f check.jq`: both values come in on stdin, never --argjson.
# It implements exactly these keywords: type, const, enum, required, properties, additionalProperties (false only),
# items, minLength, minimum, pattern, if/then/else, allOf, not, $id, $schema, $defs, $ref (local #/$defs/... only) and
# description. The first other keyword anywhere in the schema stops it with exit 2. Otherwise it prints one
# `<jq-style path>: <reason>` line per problem, sorted; no lines means the document is valid.

def known: ["$schema", "$id", "$defs", "$ref", "description", "type", "const", "enum", "required", "properties",
            "additionalProperties", "items", "minLength", "minimum", "pattern", "if", "then", "else", "allOf", "not"];

# Every $ref in the schema's own structure that isn't a local #/$defs/<name> naming an object in $root: a reference the
# checker can't follow would check nothing under it, so it stops the run like an unknown keyword (R12).
# A local ref's key: exactly one segment after #/$defs/, decoded ~1 then ~0 (RFC 6901); null when it isn't one.
def refkey: if type == "string" and startswith("#/$defs/") then ltrimstr("#/$defs/") | if contains("/") then null else gsub("~1"; "/") | gsub("~0"; "~") end else null end;

def badrefs($root):
  if type == "object" then
    to_entries[]
    | if .key == "$ref" then
        (.value | . as $v | (refkey) as $k | if $k != null
                     and ((($root | .["$defs"]) // {}) | .[$k] | type) == "object" then empty
                  else "$ref \(tojson)" end)
      elif .key == "properties" or .key == "$defs" then (.value | to_entries[] | .value | badrefs($root))
      elif (.key | IN("items", "if", "then", "else", "not")) then (.value | badrefs($root))
      elif .key == "allOf" then (.value[] | badrefs($root))
      else empty end
  else empty end;

# The first keyword the checker doesn't implement, walking the schema's own structure (data keywords' values are data).
def unknowns:
  if type == "object" then
    to_entries[]
    | if (.key | IN(known[]) | not) then .key
      elif .key == "properties" or .key == "$defs" then (.value | to_entries[] | .value | unknowns)
      elif (.key | IN("items", "if", "then", "else", "not")) then (.value | unknowns)
      elif .key == "allOf" then (.value[] | unknowns)
      elif .key == "additionalProperties" and .value != false then "additionalProperties (other than false)"
      else empty end
  else empty end;

def fmt:
  if length == 0 then "."
  else reduce .[] as $k ("";
         . + (if ($k | type) == "number" then "[\($k)]"
              elif ($k | test("^[A-Za-z_][A-Za-z0-9_]*$")) then ".\($k)"
              else "[\($k | tojson)]" end))
  end;

def typeok($t):
  if $t == "integer" then (type == "number" and . == floor)
  elif $t == "number" then type == "number"
  else type == $t end;

# Each problem is [path array, reason]. `.` is the value being checked.
def errs($s; $p; $root):
  . as $d
  | ($d | type) as $ty
  | (if ($s | has("$ref")) then
       ($root | .["$defs"][$s["$ref"] | refkey]) as $r | ($d | errs($r; $p; $root))
     else empty end),
    (if ($s | has("type")) and ($d | typeok($s.type) | not) then [$p, "must be \($s.type)"] else empty end),
    (if ($s | has("const")) and $d != $s.const then [$p, "must be \($s.const | tojson)"] else empty end),
    (if ($s | has("enum")) and ($d | IN($s.enum[]) | not)
       then [$p, "must be one of \($s.enum | map(tojson) | join(", "))"] else empty end),
    (if ($s | has("required")) and $ty == "object" then
       $s.required[] | select(. as $k | $d | has($k) | not) | [$p + [.], "is required"]
     else empty end),
    (if ($s | has("properties")) and $ty == "object" then
       $s.properties | to_entries[] | select(.key as $k | $d | has($k))
       | .key as $k | .value as $sub | ($d[$k] | errs($sub; $p + [$k]; $root))
     else empty end),
    (if ($s | has("additionalProperties")) and $s.additionalProperties == false and $ty == "object" then
       ($s.properties // {}) as $props
       | $d | keys_unsorted[] | select(. as $k | $props | has($k) | not) | [$p + [.], "is not an allowed field"]
     else empty end),
    (if ($s | has("items")) and $ty == "array" then
       $d | to_entries[] | .key as $i | .value | errs($s.items; $p + [$i]; $root)
     else empty end),
    (if ($s | has("minLength")) and $ty == "string" and ($d | length) < $s.minLength
       then [$p, (if $s.minLength == 1 then "must not be empty" else "must be at least \($s.minLength) characters" end)]
       else empty end),
    (if ($s | has("minimum")) and $ty == "number" and $d < $s.minimum then [$p, "must be at least \($s.minimum)"] else empty end),
    (if ($s | has("pattern")) and $ty == "string" and ($d | test($s.pattern) | not)
       then [$p, "must match \($s.pattern)"] else empty end),
    (if ($s | has("allOf")) then $s.allOf[] as $sub | ($d | errs($sub; $p; $root)) else empty end),
    (if ($s | has("if")) then
       (if ([$d | errs($s["if"]; $p; $root)] | length) == 0
        then (if ($s | has("then")) then ($d | errs($s["then"]; $p; $root)) else empty end)
        else (if ($s | has("else")) then ($d | errs($s["else"]; $p; $root)) else empty end) end)
     else empty end),
    (if ($s | has("not")) and ([$d | errs($s["not"]; $p; $root)] | length) == 0
       then [(if ($s["not"] | has("required")) then $p + [$s["not"].required[0]] else $p end), "is not allowed here"]
       else empty end);

input as $schema
| input as $doc
| (first($schema | unknowns) // null) as $u
| (first($schema | badrefs($schema)) // null) as $br
| if $u != null then
    ("result-check: the schema uses \($u), which the checker doesn't implement\n" | halt_error(2))
  elif $br != null then
    ("result-check: the schema uses \($br), which the checker can't resolve\n" | halt_error(2))
  else
    [$doc | errs($schema; []; $schema) | "\(.[0] | fmt): \(.[1])"] | unique[]
  end
