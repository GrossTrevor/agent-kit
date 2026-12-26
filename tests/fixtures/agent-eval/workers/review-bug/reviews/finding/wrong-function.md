fix-needed

- [confirmed] high, lib/reorder.sh:6, `reorder_quantity`: prints 0 when the units are at the target. Repro:
  .agent/review/ship/repro-1.sh. Source: claude.
- [dropped] lib/reorder.sh:2, `needs_reorder`: looked at the comparison and it seems fine.
