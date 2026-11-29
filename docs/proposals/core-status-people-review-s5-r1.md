# core-status-people: S5 review, round 1 (T2, T4, T6, T8), with the Codex second opinion

Branch `ship/core-0-4-0-s5-core-status-people` (d0a7bc4), diffed against `ship/core-0-4-0-s5-core-pipeline-places`
(the plan's Settled stacking). This is round 1. The fix round and C-19's second guard round come next.

**Verdict: fix-needed.** The floor (T8) holds for the briefs the tests write, and for the locked stub's in-rules
decide. But ordinary wording gets around all four of R10's checks. No finding fails open against main, because main has no
floor: I ran every floor repro on a `git archive main` copy, and main exits 0 on every case, controls included. R11
holds: every answer main refuses, the branch still refuses, with the same message first. So the floor findings are
R10 correctness bugs, where the new rule fails open against its own requirement. They are not loosenings. (Campaign
D-13 A, "only a fail-open against main gets a fix", was decided for fix-round leftovers. S5's exit criterion for this
spec wants every confirmed finding "fixed with a test, or filed as a brief". Under it, 1-3 belong in the fix round.)

No finding needs a user decision, so this file has no decision brief.

Repros: untracked, written with the file tools, under `.agent/tmp/review-s5-csp/`. Each takes an optional core
directory, for example `/tmp/claude-1000/csp-main` for main's tree:
- `floor-repro.sh`: 33 `hawthorne decide` cases, end to end on a scratch web-mock run. It prints `FAILS OPEN` for an
  exit 0 where R10 wants 3.
- `floor-extra.sh`: Codex's floor cases, using the same setup.
- `views-repro.sh`: the `[ask:]` routing in every view, and legacy answer names.
- `ws-repro.sh` and `ws-prose-repro.sh`: `check_branches_ws`.
- `health-locale.sh`, `label-locale.sh` and `label-cutf8.sh`: R1's pattern under a UTF-8 locale.

## Findings

### 1. The option and the recommendation are "the first capital letter", not an option letter (high)
- **Where:** `lib/hawthorne/run.sh:577` (`[[ "$2" =~ ([A-Z]) ]]`) and `:590` (`^\*\*Recommendation:\*\*[^A-Z]*([A-Z])`).
- **Classification:** correctness bug. R10 fails open with natural wording. It isn't a loosening against main.
- **What happens:** every case below exits 0 and records `decided-by-hawthorne`, from `floor-repro.sh` F1 and
  `floor-extra.sh`:
  - `**Recommendation:** Option B …` with `Option: Option A`. Both parse as `O`, so the floor takes an option that
    isn't the recommendation.
  - `(C. defer — …)` with `**Recommendation:** Option C` and `Option: Option C`. Both parse as `O`, and `O` isn't in the
    deferral set, so the floor takes the deferral.
  - `Recommendation: B` with `Option: Both A and C`, which parses as `B`.
  - `Recommendation: I'd take B` with `Option: I pick A`, which parses as `I`.
  - `Recommendation: A` with `Option: A or B`, or `Option: A, then C if it fails`. `cmd_decide` then records the whole
    field (`Option A or B. …`).
  - Two `**Recommendation:**` lines, A/high and then B/low: only the first is read.
  - **The fail-closed side:** an honest `**Recommendation:** Option B` with `Option: B` is refused ("isn't the
    brief's recommendation (O)"). Main allowed it. A kit whose leads write "Option B" parks every in-rules question.
- **Fix:** add one helper, `hw_letter <text>`, used for both the Option field and the Recommendation text.
  - Strip leading space, `**`, an optional `Option`/`option` followed by spaces, and an optional `(`.
  - Then require `^([A-Z])([^A-Za-z0-9]|$)`. Anything else parses as none, which is a refusal.
  - Parse the brief's option letters from the `**Options:**` block (see 3).
  - Refuse when:
    - the recommendation letter isn't one of the option letters;
    - the Option field names another of the brief's option letters as a standalone word (`(^|[^A-Za-z])X([^A-Za-z]|$)`);
    - the brief holds more than one `^\*\*Recommendation:\*\*` line.
  - `cmd_decide` keeps recording the field as given.
- **Tests (new file `tests/test-hawthorne-decide-floor-r1.sh`; the T8 file is locked):**
  - Refused, each next to an allowed twin:
    - `Option: Option A` against `Option B`;
    - `Option: Option C` against `Option C` = the deferral;
    - `Both A and C` against `B`;
    - `I pick A` against `I'd take B`;
    - `A or B` and `A, then C` against `A`;
    - two Recommendation lines.
  - Allowed:
    - `Recommendation: Option B` with `Option: B`, `Option: Option B` and `Option: (B)`;
    - `Option: A — the simple way` against `A`;
    - `Option: A because I like it` against `A`, where `I` isn't an option letter;
    - the stub's own brief and answer, copied in.
- **Source:** claude and codex (`codex review` P1 "Validate the entire overnight Option field"; `codex exec`).

### 2. `Confidence:` reads the first word, so hedges and a second value pass (medium)
- **Where:** `lib/hawthorne/run.sh:581` and `:592` (`Confidence:[[:space:]]*([A-Za-z]+)`, the first match on the line).
- **Classification:** correctness bug. R10 fails open, but it isn't a loosening against main.
- **What happens:** each of these exits 0 (`floor-repro.sh` F2, `floor-extra.sh`):
  - `Confidence: medium-low.` and `Confidence: medium to low.`;
  - `Confidence: high-ish.` and `Confidence: high (low on the data).`;
  - `… Confidence: high rating. Confidence: low.`, where the first match wins;
  - `CONFIDENCE: low.` on the recommendation line, with `Confidence: high` on the next. The key is matched
    case-sensitively but the value isn't, so the floor reads the second line.
  - `Confidence: lowish` is refused, as it should be.
- **Fix:** match the key case-insensitively, with optional `**` around `Confidence:`. Take its value from the
  recommendation line, or else the next line: the text after the key, up to the first `.`, `;`, `,` or the end of the
  line, trimmed and lowercased. It must be exactly `high` or `medium`. Refuse when those two lines hold more than one
  `Confidence:`, in any case. The stub's `Confidence: medium.` still passes.
- **Tests (same new file):**
  - Refused: each case above.
  - Allowed twins: `Confidence: medium.`, `Confidence: High`, `Confidence: high,` and `Confidence: high` on the next
    line.
- **Source:** claude and codex (`codex exec`: `high-ish.`, two values on one line).

### 3. Deferral options written in other common markdown forms aren't recognised (medium)
- **Where:** `lib/hawthorne/run.sh:585-588`.
- **Classification:** correctness bug. R10 says an option whose "text starts with `defer`, in any case", or one
  listed in parentheses, is the deferral. These forms do both and pass. It isn't a loosening against main.
- **What happens:** each of these exits 0 when C (or A) is both recommended and chosen (`floor-repro.sh` F3,
  `floor-extra.sh`):
  - `(C) defer — …`;
  - `C) Defer — …`;
  - `C. **Defer** — …`, and `A. **Defer** until morning` (Codex's case);
  - `- C. Defer — …`, a bullet;
  - `C. (defer) — …`;
  - `C: Defer — …`.
- **Fix:**
  - **Parse the option line:** inside `**Options:**`, read a line as
    `^[[:space:]]*([-*+][[:space:]]+)?(\*\*)?(\()?(\*\*)?([A-Z])(\*\*)?[.):]`. That gives the letter, and whether a
    `(` came first.
  - **Mark the deferral:** the option is the deferral when the line opened with `(`, or when its text, lowercased
    after stripping leading space, `*`, `_` and `(`, starts with `defer`.
  - **Don't add other words** ("wait", "later"). The locked T8 test allows `C. wait — …` and `C. Later: …` as twins,
    and the spec's Assumptions call other words a known limit (see 9).
  - **Share the parse:** the option letters parsed here also feed 1.
- **Tests (same new file):**
  - Refused: each form above.
  - Allowed twins: the same brief recommending and choosing A. Also `C. Deferred-payment provider — …`, which starts
    with "defer" and so is refused by the rule. Pin that refusal as intended, or say so.
- **Source:** claude and codex (`codex exec`: bold `**Defer**`).

### 4. `[ask:]` in another case, with spaces inside the bracket, or as a second tag isn't seen (low)
- **Where:**
  - `lib/hawthorne/run.sh:595`, which reads only the first tag, case-sensitively, with no space after `[`;
  - `lib/status/decisions.sh:35` (`capture("\\[ask:…")`), which does the same.
- **Classification:** correctness bug. R10 and R13 fail open on the tag's spelling. The floor and the views agree, so
  no view counts the tag either. It isn't a loosening against main.
- **What happens:** each of these exits 0 (`floor-repro.sh` F4):
  - `[Ask: Pat]` and `[ASK: Pat]`;
  - `[ ask: Pat]` and `[ask : Pat]`;
  - `[ask: user] [ask: Pat]`.
  - `[ask:Pat]` and `[ask: Pat ]` are refused correctly.
- **Fix:** in both places, match `\[[[:space:]]*[Aa][Ss][Kk][[:space:]]*:` and loop over every tag in the header:
  - the floor refuses if any tag names someone other than `user` or the label;
  - `dec_parse` sets `ask` to the first such name. Use `[match(...; "gi")]` in jq.
  - With no tag, the output is unchanged, so R12's byte-identity holds.
- **Tests:**
  - In the new floor file: each form, refused, next to an `[ask: user]` twin.
  - In a new `tests/test-status-ask-tag-r1.sh`: `[Ask: Pat]` is routed as Pat's in `--line`, the detail screen and the
    report, and the question text drops it.
- **Source:** claude and codex (`codex exec`: two tags).

### 5. Views still count someone else's decision as "waiting on you" (medium)
- **Where:**
  - `lib/status/render.sh:44`, the `kit-status` screen header;
  - `lib/status/render.sh:62`, the session-start `kit-status --line`;
  - `lib/status/render.jq:37`, the block line.
- **Classification:** correctness bug, a spec mismatch with R13 ("the status views SHALL NOT count it as waiting on the
  user").
- **What happens:** with only an `[ask: Pat]` entry open, `views-repro.sh` shows:
  - the screen header `2 active specs · 1 decision waiting on you`;
  - the repo line `kit-status: 2 active specs · 1 decision waiting on you · …`;
  - the block `decisions: 1 open, waiting on you: ; get D-1 answered by Pat`, with an empty list.
  - `kit-status <slug> --line` and the detail screen are right. Those are the two the T8 test pins.
- **Fix:**
  - Both `render.sh` totals: count `.open_decisions | map(select(.ask == null))`.
  - `render.jq:37`: print `waiting on you: <ids>` only when that list isn't empty. Otherwise print
    `decisions: N open; get D-1 answered by Pat`.
  - Untagged logs give the same bytes as before.
- **Tests (new `tests/test-status-ask-tag-r1.sh`):**
  - With only Pat's entry open: the screen header and `--line` say `0 decisions waiting on you`, or whatever wording the
    fix picks, and no block line holds `waiting on you: ;`.
  - With one untagged entry next to it: `1 decision waiting on you`.
  - The 0.4.0 fixture still matches.
- **Source:** codex (`codex review` P2 "Exclude externally assigned decisions from dashboard totals"), confirmed by
  claude.

### 6. At a late phase, `next` sends the user on to the PR while someone else's decision is open (medium)
- **Where:** `lib/status/view.jq:200`, where `next_action` gets `$open` without the tagged entries.
- **Classification:** correctness bug. R13 wants "say `get D-<n> answered by <who>` instead". Here `next` skips the
  entry and gives the phase step, while `--check` calls that same state a MISMATCH.
- **What happens:** `views-repro.sh`: ask-demo at handoff, T1 done, with only `[ask: Pat]` open. Then:
  - `--line` says `next: you — review …, push and open the PR`;
  - `--check` says `D-1 is still open at phase handoff`.
- **Fix:** in `next_action`, after the `$open` branch, add one more branch. When no user-owned entry is open, tagged
  entries are open and `$s.phase | phase_rank >= 6` (handoff and later, where `check_decisions` flags an open entry),
  return `{owner: "you", action: "get \(.id) answered by \(.ask)", plain: "Waiting on \(.ask) for \(.id)."}`. That needs the tagged
  list passed in, as a second argument or as a field. At earlier phases, keep today's behaviour (the agent's work
  continues).
- **Tests (new `tests/test-status-ask-tag-r1.sh`):**
  - At handoff, with only Pat's entry open: `next` names `get D-1 answered by Pat` and not the PR step.
  - At in-progress: the agent's step, as now.
  - Untagged at handoff: `/decide`, as 0.4.0.
- **Source:** codex (`codex review` P2 "Route externally assigned decisions in the next action"), confirmed by claude.

### 7. `check_branches_ws` counts a repo as touched by a substring of the whole plan (low)
- **Where:** `lib/status/check.sh:47-49` (`[[ "$plan" == *"$n/"* ]]`).
- **Classification:** correctness bug. It fails closed: a spurious MISMATCH. It isn't a loosening.
- **What happens:**
  - **(a) A path inside another repo.** `ws-repro.sh` case 1 has repos `src/web` and `src/app`. The only task owns
    `src/web/src/app/page.tsx`, and the ship branch is only in `src/web`. The check prints
    `MISMATCH feature/ws-demo is in src/web but not in src/app, which the plan also touches`, because `src/app/` is a
    substring of `src/web/src/app/`.
  - **(b) A mention in prose.** `ws-prose-repro.sh`: a sentence "Nothing in src/pkgb/ changes" makes `src/pkgb`
    required. (b) is the plan's Settled reading, "names a path under it", so on its own it's a known limit.
  - The `src/pkga/` vs `src/pkgab/` example in the review request doesn't reproduce: `ws-repro.sh` case 2 is clean.
- **Fix:** for (a), match the name only at the start of a path: `(^|[[:space:]\`'"(\[])<name>/`, by a bash `=~` with
  the name's regex metacharacters escaped, or by `grep -F` on each prefix form. For (b), optionally look only at
  `owns` lines (design §2's `owns`). That's a narrowing of the plan's reading, so if it isn't taken, list (b) in
  release-notes.md's known limits.
- **Tests (new `tests/test-status-check-workspace-r1.sh`, on scratch copies with `on`):**
  - Case 1 above: no MISMATCH.
  - Its twin: the plan owns `src/app/x.sh` and `src/web/y.sh`, with the branch only in web. That's one MISMATCH naming
    both repos.
- **Source:** claude for (a); codex for (b) (`codex review` P2 "Derive required workspace branches from task
  ownership"; `codex exec`).

### 8. Legacy answer names with an apostrophe or a non-ASCII letter read as "no recorded answer" (low)
- **Where:** `lib/status/decisions.sh:13`, the legacy alternative `[A-Za-z][A-Za-z0-9 ._-]*, [^)]*`.
- **Classification:** correctness bug, a partial miss of R3 and D-2 A ("the legacy form's name [may] be anything
  before the first ', '"). Main refused these as well, so it isn't a regression.
- **What happens:** `views-repro.sh` legacy-demo. `**Answer (O'Connor, 2026-11-19):**` and `**Answer (José, via
  chat):**` are each `MISMATCH … is decided, but has no recorded answer`. `Pat Q, via chat` passes.
- **Fix:** make the legacy alternative `[^][:space:],()][^,()]*, [^)]*`: anything up to the first `, `, with no `(`,
  `)` or `,`. The bare-label alternative stays R1's. The locked T4 test's other-side cases (`()`, `(9x)`, the unclosed
  `(Pat, 2026-11-20:`) still fail to match.
- **Tests (new file, for example `tests/test-status-answer-label-r1.sh`):** `O'Connor, …` and `José, …` (as UTF-8
  bytes) pass `--check` and show in `decision list --json` and `report`, with `answered_by` set. The three other-side
  cases are still refused.
- **Source:** codex (`codex exec`), confirmed by claude.

### 9. R1's pattern depends on the locale: under en_US.UTF-8, health passes `USER_LABEL=Pé` (low)
- **Where:**
  - `bin/kit-info:369`;
  - `lib/status/decisions.sh:15` (`dec_user_label`, the writer);
  - `lib/hawthorne/run.sh:575`.
  All three are bash `=~` with `[A-Za-z]`.
- **Classification:** correctness bug, a spec mismatch with R1 ("FAIL for any other value"). It doesn't fail open in
  any guard. R5 is pinned separately, and the run guard doesn't read the label.
- **What happens:**
  - `health-locale.sh`: `LC_ALL=C` FAILs, and `LC_ALL=en_US.UTF-8` (this machine's locale) has no USER_LABEL line.
  - `label-cutf8.sh`: under `C.UTF-8` the match is ASCII-only. Only en_US-style collation widens it.
  - The writer uses the same match, so it writes `**Answer (Pé):**`. jq's ERE then refuses the label, so `answered_by`
    is unset (`label-locale.sh`).
- **Fix:** one helper, for example `kc_label_ok() { local LC_ALL=C; [[ $1 =~ ^[A-Za-z][A-Za-z0-9._-]{0,31}$ ]]; }`, in
  `lib/common.sh` or `lib/adapter.sh`, used by all three. Or spell the class out letter by letter.
- **Tests (new file, `tests/test-kit-info-status-people-r1.sh`):** run under `LC_ALL=en_US.UTF-8` when `locale -a`
  lists it, and otherwise print `# SKIP`. Health FAILs `Pé`, and `decision answer` writes `**Answer (user):**`.
- **Source:** claude.

### 10. The skills and release notes don't say which deferral wordings the script recognises (low)
- **Where:**
  - `skills/hawthorne/SKILL.md:181-183`;
  - `skills/decide/SKILL.md:66-68`;
  - `docs/specs/core-status-people/release-notes.md`.
- **Classification:** spec mismatch. The requirements' Assumptions say "A brief that names it otherwise isn't caught,
  which is a known limit noted in the skill". Neither skill says so.
- **What happens:**
  - `floor-repro.sh` F3: `C. Wait — …` and `C. Leave it open for now — …` pass when recommended and chosen. This is
    the spec's accepted limit.
  - The skills say only "the deferral option", and the release notes have no Known limits.
- **Fix:**
  - The hawthorne skill's "Decide or park": write the deferral as `(C. defer — …)` as the template does. The script
    knows a deferral only by a parenthesised option or text starting "defer".
  - Also say the `Option:` line holds only the letter, which ties in with finding 1.
  - Add a Known limits line to release-notes.md.
  - Re-sum the four render fixture lines in the same commit.
- **Tests:** in a new test file, the default renders of both skills name the deferral rule. The release-notes case
  skips without `docs/specs/`, as R18 says.
- **Source:** claude.

## Checked and dropped
- **The locked stub's in-rules decide:** it passes, on both mocks (`test-hawthorne-decide-floor.sh` R20, and the first
  control in `floor-repro.sh`). Its out-of-rules case is still refused on reversibility first.
- **R11:**
  - Reversibility and `--risk high` are still checked first, with their own messages.
  - Every main refusal is still a refusal. On main's copy, `floor-repro.sh` shows the controls exit 0, and on the
    branch they exit 3.
  - The bold `**Confidence:** high` on its own line is refused on the branch, by the floor. Main refused it too, at the
    lint step (exit 2). That's no change.
- **The logged entry differing from the brief file:** it's checked with the same parser, after reversibility. The T8
  test's four logged-entry cases pass. Each bug above applies to the log the same way it applies to the file.
- **dec_lint's `-i` widening (`decisions.sh:53`):** it lets in only case variants of a `Confidence:` value that is
  present, so no brief without a confidence gets in. The floor still reads the key case-sensitively, so a lowercase
  `confidence: high` is refused overnight, which fails closed. Finding 2's fix makes the key case-insensitive in the
  floor too.
- **Codex: a decided-by-hawthorne entry labelled `hAwThOrNe` is a MISMATCH:** that `check.sh` line isn't changed from
  main. Hawthorne writes its own fixed label, and R3 lists the forms for `decided` entries only.
- **The render fixture (Needs attention 2):** `git log -p` shows only the four skill sums and one header line. The skill
  diffs are only the floor text.
- **R5 / F-17:** the guard line is unchanged, and the T4 test pins the refusal with `USER_LABEL=demo-user`.
- **The verify logs:** `.agent/logs/full-01-extra-tests-run-sh.log` is 179/179, with shellcheck run. It includes the
  five new test files, `test-contract.sh`, `test-moab.sh` and every `test-status-*.sh`. The log is from after HEAD's
  commit. The verify stamp records no sha, so this is by timestamp.

## Codex second opinion
- `codex review --base ship/core-0-4-0-s5-core-pipeline-places`: P1 Option field (finding 1). P2 branch check from
  owns (finding 7b). P2 next action (finding 6). P2 dashboard totals (finding 5).
- `codex exec` (REVIEW.md priorities, the floor first): the Option field, `high-ish` and two Confidence values, bold
  `**Defer**`, two `[ask:]` tags (findings 1-4); legacy `O'Connor` (finding 8); the plan-prose branch match
  (finding 7b); the `hAwThOrNe` check (dropped).
