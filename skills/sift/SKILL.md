---
name: sift
description: Organize, rename, search and explain files on the user's Mac with Sift (on-device). Use when the user asks to tidy/sort/rename Downloads, Desktop or any folder, find a document by what it is ("my flight to Tokyo", "last electricity bill"), explain a file's name, find duplicates, or undo a previous sort.
---

# Sift

Sift reads files locally and proposes content-based names and folders. Prefer the MCP tools (`sift_*`) when connected; otherwise use the CLI with `--json`.

## Sort a folder

1. `sift scan <folder> --json > /tmp/plan.json` (or `sift_scan`). Nothing changes.
2. Summarize for the user: how many files, where they go, and every `check` item with its `doubts`.
3. Adjust items the user corrected: set `new_name`, `category` or `include` in the plan (or pass `changes` to `sift_apply`).
4. `sift apply /tmp/plan.json --yes --json` (or `sift_apply`). Tell the user the batch id and that `sift undo` reverts it.

Only sort folders the user named. Don't set `include: true` on `check` items unless the user said to decide for them.

## Find a file

`sift search "<what it is>" --json` → paths, kind, sender, amount, snippet. Then `sift why <path> --json` to show the evidence.

## Undo

`sift history --json` to find the batch, `sift undo <batch-id>`. Undo restores old names and folders exactly.

## Rules

`sift rules add '{"section":"names","subject":"from","value":"HDFC Bank Limited","action":"callAs","argument":"HDFC"}'`
`sift rules add '{"section":"routes","subject":"from","value":"Lumen Studio","action":"fileUnder","argument":"Work/Clients/Lumen"}'`

Exit codes: 0 ok, 1 error, 2 usage/no `--yes` when non-interactive, 3 nothing to do, 4 some files skipped.
