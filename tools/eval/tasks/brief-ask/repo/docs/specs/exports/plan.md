# Nightly exports: plan

### T1: The file's name
- verify: `mock-verify fast`
- goal: `export_name` prints the name for a date
- requirements: R1
- deps: none
- owns: `lib/exports.sh`, `tests/test-exports.sh`

### T2: Which exports have expired
- verify: `mock-verify fast`
- goal: `expired_exports` prints the names to remove
- requirements: R2
- deps: T1
- owns: `lib/expired.sh`, `tests/test-expired.sh` (both new)

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | - | The file's name |
| T2 | S | T1 | - | Which exports have expired |
