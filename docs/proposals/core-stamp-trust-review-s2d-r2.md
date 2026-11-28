# core-stamp-trust: length cap counts characters (proposal for 0.4.1)

Source: the review `.agent/tmp/review-core-stamp-trust-s2d-r2.md` (S2d second fix round, T11). The brief file
`.agent/tmp/brief-st-s2d-r2-bytes.md` did not exist when this was written, so this is the note only.

- **F1 (medium).** The cap in `hooks/kit-guard-bash.sh` counts characters (`${#cmd}`, `${#r}`) in the hook's UTF-8
  locale, but the patterns' cost tracks bytes. Eight lines of 16383 characters of `(` plus U+1D11E (327 KB) pass the cap
  and take the guard 506 s of the 600 s hook timeout, the same as main, which has no cap.
- **F2 (low).** The release notes and ADAPTER.md said the cap keeps the guard below the timeout. It bounds length only.
  Also measured under the cap: 65536 one-character lines 70.8 s; 7200 `cd .agent/actions;` 67.8 s; and a kit's deny lines
  are not bounded. This round's docs now say so (the F2 part is done).

## Proposed fix for F1

Count bytes with `LC_ALL=C` for both checks (e.g. `kg_bytes() { local LC_ALL=C; printf -v kg_len %s "${#1}"; }`), and
say "bytes" in the two messages, ADAPTER.md and the release notes. The reviewer's `t6-fix-check.sh` on a scratch core:
the 327 KB input is refused in 0.13 s; the worst 4-byte input that fits (8 lines of 16382 bytes) takes 80.7 s. ASCII at
16384 is allowed and 16385 refused, as now. The test files were not run on the patched core; new cases (a multibyte line
over the byte cap) go in a new test file.

## Other 0.4.1 item

An `onFailure: "block"` field in the installer's hook entries.
