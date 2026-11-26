### D-?: Should the bash guard also refuse running the record hook, or its write function, by hand?   [blocks: T6, and the review]  [reversible: yes]
**Why it matters now:** R5 says no command but a bare verify records. With the sandbox off, or the directory in its write list, an agent can write the in-checkout stamp itself and pipe a made-up payload into `hooks/kit-record-verify.sh`, or source `lib/kit-common.sh` and call `kit_trusted_stamp_write`. R10's rule doesn't see either: the command never names the directory.
**Context:**
- Claude Code runs hook commands unsandboxed, while the agent's Bash is sandboxed (Claude Code hooks reference, read 2026-11-26). So with the sandbox on, the write list stops this; the spec's "Out of scope" names the sandbox as part of the protection.
- The spec's own reason for R10 is a kit with the sandbox off (requirements.md, "Assumptions").
**Options:**
  A. T6 adds both names to R10's built-in rule: refuse `kit-record-verify.sh` in command position and `kit_trusted_stamp_write` anywhere; ADAPTER.md says a copied hook still forges, so the sandbox is the boundary. About 10 lines and 8 cases. Tightening only.
  B. Document only: ADAPTER.md says the trusted stamp holds only with the sandbox on.
  (C. defer: B, and the review raises it as a finding.)
**Recommendation:** A: it closes the plain spellings now, so the review doesn't need an extra round for them. Confidence: medium.
  What would change it: no kit runs with the sandbox off; then B. If wrong: drop one rule.
**Timeline impact:** A: about 10 min on T6. B, C: none.
