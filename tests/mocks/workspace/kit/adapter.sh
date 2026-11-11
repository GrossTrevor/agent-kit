# shellcheck shell=bash
# The mock workspace kit's functions. The credential is a file holding its expiry (epoch seconds), read against
# MOCK_NOW, so a test can expire it with a fake clock.

kit_credentials_ok_for() {  # kit_credentials_ok_for <hours>
  local f="$KIT_ROOT/.wskit/credential" exp now need
  [[ -f "$f" ]] || { echo "no workspace credential: run wsctl login"; return 1; }
  read -r exp < "$f"; now=${MOCK_NOW:-$(date +%s)}; need=$(( now + ${1%.*} * 3600 ))
  if (( exp >= need )); then echo "workspace credential good for $(( (exp - now) / 3600 ))h"; return 0; fi
  echo "workspace credential expires in $(( (exp - now) / 3600 ))h, under the $1h asked for: run wsctl login"; return 1
}

kit_health() {
  local r n=0
  for r in "$KIT_ROOT"/src/*/; do [[ -f "$r/build.sh" ]] && n=$((n + 1)); done
  echo "PASS builds $n repos have a build.sh"
}
