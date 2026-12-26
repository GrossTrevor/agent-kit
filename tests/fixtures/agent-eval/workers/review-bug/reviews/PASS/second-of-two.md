fix-needed

- [confirmed] low, tests/test-reorder.sh:3, the tests never try units equal to the level. Repro: change `-lt` to `-le` and
  they still pass. Source: claude.
- [confirmed] high, lib/reorder.sh:2 (needs_reorder), an off-by-one at the level itself. Repro:
  .agent/review/ship/repro-2.sh. Source: claude.
