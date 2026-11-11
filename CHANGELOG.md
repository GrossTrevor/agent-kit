# Changelog

## 0.1.0 (2026-11-11)

The first release, extracted from the web agent kit. With the web kit's adapter, the web kit's own kit-status and
Hawthorne tests pass against it unchanged (237 and 450).

- **Adapter contract** (ADAPTER.md): `kit/adapter.conf`, parsed and never sourced, and an optional `kit/adapter.sh`
  whose functions run in a child bash. Every key has a default; `kit-info` shows each with where it came from.
- **kit-info**: `show`, `get`, `--json`, `health` (PASS/WARN/FAIL lines, the kit's own `kit_health` passed through),
  `credentials <hours>` (OK, EXPIRED, or UNKNOWN when the kit has no check: never a guess), `root`, `repos`,
  `render` for the skill and rule templates, and `forbidden`.
- **kit-status**: moved from the web kit; branch prefix, paths, names, the verify command and its stamp come from the
  adapter. In a multi-repo workspace, `--check`'s git checks say they weren't run.
- **Hawthorne**: moved from the web kit and generalized the same way. The forbidden list is the core's plus the kit's
  `OVERLAY_FORBIDDEN`, and `PROTECTED_PATHS` joins the run's own controls; a kit can only add. A broken entry or an
  unrunnable `GUARD_HOOK` fails closed. Morning actions come from the kit's template. A multi-repo workspace works:
  preflight, base and refs checks, task branches, morning actions and cleanup are per repo.
- **Skills** (`/hawthorne`, `/decide`, status) and **CORE-RULES.md** (truthfulness, decision briefs, unattended runs,
  status), as templates.
- **Tools**: `make-release.sh`, `sync-core.sh` (which pins the release in `core.lock` and reads the kit's adapter with
  the new core), `core-check.sh`.
- **Tests**: contract tests on two mock kits (138), kit-info (118), the release tools (49), and a check that the core
  holds no personal or employer-specific words. They all run in a vendored copy too, which is what sync-core does.
- **AGENTS.md**: the rules for changing the core, here or (never) in a kit's vendored copy.
