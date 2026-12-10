# core-0-8-0-install: design

## 1. Where the code goes

| file | change | requirement |
|---|---|---|
| `lib/install/rules.sh` | `ki_extra_rules_check <core> <kit> <home> <install home> <codex file> <kit name> [<item>...]`: R4's checks, refusing with the item named | R4 |
| `tools/kit-install.sh` | check phase: the items, `pending/`'s shape; step 5: header items placed, pending copies, `pending/` swapped in; step 7: block items; the summary's Kept wording; the header comment | R2-R9 |
| `lib/adapter.sh` | `INSTALL_EXTRA_RULES\|l\|\|…`, right after `ENABLE_EXCLUDES` (D-2 A) | R1, R13 |
| ADAPTER.md | the key's row, after `INSTALL_CODEX_RULES`; the pending directory in the installer's paragraph | R1, R6 |
| MIGRATION.md | one "New adapter keys" row, after `INSTALL_CODEX_RULES`'s | R13 |
| `tests/mocks/web/kit/adapter.conf` | one added line: `INSTALL_EXTRA_RULES=~/.mock-web-rules/RULES.md\|` | R13 |

## 2. The items (R1-R5)

Check phase, after `INSTALL_RULES`' check (so `RULES` is known): `mapfile -t EXTRA < <(ka_get INSTALL_EXTRA_RULES)`,
then `ki_extra_rules_check`, which expands each target with `ki_expand`, resolves its directory with `_ki_resolve`
(a missing one is resolved through its nearest existing parent), and applies R4 in order, refusing at the first bad
item. Two kits can't collide through this: another kit's file has no line in this kit's manifest, so it is kept,
never overwritten.

Step 5, after the `INSTALL_CLAUDE_DIR` files and before `ki_prune`: for each header item, `{ cat <header>; echo;
cat "$SCRATCH/codex-body"; }` into `$OUT/extra/<n>`, then `place "$OUT/extra/<n>" <target>`. The Codex body is built
once in step 5 now (`ki_block_body codex …`), before the placements, and step 7 reuses the file, so the Codex block and
every header item hold the same body even when `INSTALL_CODEX_RULES` is empty.

Step 7, after the Codex block: for each block item, `ki_put_block <target> "$NAME" "$SCRATCH/codex-body"`, listed
under Installed as `<~ target> (the <kit> block)`.

The prune's "kept" lines are mapped by path: under `~/.claude/agents/` or `~/.claude/skills/` the wording stays "no
longer installed, and edited: remove it yourself"; anywhere else (a header item no longer listed) it is "no longer
installed: remove it yourself" (R5). `ki_prune` itself is unchanged.

## 3. Pending copies (R6-R10)

`place()` (step 5) already maps `ki_place`'s answer. On `kept <dest>`: `rel=${dest#"$HOME"/}`; copy the source to
`$SCRATCH/pending/$rel` (`cp -p`, so a skill's executable bit is kept), then `diff -u --label "<~dest> (yours)" --label
"<~dest> (the kit's)" -- <dest> <src> > $SCRATCH/pending/$rel.diff` (exit 1 is "they differ", 2 is an error: no
diff written, a warning). A `dest` that isn't a regular file (a directory or a dangling link: R18 keeps it too) gets
the copy and no diff. The Kept line becomes `<~ dest>: edited, so not overwritten; the kit's version and a diff:
<~ pending path>.diff`.

After `ki_prune`, the swap: with `$SCRATCH/pending` empty, `rm -rf -- "$CFG/pending"` if it exists; else `mktemp -d
"$CFG/pending.new.XXXXXX"`, copy the tree in, move the old `pending` to `pending.old.XXXXXX`, move the new one in, then
remove the old one. A failure before the move leaves the old `pending/` as it was, and the step fails naming it. Every
path removed is `$CFG/pending` or one of the two temp names next to it, all checked not to be symlinks.

Check phase: `$CFG/pending`, when it exists, must be a directory and not a symlink (R9). `command -v diff` once; missing
→ one warning, copies only.

## State machine

Each kept destination, per install:

| before | ki_place says | after |
|---|---|---|
| no pending copy | kept | pending copy and diff |
| pending copy | kept | a fresh copy and diff (the kit's version may have changed) |
| pending copy | same, updated, new | none |
| pending copy | not placed (no longer installed) | none |

## Authorization

- The installer runs as the user, outside Claude Code (it refuses under `CLAUDECODE`); nothing here changes that.
- R4 keeps every target strictly under `$HOME`, out of `INSTALL_HOME` (replaced each install), out of the kit's config
  dir, and off the files the installer already owns, so an item can't make the installer overwrite one of its own
  files or anything outside the user's home.
- A header item goes through the manifest, so the installer overwrites it only when it is byte-for-byte what it last
  wrote. A block item only ever changes the text between the kit's markers.

## Failure modes

| failure | result |
|---|---|
| a malformed item | refused in the check phase, nothing written |
| `pending` is a file or a symlink | refused in the check phase |
| `diff` missing | copies written, one warning |
| `diff` exits 2 | that file's diff missing, one warning; the copy is written |
| the pending swap fails | the step fails, naming the path; the old `pending/` is as it was or already replaced, never half |
| a header item's target is edited | kept, with its pending copy and diff |
| a block item's markers don't pair up | `ki_put_block`'s existing warning, file untouched |

## Security and privacy

- The pending copies are what the kit would install (rendered prompts and skills), written under the user's own config
  dir with the source's modes. The diff also quotes the user's edited file, under the same dir.
- No target outside `$HOME`; no deletion outside `$CFG/pending` and the prune's existing reach.

## Production actions

None.

## Formal model

None: one process, run by hand. R10 and R11 are property tests.

## Locked edits (the user's, at the check-in before S2)

Recounted against every test file on main at e7f791b:
- `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: one line inserted in each, right after
  line 92 (`ENABLE_EXCLUDES	…`; D-2 A: after line 89, `tests/test-install-keys.sh:80-83` fails): `INSTALL_EXTRA_RULES` (an empty default; the full fixture's demo
  kit doesn't set it). They fail `tests/test-kit-info.sh` until T4 lands, so they go on the stage branch as a `test(T3)`
  commit.
- None else:
  - `tests/test-install.sh` pins the manifest to agents and skills only, and `~/.claude` to its own entries; the
    web mock's new item is a block item under `~/.mock-web-rules/`, which adds no manifest line and nothing in `~/.claude`.
  - Its R29 (`if_files`, `tests/install-fixtures.sh:160`) compares content, mode and link targets, not mtimes, so the
    rebuilt `pending/` keeps it (the diffs have fixed labels).
  - Its Kept checks (`sec_has … Kept 'agents/mw-planner\.md'`) match a substring, which R7 keeps.
  - `tests/test-install-place.sh` tests `ki_place` and `ki_prune`, which don't change.
  - No locked test lists `~/.config/<KIT_NAME>/`, or the mocks' install keys exactly (`tests/test-install-keys.sh` uses
    its own scratch kit).
