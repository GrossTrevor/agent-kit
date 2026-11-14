### D-?: When a kit sets no VERIFY_STAMP, is the Stop gate off, or do the gate and agent-verify fall back to .agent/verify-stamp?   [blocks: core-hooks T4, T7; core-verify T3, T4, T11; core-install T5]  [reversible: yes]
**Why it matters now:** the two specs disagree. core-hooks R14 turns the gate off when the key is empty; core-verify R9 and its `kit_stamp_file` fall back to `.agent/verify-stamp`. They share one function, so S1 has to pick.
**Context:**
- `VERIFY_STAMP` defaults to empty. The web mock sets it; the workspace mock doesn't (its `ws-verify` writes none).
- `kit-status --check` compares a stamp only when the key is set (`lib/status/check.sh:148,186`); the campaign rules out changing kit-status.
- `hooks/kit-hooks.json` marks the gate `needs: [VERIFY_STAMP]`, so core-install skips it for such kits.
**Options:**
  A. Gate off when unset; health WARNs. agent-verify then writes no stamp and `paths` says so. MIGRATION.md tells kits on the core's agent-verify to set `VERIFY_STAMP=.agent/verify-stamp`.
  B. Both fall back to `.agent/verify-stamp`: a kit whose verify writes no stamp is blocked at every stop, and kit-status disagrees with the gate.
  C. Give the key that default: changes kit-status for every kit without it.
**Recommendation:** A, because nothing changes for any kit until it asks for the gate, and the WARN keeps it visible. Confidence: high.
  What would change it: wanting the gate on with no adapter line at all. If it turns out wrong: health's WARN names each kit without a gate; turning it on is one adapter line.
**Timeline impact:** none for any option.
