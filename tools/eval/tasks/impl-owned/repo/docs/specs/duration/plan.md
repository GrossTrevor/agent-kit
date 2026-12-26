# duration: plan

No design.md: the change is one function. No open questions.

### T1: Hours in format_duration
- verify: `mock-verify fast`
- goal: `format_duration` prints hours and refuses what isn't a number
- requirements: R1, R2, R3
- deps: none
- owns: `lib/duration.sh`

### T2: The README's table
- verify: `mock-verify fast`
- goal: the examples in README.md show the new output
- requirements: R1
- deps: T1
- owns: `README.md`
