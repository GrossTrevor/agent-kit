# Sales summary: plan

No open questions. Each task adds its own row to README.md, so they run one after the other.

### T1: Valid rows
- goal: `valid_rows` prints the valid rows and counts the rest
- requirements: R1, R2, R3, R7
- size: M
- milestones: M1
- owns: `lib/rows.sh`, `tests/test-rows.sh`, `README.md`
- deps: none
- verify: `mock-verify fast`, then `bash tests/test-rows.sh`
- risk: low

### T2: Totals by region
- goal: `total_by_region` sums the cents of each region
- requirements: R4, R7
- size: S
- milestones: M1
- owns: `lib/totals.sh`, `tests/test-totals.sh`
- deps: T1
- verify: `mock-verify fast`
- risk: low

### T3: The summary
- goal: `summary <file>` prints each region and its amount
- requirements: R5, R6, R7
- size: M
- milestones: M1
- owns: `lib/summary.sh`, `tests/test-summary.sh`, `README.md` (the rows for `total_by_region` and `summary`)
- deps: T2
- verify: `mock-verify fast`
- risk: low

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M1 | Valid rows |
| T2 | S | T1 | M1 | Totals by region |
| T3 | M | T2 | M1 | The summary |

```mermaid
graph LR
  T1 --> T2 --> T3
```
