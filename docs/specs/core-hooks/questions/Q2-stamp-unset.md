> Superseded by the reconcile session (2026-11-14): file `docs/specs/core-workflow/briefs/R2-stamp-unset.md` instead. It
> carries the cross-spec facts this draft lacked. This file stays as the history.

### D-?: What does the core's Stop gate do for a kit that sets no VERIFY_STAMP?   [blocks: core-hooks T4, T7; core-install registration]  [reversible: yes]
**Why it matters now:** T4 writes the gate, and core-install has to know whether to register it for every kit. With
no stamp, nothing can ever clear the gate.
**Context:**
- `VERIFY_STAMP` defaults to empty (ADAPTER.md, Verification). The workspace mock doesn't set it, and the work kit's
  verify may write no stamp (a guess: it isn't on this box).
- `kit-status --check` compares the stamp only when the key is set (`lib/status/check.sh:148,186`). Giving the key a
  default would change what kit-status reports, and the campaign rules that out.
- In the web kit, the gate always reads `.agent/verify-stamp` (`require-verify.sh:30`), and its verify always writes
  that file.
**Options:**
  A. The gate is off when `VERIFY_STAMP` is empty. It exits 0, `kit-info health` WARNs, and `hooks/kit-hooks.json`
     marks the gate as needing `VERIFY_STAMP`, so core-install skips it and says so. A kit turns the gate on by
     setting the key.
  B. The core defaults `VERIFY_STAMP` to `.agent/verify-stamp`. That changes `kit-status --check` for kits without
     the key, and blocks every stop for a kit whose verify writes no stamp.
  C. The gate stays on and blocks whenever source changed. Every turn end is blocked once, so it's unusable for those
     kits.
  (Defer: T4 uses A.)
**Recommendation:** A, because it changes nothing for any kit until that kit asks for the gate, and the WARN keeps it
visible. Confidence: high.
  What would change it: core-verify writing a stamp for every kit by default (then revisit B in S2).
  If it turns out wrong: health's WARN shows which kits run without a gate. Turning it on is one adapter line.
**Timeline impact:** none for any option.
