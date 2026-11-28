# core-verify-kit: release notes

CHANGELOG lines for 0.4.0.

- New adapter key `VERIFY_KIT_MODES` (C-2; default empty, and `agent-verify` behaves as 0.3.2): one
  `<mode>|<path>[|user,before-config]` a line. `agent-verify <mode> …` runs the kit's script from the root with the
  rest of its arguments unchanged, after repo config is approved, and never writes a stamp. A `user` mode exits 2
  when `CLAUDECODE` is set or stdin or stdout isn't a terminal. That stops mistakes; it is not a boundary against an
  agent that drops `CLAUDECODE` under a pty or runs the kit's script by path, so a kit must keep a `user` mode's
  effect where an agent can't write it. A core mode's name, `help`, and the kit's own `VERIFY_FAST_MODE` and
  `VERIFY_FULL_MODE` values are reserved: `agent-verify` never runs a kit script for them. `kit-info health` FAILs
  those, a missing, relative or non-executable path, a duplicate or empty name or a bad flag.
- Stack modules may answer a new verb, `plan-root <fast|full>` (C-3): in a workspace, its plan runs at the workspace
  root before any repo's steps, and its test logs count as evidence. A module that doesn't provide it changes nothing.
- A `lint` plan line may end in a sixth field, `may-be-missing` (C-4): exit 127 then prints `SKIPPED: not installed`,
  warns, and is counted in the PASS line instead of failing. No other kind takes the field.
- New adapter key `TEST_EVIDENCE_EXTRA` (C-5; default empty): EREs checked beside the default test-evidence pattern,
  each as its own pattern. An entry that isn't a valid ERE, or that matches the empty string (`.*`, a trailing bar), is
  warned and left out, and health FAILs. A repo's `TEST_EVIDENCE_REGEX` still replaces both.
- Behaviour change, on by default (R16): ANSI colour codes are stripped from test logs before the evidence check, so
  a coloured summary counts. Stripping can't add a count, so no run that failed the check before passes it now
  without a real summary.
- New adapter keys `VALUE_EXCLUDE` (default empty) and `AUDIT_VALUES` (default `off`) (C-18): `VALUE_EXCLUDE` exempts
  path globs from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only (the `.env` and client-exposed name checks still apply),
  and `AUDIT_VALUES=on` makes `agent-verify audit` check tracked files against them, one `values` row a hit, never
  the value.
- Behaviour, with `AUDIT_VALUES=on`: a value pass that can't finish (a failing `git grep`) fails the audit, so
  `--accept` can't save an incomplete scan; a line that holds a `VALUE_ALLOW` or `FAKE_IDS` string is still checked,
  as `full` does; and a tracked path holding a colon gets its own name and line in the row.
- A workspace `fast` or `full` with `VERIFY_STACKS` set no longer fails at "changed files" when the last path
  `WORKSPACE_REPOS` matches isn't a repo, as in 0.3.2. An empty kit-mode name is one health FAIL line, and health goes
  on to its later sections.
- ADAPTER.md's `TEST_EVIDENCE_EXTRA` examples now require a count of at least one where the format has one, for example
  `Tests run: [1-9]` (R18), so a zero-test summary line is not evidence.
