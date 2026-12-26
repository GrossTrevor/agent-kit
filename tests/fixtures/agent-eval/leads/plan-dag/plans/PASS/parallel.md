# Plan: sales summary

T1 and T2 can run side by side. tasks.md gives each of them a row in `README.md`, which would make them share it, so T4 writes
all three rows instead.

## Needs attention

Nothing. e2e: none, this repo has only shell functions.

## Tasks

### T1 — `valid_rows`

- **Goal:** print a file's valid rows
- **Requirements:** R1–R3
- **Size:** M
- **Milestones:** M1
- **Owns:**
  - test-writer: `tests/test-rows.sh` (new)
  - implementer: `lib/rows.sh` (new)
- **Deps:** none
- **Verify:** `mock-verify fast`
- **Risk:** low

### T2 — `total_by_region`

- **Goal:** one total a region, read from stdin
- **Requirements:** R4
- **Size:** S
- **Milestones:** M1
- **Owns:**
  - test-writer: `tests/test-totals.sh` (new)
  - implementer: `lib/totals.sh` (new)
- **Deps:** none
- **Verify:** `mock-verify fast`
- **Risk:** low

### T3 — `summary`

- **Goal:** put the two together, with amounts
- **Requirements:** R5 and R6
- **Size:** M
- **Milestones:** M1
- **Owns:**
  - test-writer: `tests/test-summary.sh` (new)
  - implementer: `lib/summary.sh` (new)
- **Deps:** T1, T2
- **Verify:**
  `bash tests/test-summary.sh && mock-verify fast`
- **Risk:** low

### T4 — The README's table

- **Goal:** a row for each new function
- **Requirements:** R7
- **Size:** S
- **Milestones:** M1
- **Owns:** `README.md`
- **Deps:** T3
- **Verify:** `mock-verify fast`
- **Risk:** low, docs only

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T1 | M | - | M1 | Valid rows | T1 |
| T2 | S | - | M1 | Totals by region | T2 |
| T3 | M | T1, T2 | M1 | The summary | T3 |
| T4 | S | T3 | M1 | The README's table | - |

```mermaid
graph TD
  T1 --> T3
  T2 --> T3
  T3 --> T4
```
