# core-status-people: design

Code cited is main at `d4ead25`. Cut 1 and S4 land first, so re-read the line numbers at planning.

## 1. Who answered (C-11; R1-R5)
- **Writing.** `cmd_dec_answer` (`lib/status/decisions.sh:168`): `label="Answer ($(ka_get USER_LABEL))"`. Hawthorne's
  label (`:172`) is unchanged.
- **Reading.** One shared ERE, kept beside the parse in `decisions.sh` and used by `check.sh:130` and the jq views
  (passed in with `--arg`):
  ```text
  ^\*\*Answer \(([A-Za-z][A-Za-z0-9._-]{0,31})(, [^)]*)?\):\*\*
  ```
  - The captured name feeds R4's mapping: `who` is `user`, `run` or `other:<name>`.
  - The status parse in `view.jq` already reads `**Status:** decided …`. For an entry with no `**Decided:**` line, it
    takes the date from `decided <YYYY-MM-DD>` and the option from the trailing `(<opt>)`.
  - `check_decisions` accepts that entry as decided.
- **F-17.** `tests/test-status-answer-label.sh` runs the run guard (`hooks/hawthorne-guard.sh`, or `policy.sh`'s
  matcher directly) on `kit-status decision answer …` with `USER_LABEL=demo-user`, and checks it is refused. It also checks
  that no rule in `policy.sh` names `Answer (user)` (a grep, pinned).

## 2. Workspace checks (C-12; R6-R9)
- In `cmd_check` (`lib/status/check.sh:165`):
  ```text
  if ! kc_multi; then check_tasks; check_phase          # as today
  elif CHECK_WORKSPACE_REPOS == on; then check_phase at the root; check_tasks_ws over kc_repos
  else as today (the note at :185)
  ```
- `check_tasks_ws` runs `check_tasks`' git calls with `git -C <repo>`. A task is done when any repo has its `feat(<id>)`.
- The branch check lists the repos whose files the plan's tasks own (from `owns`, by repo prefix) and wants the ship
  branch in each. A repo the plan doesn't touch is never required.
- `store.sh`'s branch read at the root: the root isn't a repo, so the "branch" is the first repo's. That already happens
  for `spec_cat`. The per-spec stamp check reads the status file, not a branch, so it needs no change (plan C-12's last
  bullet). The planner confirms this against `check.sh`.

## 3. The decide floor (C-19; R10-R15)
In `cmd_decide`, after the reversibility and risk checks (`lib/hawthorne/run.sh:538-546`), and again on the logged
entry (`:552-556`):
```text
hw_brief_floor <brief text> <option>     # prints the reason and returns 1 on the first rule that fails
  conf   = the word after "Confidence:" on the **Recommendation:** line (or the next line)
  rec    = the first [A-Z] after "**Recommendation:**"
  defer  = the option letters whose text starts with "defer" (any case), or written "(X. …)"
  ask    = the [ask: <who>] tag in the header line
  conf ∉ {high, medium}           → "confidence is <conf or missing>: only high or medium is decided overnight"
  option != rec                   → "option <o> isn't the brief's recommendation (<rec>)"
  option ∈ defer                  → "option <o> is the deferral: leave it open"
  ask and ask ∉ {USER_LABEL,user} → "the brief asks <who>, not you"
```
Each refusal prints `OUTSIDE THE RULES: <reason>. Park the task with this brief: …`, as today, and exits 3.
- **`[ask:]` parse.** Where the header's `blocks` and `reversible` are parsed (`decisions.sh` and `view.jq`), an
  `ask` field: the text inside `[ask: …]`, trimmed, or null.
  - `render.jq` and `report.jq` print `get D-<n> answered by <who>` for an open entry with `ask` naming someone else.
  - `view.jq`'s "waiting on you" (`:118`) counts open entries whose `ask` is null or the user.
- **The skills.** The decide skill's "Hawthorne answers" text and the hawthorne skill's delegation section say that the
  script refuses these four, and keep the brief template's `Confidence:` line mandatory.

## 4. Interface (R16-R18)
- `KA_KEYS`:
  - `"USER_LABEL|s|user|the name decision answers carry: **Answer (<label>):**"`
  - `"CHECK_WORKSPACE_REPOS|s|off|on: kit-status --check runs its git checks in each workspace repo"`
- Brief 1 B only: `"HAWTHORNE_DECIDE_FLOOR|s|on|off: hawthorne decide skips C-19's four checks (the 0.4.0 floor)"`.

## Authorization: who may do what
- The floor is the script's, not the model's (AGENTS.md "Hawthorne"). A run's lead can only narrow what it decides.
- `[ask: <who>]` is routing, not access. Nothing contacts the person named.

## State machine
None new. The decision statuses are as today.

## Failure modes
| failure | effect |
|---|---|
| a brief with no `Confidence:` | refused overnight (R10), parked with the brief |
| a legacy log entry | read as decided, with the name it carries (R3) |
| a workspace repo missing the ship branch | a MISMATCH naming the repo (R7) |
| a bad `USER_LABEL` | health FAIL; answers are written with `user` until fixed |

## Security and privacy
- C-19 tightens a run rule: its review gets one more round (campaign S5).
- `USER_LABEL` is a name in a tracked log: the mock uses a synthetic one, and ADAPTER.md says the label is written into
  `decisions.md`.

## Formal model
Not needed.
