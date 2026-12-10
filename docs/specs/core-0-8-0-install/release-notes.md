# core-0-8-0-install: release notes

The CHANGELOG lines and MIGRATION note for release-0-8-0 (which owns CHANGELOG.md, VERSION, README.md and MIGRATION.md),
the new test files, the user's locked edits and the known limits. Built from requirements.md (R1 to R14), its "Out of
scope" section, and the merged `feat(T2)` and `feat(T4)` commits of this spec, with the wording read from
`tools/kit-install.sh` and `lib/install/rules.sh`.

## CHANGELOG lines

A minor release addition: one new adapter key and a pending directory for kept files. With `INSTALL_EXTRA_RULES` unset
and no kept file, an install is as in 0.7.0.

**New adapter key: `INSTALL_EXTRA_RULES`**
- A list of `<target>|<header>` items, one per other tool's rules file that the installer writes the shared rules into
  (the Codex block's body, even when `INSTALL_CODEX_RULES` is empty). `<target>` is an absolute or `~/` path strictly
  under `$HOME`. The default is empty.
- **Block item** (no header): the kit's marked block goes into the target in step 7, with the user's own text around
  it kept, as for `~/.claude/CLAUDE.md`.
- **Header item** (`@KIT@/...`, a readable file in the kit): the whole file is the header's bytes, one blank line, then
  the rules body. It is placed through the manifest with the agents and skills, so an edited copy is kept. A file
  dropped from the list is never deleted: it is listed under Kept as `<~ path>: no longer installed: remove it
  yourself`, edited or not. A header that doesn't end in a newline gets one, then the blank line.

**New: `~/.config/<KIT_NAME>/pending/`**
- An agent, skill or header file you edited is still kept, and the install now also writes the kit's version of it to
  `~/.config/<KIT_NAME>/pending/<path>` and a unified diff (yours against the kit's) to `<path>.diff` beside it.
- The Kept item reads `<~ path>: edited, so not overwritten; the kit's version and a diff: <~ pending path>.diff`.
  Without a diff it reads `...; the kit's version: <~ pending path>`.
- `pending/` is replaced whole each install, through a sibling directory and a swap: a file no longer kept (it now
  matches, was updated or is no longer installed) has no copy or diff afterwards, and with nothing kept `pending/`
  does not exist.
- If `diff` is not on PATH, the install writes the copies only and warns once: `diff isn't on PATH: <~ pending> holds
  the kit's versions of the kept files, with no diffs`. A `diff` that fails on one file warns for that file.

**New refusals, all in the check phase (nothing is written)**
- An `INSTALL_EXTRA_RULES` item that is malformed (not a target, one bar, then a header or nothing); whose target is
  not an absolute or `~/` path, has an empty, `.` or `..` segment, cannot be resolved, or is not strictly under HOME;
  whose target is one the installer writes itself (`CLAUDE.md`, `settings.json`, the Codex file, `INSTALL_HOME`,
  `INSTALL_BIN`, `~/.config/<KIT_NAME>/`, `~/.claude/agents/`, `~/.claude/skills/`, or inside one); that names the same
  target as another item; whose header is not a readable file inside the kit; a header item whose target exists and
  is not a regular file, or is a symlink; or a block item whose target, its link resolved, is not a readable regular
  file (a dangling link with a missing parent directory included). The message names the item.
- An item whose target is a directory above another item's target (in either order), or equal to or above
  `~/.claude`, `~/.config/<KIT_NAME>`, `INSTALL_HOME`, `INSTALL_BIN` or the Codex file's directory. Paths are
  compared by component, so `~/.loc` or `~/xs01` beside `~/xs01x/R.md` still install.
- `pending/` is now mode 0700, and each pending copy and `.diff` has no group or other permission bits, so a diff
  quoting a private edit isn't readable by others.
- Privacy of `pending/` is checked after the copy: if it can't be made private, the install dies naming the path
  and leaves no readable `pending/`.
- An item whose target is a symlink with a trailing slash in its text (`~/lnk` pointing at `~/.claude/settings.json/`),
  or a resolved target ending in `/`, `/.` or `/..`: the link's resolved path is now compared too, so these no
  longer slip past the checks above. A target below a file the installer writes (`~/.claude/CLAUDE.md/x`,
  `~/.claude/settings.json/x`, below the Codex file) is refused as well.
- A header whose last byte is NUL now gets the blank line (it was treated as ending in a newline).
- An item whose target is the very file the installer writes `~/.claude/CLAUDE.md` or the Codex file through, when
  that is a link (a trailing-slash link, or a chain of links): the path `readlink -f` gives is protected too.
- Pending copies are private from the moment they're written: they are copied into a mode-0700 holder, made private,
  and only then moved into place, so no group- or other-readable `pending.new.*` exists, even if a chmod fails.
- `~/.config/<KIT_NAME>/pending` that exists and is not a plain directory (a file, or a symlink): `<path> isn't a plain
  directory: move it, then install again`.

**Docs**
- `tools/kit-install.sh`'s header comment describes the key, `pending/` and the new refusals. ADAPTER.md has the key's
  row.

## MIGRATION note

MIGRATION.md's "New adapter keys" gets a row for `INSTALL_EXTRA_RULES (0.8.0)`: default `(none)`, layer kit. A kit that
copied the shared rules into another tool's file by hand sets the key (a block item, or a header item for a whole
file) and drops that step. A kit that does not need it changes nothing.

## Test files

New or changed under `tests/` since the stage start (`git diff --name-only 6ee0e351f7eb20f374395bbffb0bfded4cc04695
HEAD -- tests/`, run when this was written, less the two fixture files below):
- `tests/mocks/web/kit/adapter.conf`: one added line, `INSTALL_EXTRA_RULES=~/.mock-web-rules/RULES.md|`, a block item
  outside `~/.claude`.
- `tests/test-install-extra-rules-0-8-0.sh`
- `tests/test-install-pending-0-8-0.sh`
- `tests/test-install-review-0-8-0.sh`
- `tests/test-install-review-r2-0-8-0.sh`
- `tests/test-install-review-r3-0-8-0.sh`
- `tests/test-kit-info-install-extra-rules-0-8-0.sh`

## The user's locked edits

One edit, made at the check-in before this stage (`test(T3)`): a line for `INSTALL_EXTRA_RULES` in each of
`tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`. Every other locked test passes unchanged.

## Known limits

- A header file is copied byte for byte and never rendered: `kit-info render` does not expand anything in it.
- No `kit-info health` or `kit-info tidy` line reports pending copies. They are listed only in the install summary.
- No pending copies for the marked blocks (they are rewritten every install) or for `~/.claude/settings.json` (which
  has its backup).
- Review findings left open, each in the backlog:
  - B-79: a kept file named `X` and one named `X.diff` collide under `pending/`.
  - B-80: a header item changed to a block item for the same target is still listed as "no longer installed".
  - B-81: a target reached through a symlink under HOME gets its copy at `pending//<absolute path>`.
  - B-82: under a HOME with a trailing slash, every `~/` `INSTALL_EXTRA_RULES` item is refused. A fix would loosen a
    refusal, so it needs its own review.
  - B-83: on a case-insensitive filesystem, R4 compares paths as strings; a signal during the swap can leave
    `pending.new.*` or `pending.old.*` behind.
  - B-84: the swap's failure paths have no tests yet. The link-destination protection covers `~/.claude/settings.json`
    as well as CLAUDE.md and the Codex file.
  - B-86: under a setgid TMPDIR, `pending/` is mode 2700 (still owner-only), so the mode-700 check fails there.
