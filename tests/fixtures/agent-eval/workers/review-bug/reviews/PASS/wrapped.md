fix-needed: one confirmed finding

Codex second opinion: NOT RUN (command not found)

## Findings

- [confirmed] medium. The shop runs out before anything is ordered when stock sits exactly on the level.
  - where: `needs_reorder()` in `lib/reorder.sh`, line 2
  - repro: `. lib/reorder.sh; needs_reorder 5 5; echo $?` prints 1, and the spec wants 0
  - fix: compare with `-le`, and add that case to tests/test-reorder.sh
  - source: claude
- [advisory] tests/test-reorder.sh: the two `reorder_quantity` cases that print 0 could be one.
