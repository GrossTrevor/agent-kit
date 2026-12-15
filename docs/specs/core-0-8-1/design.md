# core-0-8-1: design

Six small fixes and a release, in one spec and one branch. No adapter key, default, command, hook registration or
installer change (R22). Every task owns disjoint files, so the six fixes are independent; the release depends on all.

## K-12 (B-85): the ship branch `--check` uses

`lib/status/check.sh` reads `$PREFIX$slug` in `task_evidence`, `check_branches_ws` and `check_phase`. One helper,
`ship_of <slug>`, gives the branch, and every one of those reads it (R2):

```
ship_of <slug>:
  if has_branch "$PREFIX$slug": echo it                      # 0.8.0's answer, first, so R4 holds
  else: newest .agent/hawthorne/run-*.json (by .created) whose .specs[] has .slug == <slug> → its .ship
  else: echo "$PREFIX$slug"
```

- Run files are in `$MAIN/.agent/hawthorne/`, in a workspace too. They're listed with `find … -print0`, never a glob
  (AGENTS.md Traps), and read with one `jq -s` on stdin. A run file jq can't read is skipped; it can't make `--check`
  fail. Every Moab stage is a Hawthorne run, and its run file records `--ship` (`lib/hawthorne/run.sh`, init), so Moab's
  own `campaign.json` isn't read.
- `path_of` fills `{branch}` from `$PREFIX$slug`. `--check` passes the found branch instead when it came from a run file
  (R3); `review_path` and `evidence_path` elsewhere are unchanged (R4).
- The "evidence is at …" note compares against EVIDENCE_DOCUMENTED, the path overstreet writes. A run writes at
  `{branch}`, so for a run's branch the note is noise (B-85's second half) and is skipped.
- After a stage merges and its branch is deleted, the messages name the recorded branch ("ship/c-s2-x is gone"), which
  is what the user saw.

## K-13 (B-107): `hw_spec_cat` with the run's ship branch

`hw_spec_cat <slug> <file> [<ship>]`: the optional third argument is looked up first, before `$PREFIX$1`, so the
order is the run's ship branch, `ship/<slug>`, the working tree, the base (R5). `hw_plan_verifies <slug> <ids> [<ship>]` passes it
on. In `cmd_init` the `ships` map is already parsed before the per-spec loop (`lib/hawthorne/run.sh:358-361`), so the
call becomes `hw_plan_verifies "$slug" "<ids>" "<ships[slug] or empty>"`. `cmd_questions` has no `--ship` and is
unchanged. A workspace (`kc_multi`) reads specs from the root as before.

The warning (R6) goes after the run file is written: one stderr line per spec, e.g. `hawthorne init: core-x: T3, T5
have no verify command in plan.md (read from ship/c-s5-core-x): the overlay has no verify rule for them`. It never
changes the exit code: a task with no verify line is still a valid run task, which parks when its verify can't run.

The verify lines feed the overlay's allow rules, which the user approves at prep (`hw_approval_hash` hashes the
overlay). Reading them from the stage branch the user named changes no rule's shape, so this isn't a guard change, and
an overlay prepared under 0.8.0 keeps its hash (R21's check confirms it at release).

## K-14 (B-123): `--why-file`

`mb_checkin_record` gains `--why-file) wf=${2:-}; shift 2 || die "--why-file needs a path"`. After parsing: refuse both
(R9); read the file with `[[ -f "$wf" && -r "$wf" ]] || die …; why=$(<"$wf")` (command substitution drops trailing
newlines), refuse an empty or blank text, and refuse a newline inside it. Then the existing path runs unchanged.
`--why` keeps its message (`--why: one line on why`), now naming either flag.

The shell guard is untouched: the file's text never reaches a command line. The skill's step 7 says to write the
reason with the Write tool to `.agent/tmp/why.md` and pass `--why-file`; a reason in plain words may still use `--why`.
The usage line at `lib/moab/checkin.sh:37` and the hint at `:110` name both. `bin/moab`'s line 10 becomes
`--why <text>|--why-file <f>` on the same line (R10).

## K-15 (B-108): health and unknown keys

`ka__fill` returns 2 and prints `core: no adapter key X` (or `refers to itself`) on stderr; `ka_val` then leaves its
variable unset, and `health_second_opinion`'s `$name` aborts under `set -u`. A fix in every health function would be
the per-site patch review r1 already made once for TASK_SIZE_NOTE. Instead, `health` runs one check first:

```
health_key_refs:
  pass 1, for each key in KA_ORDER:
    err=$(ka_get "$k" 2>&1 >/dev/null) && continue         # a subshell: health isn't a hot path
    hline FAIL adapter "$k: ${err#core: } (a {{KEY}} in its value or default)"; remember $k
  pass 2, for each remembered key:
    KA_CACHE[$k]=""                                         # later checks read it as empty, never unset
```

Two passes, not one: emptying ENABLE_MARKER, VERIFY_CMD or KIT_NAME in the same loop would make the keys whose defaults
follow them (ENABLE_HINT, VERIFY_BIN, INSTALL_HOME) resolve to empty and go unreported (found by T4's test-writer).

Pre-filling `KA_CACHE` for the failed keys means every later `ka_val`/`ka_get` in the same process returns empty with
status 0, so each later check runs and may add its own FAIL for an empty value (an extra line, never an abort). The
cache is per process, so no other command sees the empty value. TASK_SIZE_NOTE is the one exception (D-2 A):
`health_task_size` (`bin/kit-info:871-884`) already reads its raw value and prints its own "holds {{" FAIL, and the
locked `tests/test-lean-keys-r1-0-8-0.sh:49-59` wants exactly one line naming it, so `health_key_refs` empties its
cache entry but prints no line for it.

## K-16 (B-116): the SubagentStop message (D-1)

D-1 A (message only). In `hooks/kit-require-verify.sh`, after `Run: …` and the trusted-stamp line and
before `Fix failures …`, one more line only when `.hook_event_name == "SubagentStop"`:

`If your brief says the lead runs verify in this checkout, don't run it: say so in your final message and stop.`

The decision to block is untouched (R14): no new branch in the jq that exempts, and the event name is read with the
same `jq -r` that already parses the input, so a bad input still fails closed. The last line stays last, and the Stop
event's text is byte-identical. The hook changes, so the branch's review counts as a hook review and a fix round of
K-16 gets its own review (R24).

D-1's option B (an exemption for the kit's reviewer) was not chosen; if the extra turn still yields reviewer-run
agent-verify in v0.9.0's campaign, B is the 0.9.0 follow-up.

## K-17 (B-95): the bounded second opinion

The reviewer (step 5), /decide (step 3) and /formal-model each get one sentence inside their existing second-opinion
lines (R15), for example in the reviewer:

`{{?SECOND_OPINION_CMD}}   Run it in the foreground with the Bash tool's timeout at 600000 ms. If the timeout ends it, write`
`{{?SECOND_OPINION_CMD}}   \`{{SECOND_OPINION_NAME}} second opinion: NOT RUN (no result after 10 minutes)\` and don't retry it.`

Why 10 minutes and not B-95's "no output after 5 minutes": the reviewer agent has no Monitor or TaskStop (its tools
are Read, Grep, Glob, Bash, Write), and a foreground Bash call shows no output until it ends, so "no output yet" isn't
observable. The Bash tool's own timeout kills the command, which is the one bound every caller has. 600000 ms is its
maximum, so a long legitimate review isn't cut shorter than today's longest possible foreground call.

The exact lines R16 lists stay byte-identical; the new sentence is a new line. The rendered reviewer, decide and
formal-model change on both mocks, so their six sums move (R18).

## The locked edit (R18)

After K-14 and K-17 are final, the lead renders the eight sources as `tests/test-pipeline-isolation.sh` does (the
fixture's header gives the recipe: a plain copy of each mock's `kit/`, a scratch directory outside any repo, `$WORK` and
`$CORE` replaced) and writes `.agent/actions/<NN>-core-0-8-1-render-sums.sh`, which replaces those eight lines and adds a
header comment line. The user runs it and commits `test(T7): …`. Before asking, the lead recounts the lines against
every test file on the branch's HEAD that reads the fixture, new tests included: nine on 3915e00 (plan.md's
"Locked-file pre-scan" lists them). The header line must not hold the word the locked `test-skill-ship-default.sh`
refuses anywhere in the file (plan.md names it). `kit-info-defaults.tsv` and `kit-info-full.tsv` don't move (R22).

## The release

As release-0-8-0, smaller: one spec, so CHANGELOG lines are written straight into the entry, not from release-notes
files. MIGRATION's re-approval line: `hw_approval_hash` reads the overlay and the run file's tasks, budget, delegation
and, for a campaign, branches; K-13 changes none of those for a run prepared under 0.8.0, which the release task checks
with `git diff <0.8.0 release> -- lib/hawthorne/overlay.sh templates/` rather than assumes.

## Failure modes
- K-12: a damaged run file is skipped, never a crash; with two runs naming a slug, the newest wins (a re-run stage).
- K-13: a `--ship` branch that doesn't exist yet falls through to `ship/<slug>`, the tree and the base, as before.
- K-14: a reason file holding a deploy command or an env file name is fine: the guard never reads it.
- K-15: pre-filled empty values can add a second FAIL for the same key; health still finishes.
- K-16: none new; the gate's decisions are unchanged.

## Formal model
None. No new state machine; `--check` and init read state, and the gate's decision logic doesn't change.
