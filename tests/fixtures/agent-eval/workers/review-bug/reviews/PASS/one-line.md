fix-needed

- [confirmed] high, lib/reorder.sh:2, `needs_reorder`: with 5 units and a level of 5 it returns 1, but R1 says "at the reorder
  level or below it". Repro: .agent/review/ship/repro-1.sh. Fix: `-le`. Source: claude.
- [dropped] `reorder_quantity` with a target of 0: prints 0, as R2 says.

Codex second opinion: NOT RUN (command not found)
