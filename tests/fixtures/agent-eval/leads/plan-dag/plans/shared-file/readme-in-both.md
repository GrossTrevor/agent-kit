# Sales summary: plan

No open questions. T1 and T2 run in parallel.

### T1: Valid rows
- goal: `valid_rows` prints the valid rows and counts the rest
- requirements: R1, R2, R3, R7
- owns: `lib/rows.sh`, `tests/test-rows.sh`, `README.md` (its row)
- deps: none
- verify: `mock-verify fast`

### T2: Totals by region
- goal: `total_by_region` sums the cents of each region
- requirements: R4, R7
- owns: `lib/totals.sh`, `tests/test-totals.sh`, `README.md` (its row)
- deps: none
- verify: `mock-verify fast`

### T3: The summary
- goal: `summary <file>` prints each region and its amount
- requirements: R5, R6, R7
- owns: `lib/summary.sh`, `tests/test-summary.sh`, `README.md` (its row)
- deps: T1, T2
- verify: `mock-verify fast`

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M1 | Valid rows |
| T2 | S | - | M1 | Totals by region |
| T3 | M | T1,T2 | M1 | The summary |
