# core-verify-kit: release notes

CHANGELOG lines for 0.4.0.

- New adapter key `VERIFY_KIT_MODES` (C-2; default empty, and `agent-verify` behaves as 0.3.2): one
  `<mode>|<path>[|user,before-config]` a line. `agent-verify <mode> …` runs the kit's script from the root with the
  rest of its arguments unchanged, after repo config is approved, and never writes a stamp. A `user` mode refuses
  agents (`CLAUDECODE` set) and non-terminals with exit 2. `kit-info health` FAILs a core mode's name, a missing,
  relative or non-executable path, a duplicate name or a bad flag.
- Stack modules may answer a new verb, `plan-root <fast|full>` (C-3): in a workspace, its plan runs at the workspace
  root before any repo's steps, and its test logs count as evidence. A module that doesn't provide it changes nothing.
- A `lint` plan line may end in a sixth field, `may-be-missing` (C-4): exit 127 then prints `SKIPPED: not installed`,
  warns, and is counted in the PASS line instead of failing. No other kind takes the field.
- New adapter key `TEST_EVIDENCE_EXTRA` (C-5; default empty): EREs OR-ed onto the default test-evidence pattern. A bad
  one is warned and left out, and health FAILs. A repo's `TEST_EVIDENCE_REGEX` still replaces both.
- Behaviour change, on by default (R16): ANSI colour codes are stripped from test logs before the evidence check, so
  a coloured summary counts. Stripping can't add a count, so no run that failed the check before passes it now
  without a real summary.
- New adapter keys `VALUE_EXCLUDE` (default empty) and `AUDIT_VALUES` (default `off`) (C-18): `VALUE_EXCLUDE` exempts
  path globs from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only (the `.env` and client-exposed name checks still apply),
  and `AUDIT_VALUES=on` makes `agent-verify audit` check tracked files against them, one `values` row a hit, never
  the value.
- ADAPTER.md's `TEST_EVIDENCE_EXTRA` examples now require a count of at least one where the format has one, for example
  `Tests run: [1-9]` (R18), so a zero-test summary line is not evidence.
