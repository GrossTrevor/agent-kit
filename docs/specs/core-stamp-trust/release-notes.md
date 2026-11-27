# core-stamp-trust: release notes

CHANGELOG lines for 0.4.0.

- New adapter key `VERIFY_STAMP_TRUSTED` (default empty: off): a directory outside every repo where a new
  `record-verify` hook records a bare verify pass. With it set, the Stop gate trusts only that record, so a stamp
  forged in the checkout no longer satisfies it. The sandbox is the boundary.
- New adapter key `PREFLIGHT_VERIFY` (default `run`): `stamp` makes preflight, inside Claude Code, check the trusted
  stamp instead of running verify. It needs `VERIFY_STAMP_TRUSTED`.
