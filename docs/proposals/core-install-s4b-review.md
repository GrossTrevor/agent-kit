Three briefs from the S4b review of core-install T1 to T12 (`.agent/review/ship/core-workflow-s4b-core-install.md`),
written here because the review ran in an unattended stage. `kit-status decision add` takes one brief a file: split this
file at each `### D-` heading and file each with `kit-status decision add core-install --file <file> --by web-reviewer`,
in order. The D-ids below are placeholders (core-install's log holds D-1 to D-3, so kit-status will assign D-4 to D-6
if nothing else is filed first). Each is a spec call, so none is safe to fix tonight without an answer; all three
findings are confirmed by repros under `.agent/review/ship/core-workflow-s4b-core-install/`. Earliest-blocking first.

### D-4: Should INSTALL_SETTINGS_REMOVE be able to remove the core's own deny rules, or only entries from the user's file?   [blocks: fix round for S4b review finding C5]  [reversible: yes]
**Why it matters now:** today a kit's remove item deletes the core base's `Read(~/.ssh/**)` and the generated `Edit(<INSTALL_HOME>/**)` deny (repro r5). Fixing it means choosing which spec line wins.
**Context:**
- R26 (requirements.md:138) "each INSTALL_SETTINGS_REMOVE entry is removed from its list", and design.md:151 applies it after the union.
- R21 (requirements.md:117) and design.md:413: "a kit can only add permission rules, never remove the core's". AGENTS.md: "Kits only add."
- The only planned use is the web kit's `sandbox.excludedCommands|codex`, a stale user entry (design.md:136).
**Options:**
  A. Apply remove items to the user's file only, before the merge. The core's and the kit's layers can't be removed. Small change in settings.sh/settings.jq.
  B. Keep it, and refuse a remove item that names an entry in the base or generated layer (check phase).
  C. Defer: a kit can loosen the core's denies.
**Recommendation:** A: it matches the one use and R21 directly. Confidence: high.
  What would change it: a kit needing to drop a core base rule (none known). If wrong: a kit's remove item stops working on its own layer, seen at once in `--print-settings`.
**Timeline impact:** none for A or B (one task in the fix round).

### D-5: Should R7's refusals also cover another kit's install and the installer's own config and agent directories?   [blocks: fix round for findings C8, C9]  [reversible: yes]
**Why it matters now:** `INSTALL_HOME=~/.config/<KIT_NAME>` is accepted, and the second install's swap deletes the user's `deny-commands` and the manifest (r9), loosening the shell guard. Another kit's install is replaced without a word (r8).
**Context:**
- R7 (requirements.md:66-69) lists the shared directories by name; ~/.config/<KIT_NAME>, ~/.claude/agents and ~/.claude/skills aren't on it.
- R7's property says "an earlier install of the same kit", but its check is only `core/VERSION` and `kit/adapter.conf` (common.sh:72).
- R6: the policy files are created "only when missing", so they're meant to last.
**Options:**
  A. Add ~/.config/<KIT_NAME>, ~/.claude/agents and ~/.claude/skills to R7's list (is, holds, or is inside), and require the existing `kit/adapter.conf`'s KIT_NAME to match.
  B. A's directory list only; leave kit identity out.
  C. Defer: both repros stay possible.
**Recommendation:** A: both are one-line refusals in the check phase. Confidence: medium.
  What would change it: a kit that renames KIT_NAME and wants its old install replaced. If wrong: that kit's install refuses with a clear reason; the user removes the old directory.
**Timeline impact:** none (one task).

### D-6: Should hook commands be shell-quoted, or should the installer refuse an INSTALL_HOME a shell would split?   [blocks: fix round for finding C7]  [reversible: costly]
**Why it matters now:** with a space in INSTALL_HOME (or HOME), every registered guard exits 127 in Claude Code's shell, which doesn't block, so the guards are silently off while the install says it succeeded (r7).
**Context:**
- design.md:94-98 fixes the form: the bare absolute path. The merge's `ours` filter (settings.jq:11-13) matches it by prefix.
- ki_safe_dir (common.sh:54-74) accepts any characters.
- core-hooks expects absolute paths (its design.md:373).
**Options:**
  A. Refuse, in the check phase, an INSTALL_HOME whose path holds anything outside `[A-Za-z0-9._/+@-]`. No format change; a user with a spaced HOME can't install until they set INSTALL_HOME elsewhere (it must stay under HOME, so not at all).
  B. Quote the path in the command (`'<path>'`), and teach `ours` both forms. Changes design.md's format and the slimming night's diff.
  C. Defer: fail-open on such paths.
**Recommendation:** B, because A locks out users whose HOME has a space. Confidence: medium.
  What would change it: knowing no user of either kit has such a HOME (then A is simpler). If wrong: B's quoted form shows up in the web kit's `--print-settings` diff.
**Timeline impact:** A none; B about one task more (format, `ours`, tests).
