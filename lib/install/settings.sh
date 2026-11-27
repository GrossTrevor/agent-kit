# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# The installer's settings: the three layers and the merge with the user's ~/.claude/settings.json (core-install R21,
# R24, R26-R29; design.md, "Settings layers" and "The merge"). Functions only: sourcing this file runs nothing. The
# contract each function keeps is in tests/test-install-settings.sh's header. It merges the user's real settings, so
# anything it can't parse refuses and writes nothing: a dropped deny would be a loosening.

# shellcheck source=hooks.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/hooks.sh"

# _ki_settings_bad <file> <base|kit|layers|user>: prints why the file can't be merged; nothing when it can.
_ki_settings_bad() {
  local f=$1 kind=$2 why
  [[ -f $f && -r $f ]] || { printf 'is not a readable file\n'; return 0; }
  # shellcheck disable=SC2016  # $-names are jq's
  why=$(jq -rs --arg kind "$kind" '
    def lists: [["permissions", "allow"], ["permissions", "deny"], ["permissions", "ask"],
                ["sandbox", "filesystem", "allowWrite"], ["sandbox", "excludedCommands"],
                ["sandbox", "network", "allowedDomains"]];
    def objs: [["permissions"], ["sandbox"], ["sandbox", "filesystem"], ["sandbox", "network"]];
    if length != 1 then "is not one JSON value"
    else .[0] as $s
      | if ($s | type) != "object" then "is not a JSON object"
        elif any(objs[]; . as $p | ($s | getpath($p)) | . != null and type != "object")
          then "has a permissions or sandbox section that is not an object"
        elif $kind != "user" and any(objs[]; . as $p | ($s | getpath($p[:-1])) | type == "object" and has($p[-1])
                                       and .[$p[-1]] == null)
          then "has a permissions or sandbox section set to null, which would drop the settings of the layers under it"
        elif any(lists[]; . as $p | ($s | getpath($p)) | . != null and type != "array")
          then "has a permission or sandbox list that is not a list"
        elif $kind == "kit" and ($s | has("hooks")) then "has a hooks key: a kit adds hooks only through INSTALL_HOOKS"
        elif $kind == "kit" and ($s.sandbox // {} | has("enabled")) and $s.sandbox.enabled != true
          then "sets sandbox.enabled to something other than true"
        elif ($s | has("hooks")) and ($s.hooks | type != "object" or any(.[]; type != "array"))
          then "has hooks that are not an object of lists"
        else empty end
    end' "$f" 2>/dev/null) || why="is not valid JSON"
  [[ -z $why ]] || printf '%s\n' "$why"
}

# _ki_settings_ok <file> <kind>: dies naming the file when it can't be merged.
_ki_settings_ok() {
  local why
  why=$(_ki_settings_bad "$1" "$2")
  [[ -z $why ]] || ki_die "$2 settings $1 $why"
}

# _ki_merge <older file> <newer file> <own JSON> <rm JSON>: settings.jq over the two.
_ki_merge() {
  local jqf
  jqf="$(dirname -- "${BASH_SOURCE[0]}")/settings.jq"
  jq -s --argjson own "$3" --argjson rm "$4" -f "$jqf" "$1" "$2" || ki_die "the settings merge failed"
}

# ki_settings_layers <core_dir> <kit_dir> <install_home> <true|false>: see the test's header.
ki_settings_layers() {
  (( $# == 4 )) || ki_die "ki_settings_layers: usage: <core_dir> <kit_dir> <install_home> <true|false>"
  declare -F ka_val >/dev/null || ki_die "ki_settings_layers: the adapter isn't loaded (source lib/adapter.sh first)"
  local core=$1 kit=$2 fc=$4 ih name="" kset="" khooks="" base hooks gen step tilde
  [[ $fc == true || $fc == false ]] || ki_die "ki_settings_layers: sandbox.failIfUnavailable must be true or false, not $fc"
  ih=$(ki_expand "$3"); ih=${ih%/}
  [[ $ih == /?* ]] || ki_die "install directory $3 is not an absolute or ~/ path"
  ka_val name KIT_NAME; ka_val kset INSTALL_SETTINGS; ka_val khooks INSTALL_HOOKS
  base=$core/templates/settings.json
  _ki_settings_ok "$base" base
  [[ -z $kset ]] || _ki_settings_ok "$kset" kit
  hooks=$(ki_hooks_json "$core" "$kit" "$ih" "$khooks") || exit 1
  tilde=$(ki_tilde "$ih")
  local td="" tc=""
  ka_val td VERIFY_STAMP_TRUSTED
  if [[ -n $td ]]; then
    td=$(ki_expand "$td"); td=${td%/}
    [[ $td == /?* ]] || ki_die "VERIFY_STAMP_TRUSTED $td is not an absolute or ~/ path"
    [[ "$td/" != */./* && "$td/" != */../* ]] || ki_die "VERIFY_STAMP_TRUSTED $td has a . or .. component"
    if [[ "$td/" == "$HOME/.config/$name/"* ]]; then :
    elif [[ "$td" == "$HOME"/* ]]; then tc="Edit($(ki_tilde "$td")/**)"
    else tc="Edit(/$td/**)"; fi  # Claude Code reads a single leading / as relative to the settings file; // is absolute
  fi
  # shellcheck disable=SC2016  # $-names are jq's
  gen=$(jq -cn --arg a "Edit($tilde/**)" --arg b "Edit(~/.config/$name/**)" --arg c "$tc" --argjson fc "$fc" --argjson h "$hooks" \
    '{permissions: {deny: ([$a, $b] + (if $c == "" then [] else [$c] end))}, sandbox: {failIfUnavailable: $fc}, hooks: $h.hooks}') ||
    ki_die "ki_settings_layers: couldn't build the generated layer"
  if [[ -n $kset ]]; then step=$(_ki_merge "$base" "$kset" '[]' '[]') || exit 1
  else step=$(jq . "$base") || exit 1; fi
  _ki_merge <(printf '%s\n' "$step") <(printf '%s\n' "$gen") '[]' '[]'
}

# ki_settings_merge <user_settings> <layers_file> <install_home>: see the test's header.
ki_settings_merge() {
  (( $# == 3 )) || ki_die "ki_settings_merge: usage: <user_settings> <layers_file> <install_home>"
  declare -F ka_val >/dev/null || ki_die "ki_settings_merge: the adapter isn't loaded (source lib/adapter.sh first)"
  local user=$1 layers=$2 ih own rm='[]' items item path val
  ih=$(ki_expand "$3"); ih=${ih%/}
  [[ $ih == /?* ]] || ki_die "install directory $3 is not an absolute or ~/ path"
  _ki_settings_ok "$layers" layers
  if [[ -e $user || -L $user ]]; then _ki_settings_ok "$user" user; fi
  # shellcheck disable=SC2016  # $-names are jq's
  if [[ $ih == "$HOME"/?* ]]; then own=$(jq -cn --arg a "$ih/" --arg b "\$HOME/${ih#"$HOME"/}/" '[$a, $b]')
  else own=$(jq -cn --arg a "$ih/" '[$a]'); fi
  items=$(ka_get INSTALL_SETTINGS_REMOVE) || ki_die "INSTALL_SETTINGS_REMOVE can't be read"
  while IFS= read -r item; do
    [[ -n $item ]] || continue
    path=${item%%|*}; val=${item#*|}
    [[ $item == *'|'* && $path =~ ^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*$ && -n $val ]] ||
      ki_die "INSTALL_SETTINGS_REMOVE item $item is not a dotted path, a bar, then an entry"
    # shellcheck disable=SC2016  # $-names are jq's
    rm=$(jq -c --arg p "$path" --arg v "$val" '. + [{path: ($p | split(".")), value: $v}]' <<<"$rm") ||
      ki_die "INSTALL_SETTINGS_REMOVE can't be read"
  done <<<"$items"
  if [[ -e $user ]]; then _ki_merge "$user" "$layers" "$own" "$rm"
  else _ki_merge <(printf '{}\n') "$layers" "$own" "$rm"; fi
}
