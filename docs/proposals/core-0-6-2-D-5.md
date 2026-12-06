### D-5: In a workspace, is a plain `git commit` in a scratch repo that isn't one of kc_repos' (the hook's cwd in it, on a branch named like the base) refused?            [blocks: T2 (one test case per mock file)]  [reversible: yes]
**Why it matters now:** T2's tests can't pin this verdict, because two parts of the spec give opposite answers. Guessing wrong either refuses an agent's harmless scratch commits or allows one the user meant to keep refused.
**Context:**
- R2 (requirements.md): the base check refuses a shape-S line "only when" its repo shares a common dir with one of the run's repos; in a workspace those are what `kc_repos` lists (also design §1(c)).
- requirements.md "Out of scope": such a commit is "still refused (the cwd's repo counts as the run's, as in 0.6.0)".
- On web both agree (refused): the cwd's main checkout is the scratch repo itself. In the workspace mock (`WORKSPACE_REPOS=src/*`), a repo at `<root>/.agent/tmp/scratch` or outside the root isn't in `kc_repos`. 0.6.1 refuses it.
- R9's property allows either answer (shape S, R2's other repo).
**Options:**
  A. Refuse, as 0.6.0: the cwd's own repo always counts as one of the run's repos. Safer; one extra rule.
  B. Allow, as R2 reads: only `kc_repos` count in a workspace. Fewer false refusals; differs from web.
  (C. defer: the tests leave the case unpinned and the implementer picks.)
**Recommendation:** A because it matches web and 0.6.0, and the spec's own Out of scope says so. Confidence: medium.
  What would change it: workspace agents routinely committing in scratch repos under the root.
  If it turns out wrong: a run parks a task on that refusal; one more rule to remove.
**Timeline impact:** none for A, B or C: one test case per file.
