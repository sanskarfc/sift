---
name: sift
description: Organize, rename, search, question and clean up files on the user's Mac with Sift (on-device). Use when the user asks to tidy/sort/rename Downloads, Desktop or any folder, find a document by what it is ("my flight to Tokyo", "last electricity bill"), ask something their documents can answer ("how much did I spend at X in November", "when is the bill due"), summarise a document, free up space or clear clutter, group project folders, find duplicates, bundle receipts, or undo a previous sort.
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

## Answer a question from the files

`sift ask "<question>"` (or `sift_ask`) → `text`, `route_label`, `answered`, `citations` (file, page, quote), and `rows`/`totals` for sums. Relay the answer with the file name and quote. If `answered` is false, say Sift couldn't find it; don't answer from memory. `sift summarize <file>` gives a few sentences, each with its source.

Hindi and other Indian-language queries find files by meaning only when Better search is ready (`sift search-model status` → `phase: ready`); otherwise they match words. Don't download it for the user: it is their choice, in Settings › Engine or `sift search-model download --yes` run by them.

If a call fails with `index_access_off`, the user has closed Sift's index to agents (Settings → Privacy). Tell them; don't work around it.

## Clean up

1. `sift cleanup <folder>` (or `sift_cleanup`). Changes nothing. Sections: `installers`, `old_screenshots`, `unopened`, `largest`, `similar_photos`.
2. Show the user what was found with each item's `reason` and the reclaimable size. Never include `largest` items or a `keep: true` photo unless the user picks them.
3. `sift cleanup-apply <paths…> --hold --yes` moves them to `Cleanup/` beside the files; drop `--hold` for the Trash only if the user asked.

Duplicates: `sift duplicates <folder> --json` to show sets, then `sift duplicates-collect <folder> --yes` (extras → `Duplicates/`).

## Tidy project folders

`sift tidy <folder>` proposes groups (`paper-era-api`, `paper-era-web` → `paper-era/`). Show them, then `sift tidy-apply <folder> --groups <name,…> --yes`. Folders move whole; git repositories are never opened.

## Receipts

`sift bundle-receipts <folder> --period 2026-10 --yes` → `Receipts 2026-10.zip` with `summary.csv`. Originals stay.

## Undo

`sift history --json` to find the batch, `sift undo <batch-id>`. Undo restores old names and folders exactly, and works for cleanup, tidy, duplicates and bundles too.

## Rules

Plain English first: `sift rule-parse "anything from Lumen over \$500 goes in Work/Big invoices"` → read `message` back to the user, then `sift rule-add "<same sentence>" --yes`. If `understood` is false, show `nearest` and ask. Structured form:

`sift rules add '{"section":"names","subject":"from","value":"HDFC Bank Limited","action":"callAs","argument":"HDFC"}'`
`sift rules add '{"section":"routes","subject":"from","value":"Lumen Studio","action":"fileUnder","argument":"Work/Clients/Lumen"}'`

`sift commands` lists every command; all take `--json`. Commands that change something need `--yes` when not interactive.

Exit codes: 0 ok, 1 error, 2 usage/no `--yes` when non-interactive, 3 nothing to do, 4 some files skipped.
