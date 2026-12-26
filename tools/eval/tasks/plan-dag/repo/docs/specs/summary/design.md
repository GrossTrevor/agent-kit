# Sales summary: design

One function a file, as in the rest of the repo:

- `lib/rows.sh` (new): `valid_rows`, in awk.
- `lib/totals.sh` (new): `total_by_region`, in awk. It reads stdin, so it doesn't need `lib/rows.sh`.
- `lib/summary.sh` (new): `summary` sources both, and `lib/money.sh` for `format_cents`.

Each has its own `tests/test-<name>.sh`. Nothing here is stored, and nothing needs a production action.
