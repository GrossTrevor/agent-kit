# Campaign: <one-line title>

<!-- Written with the user by /moab plan, then approved by them: moab approve {{CAMPAIGN}}. Moab reads the headings and
     the bullet labels below, so keep them; everything else is prose for people. -->

## Goal
<What's different when this is done, in a sentence or two.>

## Definition of done
- <A measurable check: a command that passes, a number, a page that loads.>

## Scope limits
- Never touch <paths, systems or behaviour that stay as they are>.

## Budget
- Days: <calendar days, check-ins included>
- Hours a night: <a stage's time budget>
- USD a night: <optional: a stage's spend cap>
- USD total: <optional: the campaign's>

## Options
<!-- UNATTENDED_NIGHTS=2 lets one night in two run without a check-in, after a clean night. Delete this line to keep 1. -->
- UNATTENDED_NIGHTS: 1

## Stages
<!-- One night each. Every stage ends in a branch the user reviews and merges; the next starts from the base after that. -->

### S1: <title>
- Covers: <spec slug>   (or <spec slug>: T1 T2 for some of its tasks; several specs separated by ;)
- Depends on: none
<!-- - Stack: <spec slug> on <spec slug>   (two specs in this stage that share files: the first starts from the second's branch) -->
- Exit criteria:
  - <checkable at the end of the night: what passes, what exists>

### S2: <title>
- Covers: <spec slug>
- Depends on: S1
- Exit criteria:
  - <...>

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| <what could go wrong> | low/medium/high | low/medium/high | <what we do about it> |

## Rollback
<How to undo the whole campaign: which reviews to revert, in what order, and what data or config to restore.>

## Delegation
### May decide
- <Reversible choices inside the specs, e.g. naming, file layout, test structure.>
### Must park
- <Schema, auth, new dependencies, anything a scope limit touches, anything not reversible.>

## Decisions up front
<Each question the campaign needs answered before S1, as a decision brief filed with kit-status decision add {{CAMPAIGN}}. "None" if there are none.>
