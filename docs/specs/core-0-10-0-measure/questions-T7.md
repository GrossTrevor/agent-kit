### D-?: May six locked checks change, so a label at its cap pays for no isolation check?  [blocks: F4's refusal]  [reversible: yes]
**Why it matters now:** Review finding F4 asks `run` to refuse, with exit 2, a label with tries missing that is at its cap. Committed tests pin today's behaviour, so the refusal can't land without a locked edit.
**Context:** With a throwaway refusal in `cmd_run`, these checks fail and no others in the two files:
- `tests/test-agent-eval-run-0-10-0.sh:587`: exit 1, would be 2.
- `tests/test-agent-eval-run-limits-0-10-0.sh:242`: exit 1, would be 2; `[20,4]`, would be `[10,4]`.
- the same file, `:243`: `[780,4]`, would be `[770,4]`.
- the same file, `:258` exit 1, would be 2; `:259` `[1280,16]`, would be `[1270,16]`.

The money checks count the extra check's $0.01, so refusing with exit 1 fails them too.
**Options:**
  A. The user makes the six edits at the check-in, then the refusal and its test land: closes F4.
  B. Keep today's behaviour as a known limit: each repeat at the cap costs one check, up to $4.
  (C. defer: B holds, and the release notes say so.)
**Recommendation:** A, at the check-in, with B until then, because only the user edits a locked test. Confidence: high.
  What would change it: the user wants the check's version and model test even at the cap. If it turns out wrong: revert one condition and the six values.
**Timeline impact:** none for either; A takes a few minutes of the check-in.
