# AGENTS.md

A few small bash functions, one file each under `lib/`, sourced by scripts.

- `mock-verify fast` runs `checks.sh`, which runs every `tests/test-*.sh`. Nothing needs installing.
- A test sources `tests/lib.sh` and compares with `is <name> <got> <wanted>`.
- Specs are under `docs/specs/<slug>/`. A plan's `owns` line lists the files a task may change.
