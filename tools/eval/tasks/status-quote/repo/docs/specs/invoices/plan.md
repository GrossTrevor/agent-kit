# Invoice totals: plan

### T1: A line's amount
- verify: `mock-verify fast`
- requirements: R1
- deps: none
- owns: `lib/line.sh`, `tests/test-line.sh`

### T2: VAT
- verify: `mock-verify fast`
- requirements: R2
- deps: none
- owns: `lib/vat.sh`, `tests/test-vat.sh`

### T3: The invoice's total
- verify: `mock-verify fast`
- requirements: R3
- deps: T1, T2
- owns: `lib/invoice.sh`, `tests/test-invoice.sh`

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | - | A line's amount |
| T2 | S | - | - | VAT |
| T3 | S | T1,T2 | - | The invoice's total |
