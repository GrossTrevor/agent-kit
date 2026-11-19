# capability-slots: design

Requirements are in `requirements.md` (R-numbers below). File:line references were checked on 2026-11-14 against the
core at 0.2.3 and the web kit read-only.

## 1. Overview

```
             core default        kit/adapter.conf       repo config (committed)    local config / environment
             (KA_KEYS, slot      (a kit fills or        .kit/verify.env in the     .agent/*.local.env, $KEY
              files)              adds)                  web kit                    (honoured, always reported)
  lowest ───────────────────────────────────────────────────────────────────────────────────────▶ wins
```

A slot is **data plus a state function**. `lib/slots.sh` holds a registry of slots that names existing keys. It
works out each slot's state for a root from those keys, and three consumers print that state: `kit-info slots`,
`agent-verify` (`diff`, `full`, `e2e`, `paths`) and `/onboard` (through `kit-info slots brief`). Nothing in a hook
reads the registry (R10). e2e is the one slot with its own state function and framework files. Every other slot uses
the generic state function, so S1's and S2's plain keys conform without change (R6).

## 2. The slot contract

### 2.1 What a slot is

| part | meaning |
|---|---|
| id | lower-case name: `e2e`, `stack`, `graph`, `formatter`, `scanner-rules`, `secrets`, `prod-guards`, `client-prefixes`, `credentials` |
| kind | `run`: the core runs something and reads its output. `list`: data the core applies, such as patterns or prefixes. `tool`: a program or function the kit provides |
| required | `yes`: unfilled shows under Needs attention and gets an onboarding brief (R4). `no`: unfilled is only shown in `kit-info slots` and `paths` (R5) |
| additive | `yes`: higher layers add, and never remove or narrow (R7). Every guard list is additive |
| keys | the keys that fill it, adapter keys or repo-config keys. The first key is the *choice key*, and the state comes from it |
| what runs | the command, or the hook that applies the data |
| evidence | what output proves the run happened. For `list` slots: the merged list printed by `kit-info slots`, plus the guard's contract tests |
| owner | the spec that builds the keys' behaviour |

### 2.2 States

| state | when (generic state function) | e2e (its own function, §4.4) |
|---|---|---|
| `filled` | the choice key resolves to a non-empty value | `E2E_FRAMEWORK` is a known framework or `custom`, and passes validation |
| `declined` | (no generic case) | `E2E_FRAMEWORK=none` with `E2E_NONE_REASON` |
| `unfilled` | the choice key is empty, and no fallback key is set (for `stack`: no stack module and no `EXTRA_FAST_CMD`) | `E2E_FRAMEWORK` empty at every layer |
| `invalid` | a slot-specific check fails (a list entry that won't compile is the owner's check, surfaced here) | any of E1 to E7 (§4.5) |

There are exactly these four, and one applies at a time (R3). The source is one of `environment`, `local:<file>`,
`repo:<file>`, `kit`, `core`. It's recorded alongside `filled` and `declined`, and also alongside `invalid` so the
message can say which file to fix.

### 2.3 Resolution (R2)

`ks_value <root> <KEY>` sets `KS_V` and `KS_SRC`:
1. the environment variable, if set and non-empty → `environment`;
2. the `REPO_CONFIG` files, last one first. The first file in that list is `repo:<file>`, any other is
   `local:<file>`. Each is found in the root, or else in its main checkout (`config_files`, `lib/common.sh:45-54`);
3. the adapter value, if the key is in `KA_KEYS` and the kit set it → `kit`;
4. the `KA_KEYS` default, or the documented repo-key default → `core`.

This is `cfg_get` (`lib/common.sh:55-64`) with the source recorded, followed by `ka_val`. It is a sed parse, never a
source, and it never runs in a hook.

### 2.4 Conformance checklist for S1 and S2 (R6)

A key that S1 or S2 adds already conforms to this contract when it has all of these:
1. **A default.** An adapter key gets a `KA_KEYS` entry. A repo key gets a row in ADAPTER.md's "Repo config keys".
   An empty default is allowed only when the slot is required (the reporting comes in S3), or when empty means
   "nothing to add" for an additive list.
2. **Its ADAPTER.md row names the slot**, such as "(slot: prod-guards)".
3. **Empty never reads as a pass.** If the value is empty and nothing ran, the code says so (`note`/`warn` naming
   the key). The stack modules already do this: "PASS (nothing to check)" counts.
4. **Guard lists are kind `a`, read with `ka_val` in hooks.** A pattern that doesn't compile fails closed, as
   `OVERLAY_FORBIDDEN` does (core AGENTS.md).
5. **No new evidence rule invented per key.** A step that runs tests registers its log for the test-evidence check
   (core-verify's `TEST_LOGS`), so R8 holds.

S3 then adds one registry line per slot (§3) and changes nothing in S1's or S2's files except the e2e mode and the
report output (§5).

### 2.5 The registry

`lib/slots.sh`:

```
# id|kind|required|additive|keys (space-separated; first is the choice key)|owner|what runs|evidence
KS_SLOTS=(
  "e2e|run|yes|no|E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX|capability-slots|agent-verify e2e|the framework's EVIDENCE in the run's output"
  ...one line per row of §3...
)
ks_state <root> <id>      # sets KS_STATE KS_VALUE KS_SRC KS_MSG KS_FIX; dispatches to ks_state_<id> when defined
ks_attention <root>       # prints the Needs attention lines (R21, R25), one per slot, no markup
ks_list <root> [--json]   # the kit-info slots table
KS_REPO_KEYS=(E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD TEST_EVIDENCE_REGEX)
                          # repo-config keys with their defaults (ADAPTER.md "Repo config keys"); R12 checks every
                          # registry key is here or in KA_KEYS
```

Functions are prefixed `ks_` and variables `KS_`. The file needs `lib/adapter.sh` and `lib/common.sh`, as `kit-info`
already loads them. The core's `agent-verify` sources the same pair.

## 3. The slot list

Key names for slots owned by other specs are the ones the reconcile session settled (2026-11-14,
`docs/specs/core-workflow/reconcile.md`), and the registry follows them (R12 makes the test fail on a stale name).

| id | kind | req. | additive | keys (owner) | core default | web kit | work kit | what runs / evidence |
|---|---|---|---|---|---|---|---|---|
| `e2e` | run | yes | no | `E2E_FRAMEWORK`, `E2E_CMD`, `E2E_NONE_REASON`, `E2E_EVIDENCE_REGEX`, `E2E_FRAMEWORK_DIRS` (capability-slots); `E2E_COMPOSE` (core-verify, moved as is) | unset | `playwright` | its own choice, if it sets one (unknown from this box) | `agent-verify e2e`; the framework's evidence pattern (§4) |
| `stack` | run | yes | no | `VERIFY_STACKS` (kind `l`, module names or paths; core-verify), `EXTRA_FAST_CMD` (repo; exists) | none on; `js` and `py` modules ship opt-in | `js py` | its build-tool module | `fast`/`full` steps; the test-evidence check per package (`TEST_EVIDENCE_REGEX`) |
| `graph` | tool | no | no | `VERIFY_GRAPHS` (kind `l`, `<stack>\|<command>`; core-verify) | each module's `affected` verb, else the package that holds each changed file, else `.` | the JS module's workspace graph (`ws-graph.mjs`) | its build tool's graph | the affected-package list in `diff` |
| `formatter` | run | no | no | `FORMATTERS` (kind `l`, module names or paths, each answering `format <file>`; core-verify) | none | the `js` and `py` modules (biome or prettier where configured, ruff) | its own | the PostToolUse format hook; problems go back to the agent |
| `scanner-rules` | list | no | yes | `SCAN_RULE_PACKS` (kind `a`, semgrep config paths; core-verify) | the enabled modules' `rules`, then the repo's `.semgrep/` | web semgrep pack | its own | `full`'s semgrep step; findings |
| `secrets` | run | no | no | (none: always on) | gitleaks | — | — | `full`'s gitleaks step |
| `prod-guards` | list | no | yes | `GUARD_PROD_RULES`, `GUARD_DESTRUCTIVE_DB`, `GUARD_LOCAL_DB_HOSTS`, `GUARD_SNAPSHOT_RULES` and `PROTECTED_TEST_GLOBS` (kind `a`; rules are `label\|cmd:<words>` or `label\|re:<ERE>`; core-hooks) | the core's built-in lists (`lib/kit-rules.sh`) | adds its eight hosting-provider rules (core-workflow D-10: A) | adds its own patterns | the Bash guard hook; its blocked/allowed contract tests |
| `client-prefixes` | list | no | yes | `CLIENT_EXPOSED_PREFIXES` (kind `a`, words without the trailing `_`; core-verify's scanner) | empty | `NEXT_PUBLIC VITE PUBLIC EXPO_PUBLIC REACT_APP NUXT_PUBLIC GATSBY` | — | `full`'s client-exposed-secrets scan |
| `credentials` | tool | no | no | `KIT_CREDENTIALS`, `kit_credentials_ok_for` (exist) | empty → UNKNOWN | `none` | its credential check | `kit-info credentials`; Moab's preflight already stops on UNKNOWN |
| browser tooling | — | — | — | none in the core this campaign | — | Playwright MCP, in its own rules and `check-tools` | — | not registered (requirements, Out of scope) |

`stack` is required because a repo where `fast` checks nothing must say so in `diff` and `full`: "stack: no stack
module and no EXTRA_FAST_CMD, so fast checks nothing". This repo sets `EXTRA_FAST_CMD`, so it shows as filled.

## 4. The e2e slot

### 4.1 Keys

`E2E_FRAMEWORK` is both an adapter key (the kit default) and a repo key. The others are repo keys only: in
`adapter.conf` they are unknown keys and give a `WARN`, as today.

```
# .kit/verify.env (the web kit's committed repo config)
E2E_FRAMEWORK=playwright|hurl|bats|maestro|custom|none   # or a kit-added framework
E2E_CMD=...              # required for custom; otherwise replaces the framework's command
E2E_NONE_REASON=...      # required for none, e.g. "library, no user journeys"
E2E_EVIDENCE_REGEX=...   # optional: replaces the evidence pattern (otherwise: the framework's EVIDENCE for its CMD;
                         # TEST_EVIDENCE_REGEX, else the generic one, for E2E_CMD, SCRIPT and custom)
```

### 4.2 Framework files

Each framework is a file `lib/slots/e2e/<name>.conf`, in the same `KEY=value` format as `adapter.conf`: parsed with
`ka_unquote_to`, never sourced, with `@KIT@` and `@CORE@` expanded. `E2E_FRAMEWORK_DIRS` (kind `a`, default
`@CORE@/lib/slots/e2e`) lists the directories to read. A kit adds `@KIT@/kit/e2e`, and a file there with the same name
replaces the core's. A file is named `<name>.conf`, where `<name>` matches `^[a-z][a-z0-9-]*$` and isn't `custom` or
`none`.

| key | required | meaning |
|---|---|---|
| `LABEL` | yes | human name |
| `TOOL` | no | a binary probed with `command -v` before running; empty: no probe |
| `INSTALL` | no | **text for the human, never run**, shown when `TOOL` is missing |
| `SCRIPT` | no | a package script name, shown by `kit-info slots e2e`. The e2e mode doesn't run it itself: the enabled modules' `plan e2e` does (core-verify; the js module runs `test:e2e` in the root, else in each affected package, the web kit's behaviour, `modes.sh:48-56`) |
| `CMD` | one of SCRIPT/CMD | the default command, run in the repo root |
| `FILES` | no | space-separated globs (globstar). When none matches and there's no `E2E_CMD` and no module plans an e2e step, there is nothing to run (R17). Empty: always run |
| `EVIDENCE` | yes | an ERE that the output of `CMD` must match (R8). When `E2E_CMD` or a module's planned e2e step ran instead, the generic test evidence applies (`TEST_EVIDENCE_REGEX` or its default), as in the web kit today, so an existing `E2E_CMD` or a non-Playwright `test:e2e` keeps passing. `E2E_EVIDENCE_REGEX` replaces both |
| `SURFACES` | no | the surfaces it suits (`web-ui http-api cli mobile`), for the brief's options |
| `TESTS` | yes | one line telling the test-writer how to write a test in it (§7) |

The four the core ships:

| | playwright | hurl | bats | maestro |
|---|---|---|---|---|
| TOOL | `npx` | `hurl` | `bats` | `maestro` |
| INSTALL | `npm i -D @playwright/test, then npx playwright install chromium` | `install the hurl binary (one file, any OS)` | `install bats-core (package manager or npm i -D bats)` | `install the Maestro CLI; it needs a running emulator or device` |
| SCRIPT | `test:e2e` | — | — | — |
| CMD | `npx playwright test` | `hurl --test --glob 'e2e/**/*.hurl'` | `bats --tap -r e2e` | `maestro test .maestro/` |
| FILES | `playwright.config.*` | `e2e/**/*.hurl` | `e2e/**/*.bats` | `.maestro/*.yaml .maestro/*.yml` |
| EVIDENCE | `[0-9]+ (passed\|failed)` | `Executed files:[[:space:]]+[1-9]` | `^1\.\.[1-9]` | `\[Passed\]\|[0-9]+/[0-9]+ Flows? Passed` (guess, see below) |
| SURFACES | `web-ui http-api` | `http-api` | `cli` | `mobile` |
| TESTS | Playwright tests (`*.spec.ts`) beside the repo's e2e tests: `page` for UI journeys, `request` for HTTP endpoints; start the servers they need, since a sandboxed command's localhost is its own | Hurl files (`e2e/<journey>.hurl`): requests with `[Asserts]`, the base URL from a variable passed in `E2E_CMD` | bats-core tests (`e2e/<command>.bats`) that run the CLI as a user would: `run <cmd>`, then assert `$status` and `$output` | Maestro flows (`.maestro/<journey>.yaml`); they need an emulator, which a sandbox usually lacks, so say when they couldn't run |

The playwright, hurl and bats evidence patterns come from those tools' documented summaries: Playwright's list
reporter prints `N passed`, `hurl --test` prints `Executed files: N`, and TAP's plan line is `1..N`. **Maestro's
summary format is a guess.** T4's tests use a stub binary. The first real Maestro repo confirms or fixes the pattern
(`E2E_EVIDENCE_REGEX` overrides it meanwhile). Hurl and bats default to `e2e/` and Maestro to `.maestro/`. `E2E_CMD`
replaces any of these.

### 4.3 What runs, per state (R16 to R20)

| state | `agent-verify e2e` | `full` | `diff` | `kit-info slots e2e` |
|---|---|---|---|---|
| filled | services (`E2E_COMPOSE`), `TOOL` probe, `E2E_CMD` / the modules' `plan e2e` steps / `CMD` + filter, evidence required; nothing to run → WARN (R17) | nothing new (e2e isn't part of full) | nothing, unless the source is `environment`/`local` (R25) | `filled <name> (<source>)` + run/tests/evidence/tool lines |
| declined | `e2e: none (<reason>)`, `PASS (nothing to check)` | nothing | nothing | `declined none (<source>) — <reason>` |
| unfilled | WARN `e2e: no framework chosen`; runs `E2E_CMD` if set (generic evidence), else nothing | `needs attention:` line | `### Capability slots` line | `unfilled` + the fix line |
| invalid | FAIL before anything runs | FAIL (D-1 A) | attention line, level `RISK` | `invalid — <message>`, exit 1 |

### 4.4 State function `ks_state_e2e`

Order: resolve `E2E_FRAMEWORK` with its source → validate (§4.5) → empty: `unfilled` → `none`: `declined` → else
`filled`. The framework files are parsed once per process into `KS_FW_<field>[name]` arrays. When the slot is
unfilled but `E2E_CMD` is set, the fix line suggests `E2E_FRAMEWORK=custom`, since the command already exists.

### 4.5 Validation errors

`<file>` is the source file of the offending key, or `the environment`, or `kit/adapter.conf`.

| # | condition | message |
|---|---|---|
| E1 | `E2E_FRAMEWORK` not a known framework, `custom` or `none` | `e2e: E2E_FRAMEWORK=<v> in <file> isn't a framework this kit knows (<list>)` |
| E2 | `none` and `E2E_NONE_REASON` empty | `e2e: E2E_FRAMEWORK=none in <file> needs E2E_NONE_REASON (why this repo has no e2e)` |
| E3 | `custom` and `E2E_CMD` empty | `e2e: E2E_FRAMEWORK=custom in <file> needs E2E_CMD (the command that runs the e2e tests)` |
| E4 | `none` and `E2E_CMD` set | `e2e: E2E_FRAMEWORK=none in <file> contradicts E2E_CMD; remove one` |
| E5 | `E2E_EVIDENCE_REGEX` doesn't compile (`grep -E` exits 2) | `e2e: E2E_EVIDENCE_REGEX in <file> isn't a valid ERE` |
| E6 | a framework file has a non-`KEY=value` line, a key that isn't one of the nine in §4.2 (D-4), lacks `LABEL`, `EVIDENCE`, `TESTS` or both `SCRIPT`/`CMD`, has an `EVIDENCE` that doesn't compile, or has a reserved/bad name | `e2e: framework file <path>: <what>`; for an unknown key, `<what>` is `line <n>: unknown key <KEY>` |
| E7 | the adapter's `E2E_FRAMEWORK` is `custom` or `none` | `e2e: kit/adapter.conf sets E2E_FRAMEWORK=<v>; custom and none are a repo's choice, with its own E2E_CMD or reason` |

`E2E_NONE_REASON` set while the framework isn't `none` is not an error. `kit-info slots e2e` notes it as ignored.
E6 and E7 are kit-level, so `kit-info health` always FAILs on them. E1 to E5 are repo-level: `kit-info health` FAILs
on them in each repo it checks, under D-1 A only.

## 5. Reporting

### 5.1 `kit-info slots`

```
$ kit-info slots
e2e: unfilled — no framework chosen. Add to .kit/verify.env: E2E_FRAMEWORK=<playwright|hurl|bats|maestro|custom|none>  (/onboard files a brief: kit-info slots brief e2e)
stack: filled js py (kit)
graph: filled whole repo (core)
formatter: unfilled (optional)
...
$ kit-info slots e2e
e2e: filled playwright (repo: .kit/verify.env)
  run:      agent-verify e2e  (E2E_CMD, else the test:e2e script in the root or affected packages, else npx playwright test)
  tests:    Playwright tests (*.spec.ts) beside the repo's e2e tests: ...
  evidence: /[0-9]+ (passed|failed)/ in the run's output
  tool:     npx (on PATH)
```

`run:` uses the adapter's `VERIFY_CMD`. `--json` prints an array of
`{id, kind, required, additive, state, value, source, message, fix}`. Exit codes: 0 normally, 1 when any slot is
`invalid`, 2 on a usage error or when there's no kit root. The `{{...}}`-free fix line is copy-ready, in the user-steps
format once S1 defines it.

### 5.2 `agent-verify diff` (R21, R22)

Under the existing `## Needs attention (put these first in the hand-off)` heading (`modes.sh:157`), after the risk
paths:

```
### Capability slots
- **e2e: no framework chosen** — add `E2E_FRAMEWORK=<playwright|hurl|bats|maestro|custom|none>` to `.kit/verify.env`; `/onboard` files a brief
- **e2e: E2E_FRAMEWORK=none comes from the environment**, not `.kit/verify.env`
- **e2e: invalid config** — e2e: E2E_FRAMEWORK=custom in .kit/verify.env needs E2E_CMD (...)
```

The section heading now appears when there are slot lines too. The level stays `NONE`/`LOW` for unfilled and
non-committed slots, and becomes `RISK` for `invalid`. The stdout summary prints the same lines without markup, after
the existing ones.

### 5.3 `agent-verify full` (R23)

```
▶ ... ok
needs attention:
  ! e2e: no framework chosen — add E2E_FRAMEWORK=... to .kit/verify.env; /onboard files a brief
VERIFY full: PASS (9 steps)  logs: .agent/logs
```

The block prints between the warnings and the summary, so the summary stays the last line and keeps its form.
`invalid` turns into a step, `slots valid`, that fails like any other step.

### 5.4 `agent-verify paths` (R24)

Adds a `slots:` block with one `kit-info slots` line per slot.

## 6. Onboarding (R27 to R31)

### 6.1 Surface signals (`lib/slots/surface.sh`)

The detector reads the root and up to three levels below it, skipping the `SCAN_EXCLUDES` directories (core-verify),
`.git` and `.claude`. It never opens a `.env*` file, and has no network access.

| surface | signals (any one) |
|---|---|
| existing e2e | a framework's `FILES` glob matches; `@playwright/test` in a `package.json` |
| mobile | `react-native` or `expo` in a `package.json`; `app.json` with an `"expo"` key; `pubspec.yaml`; `android/app/src/main/AndroidManifest.xml` together with an `ios/*.xcodeproj` |
| web UI | one of `react-dom vue svelte @sveltejs/kit next nuxt astro solid-js @angular/core @remix-run/react` in a `package.json`; `index.html` at the root or in `public/`/`src/` |
| HTTP API | `express fastify koa hono @nestjs/core` in a `package.json`; `fastapi flask django starlette` in `pyproject.toml` or `requirements*.txt`; `openapi.{yaml,yml,json}` |
| CLI | a `"bin"` key in a `package.json`; `[project.scripts]` in `pyproject.toml`; `[[bin]]` in `Cargo.toml`; `cmd/*/main.go`; an executable with a shebang in `bin/` |
| library | a package manifest (`package.json`, `pyproject.toml`, `Cargo.toml`, `go.mod`) and none of the above |

`package.json` matching is a key match on `dependencies` and `devDependencies` with `jq`, which is already a core
dependency. The others are `grep -E` on the file.

### 6.2 Recommendation (R29)

1. Existing tests of exactly one framework → that framework, `high`. Several → the one with the most matching files,
   `medium`, with the others named in the Context.
2. Otherwise, the first surface in the order mobile, web UI, HTTP API, CLI: `maestro`, `playwright`, `hurl`, `bats`.
   With web UI and HTTP API together, that is still `playwright`, which covers both.
   Confidence is `medium` with one surface, `low` with two or more that need different frameworks.
3. Only a library → `none` with the proposed reason "library, no user journeys", `low`.
4. Nothing → `custom`, `low`.

`kit-info slots suggest e2e` prints `playwright medium web-ui,http-api`.

### 6.3 The brief (`kit-info slots brief e2e`)

It is generated from this text, with options ordered: the recommendation, the surface table's alternative (for HTTP
API, playwright; otherwise the next framework whose `SURFACES` overlap), `custom`, `none`. Its length is checked
against 260 words in T6.

```
### D-<n>: Which e2e framework should this repo use?   [blocks: e2e tests for journey-changing specs]  [reversible: yes]
**Why it matters now:** no e2e framework is chosen, so every `agent-verify diff` and `full` lists "e2e: no framework chosen", and the planner plans no e2e tests. A wrong guess means tests in a tool nobody runs.
**Context:**
- Detected: <surface> (<signal> in <file>), one line each.
- Existing e2e tests: <none found (looked for <globs>) | N files for <framework>>.
- The kit's default: <none | <name>, which differs from what was detected>.
- It goes in <committed config file> as `E2E_FRAMEWORK=`; `custom` needs `E2E_CMD`, `none` needs `E2E_NONE_REASON`. <In a workspace: one choice for every repo here.>
**Options:**
  A. <recommended> — <SURFACES>; needs <TOOL>. <TESTS, first clause>.
  B. <alternative> — ...
  C. custom — your own command in `E2E_CMD`; evidence by `E2E_EVIDENCE_REGEX`.
  D. none — no user journeys; `E2E_NONE_REASON` says why. Nothing e2e runs, and diff stops asking.
  (E. defer — the slot stays unfilled: every diff and full says so, and the planner flags journey-changing specs.)
**Recommendation:** <A> because <the deciding signal>. Confidence: <high|medium|low>.
  What would change it: <a surface it didn't see, e.g. a mobile app in another directory>. If it turns out wrong: change one line in <config>; e2e tests already written need porting.
**Timeline impact:** none for onboarding; A to C add an e2e test task to each journey-changing spec.
```

Placeholders in angle brackets are filled before printing, and the output must pass `dec_lint`
(`lib/status/decisions.sh:30-50`). A placeholder from its reject list, such as `<option>`, can't survive.

## 7. Templates: the keys and the text core-pipeline takes (R32 to R35)

Templates are rendered **once per kit** at install (`kit-info render`), and `E2E_FRAMEWORK` is a **per-repo** choice.
So the wording comes from `kit-info slots e2e` when an agent runs. The only template key is the kit default:

| key | used as | value |
|---|---|---|
| `{{E2E_FRAMEWORK}}` | `{{?E2E_FRAMEWORK}}` lines only, naming the kit's default | the adapter's `E2E_FRAMEWORK` (empty in the core, `playwright` in the web kit) |
| `{{VERIFY_CMD}}`, `{{SKILL_ONBOARD}}`, `{{AGENT_TEST_WRITER}}` | existing keys | — |

`kit-info render` needs no change, because `E2E_FRAMEWORK` is in `KA_KEYS`. The text below is carried as is.
Wording may be adjusted if the meaning stays the same (campaign Delegation).

**Planner** (replaces "User-visible journeys get an e2e test task", `web-planner.md:28-29`):
```
- e2e: run `kit-info slots e2e` once, before planning tests. It says which framework this repo uses and how its tests are written and run, or that there is none.
  - A framework: each task that changes a user journey gets a {{AGENT_TEST_WRITER}} task for an e2e test in that framework, verified with `{{VERIFY_CMD}} e2e`.
  - `none`: no e2e tasks; quote its reason in plan.md.
  - No framework chosen: plan no e2e tasks, and don't pick a framework yourself. If the spec changes a user journey, put "e2e: no framework chosen" first under plan.md's `## Needs attention` heading, naming the journeys and the repo's e2e decision (not under `## Open questions`, which stop the ship skill).
```
**Test-writer** (replaces "an e2e test (Playwright or the repo's e2e runner)", `web-test-writer.md:13-14`):
```
   e2e tests only in the framework `kit-info slots e2e` reports, written as its `tests:` line says. If it reports `none` or no framework chosen, write none, and say which in your final message.
```
**Verifier** (extends step 2, `web-verifier.md:11`):
```
2. `{{VERIFY_CMD}} e2e` when the change touches user journeys, API routes or the database, unless `kit-info slots e2e` says `none`. The evidence states the e2e slot: the framework and its result, `none` and its reason, or "e2e: no framework chosen" under Needs attention.
```
**Onboard, generic half:**
```
- Capability slots: run `kit-info slots`. For each required slot that's unfilled, file a brief. For e2e: `kit-info slots brief e2e > .agent/tmp/e2e-brief.md`, then `kit-status decision add repo --file .agent/tmp/e2e-brief.md --by {{SKILL_ONBOARD}}`. If e2e is filled only by the kit's default and `kit-info slots suggest e2e` agrees, write `E2E_FRAMEWORK=<that framework>` into the repo's config instead, and say so in the hand-off.
{{?E2E_FRAMEWORK}}- This kit's default e2e framework is {{E2E_FRAMEWORK}}; a repo may choose another in its own config.
```

## State machine

The e2e slot, per root. Other slots have only `filled`, `unfilled` and `invalid`.

```
               set E2E_FRAMEWORK=<fw> (repo)                  set none + reason
   unfilled ─────────────────────────────────▶ filled ◀──────────────────────▶ declined
      ▲  ▲                                      │  ▲    set <fw>                   │
      │  └──────── remove the line ─────────────┘  │                             │
      │                                              │ fix                         │ fix
      │  kit drops its default (filled(kit) only)   ▼                             ▼
      └─────────────────────────────────────── invalid ◀──── a bad edit (E1–E7) ──┘
```

Transitions happen only through config edits, never at run time. `invalid` returns to whichever state the fixed
config gives. A run's overlay forbids writing `PROTECTED_PATHS` (the web kit's `.kit/*`), so an overnight run can't
move a slot out of `unfilled` or into `declined`. It can set a local or environment value, and R25 reports that.

## Components touched

| file | change | task |
|---|---|---|
| `lib/slots.sh` | new: registry, `ks_value`, generic `ks_state`, `ks_attention`, `ks_list` | T2 |
| `lib/slots/e2e.sh` | new: framework-file parser, `ks_state_e2e`, validation E1–E7, the `slots e2e` detail lines | T2 |
| `lib/slots/e2e/{playwright,hurl,bats,maestro}.conf` | new | T3 |
| `lib/adapter.sh` | two `KA_KEYS` lines: `E2E_FRAMEWORK\|s\|\|…`, `E2E_FRAMEWORK_DIRS\|a\|@CORE@/lib/slots/e2e\|…` | T2 |
| `bin/kit-info` | `slots [<id>] [--json]`, `slots suggest e2e`, `slots brief e2e`; health FAIL lines; header and `sed -n '3,18p'` range | T3, T7 |
| `ADAPTER.md` | `### Capability slots` section (contract, table, e2e keys), `### Repo config keys`, rows for the two keys | T3 |
| `lib/slots/surface.sh` | new: detector and brief | T7 |
| core-verify's e2e mode (`lib/verify/e2e.sh`) | dispatch by slot state (§4.3) | T5 |
| core-verify's report output (`diff`, `full`, `paths`) | attention lines, `slots valid` step, `slots:` block | T5 |
| `tests/mocks/workspace/kit/adapter.conf` | add `E2E_FRAMEWORK=bats` (a kit default, workspace shape) | T2 |
| `tests/mocks/web/kit/adapter.conf` | add `E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e`; E2E_FRAMEWORK stays unset (campaign DoD) | T2 |
| `tests/mocks/web/kit/e2e/mockwright.conf` | new: a kit-added framework whose `TOOL` is a stub | T2 |
| `tests/test-slots.sh`, `test-slot-verify.sh`, `test-slot-brief.sh`, `test-slot-templates.sh` | new | T1, T4, T6, T8 |

No data model, migration, API or auth changes. This is a CLI and its config.

## Failure modes

| failure | behaviour |
|---|---|
| malformed framework file | E6: `kit-info health` FAIL, slot `invalid`, `e2e` and `full` FAIL. Fails closed, so a broken file never silently drops a framework |
| evidence ERE doesn't compile | E5/E6, same as above |
| tool not on PATH | the `e2e` step `<tool> works` FAILs with `INSTALL`; `kit-info slots e2e` shows `tool: hurl (not on PATH: <INSTALL>)` |
| framework has no tests here | WARN (R17), not a fail. Parity with the web kit |
| test command prints no evidence | FAIL under `REQUIRE_TESTS=1` (R8). Parity with `tests_check` |
| an agent sets `E2E_FRAMEWORK=none` in the environment or in a local file to quiet the report | it's honoured, and shown under Needs attention as non-committed (R25) |
| surface detection is wrong | the brief says the confidence and which signals it used, and the user decides |
| Maestro can't run in a sandbox | its `TESTS` line tells the test-writer to say so; `e2e` fails on missing evidence, which is truthful |
| a stale key name in the registry after reconcile | `test-slots.sh` fails (R12) |
| a hook comes to depend on slots | `test-slots.sh` greps `hooks/` and the hook library for `slots` (R10) |

## Security and privacy

- Framework files and repo config are parsed, never sourced. `E2E_CMD` runs as today (`bash -c` from committed repo
  config), with the same trust as the web kit's `E2E_CMD`. `INSTALL` is never run.
- The surface detector reads manifests only, never `.env*` (and Claude Code's sandbox hides them anyway). It sends
  nothing anywhere.
- No secrets in any key. The adapter rules already forbid them.
- Guards stay additive. This spec adds no guard and changes no hook (R10, R38).
- **No production action for the user.** Nothing here touches a hosted system.

## Formal model

None. Slot state is a pure function of config, with no concurrency, ordering or time. The exhaustive enumeration in
T1 (R3, R36, R37) checks the whole state space directly (a few hundred combinations), which is stronger than a model
of it.

## Adapter keys

The brief's layer column is extended with `repo`, for keys that live in a repo's committed config.

| key | default | layer | read by | read by a hook? |
|---|---|---|---|---|
| `E2E_FRAMEWORK` | empty (unset: a required choice) | core: unset; web kit: `playwright`; work kit: its choice; repo: wins over the kit | `lib/slots/e2e.sh` (`kit-info slots`, health, `agent-verify e2e/full/diff/paths`), `kit-info render` | no |
| `E2E_FRAMEWORK_DIRS` | `@CORE@/lib/slots/e2e` (kind `a`) | core; kits add `@KIT@/kit/e2e` | `lib/slots/e2e.sh` | no |
| `E2E_CMD` | empty | repo (exists in the web kit) | `lib/slots/e2e.sh`, e2e mode | no |
| `E2E_NONE_REASON` | empty | repo | `lib/slots/e2e.sh` | no |
| `E2E_EVIDENCE_REGEX` | empty → the framework's `EVIDENCE` for its `CMD`; `TEST_EVIDENCE_REGEX`, then the generic, for `E2E_CMD`, `SCRIPT` and custom | repo | e2e mode | no |

Registered but owned elsewhere, under the names reconcile settled: `VERIFY_STACKS`, `VERIFY_GRAPHS`, `FORMATTERS`,
`SCAN_RULE_PACKS`, `CLIENT_EXPOSED_PREFIXES` (core-verify); `GUARD_PROD_RULES`, `GUARD_DESTRUCTIVE_DB`,
`GUARD_LOCAL_DB_HOSTS`, `GUARD_SNAPSHOT_RULES`, `PROTECTED_TEST_GLOBS` (core-hooks). Existing keys registered: `EXTRA_FAST_CMD`, `E2E_COMPOSE`, `TEST_EVIDENCE_REGEX`
(repo), `KIT_CREDENTIALS`.

Core AGENTS.md asks for "a case in `tests/test-kit-info.sh`" for each new key. D-1 locks that file, so those cases go
in `tests/test-slots.sh`, and the two new keys' rows go in the D-5 fixtures (`tests/fixtures/kit-info-defaults.tsv`,
`-full.tsv`), as for every spec.

## Interfaces with the other core-workflow specs

**Gives**
- *To every spec:* the contract (§2), the conformance checklist (§2.4) and the slot list (§3). A spec that adds a
  stack-dependent key names its slot in its ADAPTER.md row.
- *To core-verify:* the e2e dispatch (§4.3). `ks_attention <root>` (lines without markup), `ks_state`/`KS_*`, and the
  `slots valid` check for `full`.
- *To core-pipeline:* the four text blocks in §7, the template key `{{E2E_FRAMEWORK}}`, and the run-time commands
  `kit-info slots e2e`, `kit-info slots suggest e2e` and `kit-info slots brief e2e`.
- *To core-install:* rows for `MIGRATION.md`. These are the five e2e keys with their defaults, and "web kit: set
  `E2E_FRAMEWORK=playwright` in `kit/adapter.conf`, delete its own `mode_e2e`, and let `check-tools` read the chosen
  framework's `TOOL`/`INSTALL` from `kit-info slots e2e --json`". `lib/slots/` ships inside `core/`, so nothing is
  installed separately.
- *To user-steps:* the fix lines in §5.1 and §5.2 are steps for the user. They follow its copy-ready format (CORE-RULES §
  Copy-ready steps, S1) and pass `steps_lint`.

**Expects**
- *From core-verify (S2):*
  - (1) the e2e mode in its own file, `lib/verify/e2e.sh` with `mode_e2e`, moved with the web kit's behaviour, which
    T5 replaces (core-verify gives this);
  - (2) the attention seam `AV_ATTENTION_HOOKS`: an array of function names, empty in S2, whose lines `full` prints
    before the summary and `diff` writes under Needs attention. T5 appends `ks_attention` to it (core-verify gives
    this; reconciled from the proposed `v_attention`);
  - (3) each enabled module's `plan e2e` (core-verify's protocol), which plans the package script where there is one,
    and an empty plan when it has nothing; this replaces the proposed `js_run_script`;
  - (4) the key names in §3 (settled);
  - (5) `TEST_EVIDENCE_REGEX` and its default readable from the e2e mode;
  - (6) `SCAN_EXCLUDES`, a variable in core-verify's `lib/verify/scan.sh`, readable by the surface detector;
  - (7) the summary line and stamp unchanged (R23).
- *From core-hooks (S1):* the guard list keys' names, kind `a`, read with `ka_val`. No hook sources `lib/slots*`.
- *From core-pipeline (S3, same night):* the §7 blocks in `agents/planner`, `agents/test-writer`, `agents/verifier`
  and `skills/onboard`, and no framework named anywhere else in `agents/`, `skills/` or `rules/`. T8 checks this and
  depends on those tasks.
- *From user-steps (S1):* the step format the fix lines use.
- *From core-install (S4):* nothing beyond carrying `lib/slots/` in the release, which `git archive` already does.
