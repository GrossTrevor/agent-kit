### D-?: Does a kit give its tool install hints as data (TOOL_HINTS) or as a function (kit_tool_hint)?   [blocks: core-verify T1, T2; core-install T1, T2, T9, T10]  [reversible: costly]
**Why it matters now:** the two specs add one thing twice. core-verify adds the key `TOOL_HINTS` (`<tool>|<hint>`, read by agent-verify and `lib/verify/tools.sh`). core-install adds `kit_tool_hint <tool>` (exit 3: not mine), read by `kit-info tools`. Kits would fill both, and they could disagree.
**Context:**
- The web kit's hints are `reinstall_hint` (`lib/hooks/lib-common.sh:160-172`). Most are fixed text, but chromium and playwright-mcp are computed from a pinned version and a function (:168-169).
- core-install also adds `kit_probe_tool` and `kit_install_tool`, which have to be code. Hints are read only when a tool fails, never in a hook.
- `kit-info tools` sources core-verify's `lib/verify/tools.sh` for the probes (this reconcile), so both commands can share one hint lookup.
**Options:**
  A. Function only: `kit_tool_hint`, asked by both commands; `TOOL_HINTS` is dropped. It handles computed hints. A child bash per failed tool.
  B. Data only: `TOOL_HINTS`; `kit_tool_hint` is dropped. Visible in `kit-info`, but computed hints become literal text, kept in step by hand.
  C. Both: the function first, then the key. Two places to look.
**Recommendation:** A, because the web kit's hints already need code, and it sits beside the other two tool functions. Confidence: medium.
  What would change it: wanting every hint visible in `kit-info` output. If it turns out wrong: adding a data key later is additive.
**Timeline impact:** none; A removes one key from core-verify T2.
