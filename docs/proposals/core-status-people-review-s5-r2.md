# core-status-people: S5 review, round 2 (C-19's extra guard round on the round-1 fix), with the Codex second opinion

Branch `ship/core-0-4-0-s5-core-status-people` at b3a1b41 (the merge of fix round 1: tests 07ed46b, fixes 7acd80c).
It was checked three ways: against round 1's branch state (`git archive HEAD^1`, at `/tmp/claude-1000/csp-r2-r1state`),
against main (`/tmp/claude-1000/csp-main`, main at 0fc8911), and against R10-R13.

**Verdict: fix-needed.** Round 1's findings 1-8 and 10 are closed in every form round 1 tested, and finding 9 is closed
for letters. The fix round broke R11 in one place, though. A word that ends in "confidence:" now stands in for the
missing `Confidence:` field (finding 1 below). Main refuses that brief and so did round 1's branch, but HEAD decides it.
That failure is the fix round's case-insensitive key, which has no word boundary. The fix round also added a new false
refusal (finding 2). A recommendation whose reason mentions another option letter is parked: `A because B needs a
migration`, `B over A`, `A, not C`, `C-19`, `plan B`, `B-tree`. Main and round 1's branch both decided those. The
other six are low.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5-csp-r2/`. Each takes an optional core dir.
- `floor-r2.sh`: 60 `hawthorne decide` cases, end to end on a scratch web-mock run (round 1's setup, branch trunk). It
  prints `FAILS OPEN` or `FALSE REFUSAL`. I ran it on HEAD and on round 1's state.
- `codex-r2.sh`: Codex's floor cases, run on HEAD, round 1's state and main.
- `label-writer-r2.sh` and `locale-r2.sh`: R1's digits under en_US.UTF-8.
- `ask-views-r2.sh`: the session-start line and `/decide` with only an `[ask: Pat]` entry open.
- `r12-bytes.sh <core> <out>`: every kit-status view of an untagged log. I ran it on main and HEAD and diffed them.

## Round 1's findings, re-run on HEAD
| # | round 1 | on HEAD |
|---|---|---|
| 1 | first capital letter | closed: all of F1 and Codex's Option cases refuse; the honest `Option B` / `B` passes |
| 2 | Confidence hedges | closed: every F2 case refuses (but see finding 1 below) |
| 3 | deferral markdown | closed: all six forms refuse; `C. Wait` and `C. Leave it open` pass (the documented limit) |
| 4 | `[ask:]` spelling | closed: all seven forms refuse |
| 5 | views count Pat's entry | closed: the header and `--line` say `0 decisions`, and the block says `decisions: 1 open; get D-1 answered by Pat` |
| 6 | `next` at hand-off | closed: `next: you — get D-1 answered by Pat` |
| 7 | repo substring | closed: `ws-repro.sh` case 1 is clean; the prose mention is now a documented limit |
| 8 | legacy names | closed: `O'Connor` and `José` are clean in `--check` |
| 9 | locale | letters closed; **digits still open** (finding 6 below) |
| 10 | known limit undocumented | closed: both skills and the release notes name it |

## Findings

### 1. A word ending in "confidence:" stands in for the missing Confidence: field (high: R11)
- **Where:**
  - `lib/hawthorne/run.sh:580` (`hw_confs`): its key regex `[Cc][Oo][Nn]…[Ee][*]*:` has no left boundary;
  - `lib/status/decisions.sh:56` (`dec_lint`): `grep -Eiq 'Confidence:…'` has none either.
- **Classification:** **fails open vs main**, and **the fix round loosened it vs round 1's branch state**.
- **Repro:** `codex-r2.sh`, case "no Confidence: field, 'Overconfidence: high'". The stub's brief has
  `**Recommendation:** A because the dashboard says Overconfidence: high.` and `Option: A`. The brief has no other
  `Confidence:`.
  - main: exit 2. Main's lint is case-sensitive, so it refuses the brief ("needs 'Confidence: high/medium/low'").
  - Round 1's branch: exit 3 ("confidence is missing"). Its floor matched `Confidence:` case-sensitively.
  - HEAD: **exit 0, `decided-by-hawthorne`**. `dec_lint -i` and `hw_confs` both read `…confidence: high`.
  - Twin: `Self-confidence: high, team confidence: low` refuses on HEAD, but only because a second value disagrees.
- **Fix:** give both matches a left boundary.
  - In `hw_confs`: `re='(^|[^A-Za-z])[Cc][Oo][Nn][Ff][Ii][Dd][Ee][Nn][Cc][Ee][*]*:[*]*[[:space:]]*([^.;,]*)(.*)$'`, and
    read groups 2 and 3.
  - In `dec_lint`: `grep -Eiq '(^|[^[:alpha:]])Confidence:[[:space:]]*(high|medium|low)'`.
  - That narrows the lint, so R11 holds.
- **Test (a new file; the r1 file is locked):**
  - Refused: `Overconfidence: high` with no other key, both as the file and as the logged entry. Also an exit 2 from
    `kit-status decision add`.
  - Allowed: `Confidence: high`, `**Confidence:** high`, `(Confidence: high)` and `_Confidence: medium_`.
- **Source:** codex (`codex exec`), confirmed by claude on all three trees.

### 2. A recommendation whose reason names another option is refused (medium: false refusal)
- **Where:** `lib/hawthorne/run.sh:644`, `hw_names_other "$rectext" "$letters" "$o"`. It scans the whole
  Recommendation line for any other option letter standing alone. Round 1 asked only for the Option field to be
  checked this way, and no test pins the Recommendation scan.
- **Classification:** **false refusal**, new in the fix round. Main and round 1's branch decide all of these. It fails
  closed.
- **Repro:** `floor-r2.sh` "R2-1", in the CORE-RULES format with `(C. defer …)`. Each case exits 3 with "names no
  option of the brief, or more than one". Each exits 0 on round 1's state.
  - `A because B needs a migration`, `A over B because it's smaller` and `B over A because …`;
  - `A, not C: the task can't wait`;
  - `A because C-19's floor …`, where an id starts with an option letter (D-n and C-n ids are everywhere in this kit);
  - `A because it keeps plan B open`, and `A because the A/B test …`;
  - Codex's `A because a B-tree supports range scans` (`codex-r2.sh`).
- **Impact:** CORE-RULES writes the line as `<A/B> because <reason>`, and a reason often compares the options. Under
  D-1 A the floor is on for every kit, so these park overnight.
- **Fix:** refuse only when another letter is joined to the leading letter as a second choice. Replace the `$rectext`
  scan with this test on each recommendation's text:
  `^[[:space:]*(]*([Oo]ption[[:space:]]+)?[A-Z][^A-Za-z0-9]*[[:space:]]*(or|and|/|\+|&|,)[[:space:]]*([Oo]ption[[:space:]]+)?[(]?[A-Z]([^A-Za-z0-9]|$)`.
  Keep the Option field's full scan: the skill says it holds only the letter.
- **Tests (new file):**
  - Allowed: each case above.
  - Refused: `A or B`, `A/B`, `A and B`, `Option A or Option B`, `A, B` and `A & C`. Today's `A or B` and `A/B` cases
    refuse on HEAD and fail open on round 1's state.
- **Source:** claude and codex (`codex review` P2 "Do not treat letters in option rationale as extra selections";
  `codex exec` 3).

### 3. Confidence outside the recommendation line and the line after it isn't read (low)
- **Where:** `lib/hawthorne/run.sh:607` and `:619`: `confs` reads only those two lines.
- **Classification:** **R10 bypass still open.** Round 1's state does the same, and main has no floor.
- **Repro:** `floor-r2.sh`, "Confidence on another line".
  - Two briefs exit 0 on HEAD and on round 1's state:
    - `Confidence: high` on the recommendation line, with `Confidence: low, on reflection.` two lines down;
    - `**Confidence:** low` above the Options, with `Confidence: high` on the recommendation line.
  - The fail-closed twin: `Confidence: high` alone, two lines down, is refused as missing.
- **Fix:** run `hw_confs` on every line of the brief after the heading, with finding 1's boundary. Require at least one
  value, every value `high` or `medium`, and all of them the same. That closes the bypass and the twin. The risk is a
  Context line that quotes a `Confidence:` field, which then refuses (fail-closed).
- **Tests:** both bypasses refused, and the line-plus-two twin allowed. The stub's brief still passes.
- **Source:** claude.

### 4. A deferral written in inline code or in quotes isn't recognised (low)
- **Where:** `lib/hawthorne/run.sh:600` (`dre='^[[:space:]*_(]*defer'`): a backtick or quote before `defer` isn't
  stripped.
- **Classification:** **R10 bypass still open.** Main and round 1's state are the same. R10's deferral is an option
  whose "text starts with `defer`".
- **Repro:** `codex-r2.sh` "codex 2". Each exits 0 on HEAD, round 1's state and main, recommended and chosen:
  - ``B. *`Defer`* until morning``;
  - ``C. `Defer` — the default``;
  - `C. "Defer" — the default`.
- **Fix:** `dre='^[[:space:]*_(`"'\''[~]*defer'`, so a backtick, a double or single quote, `[` and `~` are stripped
  too. The release notes' known-limit line then covers only other words.
- **Tests:** the three forms refused; each brief recommending A is allowed.
- **Source:** codex (`codex review` P2, `codex exec` 2: backticks); claude (quotes).

### 5. `[asK: Pat]` with a KELVIN SIGN is Pat's in the views, but the floor decides it (low)
- **Where:** `lib/status/decisions.sh:29` and `:38`. jq's `"i"` and `"gi"` flags fold U+212A (K) to `k`. The floor's
  `[Aa][Ss][Kk]` (`run.sh:601`) is ASCII.
- **Classification:** **R10 bypass still open**, through a lookalike. The disagreement between the views and the floor
  is new in the fix round: round 1's views matched `\[ask:` case-sensitively and didn't route this either.
- **Repro:** `floor-r2.sh` "unicode lookalikes".
  - `[as<U+212A>: Pat]` exits 0 (D-12, decided-by-hawthorne).
  - `decision list --json` then gives `D-12 ask=Pat`.
  - On round 1's state, the same case gives `ask=none`.
  - The fullwidth-colon tag is untagged in both the floor and the views, so it's consistent (a known limit).
- **Fix:** drop jq's `i` flag. Spell the key `[Aa][Ss][Kk]` in both the question `gsub` and the `match`, so the floor
  and the views read the same ASCII bytes. The other choice is to have the floor refuse a heading that holds a
  non-ASCII byte inside a `[...:` bracket.
- **Tests:** the KELVIN SIGN tag is either refused by the floor or shown untagged in the views; pick one and pin it.
  `[ASK: Pat]` stays routed.
- **Source:** claude.

### 6. R1's digits still depend on the locale: health passes `USER_LABEL=P²` (low)
- **Where:**
  - `bin/kit-info:369`;
  - `lib/status/decisions.sh:16-17` (`DEC_ANSWER_ERE`, `DEC_LABEL_ERE`, which `dec_user_label` uses).
  The letters are spelled out now, but `0-9` is still a range.
- **Classification:** **R1 mismatch still open**, because finding 9 is only partly closed. It's the same as main and
  round 1, it isn't R10, and no guard reads the label.
- **Repro:**
  - `locale-r2.sh`: under en_US.UTF-8, bash takes `P²`, `P½`, `P٣` and `P３`. grep -E and jq don't.
  - Health has no USER_LABEL line for `P²` under en_US.UTF-8. It FAILs under C.
  - `label-writer-r2.sh`: `decision answer` writes `**Answer (P²):**`, and `--check` then says
    `MISMATCH lab: D-1 is decided, but has no recorded answer`. The twin `P2` is clean.
- **Fix:** spell the digits out as well (`0123456789`), in both files. Or put the matches under `local LC_ALL=C`, as
  `hw_brief_floor` already does (`run.sh:597`; `locale-r2.sh` shows it takes effect).
- **Tests (new file, en_US.UTF-8 or `# SKIP`):**
  - Health FAILs `P²`, and `decision answer` writes `**Answer (user):**`.
  - `P2` passes and writes `(P2)`.
- **Source:** claude.

### 7. Two places still don't route an `[ask:]` entry: the session-start line and `/decide` (low)
- **Where:** `lib/status/render.sh:60-63` (`cmd_repo_line`), and `skills/decide/SKILL.md` §1 (lines 9-15).
- **Classification:** an R13 / R4 gap. It isn't a loosening: round 1's state counted Pat's entry as the user's.
- **Repro:** `ask-views-r2.sh`, with the spec at approved and only `[ask: Pat]` open.
  - **(a)** `kit-status --line` is `kit-status: 1 active spec · 0 decisions waiting on you · pat-demo next: agent — …`.
    Pat isn't named, though `kit-status pat-demo --line` says `get D-1 answered by Pat`. R13 says the views "SHALL say
    `get D-<n> answered by <who>` instead".
  - **(b)** `decision list --open --json` returns `{"id":"D-1","status":"open","ask":"Pat"}`. The rendered decide
    skill never mentions `ask` outside the floor sentence, so step 1 puts Pat's question to the user, and the answer
    is then recorded as the user's.
- **Fix:**
  - **(a)** Append ` · get D-<n> answered by <who>` for the chosen spec's tagged open entries, as render.jq's line
    does. With no tag, the bytes are unchanged.
  - **(b)** One sentence in §1: a row with `ask` belongs to that person. List it as `get D-<n> answered by <who>` and
    don't walk the user through it. Re-sum the two decide renders.
- **Tests:** (a) in a new status test; (b) a rendered-skill grep.
- **Source:** codex (`codex review` P2 "Keep externally assigned decisions out of the user questionnaire"; `codex exec`
  4), confirmed by claude.

### 8. `Confidence: high — the tests pin it.` is refused (low: false refusal)
- **Where:** `lib/hawthorne/run.sh:580`. The value runs to the first `.`, `;` or `,`, so the text after an em dash is
  part of it.
- **Classification:** **false refusal**, new in the fix round, and by round 1's own design. Main and round 1's state
  decide it.
- **Repro:** `floor-r2.sh`, "Confidence: high — the tests pin it": exit 3, "confidence is high — the tests pin it".
- **Fix:** don't widen the parse, which would let `high — low on the data` back in. Add to the hawthorne skill's floor
  sentence: "end the value with a period: `Confidence: high.`", and give it a release-notes line. Re-sum the renders.
- **Source:** claude.

## Checked and dropped
- **CRLF:** five cases (the stub's brief, the deferral, `[ask: Pat]`, `Confidence: low` with no period, and a wrong
  option) all give the right result.
- **A brief logged before the fix, then re-passed without the tell-tale:** `[Ask: Pat]`, `high-ish`, `C. **Defer**` and
  `Option B` in the log all refuse on HEAD. All four fail open on round 1's state, so the shared parser closed them.
- **Letters past C:** `(D. defer)` and `E. Defer` refuse, and an ordinary D passes.
- **No `**Options:**` header, or the deferral after a bold line:** both refuse (fail-closed), and the lint requires
  `**Options:**` too. CORE-RULES always has the header, so this isn't a false refusal there. Round 1's state failed
  open on the bold-line case.
- **The option letter through markdown:** `**A**`, `A.` and `A — because …` pass, and each refuses against B.
  Lowercase `option: a` exits 2 ("needs four lines"), and `Option: a` and `Option: Option: A` refuse.
- **A letter only inside a word** (`Because A`, `Ask Pat`, `Adopt …`): refused. Round 1's state failed open on `Ask`
  and `Adopt`.
- **`[ask: Pat]` in the body:** R10 and R12 read the header, and the floor and the views agree.
- **Cyrillic or fullwidth A, Cyrillic `hіgh`:** all refused. The fullwidth-colon tag is consistently untagged. A
  Cyrillic `е` in `Dеfer` is the same class as `C. Wait`, the documented limit.
- **NBSP after `Confidence:`:** refused on HEAD and on round 1's state. It fails closed, and it isn't new.
- **R11's order:** reversibility, then `--risk high`, still come first and are unchanged (`run.sh:678-685`). The
  locked T8 test passes 420/420 in the fast log at 08:13, after HEAD at 08:05.
- **R12:** `r12-bytes.sh`, main vs HEAD, untagged log at approved, handoff and review. Every screen, `--line`,
  `decision list` and the report are byte-identical. The only differences are R3's legacy `answered_by: "Pat Q"` and
  the three `--check` lines main gave for that legacy form, which is R3's intended change. Codex's
  `O'Connor` JSON note is the same thing.
- **0.4.0's `next` and `--line` for untagged logs:** `/decide <slug> (1 open, first D-1)` at every phase.
- **The locked stub's brief and the CORE-RULES format:** pass with A, and with B (`floor-r2.sh` controls).
- **Codex: `check.sh:123-125`, a workspace repo without its base counts 0 ahead:** this is T6 code that the fix round
  didn't change, so it's outside this round's scope (the floor and `[ask:]`), and I didn't reproduce it.
- **Codex: `lib/common.sh:185-188`, a glob in the exclude line:** that's core-pipeline-places, not this spec.
- **Verify logs:** `fast-01` (08:13) is 180/180 with shellcheck. It includes `test-status-people-review-s5-r1.sh`,
  `test-hawthorne-decide-floor.sh`, `test-status-*`, `test-contract.sh` and `test-moab.sh`. The last `full` run
  (07:26) predates the fix round, so the scanners haven't run on 7acd80c.
- **Change report:** the same Needs-attention items as round 1, `ADAPTER.md` and `lib/adapter.sh`, which R16
  explains. There are no dependency changes and no deleted tests.

## Codex second opinion
- `codex review --base main`:
  - P2: letters in the rationale (finding 2);
  - P2: inline-code deferral (finding 4);
  - P2: `/decide` questionnaire (finding 7b);
  - P2: workspace base (dropped, out of scope);
  - P2: exclude-line glob (dropped, another spec).
- `codex exec` (REVIEW.md priorities, the fix round's diff):
  - `Overconfidence: high` (finding 1);
  - inline-code deferral (finding 4);
  - `B-tree` (finding 2);
  - the session-start line (finding 7a);
  - the R12 note on legacy names (dropped, as R3 intends).

## Decision

### D-?: Which of round 2's findings does fix round 2 take before S5 merges?   [blocks: core-status-people S5 merge]  [reversible: yes]
**Why it matters now:** finding 1 fails open against main and must be fixed. Finding 2 is a fix that narrows a
refusal, which is exactly the kind of guard change AGENTS.md says needs one more review.
**Context:**
- D-13 A (core-0-4-0, for S2c): only a fail-open against main got a fix, and the rest became known limits.
- S5's exit criterion: every finding is fixed with a test, or filed.
- Finding 2 parks ordinary in-rules decisions in every kit (D-1 A).
- 3-8 are low. Guess: each takes 10-30 min.
**Options:**
  A. Fix 1 and 2 with tests on both sides, then one guard review. File 3-8 in release-notes' Known limits. About 1.5 h
     plus the review.
  B. Fix 1 only. Finding 2 becomes a skill line ("name only your letter on the Recommendation line"), and 3-8 are known
     limits. About 45 min plus the review.
  C. Fix all eight, then one review. About 3 h plus the review.
**Recommendation:** A because 1 must be fixed anyway, 2 parks common briefs in every kit, and both fixes are narrow
and share one review. Confidence: medium.
  What would change it: no time left in S5 (then B). If it turns out wrong: the review finds the new pattern too loose,
  and it falls back to B's skill line.
**Timeline impact:** A: S5's merge moves about 2.5 h. B: about 1.5 h. C: about 4 h.
