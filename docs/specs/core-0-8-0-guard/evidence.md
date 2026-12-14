READY for the user's review and merge: review r5 (the last guard fix round's own review, with Codex) approves under campaign D-10 A's stopping rule; `agent-verify full` PASS on 19570b3 and `fast` PASS on 69dfff0 (the docs-only r5 fixes); S6 exit criteria 1-5 pass. Needs attention: risk path `ADAPTER.md`; two locked edits by the user (05919fe on main, 748b5f3 here); a key-setting gap that 0.7.0 has too (brace alternation, `$1` prefix) stays open, named in Known limits

# Evidence: core-0-8-0-guard (campaign core-0-8-0, stage S6)

Branch `ship/core-0-8-0-s6-core-0-8-0-guard`, HEAD 69dfff0 plus this file, merge-base c4730e0 with `main` (main has
moved on with docs-only commits since: specs, decisions and backlog; none touches a file this branch changes). Spec
`docs/specs/core-0-8-0-guard/` (requirements.md R1-R11, design.md, plan.md, tasks.md, decisions.md D-1 A, confirmed by
the user on 2026-12-13, release-notes.md, review.md = r1, review-r2.md to review-r5.md). `kit-status core-0-8-0-guard
--line`: `verified · 3/3 tasks · M1 2026-12-12 missed · next: agent — /overstreet core-0-8-0-guard (hand off)`.

The night (2026-12-13) ran T4 and T5, review r1 and its fix round, and review r2. By day (2026-12-14, attended, campaign
D-9 A and D-10 A) three more fix rounds ran, each with a new test file first and its own review with Codex:
- r2's N1, N2: test ab7ff92, fix d899008 (merged 9bfd90d, 8e04173); N3 by the user's locked edit 748b5f3.
- review r3's P1-P3: test 2ea8203, fix ced0730 (merged 9110f07, 892aed9).
- review r4's Q1, Q2: test c75e65c, fix 39150d8 (merged 449c720, 19570b3).
- review r5: `approve`; its two docs findings fixed in 69dfff0 (comments, ADAPTER.md and release notes only).

Affected: `lib/verify/config.sh` (the `EXTRA_FAST_CMD` guard) and ADAPTER.md's `EXTRA_FAST_CMD` bullet, plus one fixture
and six new test files (`git diff --name-only main...HEAD -- tests/`: `fixtures/guard-main-config.sh`,
`test-verify-guard-{cost,r1,r2,r3,r4,structural}-0-8-0.sh`) and the spec's docs. Nothing under `bin/`, `hooks/`,
`agents/`, `skills/`, `lib/hawthorne/`, `lib/install/` or `lib/verify/run.sh` changes.

## Needs attention

1. **Risk path `ADAPTER.md`** (the change report's one): the `EXTRA_FAST_CMD` bullet states the rule, the 1,024-byte
   cap, the 32-level depth limit and every accepted false refusal with an example (R9). No adapter key is added.
2. **Two locked edits, both the user's:** 05919fe on main (T1, the r10 file, 2026-12-12 check-in) and 748b5f3 on this
   branch (the r1 and structural files fail when their end-to-end setup fails: review r2 N3, backlog B-113, 2026-12-13
   check-in). No other commit changes a locked test, fixture or pinned source.
3. **Accepted false refusals** (fail closed; release-notes.md R5 bullet and MIGRATION text): the four R2/R8 ones, and
   past 32 levels of nesting after a key, a `{` anywhere later followed by `,` or `..`, or a `++`/`--` spelled with quote
   marks or backslashes (`echo $SPECS_DIR` + 33 nested `${e:-`..`}` + `; echo {a,` or `; echo +"+"`).
4. **D-10 A's stopping rule** decided r5's verdict: a past-depth difference from main that sets no key would have been
   filed as a known limit. r5 found none (`fix-needed` would have needed a line that sets a key, a regression against
   892aed9, an undocumented false refusal or a broken bound).
5. **Known gaps 0.7.0 shares** (release notes, Known limits; backlog follow-ups filed at this check-in): a key inside a
   brace alternation (`env {PROTECTED_TESTS,X}=x <step>`) or after an empty positional parameter
   (`env $1PROTECTED_TESTS=x <step>`) still sets it and runs, on main as on this branch. The merge makes neither worse.

## Verify

- `VERIFY full: PASS (7 steps; untested: 8 files)` on 19570b3 (the last code change), run by the lead.
- `VERIFY fast: PASS (2 steps; untested: 8 files)` on 69dfff0: `tests/run.sh` `# tests 342`, `# pass 342`, `# fail 0`,
  `ok - shellcheck (427 files)`. 69dfff0 changes comments and docs only (`git diff -U0 19570b3 69dfff0 --
  lib/verify/config.sh` holds only `#` lines).
- The 15 guard test files all pass: the six new ones (r1 516, structural 368, cost 54, r2 345, r3 355, r4 635) and the
  nine locked ones unchanged (keys-0-6-2 113, d13 120, d13-r7 66, d13-r8 38, b68 132, b68-r9 188, b68-r10 186,
  config-guard-keys 323, config-guard-keys-review-s3 3).
- "untested: 8 files" is the core's usual accounting: no stack module maps `lib/` or `tests/` to tests;
  `tests/run.sh` (`EXTRA_FULL_CMD`) runs them all.

## Review rounds

**Review r1** (`review.md`, against main at ec22f8c; Codex second opinion **run**: `codex review --base main` and `codex
exec`). The verdict was `fix-needed`: 3 confirmed, 4 dropped. Its JSON twin passes `result-check`. One fix round
followed: test a530294, fix 6006c1b, merged ddb36ce. The verifier reran `.agent/review/s6-r1/e2e-repro.sh` with
`REPRO_CORE` set to the checkout on HEAD. It gave `# tests 20 / # pass 16 / # fail 4`, and the 4 failures are r1's two
backlog cases, as expected:
- **F2 (medium), fixed:** a key split by `$'..'` or `$".."` before `$'\075'x` (`env PROTECTED_$'TESTS'$'\075'x`,
  `env PROTECTED_$"TESTS"$'\075'x`) now exits 2 and the step never runs. The `"`-split control is refused too.
- **F1 (low), fixed as r1 wrote it:** `echo $SPECS_DIR` + 33 nested `${e:-` + `'{'` + `}`s + `{a,b}` exits 2, and the
  depth-31 control too. r2 found the fix incomplete (N1).
- **F3 (low), fixed:** with `AV_GD=32` inherited, `env PROTECTED_TESTS$'\075x'` is refused. With `AV_GD=bogus`, the
  anchor control runs (exit 0, no crash).
- Still failing, as expected: `env {PROTECTED_TESTS,X}=x` and `env $1PROTECTED_TESTS=x` exit 0 and the step sees
  `PROTECTED_TESTS=x`. Both are pre-existing on main and are r1's backlog lines.

`tests/test-verify-guard-r1-0-8-0.sh` pins F1-F3 (516/516). r2's revert check found 70, 36 and 57 failures when
reverting F1, F2 and F3 alone.

**Review r2** (`review-r2.md`, the fix round alone, c223d73..ddb36ce; Codex second opinion **run**: `codex review --base
c223d73` and `codex exec`). The verdict was `fix-needed`: 3 confirmed, 3 dropped. Its JSON twin fails `result-check`
(Needs attention 5). It was left for the day (plan.md Needs attention 2), and the verifier reproduced it on HEAD:
- `.agent/review/s6-r2/e2e-r2.sh` (`REPRO_CORE` = the checkout) gave `# tests 14 / # pass 6 / # fail 8`. All 8 failures
  are r2's finding lines, and every control passes:
  - **N1:** `echo $SPECS_DIR<33 deep>'{'<close>$${a,b}` and `…$${1..2}` exit 0 through `fast --all`, and the step runs.
    The depth-31 control and r1's F1 line are refused.
  - **N2:** `echo $SPECS_DIR$(case x in x) echo y;; esac); cp f{,.bak}` and `echo $SPECS_DIR<33 deep>'x'<close>; ls
    {a,b}` exit 2, and the step never runs. The control without a brace group runs.
- `cmp3.sh` (main's frozen guard, c223d73's, and HEAD's) on r2's candidate files:
  - **N1:** 11 lines give `main=2 r1=0 new=0`: 7 in `cand-dollar-brace.txt` (`$${a,b}`, `$${1..2}` past depth 32) and 4
    in `cand-codex-exec.txt` (`{1.\.3}`, `{1'.'.3}`, `{1".".3}` after 33 nested `$(`/`${`). Each was already open at
    c223d73, so it's r1's F1 left open, not something the fix round made worse.
  - **N2:** 9 lines give `main=0 r1=0 new=2`: the three R2 anchor lines (`grep -q '^BASE_BRANCH$' f || echo {a,b}`,
    its `"` form, and `grep -q '^SPECS_DIR$' list && cp x{,.bak}; step`), the two `case` lines (`cp f{,.bak}`, `awk
    '{print $1, $2}'`), and four past-depth lines with a later brace group, quoted or not (one in `cand-docs.txt`,
    three in `cand-codex-quoted.txt`).
  - No line exits anything but 0 or 2.
- **N3** was not rerun (`p3-setup-fail.sh` puts a failing `git` first on PATH). The file's lines `:167`, `:172` and
  `:215-216` read as r2 says.

## Cost (R6 and the S6 exit criterion)

`bash tests/test-verify-guard-cost-0-8-0.sh` on HEAD, run by the verifier (54/54):

```
# cost SPECS_DIR"$( repeated, 1024 bytes: 0.000 s
# cost $SPECS_DIR"$( repeated, 1024 bytes: 0.431 s
# cost $SPECS_DIR${ repeated, 1024 bytes: 0.591 s
# cost $PROTECTED_TESTS"$( repeated, 1024 bytes: 0.367 s
# cost 500 nested ${ after $SPECS_DIR, 1015 bytes: 0.012 s
# cost 500 nested $( after $SPECS_DIR, 1015 bytes: 0.013 s
# cost 336 nested "$( after $SPECS_DIR, 1023 bytes: 0.009 s
# cost 500 nested "$( after $SPECS_DIR, 1515 bytes (over the cap): 0.000 s
# cost B-90: echo SPECS_DIR and 2000 ${, 4014 bytes (over the cap): 0.000 s
```

- The worst shape is 0.591 s, under both the 2 s in plan.md Needs attention 3 and R6's 5 s.
- B-90's line passes the file's assertions: exit 2 with `EXTRA_FAST_CMD is over 1024 bytes (4014)`, never 139.
- r2's `cost-r2.sh` found no 1,024-byte shape aimed at the new regexes over 0.52 s.


**Review r3** (`review-r3.md`, the r2 fix round; Codex run): `fix-needed`. P1 (low, R7, introduced by the r2 round:
dropping `$'`/`$"` ate the second `$` of `$$`), P2 (low, R7, open since r1's F2: a key and expansion inside a brace
group), P3 (low, R9, the false refusal worded too narrowly). Fixed by 2ea8203 + ced0730.

**Review r4** (`review-r4.md`, the r3 fix round; Codex run): `fix-needed`. Q1 (low, R7, open since the depth limit: a
quote-split `++`/`--` past depth), Q2 (low, R9, a stale comment sentence). Fixed by c75e65c + 39150d8 (D-10 A).

**Review r5** (`review-r5.md`, the r4 fix round; Codex run): `approve` under D-10 A. No class (a) bypass, no regression
against 892aed9, no undocumented false refusal. Reruns at 19570b3: cmp3 on all 107 candidate lines and 52 new ones, 0
loosened against main; e2e-r2/r3/r4 fail only the documented false refusal; fuzz 4 x 3,000 lines, 0 loosened, 0 bad
exits; revert checks caught by the r4 file (267, 257, 11 and 29 failures); cost worst 0.735 s. Its two docs findings
are fixed in 69dfff0. Repros: `.agent/review/s6-r1/` to `s6-r5/` in the main checkout (not tracked).

## S6 exit criteria (`moab status core-0-8-0`)

1. **Every task done, `tests/run.sh` passes with shellcheck run: pass.** T1, T4, T5 done (3/3); `fast` on 69dfff0
   342/342, shellcheck 427 files.
2. **A new test file refuses every review r3 (core-0-8-0-verify) line, the step never running, and B-90's deep nesting
   exits 2, never 139: pass.** The structural file (368/368) and the cost file (54/54).
3. **Every worst shape at the new cap within 5 s; every locked guard test unchanged apart from the user's edits: pass.**
   Worst 0.735 s (r5), under the 2 s target too. The nine locked guard files pass unchanged; the locked edits are
   05919fe and 748b5f3, both the user's.
4. **No commit changes a locked test, a fixture or a pinned source unless the user made it: pass.** Only 748b5f3 (the
   user's) modifies an existing test on this branch; every other `tests/` change is an added file.
5. **release-notes.md, a review with Codex, every confirmed finding fixed with a test or filed, and the guard fix
   round's own review before the merge: pass.** Five reviews, all with Codex; r1 to r4's confirmed findings fixed with
   a new test file each (N3 by the user's edit); the last fix round reviewed by r5 (`approve`); the reviewers' backlog
   lines filed at the 2026-12-13 and 2026-12-14 check-ins (B-112 to B-118 and this check-in's r1 and r5 lines).

## What the user must do

Nothing to deploy, migrate or configure. Push the branch, open the PR with this file as its body, and merge it; then
`kit-status mark core-0-8-0-guard pr-open` and `merged`. The lead gives these as numbered steps.

## What could go wrong after merge

The guard only decides whether a repo's own `EXTRA_FAST_CMD` runs on `agent-verify fast`; it never runs the line and
holds no state. The likely failure is a false refusal: a kit whose `EXTRA_FAST_CMD` is over 1,024 bytes, puts a guard
key right before an expansion, or nests more than 32 levels after a key and then has a brace group or a split `++`/`--`.
Its `fast` exits 2 with `agent-verify: EXTRA_FAST_CMD sets <key>` or `EXTRA_FAST_CMD is over 1024 bytes (<n>)`, on the
first `fast` in that repo. The kit's way out is a script file (MIGRATION text). The core's way back is to revert
`lib/verify/config.sh` and ADAPTER.md to main (two files, no migration). A line that sets a key and still runs is what
R1-R3 close; the gaps left (Needs attention 5) are on main too.

Open decisions (`kit-status decision list core-0-8-0-guard --open`): none.
