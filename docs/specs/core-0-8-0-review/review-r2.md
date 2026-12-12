fix-needed

# Review r2: core-0-8-0-review's review r1 fix round (967f6fa..928aa53)

Asked by the user (D-2 B), 2026-12-12; reviewer agent with the Codex second opinion (`codex review --base 967f6fa`:
2 findings; `codex exec` with the REVIEW.md prompt naming 967f6fa..928aa53: 4). Recorded by the lead from the
reviewer's final report: the reviewer's own file, its JSON twin and the four `r2-*.sh` repros were written under an
isolated worktree's ignored `.agent/`, and the worktree was removed when the agent finished, so they are lost. The
findings below are as the reviewer reported them. D-3 C: known limits in release-notes.md, fixed in core-0-8-0-lean.

Tests run by the reviewer: `test-review-fixes-0-8-0.sh` 88/88, `test-result-schema-0-8-0.sh` 663/663,
`test-verify-result-0-8-0.sh` 666/666. R13 holds apart from findings 1 and 2; R14 and R15 hold; result-check still
exits 2 for everything it can't check apart from finding 4. The summary pattern shipped is `^[^\n]*(?![\s\S])`, which
answers the same in jq 1.8.1 and node 24 with `u` (the lookahead stops jq's `$` passing `"a\n"`).

- [confirmed] low — lib/verify/run.sh:28-31 (`av_json`) — a step label holding a form feed, ESC or ^A gets no result file: the run passes but prints `could not write`, because `av_json` escapes only backslash, quote, tab, LF and CR. Before the fix round the same labels gave a valid result: a regression against R13. Repro: r2-step-label-control-char (lost; see above). Fix: escape every control character below 0x20 as `\u00XX`, or build the line with `jq -cn --arg`. Source: codex, confirmed by claude.
- [confirmed] low — lib/verify/run.sh:42 (`av_result`, with `fail_now` at :56) — a failing step whose label holds a newline puts the newline in `.summary`, and result-check refuses the file (exit 1). The fix round tested newline labels on passing runs only. Repro: r2-failing-step-newline-label (lost). Fix: flatten control characters in the label before it reaches the summary. Source: codex, confirmed by claude.
- [confirmed] low — lib/result/check.jq:17-18 (`badrefs`) — any `#/$defs/...` pointer that lands on an object is accepted: `#/$defs/step/properties` makes the checker check nothing, so a broken document exits 0 (R12 wants exit 2); `#/$defs/a~1b` is looked up literally, not as JSON Pointer's `a/b`. Repro: r2-ref-not-a-def (lost). Fix: accept only `#/$defs/<name>` naming a definition, decoding `~1` and `~0`. Source: claude (first case), codex (second).
- [confirmed] low — bin/kit-info:1084-1088 (`cmd_result_check`) — jq accepts the number forms `01`, `+1` and `1.`, which aren't JSON, so result-check exits 0 (R10 wants exit 2). Repro: r2-non-json-numbers (lost). Fix: one pass over the raw tokens outside strings refusing them along with the bare words, which also cuts the bare-word scan's time (11.2 s down to 2.4 s at 2500 steps, as measured by the reviewer). Source: codex, confirmed by claude.
- [dropped] result-check's bare-word scan slows as strings grow (0.05 s at 50 steps, 0.5 s at 500, 11.2 s at 2500): taken up by finding 4's suggested fix, not a separate entry.
