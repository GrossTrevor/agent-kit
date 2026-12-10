# core-0-8-0-install: plan

C-28 (extra rules targets) and C-42 (pending copies of kept files), for Moab campaign core-0-8-0's stage S2: one
unattended Hawthorne night, as soon as the check-in below is done (possibly tonight, Wednesday 2026-12-09; D-1 A
planned the night of 2026-12-11), 10 h budget, one foreground task at a time (campaign D-1 A, roadmap-1-0 D-5 A). S2
doesn't depend on S1. Inputs: requirements.md (R1-R14, milestones M1 and M2), design.md (§1-§3, "State machine",
"Failure modes", "Locked edits"), tasks.md (T1-T5), decisions.md (D-1 A, decided), campaign.md (S2's exit criteria,
Scope limits, Delegation). The code and every test file were read on main at `cd05bd5`.

## Open questions

None (D-2 A, decided by the user on 2026-12-09: the key after `ENABLE_EXCLUDES`; the user's `test(T3)`, then the
lead's `feat(T4)` registration at the check-in; Needs attention 1).

## Needs attention

1. **The check-in's two commits, on the stage branch, before prep (D-2 A).** design.md "Locked edits" puts the
   fixture line after line 89 (`INSTALL_CODEX_RULES`) and the key right after `INSTALL_CODEX_RULES` in `lib/adapter.sh`
   ("Decided in this spec"; §1's table). **That placement fails a locked test:** `tests/test-install-keys.sh:80-83`
   takes the twelve keys after `REQUIRED_TOOLS` in `KA_ORDER` and compares them with its list (`:30-31`), which ends
   `INSTALL_CODEX_RULES CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES`. design.md's recount (at `e7f791b`) missed it. The key
   goes right after `ENABLE_EXCLUDES` instead, which keeps design.md's reason (independent of S1's key, appended last)
   and needs no other locked edit. The stage branch is `ship/<the S2 branch>`; `ship/core-0-8-0-s2-core-0-8-0-install`
   by 0.7.0's pattern (a guess: `moab status core-0-8-0` names it once prep has made it).
   - The user's locked edit, `test(T3): …`: one line `INSTALL_EXTRA_RULES` (no tab, no value: the default is empty,
     and the full fixture's demo kit doesn't set it) inserted after line 92 (`ENABLE_EXCLUDES	.agent/ ;;
     /.claude/worktrees/`) of each of `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`,
     so it becomes line 93 and `ENABLE_CORE_FILES	on` moves to 94. Not after line 89, as design.md says.
   - Then the lead, `feat(T4): register INSTALL_EXTRA_RULES (default, ADAPTER.md and MIGRATION.md rows)`, three added
     lines and nothing else:
     - `lib/adapter.sh`, after line 108 (the `ENABLE_EXCLUDES` entry), so `KA_ORDER` matches the fixtures:
       `  "INSTALL_EXTRA_RULES|l||more rules files the installer writes the shared rules into: a target, a bar, then a
       header file in the kit or nothing (empty: none)"` (one line in the file);
     - `ADAPTER.md`, `### Install, tools and enable`, after the `INSTALL_CODEX_RULES` row (`:462`): `` | `INSTALL_EXTRA_RULES` |
       empty | list: `<target>\|<header>`, a rules file the installer also writes the shared rules into (the Codex
       block's body): with no header, the kit's marked block in that file; with a header file in the kit, the whole
       file, placed through the manifest | ``;
     - `MIGRATION.md`, "New adapter keys", after the `INSTALL_CODEX_RULES` row (`:88`): `` | `INSTALL_EXTRA_RULES`
       (0.8.0) | (none) | kit | optional: one `<target>\|<header>` a line, for each other tool's rules file it used to
       copy the shared rules into by hand | ``.
   - **The web mock's line is not in it:** T4 adds `INSTALL_EXTRA_RULES=~/.mock-web-rules/RULES.md|` tonight
     (design.md §1, tasks.md T4). The check-in doesn't need it (measured below), it has no effect until T4's
     installer reads the key, and leaving it to T4 keeps T4's kit-info test failing until T4 lands (tasks.md T3).
   - Check, before prep: `bash tests/test-kit-info.sh && bash tests/test-install-keys.sh && bash tests/test-migration.sh
     && bash tests/test-install-mocks.sh && bash tests/test-steps-docs.sh`.
   - Measured on scratch copies of `cd05bd5` (`git archive`, no history, in `$TMPDIR`, deleted after):
     - (a) design.md's two fixture lines alone (after line 89): `tests/test-kit-info.sh` fails 3 of 178 ("every key
       has its documented default, and no key is missing or extra", "get INSTALL_EXTRA_RULES is its default", "every
       key the kit sets is read: …"); `test-install-keys.sh` (189), `test-migration.sh` (220), `test-kit-hooks-keys.sh`
       (133), `test-install-mocks.sh` (128) and `test-pipeline-keys.sh` (117) pass.
     - (b) design.md's whole registration (fixture after 89, key after `INSTALL_CODEX_RULES`, both rows, the mock
       line): `test-kit-info.sh` passes 178 of 178, but `tests/test-install-keys.sh` fails 1 of 189: "the twelve follow
       REQUIRED_TOOLS as one block, in design.md's order".
     - (c) option A's two commits plus the web mock's line (fixture after 92, key after `ENABLE_EXCLUDES`, both rows):
       those six pass (178, 189, 223, 133, 128, 117). The whole `tests/run.sh` (`TEST_JOBS=8`, 1177 s): `# tests
       305`, `# pass 301`, `# fail 4`, `ok - shellcheck (389 files)`. The four were `test-verify-plan-root.sh`,
       `test-verify-py.sh`, `test-verify-vendored-warn.sh` and `test-verify-workspace.sh`, each failing on `fork: retry:
       Resource temporarily unavailable` or a thread spawn's EAGAIN (a guess: the per-user process limit, 3270, under eight
       jobs and other sessions);
       none touches an adapter key or the installer, and run again alone on the same copy all four pass (89, 163, 31
       and 76 of each).
     - (d) option A's two commits alone, without the web mock's line (the exact check-in content): the whole
       `tests/run.sh` (`TEST_JOBS=5`, 1280 s) passes: `# tests 305`, `# pass 305`, `# fail 0`, `ok - shellcheck (389 files)` (every one of the 304 test files,
       plus shellcheck). So option A's commit is enough on its own.
     - (e) (c) plus a throwaway prototype of T2's pending copies and new Kept wording and T4's block items (step 7),
       in the scratch copy's `tools/kit-install.sh` only, to check the locked installer tests against the behaviour
       the night will build (the web mock's block item live, pending copies made and swapped). Every locked file
       that runs the installer passes, and the key and doc tests: `test-install.sh` 146, `test-install-check.sh` 216,
       `test-install-onfailure.sh` 155, `test-install-sandbox-retry.sh` 56, `test-install-skill-rename.sh` 98,
       `test-install-review-s4b.sh` 49, `-s4c.sh` 89, `-s4c-round2.sh` 32, `-s4c-round3.sh` 42, `test-install-mocks.sh`
       128, `test-install-keys.sh` 189, `test-install-place.sh` 193, `test-install-block.sh` 316, `test-install-rules.sh`
       90, `test-tools-install.sh` 288, `test-kit-info.sh` 178, `test-migration.sh` 223, all with no failure. A probe
       install on that copy showed `~/.mock-web-rules/RULES.md (the mock-web-kit block)` under Installed and, after an
       edited agent, the Kept item naming `~/.config/mock-web-kit/pending/.claude/agents/mw-planner.md.diff`, with the
       copy and the labelled diff there. So the web mock's line, live, changes no locked installer test's expectations,
       and it can wait for T4. The prototype is evidence only; T2 and T4 write their own code.
   - The night's T4 then owns the key's behaviour, the mock line and the final wording of the description and both doc
     rows (the `KA_KEYS` position stays).
   - design.md's "Locked edits" and §1 still say line 89 and "after `INSTALL_CODEX_RULES`". This plan supersedes them
     for the night; the lead may correct design.md in the same check-in (a `docs(core-0-8-0-install): …` commit), which
     no task depends on.
2. **Test-only boxes are folded into their implementers, as every plan in this repo has done** (core-0-8-0-verify's
   too). tasks.md's T1 and T3 write tests that fail until T2 and T4 land, and `tests/run.sh` runs every
   `tests/test-*.sh`, so merged alone either would turn `fast` red on the stage branch; the Hawthorne loop runs the
   test-writer and then the implementer inside one task (`skills/hawthorne/SKILL.md`, the loop's step 3). So the night
   has three tasks, T2, T4 and T5; every tasks.md id keeps its number, and the Task index's `tasks.md` column maps each
   row to its boxes. The test-writer commits `test(<row id>): …`, the implementer `feat(<row id>): …`. The user's
   fixture commit keeps the subject `test(T3)` that design.md gives it, and the lead's registration is `feat(T4)`;
   `kit-status --check` only reads subjects as evidence for a row (`lib/status/check.sh:24-29`).
3. **The night is one chain: T2 → T4 → T5.** tasks.md's order (`tools/kit-install.sh` T2 → T4; C-42 first, so C-28's
   step 5 and 7 changes land on top of it) leaves no two tasks free to run apart, and T5 needs both. A park of T2 blocks
   T4 and T5.
4. **+1 review, twice** (tasks.md "Order"; AGENTS.md "Rules for changes"; S2's exit criterion 5). The finish's review,
   with the Codex second opinion, covers the whole spec. Its fix round then gets two reviewer passes of its own, each
   with the Codex second opinion, before the merge: one on the fix round's changes to T2's part (the check phase's
   `pending` check, `place()`, the swap, the Kept wording) and one on T4's (`ki_extra_rules_check`, step 5's header
   items, step 7's block items, the prune's wording), each only when the fix round touched that part. In the night if
   it has room (budgeted below); otherwise by day, one on 2026-12-12 and one on 2026-12-13, before the user merges (M2
   2026-12-13, D-1 A). A finding in a +1 pass that only tightens is fixed with a test (campaign Delegation); one that
   doesn't is parked.
5. **`agent-verify fast` takes about 15 minutes here**, past the 600 s foreground limit: the lead starts it with
   `run_in_background` and waits for the notification. Each task's `- verify:` line holds the task's own new tests
   first, then the locked tests it touches; the run's loop adds `agent-verify fast` after it (the Hawthorne skill,
   step 5). Run the verify line first and `fast` after it, never both at once (`tests/test-tools-check.sh` times a
   probe). One agent-verify per checkout at a time (CLAUDE.local.md). T2's and T4's verify lines run several installer
   tests end to end (measured unloaded on a scratch copy: one install of the web mock about 6 s; `test-install.sh` 45 s,
   `test-install-check.sh` 91 s, `test-install-review-s4b.sh` 105 s, `test-install-review-s4c.sh` 77 s; T2's locked
   part about 5 min, T4's about 6 min, more under load): start them with `run_in_background` too.
6. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`) for UI journeys and HTTP endpoints. This spec changes the installer, a command-line tool run from the user's
   shell, and docs: no UI journey or HTTP endpoint. Each new test drives the scratch kit's own
   `core/tools/kit-install.sh` end to end on scratch copies of both mocks under `tests/lib.sh`'s throwaway `HOME`.
7. **Tests never run the installer for real:** only through `tests/install-fixtures.sh`'s `if_kit`, `if_home` and
   `if_install` (a throwaway `HOME`, `if_setup`'s stubs first on PATH, `TMPDIR` under `$WORK`, no network), as the
   locked installer tests do (campaign Scope limits; AGENTS.md "Install, enable and release").
8. **What the run's guard refuses on a command line** (CLAUDE.local.md): an env file's name, git's hook-skipping flag,
   the user's Moab commands, a cloud provider's name, and the bare word for the Claude CLI as an argument. No verify
   line below holds one. The installer tests need `~/.claude/…` paths and the CLI's stub: those live inside the test
   files (`if_setup` already writes the stub), and agents read such files with the Read tool.

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

Recounted on main at `cd05bd5`: `git ls-files tests/` lists 346 files, 304 of them `tests/test-*.sh`. The run's test
guard locks `tests/*` (`lib/kit-rules.sh:50`), and `.kit/verify.env`'s `PROTECTED_TESTS` adds `tests/test-*.sh
tests/lib.sh tests/run.sh tests/stub-claude.sh`. None of the three new test files exists yet. Also checked: the 28 sums
in `tests/fixtures/render-0.4.0.sha256` (no task touches `agents/` or `skills/`), and the guards and hooks (no task
touches `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh` or `lib/hawthorne/`). Nine locked files run the installer
(`if_install`): `test-install.sh`, `test-install-check.sh`, `test-install-onfailure.sh`,
`test-install-sandbox-retry.sh`, `test-install-skill-rename.sh`, `test-install-review-s4b.sh`,
`test-install-review-s4c.sh`, `-s4c-round2.sh` and `-s4c-round3.sh`; ten more source `tests/install-fixtures.sh` for
its other helpers (the enable and health tests) and never run it.

**Result: the user's two fixture lines (at line 92, not 89) are the only locked edit. No other is needed,** with each
constraint below kept by the task named:

- **(a) The key's place.** `tests/test-install-keys.sh:80-83` pins the twelve keys after `REQUIRED_TOOLS`
  (`INSTALL_HOME` … `ENABLE_EXCLUDES`, `:30-31`) as one block; `tests/test-kit-info.sh:22-25,99-101` compare
  `kit-info --json` with the two fixtures in `KA_ORDER`; `tests/test-pipeline-keys.sh:60-63` pins the five after
  `EVIDENCE_DOCUMENTED` and `tests/test-kit-info-config-trust.sh:46-52` one after `WORKSPACE_REPOS`, both far from it.
  **The check-in's constraint:** right after `ENABLE_EXCLUDES`, never inside the twelve. **T4's:** it rewords the
  description only and never moves the line. Measured: Needs attention 1.
- **(b) The doc rows.** `tests/test-migration.sh:162-179` wants one "New adapter keys" row per key 0.2.3 didn't have,
  its default cell `(none)`, and the layer and "what a kit does" cells filled; row order isn't checked.
  `tests/test-install-mocks.sh:201-243` checks the rows of its own twelve keys only.
- **(c) The summary's five sections (T2, T4).** `tests/test-install.sh:107-110` wants the five headings once each, in
  order; `tests/test-install-skill-rename.sh:56,105,145` wants the line `Kept (edited files it didn't overwrite):`
  exactly (`grep -cxF`). **Constraint:** no heading changes and no new section; pending copies and items are lines
  inside the existing sections.
- **(d) The Kept wording (T2, T4).** Every locked check of a Kept item matches a substring or an item's start:
  `tests/test-install.sh:338,349,350,334` (`sec_has … Kept 'agents/mw-planner\.md'`, `skills/mw-ship/SKILL\.md`),
  `:287` and `:340` (`sec_hasnt … 'mw-|\.md'` on run 1, where nothing is kept, and `mw-checker|mw-design|mw-deliver|
  mw-verifier` on run 3), and `tests/test-install-skill-rename.sh:146`, which anchors the whole item:
  `^~/\.claude/skills/ship/SKILL\.md(:.*)?$`. design.md §3's `<~ dest>: edited, so not overwritten; the kit's version
  and a diff: <~ pending path>.diff` starts with the path and a colon, and the pending path
  (`~/.config/mock-web-kit/pending/.claude/agents/mw-planner.md.diff`) names none of run 3's forbidden names.
  **T4's constraint:** the prune's "kept" wording under `~/.claude/agents/` and `~/.claude/skills/` stays
  `no longer installed, and edited: remove it yourself` (`:349`; skill-rename `:146`); only a header item's differs (R5).
- **(e) R29 and the snapshots (T2, T4).** `tests/test-install.sh:121,303,348,388` compare `if_files "$HOME"`
  (`tests/install-fixtures.sh:160-175`: path, owner-exec bit, sha256 and link targets; no mtimes) across a second
  install with nothing changed, including run 3 to run 4, where `mw-planner.md` is kept (so `pending/` exists in both).
  **T2's constraint:** the rebuilt `pending/` is byte-identical: `cp -p` copies, `diff -u` with the two fixed `--label`s
  (no timestamps), and neither `pending.new.*` nor `pending.old.*` left behind. `if_snap` (`install-fixtures.sh:151-158`)
  does compare mtimes, but only around refusals (below).
- **(f) What `$HOME` holds (T2, T4).** `tests/test-install.sh:123,268,367` (`claude_entries`: `~/.claude` holds exactly
  `CLAUDE.md agents settings.json skills` besides backups), `:166-168` (the agents and skills placed, exactly),
  `:170-175` (the manifest: every file under `~/.claude/agents` and `~/.claude/skills` with its hash, nothing else),
  `:279` (`~/.codex` holds only `AGENTS.md`), `:197-198` (`INSTALL_BIN` holds exactly the links), and
  `tests/test-install-check.sh:334-336,356,374` (`~/.local/share` holds only the install and `other-app`). **T2's
  constraint:** pending copies live under `~/.config/<KIT_NAME>/pending/` and never in the manifest. **T4's:** the web
  mock's item is a block item (empty header) at `~/.mock-web-rules/RULES.md`, so it adds no manifest line and nothing
  in `~/.claude`, `~/.codex` or `~/.local/share` (requirements.md R13); `ki_put_block` writes its temp file in that
  directory and renames it, leaving nothing else there.
- **(g) The check phase writes nothing, and its refusals keep their messages (T2, T4).** `tests/test-install-check.sh:
  104-118` (`refuses`: `if_snap` of `$HOME` and the kit before and after, with mtimes, and `TMPDIR` empty, `:99`) runs
  every refusal on the web mock; the cases at `:160-206` (root to `INSTALL_RULES`) refuse before design.md §2's item
  check, and those at `:208-275` (destinations, templates, hooks, layers, settings.json) after it, on a HOME where
  the mock's item is valid. Also `tests/test-install-onfailure.sh:228-240` (`refuses_whole`, hooks refused after the
  item check), `tests/test-install-review-s4c.sh:72-76,213-262` (`snapchk` around refused `INSTALL_HOME`s) and
  `tests/test-install-review-s4b.sh:97-120` (F9: refusals before the first write). **Constraints:** T2's `pending`
  check and `command -v diff` only read; T4's `ki_extra_rules_check` sits after `ki_rules_check` (`tools/kit-install.sh:
  104-106`), resolves a missing target's directory through its nearest existing parent without creating it, and
  writes nothing, in the check phase and under `--print-settings`.
- **(h) Unusual HOMEs (T2, T4).** `tests/test-install-review-s4c.sh:307-353` installs with a space in `HOME`, `:387-396`
  runs `--print-settings` with `+` and `@` in it (exit 0 wanted), and `:398-413` wants a single quote refused (exit 1,
  nothing written, whichever check refuses first). **T4's constraint:** R4's "strictly under `$HOME`" compares the
  resolved target with the resolved `$HOME` (`_ki_resolve`), every path quoted, so the mock's item passes under all
  three. **T2's:** the pending paths are quoted the same way.
- **(i) Untouched functions.** `ki_place` and `ki_prune` (`tests/test-install-place.sh`, header `:11,64`; design.md
  "Decided": pending copies are the installer's), `ki_put_block` (`tests/test-install-block.sh`), and `lib/install/
  rules.sh`'s three functions (`tests/test-install-rules.sh:111`: sourcing prints nothing and defines them; a new
  function beside them is fine). **T2 and T4 never edit `lib/install/place.sh` or `block.sh`.**
- **(j) The blocks' contents.** `tests/test-install.sh:270-278,368-373` compare `~/.claude/CLAUDE.md` and the Codex
  file byte for byte, and `:373,379,392` want no Codex file and no Installed line for it when the workspace mock sets
  `INSTALL_CODEX_RULES=`. **T4's constraint:** building the Codex body once in step 5 (design §2) writes nothing
  outside `$SCRATCH`, and step 7 writes and lists the Codex file only when the key is set.
- **(k) `--help`.** `tests/test-install-check.sh:139-154` compares `--help`'s output with the script's own header
  comment (the block from line 2) and wants `--print-settings` and `--help` named; `tools/kit-install.sh` prints its
  header with awk (`:28`), not a `sed -n` range, so AGENTS.md's help ranges and `tests/test-release-files.sh:113-121`
  (bin/ scripts only) don't apply. **Constraint (T2, T4):** the header stays one comment block from line 2, naming both
  flags.
- **(l) Health and the mocks.** `tests/test-install-mocks.sh:192-199` wants both mocks, as committed, health-clean with
  no unknown key, so the mock's line can't land before the key (it is in T4, after the check-in).
  `tests/test-kit-health-precommit.sh:966-1010` compares health's whole output on both mocks with a pinned
  `bin/kit-info`: no task touches `bin/kit-info`, and the key gets no health line (design.md "Decided"). Mocks take
  additions only: one line in `tests/mocks/web/kit/adapter.conf` (T4).
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset` (AGENTS.md, Kit hooks).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 over `bin/*`, `lib/**/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts.
- **The verify lines.** Each task's `- verify:` line is the first bullet under its `### Tn` heading, one backticked
  command (`hw_plan_verifies`, `lib/hawthorne/run.sh:315-327`, reads the heading's second word as the id). They are
  tasks.md's, without `agent-verify fast` (the loop adds it, Needs attention 5), with the locked tests the pre-scan
  found constraints in added.
- **Shared files, one task at a time** (tasks.md "Order"):
  - `tools/kit-install.sh`: T2 (check phase, step 5's `place()`, the swap, the summary, the header), then T4 (check
    phase, step 5's header items and the Codex body, step 7, the prune's wording, the header).
  - `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`: the check-in, then T4.
  - Only one task each: `lib/install/rules.sh`, `tests/mocks/web/kit/adapter.conf` (T4), `release-notes.md` (T5).
- **Waves.** None: the chain is strictly serial (Needs attention 3).

## Every task

- A new test file:
  - is mode 100755 (check with `git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 is separate from SC2317, and SC2154 flags
    names set by `printf -v`; the locked installer tests' disable lines for SC2016, SC2034, SC2088 and SC2154 show
    what `install-fixtures.sh`'s helpers need);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`, build ids at run time), and
    email addresses only at `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history, and measures no time: `tests/run.sh`'s list of files that run alone is locked, so a new file
    can't join it.
- Tests:
  - source `tests/lib.sh`, then `tests/install-fixtures.sh` (read only; anything more goes in the new file), call
    `if_setup` once, and run only the scratch kit's own `core/tools/kit-install.sh` through `if_install` under
    `if_home`'s throwaway `HOME`, never the real installer, `HOME`, bwrap or network (Needs attention 7);
  - cover both mocks, copied by `if_kit`: `tests/mocks/web` and `tests/mocks/workspace`; extra adapter lines go through
    `if_kit`'s arguments, never into a mock;
  - capture output first, then grep (`pipefail`), and never read a loop from `< <(cmd)` where an empty result would
    read as success;
  - print the property's seed on failure (as `tests/test-install.sh:75-76,394` does with `T12_SEED`);
  - synthetic data only.
- Before committing: the task's verify line, then the "locked tests to run" listed with it.
- Git: one git command per Bash call; commit named paths only, never `-A` or `.` (the sandbox's placeholder files);
  never `SendMessage` to resume a subagent, start a fresh foreground one.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs and action scripts included): keep
  flagged values out of them.

## Tasks

### T2: Pending copies of kept files, C-42 (tasks.md T1 + T2) +1 review
- verify: `bash tests/test-install-pending-0-8-0.sh && bash tests/test-install.sh && bash tests/test-install-check.sh && bash tests/test-install-place.sh && bash tests/test-install-mocks.sh && bash tests/test-install-skill-rename.sh && bash tests/test-install-review-s4c.sh`
- goal: when the installer keeps an edited file in step 5, `~/.config/<KIT_NAME>/pending/` holds the version it would
  have installed and a `diff -u` against the user's, the Kept line names the diff, and `pending/` is replaced whole each
  install
- requirements: R6, R7, R8, R9, R10, R11 (kept part), R12
- size: L (test about 260 lines, code about 60, header and comments about 10)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T1, committed `test(T2): …`): `tests/test-install-pending-0-8-0.sh` (new), on both
    mocks through `if_kit`/`if_home`/`if_install`:
    - install, edit a placed agent, a skill's `SKILL.md`, an executable non-`.md` skill file (added to the scratch
      core's skill, as `tests/test-install.sh:207-208` does) and, on the web mock, an `INSTALL_CLAUDE_DIR` file
      (`agents/mw-extra.md`); install again: each kept file's copy is the version the installer would have placed, byte
      for byte (compare with a fresh install's placed file in another HOME), with its mode; its `.diff` has the labels
      `<~ path> (yours)` and `<~ path> (the kit's)` and no timestamp; the Kept item is `<~ path>: edited, so not
      overwritten; the kit's version and a diff: <~ pending path>.diff`;
    - a third install with nothing changed: `if_files "$HOME"` (settings backups aside) byte-identical (R11);
    - undo one edit: its copy and diff gone, the other's kept; undo all: `pending/` gone; rename an edited agent's key:
      no pending copy for it (it is listed by the prune), and none left from before;
    - `pending` as a file and as a symlink: exit 1, nothing written (`if_snap` before and after, `TMPDIR` empty);
    - no `diff` on PATH (a PATH without it, built in `$WORK` from links to the tools the installer needs): the copies
      only, one warning under Warnings;
    - R10 as a property: at least 40 generated cases (fixed `RANDOM` seed, printed on failure), each a random set of
      edits, undos and renames between two installs; after the second, `pending/` holds exactly one copy and one diff
      per file that install kept, each copy byte-identical to what it would have placed. An install takes about 6 s
      unloaded, so 40 separate pairs would be 80 installs (8 minutes or more under `tests/run.sh`'s load): run the
      cases as one chain on one scratch kit and HOME, case k being installs k-1 and k (41 installs in all), with the
      first install's state as case 0;
    - it fails until the code lands.
  - code (implementer, tasks.md T2, committed `feat(T2): …`), design §3 and "State machine", in `tools/kit-install.sh`
    only:
    - check phase, next to the destinations' shapes (`:165-186`): `$CFG/pending`, when it exists or is a link, must be
      a directory and not a symlink (R9), refused naming it; `command -v diff` once;
    - step 5's `place()` (`:260-267`): on `kept <dest>`, the copy under `$SCRATCH/pending/<path under $HOME>` (`cp -p`)
      and the diff (exit 1 means they differ; 2 drops that diff with a warning); a `dest` that isn't a regular file gets
      the copy only; the Kept item's new wording (pre-scan (d));
    - after the prune's lines (`:294-301`), the swap: `mktemp -d "$CFG/pending.new.XXXXXX"`, the old one moved to
      `pending.old.*`, the new one moved in, the old one removed; with nothing kept, `pending` removed; every path
      removed is one of those three, checked not to be a symlink; a failure dies naming the path (pre-scan (e), (g));
    - the header comment: the pending directory in the step-5 sentence and among the check phase's refusals
      (pre-scan (k)).
- locked tests to run before committing: the six in its verify, `tests/test-install-onfailure.sh`,
  `tests/test-install-review-s4b.sh`, `tests/test-install-review-s4c-round2.sh`, `tests/test-install-review-s4c-round3.sh`,
  `tests/test-install-sandbox-retry.sh`, `tests/test-install-block.sh`, `tests/test-tools-install.sh`, `tests/test-clean.sh`
- deps: none (it starts after the check-in's two commits)
- risk: high. The installer writes into the user's home and now deletes a directory there each install. Every removal
  is `$CFG/pending` or its two temp siblings, checked not to be links; the check phase refuses a `pending` that isn't a
  plain directory; R10's property and R11's snapshot pin the result; +1 review (Needs attention 4).

### T4: Extra rules targets, C-28 (tasks.md T3 + T4) +1 review
- verify: `bash tests/test-install-extra-rules-0-8-0.sh && bash tests/test-kit-info-install-extra-rules-0-8-0.sh && bash tests/test-install-pending-0-8-0.sh && bash tests/test-install-rules.sh && bash tests/test-install.sh && bash tests/test-install-check.sh && bash tests/test-install-keys.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-install-review-s4c.sh`
- goal: `INSTALL_EXTRA_RULES` items get the Codex block's body: a block item as the kit's marked block in step 7, a
  header item as the whole file placed through the manifest in step 5; a malformed item is refused before any write;
  a dropped header item is never deleted
- requirements: R1, R2, R3, R4, R5, R11 (items part), R12, R13
- size: L (tests about 330 lines, code about 110, docs about 10)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T3, committed `test(T4): …`; the user's fixture lines are already on the branch as
    `test(T3)`):
    - `tests/test-install-extra-rules-0-8-0.sh` (new), a scratch kit built by `if_kit` with `INSTALL_EXTRA_RULES` lines
      passed as arguments: a block item over an existing file holding the user's text and one over a missing file, and
      a header item: each block's body equals the Codex block's, and the header file is the header's bytes, one blank
      line, then that body; Installed lists them; a second install with nothing changed is byte-identical (`if_files`);
      an edited header item is kept with its pending copy and diff (T2's); a header item dropped from the key is kept,
      its file untouched, listed as "no longer installed: remove it yourself"; with `INSTALL_CODEX_RULES=` the items
      still get the body and no Codex file is written; every R4 shape refused with `$HOME` unchanged (`if_snap` before
      and after) and the item named: no bar, two bars, a relative target, `.`, `..` and empty segments, a target outside
      `$HOME` or equal to it, `~/.claude/CLAUDE.md`, `~/.claude/settings.json`, the Codex file, inside `INSTALL_HOME`,
      `INSTALL_BIN`, `~/.config/<KIT_NAME>/`, `~/.claude/agents/`, `~/.claude/skills/`, one target named twice, a
      header outside the kit or unreadable, a header item over a directory or a symlink, a block item over a directory;
      and a valid item under a HOME with a space, `+` and `@` (pre-scan (h)); on both mocks;
    - `tests/test-kit-info-install-extra-rules-0-8-0.sh` (new): `kit-info get INSTALL_EXTRA_RULES` empty with no
      adapter and on the workspace mock (source default), `~/.mock-web-rules/RULES.md|` on the web mock (source
      adapter); kind `l`, a description, registered once; health on both mocks has no FAIL line. It fails until T4
      adds the mock's line;
    - both fail until the code lands.
  - code (implementer, tasks.md T4, committed `feat(T4): …`), design §2:
    - `lib/install/rules.sh`: `ki_extra_rules_check <core> <kit> <home> <install home> <codex file> <kit name>
      [<item>...]`, R4 in order, the first bad item named on stderr, return 1; reads only; the resolved target compared
      with the resolved `$HOME` (pre-scan (h)); the other three functions unchanged (pre-scan (i));
    - `tools/kit-install.sh`: the check phase after `ki_rules_check` (`:104-106`, pre-scan (g)); step 5: the Codex body
      built once with `ki_block_body codex` after step 4, then each header item built in `$OUT/extra/<n>` and placed
      through `place()` before the prune (so T2's pending copies cover it); the prune's kept lines worded by path
      (pre-scan (d)); step 7: the Codex block from that body (pre-scan (j)), then each block item through
      `ki_put_block`, listed under Installed as `<~ target> (the <kit> block)`; the header comment;
    - `lib/adapter.sh`: the description's final wording (the check-in placed the key; never move it, pre-scan (a));
    - `ADAPTER.md` (the key's row; the pending directory in the installer's paragraph) and `MIGRATION.md` (its row):
      final wording;
    - `tests/mocks/web/kit/adapter.conf`: one added line, `INSTALL_EXTRA_RULES=~/.mock-web-rules/RULES.md|`.
- locked tests to run before committing: the eight in its verify, `tests/test-install-mocks.sh`,
  `tests/test-install-skill-rename.sh`, `tests/test-install-onfailure.sh`, `tests/test-install-review-s4b.sh`,
  `tests/test-install-review-s4c-round2.sh`, `tests/test-install-review-s4c-round3.sh`,
  `tests/test-install-sandbox-retry.sh`, `tests/test-install-place.sh`, `tests/test-install-block.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-pipeline-keys.sh`, `tests/test-steps-docs.sh`, `tests/test-clean.sh`
- deps: T2 (`tools/kit-install.sh`; its pending copies cover header items)
- risk: high. A new key decides where the installer writes in the user's home. R4 keeps every target strictly under
  `$HOME` and off every file and directory the installer owns; a block item only ever changes the text between the
  kit's markers, a header item goes through the manifest; nothing is deleted. +1 review (Needs attention 4).

### T5: release-notes.md (tasks.md T5)
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`
- goal: `release-notes.md` names the key, the pending directory, the new Kept wording and the new refusals, for S6's
  CHANGELOG
- requirements: R14
- size: S (about 60 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-8-0-install/release-notes.md` (new), in core-0-8-0-verify's layout: `## CHANGELOG lines` (the
    key and its two kinds of item; `~/.config/<KIT_NAME>/pending/` and the new Kept item; the check phase's new
    refusals: R4's shapes and a `pending` that isn't a plain directory; `diff` missing warns), a MIGRATION note (the
    key's row, `(none)`, kit layer: a kit that copied its rules into another tool's file by hand sets the key and drops
    that step), `## Test files` (`git diff --name-only <stage start> HEAD -- tests/` at the time of writing, which also
    lists the user's two fixture files and the web mock: name the fixtures under `## The user's locked edits` instead),
    `## Known limits` (header files are copied byte for byte, never rendered; no health or tidy line about pending
    copies; no pending copies for the marked blocks or settings.json: requirements.md "Out of scope"). No
    `## Unreleased` heading.
  - The test-file list is checked again after the review's fix round, whose new tests are the ones missed (AGENTS.md
    "Install, enable and release"); a fix is a `docs(T5): …` commit before the verifier.
- locked tests to run before committing: `tests/test-release-files.sh`, `tests/test-clean.sh`
- deps: T2, T4
- risk: low. Docs only. The lead runs `agent-verify full` on the stage branch at the finish (the Hawthorne skill,
  `spec` step).

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T2 | L | - | M2 | Pending copies and diffs of kept files, pending/ replaced whole, Kept names the diff (+1 review) | T1, T2 |
| T4 | L | T2 | M2 | INSTALL_EXTRA_RULES block and header items, R4 refusals, the mock line (+1 review) | T3, T4 |
| T5 | S | T2,T4 | M2 | release-notes.md; test files re-checked after the fix round | T5 |

M1 (the spec approved and the fixture lines in place) has no task on its path: it is the check-in's work (Needs
attention 1).

## Critical path and the night's hours

Points (S=1, M=2, L=4): 9. Critical path: T2 → T4 → T5, all 9 points; every task is on it.

Hour estimates, from the last four Hawthorne runs' files (an estimate, not this spec's history): L tasks took 17 to 60
minutes (median about 48), M 16 to 43 (median about 26), S 17 to 58, each including its `fast` run
(`.agent/hawthorne/run-20261207T084553Z.json` to `run-20261209T071025Z.json`, as core-0-8-0-verify's plan read them).
The installer tests are slower than most: one web-mock install takes about 6 s unloaded, and T2's and T4's locked
installer tests about 5 and 6 minutes (Needs attention 5), on top of `fast`.

| task | estimate | why |
|---|---|---|
| T2 | 70-90 min | a 40-case property (41 installs, about 4 min), both mocks, about 5 min of locked installer tests |
| T4 | 80-105 min | two new files, about 20 refusal shapes, both kinds of item, both mocks, about 6 min of locked tests |
| T5 | 15-20 min | docs |
| tasks | 2.75-3.6 h | |
| finish | 1.5-2.5 h | `full` (about 20 min, background), the review with the Codex second opinion, one fix round, the verifier |
| +1 passes | 1.0-1.5 h | the fix round's own review, T2's part and T4's part, each with the Codex second opinion (Needs attention 4) |
| night | 5.25-7.6 h | of the 10 h budget |

It fits, with 2.4 to 4.75 h to spare: about two retried L tasks. No task moves to a second run. If the night runs long,
Hawthorne stops at the budget and the next check-in splits what's left into its own run (campaign "Risks", row 1); by
the chain's order that is T5, then the finish. The two +1 passes move to the day (2026-12-12 and 2026-12-13, D-1 A)
when the night has no room.

## Risks for the night

| risk | likelihood | impact | mitigation |
|---|---|---|---|
| D-2 isn't decided at the check-in, or the registration commit is missing or at line 89: T2's `fast` fails and parks, and T4's would too | medium | high | D-2 is the plan's one open question; Needs attention 1 has both commits, the line numbers and the check to run before prep |
| T2 parks, blocking T4 and T5 (one serial chain) | medium | high | T2 runs first with the most time behind it; its verify runs six locked installer tests; a park's brief names the failing case so the check-in can re-plan |
| The swap deletes something it shouldn't, or leaves `pending/` half built | low | high | Removals limited to `$CFG/pending` and its two temp siblings, each checked not to be a link; R10's property; +1 review |
| An extra rules item writes outside the user's home or over a file the installer owns | low | high | R4 refuses each shape in the check phase, before any write; T4's test covers every shape with `$HOME` snapshots; +1 review |
| A locked installer test changes behaviour on the web mock once its item is live (T4) | low | medium | Pre-scan (c)-(l); measured (e): the locked installer tests pass with a prototype of the night's behaviour |
| The installer tests are slow under `tests/run.sh`'s parallel load, and the property makes them slower | medium | low | Two installs a case, kits shared across cases; verify lines start in the background |
| The run's guard refuses a command line naming `~/.claude` paths or the CLI's stub | medium | low | Such words live inside test files (`if_setup` writes the stub); read with the Read tool (Needs attention 8) |
| Two agent-verify runs in one checkout overwrite each other's logs | low | low | The verify line first, `fast` after it; an empty step log is read as that collision |

## DAG

```mermaid
graph TD
  C[check-in: user test T3 fixture lines at 92, lead feat T4 registration] --> T2
  T2[T2 pending copies, tests T1, +1 review] --> T4[T4 extra rules targets, tests T3, +1 review]
  T2 --> T5[T5 release notes]
  T4 --> T5
```
