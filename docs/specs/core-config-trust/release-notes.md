# core-config-trust: release notes for 0.4.0

The lines this spec adds to CHANGELOG.md at the 0.4.0 release stage (R26). No `## Unreleased` heading goes in
CHANGELOG.md before then.

## Adapter interface
- New adapter key `BASE_BRANCH_FALLBACKS` (default `main master`): the branches `base_branch` tries, in order, when
  neither `BASE_BRANCH` nor `origin/HEAD` names the base.
- New optional adapter.sh function `kit_config_file <path> <config|deny|allow>`: which copy of a repo config or
  policy file the core reads.
- New optional adapter.sh function `kit_test_globs <root>`: test-file globs for a root, added to the protected-test
  globs in force.
- With both functions undefined and the key unset, nothing behaves differently from 0.3.2.

## Approved config and policy files (C-1)
- **A kit can approve a repo's config and policy files** (`kit_config_file`). The core then reads the approved copy
  of each `REPO_CONFIG` file and `allow-commands` file, reads nothing from an unapproved one, and reads a
  `deny-commands` file live plus its approved copy, so a new deny line applies at once and a removed one waits for
  approval. agent-verify refuses to run on an unapproved config file, writing no stamp. A crashing or unknown answer
  refuses: the hooks block, the bash guard refuses every command, the CLIs exit nonzero and `kit-info health` FAILs.

## Base-branch fallbacks (C-20)
- **`base_branch` tries `BASE_BRANCH_FALLBACKS` in order** when neither `BASE_BRANCH` nor `origin/HEAD` names the
  base, so a repo whose base is called something other than `main` or `master` is found without config. An entry
  that isn't a valid branch name is skipped, and `kit-info health` WARNs naming it.

## Repo-derived protected-test globs (C-22)
- **A kit can add protected-test globs per root** (`kit_test_globs`). The test guard adds them to the globs in
  force, the built-in and kit globs or a repo's `PROTECTED_TESTS`, and they only ever add. Exit 3 adds nothing. A
  crash or any other exit protects every file under that root: the test guard refuses every edit there, new files
  included, naming `kit-info health`, and health FAILs for that root.

## Review round 2 (adapter.sh load failures, health coverage)
- **An adapter.sh that stops loading refuses.** An exit, a `set -u` trip or a failed source while a kit function is loaded makes `ka_call` return 99, and when adapter.sh does not load, a function its text defines counts as defined, so the guards refuse instead of reading it as undefined. `kit-info health` FAILs "adapter.sh doesn't load".
- **`kit-info health` probes more.** Run in a linked worktree it also checks the worktree's `kit_test_globs` (a workspace repo's too) and the main checkout's config files.
- **Review round 3 (S2 review).** The probe reads exported and readonly functions, keeps the functions defined before a failed load, and counts a load as clean only after a `KA__LOADED` line, so a kit's own EXIT trap can't hide a failure. `ka_call` returns 99 for a failed load without sourcing again, and an unreadable adapter.sh counts every kit function as defined. A kit's own top-level EXIT trap runs again after a clean load, as in 0.3.2. `kit-info health` prints one line per config or policy file and also checks a workspace repo's linked worktree.
- **Review round 4 (S2 review, adapter.sh probe).** The probe and `ka_call` use `builtin` for `echo`, `declare`, `trap`, `exit` and `shift`, so a kit's functions of those names can't hide a failed load, and a failed source still lists the functions defined before it. `kit-info health` finds its root from a workspace repo's linked worktree outside the workspace directory, and FAILs there as the bash guard refuses.
- **Review round 5 (S2b review).** A kit's own function named `builtin` can no longer reach the core's probe or `ka_call` (the core unsets it after the source), a kit that disables `echo`, `declare`, `trap` or `exit` no longer blinds them (the core re-enables them), `ka_call` runs the kit function without `builtin shift`, and `kit-info health` takes its root from the same scope the bash guard uses, so it FAILs wherever the guard refuses, including below a nested marker in a worktree outside the workspace.
- **Review round 6 (S2b fix-round review).** The probe prints a `KA__LISTED` line after its listing on both failure paths, and a failed load without it counts as unread (`ka_call` returns 99), so a failed load with the sentinel missing gets a refusal (99) from the probe in the cases the tests cover (a kit that disables `builtin`, `unset`, `enable` or `declare` and defines the function in the failed load gets 99; only a `builtin()` that drops `declare` together with a disabled `unset` gets 127) (review fix round: the sentinel is now joined to the listing with `&&`, and `ka_call` runs no `builtin` word on the success path and leaves a kit's `KA__N` alone). Known limits are recorded in ADAPTER.md: a kit can forge the marker lines from its own EXIT trap or a pass-through `builtin`, which gives 0.3.2's answer in the cases the tests cover; a failed load that also disables `echo` refuses. The core re-enables the builtins in the probe child only; a kit's own function runs in a shell whose builtins the kit may have changed. The earlier claim that a kit function named `builtin` can no longer reach the core is narrowed to this: the core unsets it after the source, but a kit that has already disabled `unset` or `enable` is handled by the sentinel (refuse) rather than prevented. `kit-info health` also checks the nested kit.conf root the Hawthorne guard reads (`kc_find_root` of the current directory) when it differs from the roots already checked.
- **Review round 7 (S2d).** The call child clears an inherited `KA__OK`, and the probe now clears it too and reports a kit that writes `KA__OK` at load time, so `ka_call` returns 99 from the parent shell. The limits in ADAPTER.md say what is tighter than 0.3.2 (a failed load that 0.3.2 let through now refuses) and what is not. Two cases are newly looser: a kit that writes `KA__OK` at load time and also keeps a pass-through `builtin()` or `unset()` alive past the source (by `readonly -f`, its own `unset()`, or a disabled `unset`) can answer 0 with no output, and a kit that writes `KA__OK` only in the call and exits 0 from its own EXIT trap also answers 0 with no output; in both the test-file guard passes where 0.3.2 refused (no fix is designed; see docs/proposals/core-config-trust-review-s2d.md). Accepted as 0.4.1 limits (core-config-trust D-11 A). A kit that declares `KA__OK` readonly with no value and exits 0 from its EXIT trap also answers 0 with no output, as before round 7, where 0.3.2 runs the function. Also open: a kit DEBUG trap (0.3.2 is open the same way), a helper that writes `KA__OK` and then exits or fails only in the call (0.3.2's answer), the core's EXIT trap showing in `trap -p EXIT` inside a kit's function, a kit that disables `builtin`, `unset`, `enable` or `declare` (99), a `builtin()` that drops `declare` together with a disabled `unset` (127, not 99), and a clean kit whose own EXIT trap prints the line `KA__LOADED reserved` (99, a refusal).
