# Changelog

## 0.2.3 (2026-11-13)

Found by the first live Moab trial's two nights and check-ins. No adapter key changes, so a kit syncs it as it is.

- **The morning cleanup works as written.** It used to give `git worktree prune && git branch -D <task branches>`,
  which fails for a branch still checked out in a worktree and missed the test-writer's and review-fix worktrees. It
  now removes each worktree inside the repo whose branch a ship branch holds, task branches' too, then deletes the
  branches. A worktree holding files git doesn't track gets `--force`, with the files named so they're read first.
  A branch no ship branch holds is kept and listed.
- **The checkout goes back to the base when a run ends**, when it's on the run's ship branch with nothing
  uncommitted. The report's Evidence section says where it was left, and why when it wasn't moved.
- **The gate approves `git commit -q -m` and `-q -F`** (two new overlay rules), and judges `cd <dir> && <one command>`
  (or `;`) as that command run in `<dir>`, when `<dir>` is inside the run's checkout: subagents write it to commit in
  their worktree. The run guard checks the base branch in `<dir>` too. Anything else is still one plain command only.
- **A repo with no remote gets a local review** in the morning actions (`git diff`, then a local `--no-ff` merge and
  `kit-status mark <slug> merged`) instead of the kit's push and PR template.
- **Questions the night filed that block nothing are shown**: the report's Needs you has "Questions waiting on you",
  and the check-in has "Still open". A parked task's question isn't listed twice.
- **`hawthorne spec <slug> done` moves the spec's phase on** (`handoff`, or `verified` when the evidence is missing or
  says NOT READY), so kit-status no longer says "integrate, then review" after a finished night. A partial run, or a
  campaign stage covering part of a spec, doesn't.
- **Moab sees a merge in git.** A finished stage whose branches' tips are in the base is marked merged by itself, so
  `moab prep` no longer needs `--merged` recorded first. The tips are kept when the stage finishes, so deleting the
  branch or adding commits before merging doesn't hide it. A squash or rebase merge still needs `--merged`.
- **The forecast gives each stage left at least a day** (one stage a night). It said "averaging 0 days a stage" and a
  finish date of today with a stage to go.
- **The check-in no longer prints a jq error** once every stage is done, and spend is shown in whole cents.
- Tests: the stub lead can work in a worktree, stay on its ship branch, write evidence and file a follow-up; its cost
  is settable (`STUB_COST`). New cases in `test-contract.sh` and `test-moab.sh`, each checked to fail on 0.2.2.

## 0.2.2 (2026-11-12)

Found by the first live Moab trial: S1's preflight failed in the user's terminal.

- **The Claude login check gives `claude auth status` no stdin.** `timeout` runs it in its own process group, so from
  a terminal claude stopped on SIGTTIN until it was killed at 30 seconds, and preflight read that as no answer
  (UNKNOWN, so the stage didn't start). The sandbox probe's command gets no stdin either.
- The test stub now answers `auth status` only when its stdin is `/dev/null`, and S1's start in `test-moab.sh` runs
  with stdin left open, so this can't come back unnoticed.

## 0.2.1 (2026-11-12)

Found by the first live Moab trial, before any real stage ran.

- **A campaign's stage starts only through `moab`.** `hawthorne start` and `hawthorne resume` refused nothing for a
  stage, and `hawthorne approve` told the user to run `hawthorne start`, which skipped the stage's preflight (base
  merged in, login and credentials, days and money left). Both now refuse a stage that Moab didn't start and name
  the command: `moab start <campaign>` or `moab resume <campaign>`. A run without a campaign works as before.
- **`moab status` and `kit-status campaign` see a stage's approval.** They said "hawthorne approve <run>" for a stage
  already approved; now it is "prepared and approved: from your own shell: moab start <campaign>".

## 0.2.0 (2026-11-11)

Adds Moab, the multi-night tier, marked experimental. Everything from 0.1.0 works as before; the Hawthorne changes are
new flags and fields that a run without a campaign doesn't use.

- **Moab** (`bin/moab`, `lib/moab/`, `skills/moab/`, `templates/campaign.md`): a campaign of nightly Hawthorne stages
  with a daily check-in. `plan`, `lint`, `init`, `approve`, `checkin` (and `--record` with the one-line verdict),
  `prep`, `preflight`, `start`, `status`, `stop`, `resume`, `close`, plus `journal` and `exit` for a stage's lead.
  Locked defaults: one stage a night, each on its own branch; the next starts from the base after the merge, or stacks
  on the last stage's branch if the user chose that; a check-in every morning, unless `UNATTENDED_NIGHTS: 2` and the
  last night was clean, and never more than 2 nights in a row. Preflight before every stage: approval, days, USD,
  a usage-limit stop, Claude's login, the kit's credentials (UNKNOWN stops), health, the base fast-forwarded and merged
  into the stage branch (a conflict lists the files and doesn't start), and Hawthorne's preflight. `close` writes the
  final report and a lessons proposal for AGENTS.md / CLAUDE.local.md, then archives the state.
- **Hawthorne**: `init` takes `--only <slug>=<T1,T2>`, `--ship <slug>=<branch>`, `--from <slug>=<branch>` and
  `--campaign <c>/<stage>`. `task done` checks the merge into the spec's own ship branch. Decisions record their risk.
  A new forbidden entry, the user's own Moab commands, and `.agent/moab/*` is protected. The report reviews a stacked
  branch onto the branch it stacks on, and a campaign stage points at `moab checkin` instead of `kit-status mark`.
- **kit-status**: `kit-status campaign [<name>] [--json|--line]`, and a Campaigns section in `--report`.
- **Adapter keys**: `MOAB_STATUS` now defaults to `experimental`; new `MOAB_MAX_UNATTENDED_NIGHTS` (1 or 2) and
  `KIT_CREDENTIALS` (`none` for a kit whose runs need nothing beyond Claude's login).
- **Rules**: CORE-RULES.md has a Campaigns section.
- **Tests**: `test-moab.sh`, a three-stage campaign over simulated nights on both mock kits; new kit-info and contract
  cases for the new keys and the Moab forbidden entry.

## 0.1.0 (2026-11-11)

The first release, extracted from the web agent kit. With the web kit's adapter, the web kit's own kit-status and
Hawthorne tests pass against it unchanged (237 and 450).

- **Adapter contract** (ADAPTER.md): `kit/adapter.conf`, parsed and never sourced, and an optional `kit/adapter.sh`
  whose functions run in a child bash. Every key has a default; `kit-info` shows each with where it came from.
- **kit-info**: `show`, `get`, `--json`, `health` (PASS/WARN/FAIL lines, the kit's own `kit_health` passed through),
  `credentials <hours>` (OK, EXPIRED, or UNKNOWN when the kit has no check: never a guess), `root`, `repos`,
  `render` for the skill and rule templates, and `forbidden`.
- **kit-status**: moved from the web kit; branch prefix, paths, names, the verify command and its stamp come from the
  adapter. In a multi-repo workspace, `--check`'s git checks say they weren't run.
- **Hawthorne**: moved from the web kit and generalized the same way. The forbidden list is the core's plus the kit's
  `OVERLAY_FORBIDDEN`, and `PROTECTED_PATHS` joins the run's own controls; a kit can only add. A broken entry or an
  unrunnable `GUARD_HOOK` fails closed. Morning actions come from the kit's template. A multi-repo workspace works:
  preflight, base and refs checks, task branches, morning actions and cleanup are per repo.
- **Skills** (`/hawthorne`, `/decide`, status) and **CORE-RULES.md** (truthfulness, decision briefs, unattended runs,
  status), as templates.
- **Tools**: `make-release.sh`, `sync-core.sh` (which pins the release in `core.lock` and reads the kit's adapter with
  the new core), `core-check.sh`.
- **Tests**: contract tests on two mock kits (138), kit-info (118), the release tools (49), and a check that the core
  holds no personal or employer-specific words. They all run in a vendored copy too, which is what sync-core does.
- **AGENTS.md**: the rules for changing the core, here or (never) in a kit's vendored copy.
