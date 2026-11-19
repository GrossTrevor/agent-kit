# shellcheck shell=bash
# shellcheck disable=SC2034  # SF_* are read by the tests that source this
# Synthetic repos for the e2e surface detector (docs/specs/capability-slots design §6.1-§6.2; plan T6). Sourced, never
# run: tests/run.sh runs only tests/test-*.sh. Source tests/lib.sh first ($CORE, $WORK and new_git come from it).
# tests/test-slot-suggest.sh (T6) and tests/test-slot-brief.sh (T7) source it, read only. The names below are a stable
# API: a later id adds fixtures in its own test file and never changes these.
#
#   SF_FIXTURES                  the fixture names: one per row of design §6.1, plus web-cli (two surfaces that need
#                                different frameworks, the low-confidence rule):
#                                web-ui http-api web-api cli mobile library nothing hurl-tests two-frameworks web-cli
#   SF_EXPECT_FW[<name>]         the framework `kit-info slots suggest e2e` recommends there
#   SF_EXPECT_CONF[<name>]       its confidence: high, medium or low
#   SF_EXPECT_SURF[<name>]       its surfaces field: comma-joined in the order mobile, web-ui, http-api, cli, then
#                                library; `-` for none. Empty when the spec doesn't pin it (the two fixtures whose
#                                deciding signal is existing tests, hurl-tests and two-frameworks)
#   SF_SIGNALS[<name>]           the repo-relative files that hold the fixture's signals, space-separated (empty: none)
#   SF_MARKER                    the string sf_env writes. It must never appear in any output (R27)
#   SF_WS_EXPECT                 the suggest line at sf_workspace's root
#   sf_kit <dir> <mock> [<line>...]
#                                tests/mocks/<mock>/kit copied to <dir>/kit, without its E2E_FRAMEWORK and
#                                E2E_FRAMEWORK_DIRS lines, plus each <line>. The adapter is <dir>/kit/adapter.conf.
#                                Without a DIRS line, only the core's framework files (lib/slots/e2e/*.conf) are known
#   sf_repo <name> <dir>         fixture <name> at <dir>: a git repo (new_git) holding the web mock's marker
#                                (.kit/mock.conf, empty) and the fixture's files, left untracked. Exit 2 on an unknown name
#   sf_all <parent>              every fixture, at <parent>/<name>
#   sf_env <dir>                 writes <dir>/.env and <dir>/.env.local, each holding react-dom, express, a "bin" key and
#                                SF_MARKER: every signal a detector that opened them would see. Written at run time only
#   sf_workspace <dir>           the workspace mock's layout at <dir>: its marker (.wskit/kit.conf) and two git repos,
#                                src/web (react-dom) and src/api (express), under WORKSPACE_REPOS=src/*
#   sf_put <file> <line>...      writes <file> (its directory made first), one <line> a line: for a test's own fixtures
# Synthetic data only: every name, dependency and URL here is made up.

SF_FIXTURES=(web-ui http-api web-api cli mobile library nothing hurl-tests two-frameworks web-cli)
SF_MARKER=zq-synthetic-envmarker-7f3e
SF_WS_EXPECT='playwright medium web-ui,http-api'
declare -gA SF_EXPECT_FW=() SF_EXPECT_CONF=() SF_EXPECT_SURF=() SF_SIGNALS=()

sf__expect() {  # sf__expect <name> <framework> <confidence> <surfaces, or "" when unpinned> <signal files>
  SF_EXPECT_FW[$1]=$2; SF_EXPECT_CONF[$1]=$3; SF_EXPECT_SURF[$1]=$4; SF_SIGNALS[$1]=$5
}
sf__expect web-ui         playwright medium web-ui           package.json
sf__expect http-api       hurl       medium http-api         pyproject.toml
sf__expect web-api        playwright medium web-ui,http-api  package.json
sf__expect cli            bats       medium cli              Cargo.toml
sf__expect mobile         maestro    medium mobile           pubspec.yaml
sf__expect library        none       low    library          package.json
sf__expect nothing        custom     low    -                ""
sf__expect hurl-tests     hurl       high   ""               "e2e/api/health.hurl e2e/api/login.hurl"
sf__expect two-frameworks hurl       medium ""               "e2e/api/list.hurl e2e/api/create.hurl e2e/api/remove.hurl e2e/cli/run.bats"
sf__expect web-cli        playwright low    web-ui,cli       package.json

sf_put() {
  local f=$1; shift
  mkdir -p "${f%/*}" || return 2
  printf '%s\n' "$@" > "$f" || return 2
}

sf_kit() {
  local d=$1 mock=$2 l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/" || return 2
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)=' "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/kit/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}

sf__hurl() { sf_put "$1" "GET http://127.0.0.1:3000/$2" 'HTTP 200'; }  # sf__hurl <file> <path>: one synthetic request

sf_repo() {
  local name=$1 d=$2
  new_git "$d" >/dev/null 2>&1 || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  case "$name" in
    web-ui)
      sf_put "$d/package.json" '{"name":"fixture-web","version":"0.0.0","private":true,' \
        '"dependencies":{"react":"1.0.0","react-dom":"1.0.0"}}' ;;
    http-api)
      sf_put "$d/pyproject.toml" '[project]' 'name = "fixture-api"' 'version = "0.0.0"' 'dependencies = ["fastapi>=0.1"]' ;;
    web-api)
      sf_put "$d/package.json" '{"name":"fixture-webapi","version":"0.0.0","private":true,' \
        '"dependencies":{"express":"1.0.0"},"devDependencies":{"react-dom":"1.0.0"}}' ;;
    cli)
      sf_put "$d/Cargo.toml" '[package]' 'name = "fixture-cli"' 'version = "0.0.0"' '' '[[bin]]' 'name = "fixture-cli"' \
        'path = "src/main.rs"'
      sf_put "$d/src/main.rs" 'fn main() {}' ;;
    mobile)
      sf_put "$d/pubspec.yaml" 'name: fixture_mobile' 'version: 0.0.0' 'dependencies:' '  flutter:' '    sdk: flutter' ;;
    library)
      sf_put "$d/package.json" '{"name":"fixture-lib","version":"0.0.0","main":"index.js",' \
        '"dependencies":{"fixture-dep":"1.0.0"}}'
      sf_put "$d/index.js" 'module.exports = function add(a, b) { return a + b; };' ;;
    nothing)
      sf_put "$d/notes/todo.txt" 'synthetic notes, no manifest' ;;
    hurl-tests)
      sf__hurl "$d/e2e/api/health.hurl" health
      sf__hurl "$d/e2e/api/login.hurl" login ;;
    two-frameworks)
      sf__hurl "$d/e2e/api/list.hurl" items
      sf__hurl "$d/e2e/api/create.hurl" items/new
      sf__hurl "$d/e2e/api/remove.hurl" items/old
      # shellcheck disable=SC2016  # bats source, written as it is
      sf_put "$d/e2e/cli/run.bats" '@test "runs" {' '  run true' '  [ "$status" -eq 0 ]' '}' ;;
    web-cli)
      sf_put "$d/package.json" '{"name":"fixture-webcli","version":"0.0.0",' \
        '"bin":{"fixture-cli":"bin/cli.js"},"dependencies":{"react-dom":"1.0.0"}}'
      sf_put "$d/bin/cli.js" 'console.log("fixture");' ;;
    *) printf 'sf_repo: no fixture %s\n' "$name" >&2; return 2 ;;
  esac
}

sf_all() {
  local n
  for n in "${SF_FIXTURES[@]}"; do sf_repo "$n" "$1/$n" || return 2; done
}

sf_env() {
  local f
  for f in "$1/.env" "$1/.env.local"; do
    sf_put "$f" 'SYNTH_UI=react-dom' 'SYNTH_API=express' "SYNTH_TOKEN=$SF_MARKER" \
      '{"dependencies":{"react-dom":"1.0.0","express":"1.0.0"},"bin":{"fixture":"x"}}' || return 2
  done
}

sf_workspace() {
  local d=$1
  mkdir -p "$d/.wskit" "$d/src" || return 2
  printf 'BASE_BRANCH=main\n' > "$d/.wskit/kit.conf"
  new_git "$d/src/web" >/dev/null 2>&1 || return 2
  sf_put "$d/src/web/package.json" '{"name":"fixture-ws-web","version":"0.0.0","dependencies":{"react-dom":"1.0.0"}}'
  new_git "$d/src/api" >/dev/null 2>&1 || return 2
  sf_put "$d/src/api/package.json" '{"name":"fixture-ws-api","version":"0.0.0","dependencies":{"express":"1.0.0"}}'
}
