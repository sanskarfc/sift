# Using Sift from an agent

Sift is built to be driven by agents as well as people. Everything the app does is available as
**MCP tools** (`sift mcp`) and as a **CLI with stable JSON** (`sift … --json`). Both share the app's history,
so anything an agent does shows up in the app's History and can be undone there, and vice versa.

Everything runs on the Mac. No file content leaves the machine.

## Install

```sh
# From the app bundle
sudo ln -sf /Applications/Sift.app/Contents/MacOS/sift-cli /usr/local/bin/sift
# Or from source
scripts/toolchain swift build -c release --product sift && cp .build/release/sift /usr/local/bin/
```

## Connect over MCP

| Client | Setup |
|---|---|
| Claude Code | `claude mcp add sift -- sift mcp` |
| Codex | `~/.codex/config.toml`: `[mcp_servers.sift]` `command = "sift"` `args = ["mcp"]` |
| Cursor | `.cursor/mcp.json`: `{"mcpServers": {"sift": {"command": "sift", "args": ["mcp"]}}}` |
| Claude Desktop | `claude_desktop_config.json`: `{"mcpServers": {"sift": {"command": "/usr/local/bin/sift", "args": ["mcp"]}}}` |

### Tools

| Tool | Changes files? | What it does |
|---|---|---|
| `sift_scan {paths}` | no | Read files/folders; returns `plan_id` and one item per file: `new_name`, `destination`, `category`, `kind`, `band` (`sure`/`check`/`left_alone`), `doubts`, `reasons`, `who`/`what`/`date`/`amount`/`place` |
| `sift_apply {plan_id, changes?, include_all?}` | yes | Apply a plan. `changes: [{path, new_name?, category?, include?}]` edits items first. Skips files changed since the scan. Returns a `batch` with an `id` |
| `sift_sort {paths}` | yes | Scan + apply only the `sure` files in one step; returns what it left alone |
| `sift_undo {batch_id?}` / `sift_redo {batch_id?}` | yes | Put a batch back exactly (old names, old folders) / re-apply it |
| `sift_history {limit?}` | no | Batches, newest first |
| `sift_search {query}` | no | Find files Sift has read, sorted or not, by words (full text), meaning ("flight to Tokyo") or what a photo shows. Hits carry `sorted` |
| `sift_why {path}` | no | Evidence for a name: the text behind each field, page, normalized box, reasons, doubts |
| `sift_read {path}` | no | The text Sift reads from a file (OCR, PDF text) |
| `sift_inbox` | no | Files auto-sort held back as unsure |
| `sift_duplicates {paths}` | no | Identical and near-identical sets with the copy to keep |
| `sift_trash {paths}` | yes | Move files to the Trash as one undoable batch (never deletes) |
| `sift_rules {op, rule?, id?}` | settings | List/add/remove rules (aliases, routes, ignores) |
| `sift_status` | no | Version, data folder, which engines are available |

Added in 0.2.0 (35 tools in all, with `sift_search_model` from the next release). Each is also a CLI command: `sift_index_crawl` ↔ `sift index-crawl`.

| Tool | Changes files? | What it does |
|---|---|---|
| `sift_ask {question}` | no | Answer from the user's files. Returns `text`, `route` (`computed`/`quoted`/`generated`/`none`), `route_label`, `answered`, `citations: [{path, name, page, quote, box, field}]`, and for totals `rows` and `totals` per currency. `answered: false` means the files don't say; don't guess for it |
| `sift_summarize {path, sentences?}` | no | A few sentences, each with a `source` citation. `route` is `extractive` or `generated` |
| `sift_similar {path, limit?}` | no | Pictures that look like this one |
| `sift_index` | no | What the index holds: files, sorted/seen, passages, bytes, per-folder counts, exclusions |
| `sift_index_crawl {folders?}` | index only | Read folders into the index and wait. Never moves files |
| `sift_forget {path}` | index only | Remove a file or folder from the index. Files untouched |
| `sift_index_exclude {folder, undo?}` | index only | Never index a folder (and forget it); `undo: true` includes it again |
| `sift_index_erase` | index only | Erase the whole index. Files untouched |
| `sift_cleanup {paths, only?, months?, top?}` | no | Clutter report in sections: `installers`, `old_screenshots`, `unopened`, `largest`, `similar_photos` (`keep` marks the best shot). Each item has `path`, `size`, `reason`, `include` |
| `sift_cleanup_apply {paths, hold?}` | yes | Move chosen files to the Trash, or with `hold: true` into `Cleanup/` beside them. One batch |
| `sift_tidy {folder}` | no | Propose grouping sibling folders by shared name prefix. Members carry `is_repository` |
| `sift_tidy_apply {folder, plan?, groups?}` | yes | Move groups into their folders as one batch. Folders move whole; nothing inside changes |
| `sift_duplicates_collect {paths, trash?}` | yes | Move extra copies into `Duplicates/` beside them (or the Trash). One batch |
| `sift_bundle_receipts {folder, period, kinds?}` | yes | `Receipts 2026-10.zip` with a `summary.csv` inside. `period` is `2026-10` or `2026`. Originals stay; undo trashes the ZIP |
| `sift_rule_parse {text}` | no | Turn a sentence into a rule: `understood`, `message` (the rule read back), `rule`, `nearest` |
| `sift_rule_add {text}` | settings | Save a sentence rule, only if fully understood (else error `not_understood`) |
| `sift_folder_presets` | no | Suggested folders (Downloads, Desktop, Documents, iCloud Drive Downloads) and whether each exists |
| `sift_ocr_languages` | no | OCR languages this Mac supports and text-layer languages (`en es de fr ja hi mr`) |
| `sift_agent {action, app?}` | system | Background sorting while the app is closed: `install`, `uninstall`, `status` |
| `sift_version` | no | Sift's version |
| `sift_search_model` | no | Better search (optional multilingual search model): `phase` (`off`, `downloading`, `preparing`, `ready`, …), `download_bytes`, `prepared`/`total`, `disk_bytes`, `source`, `sha256`. Status only: agents cannot download or remove it. The CLI `sift search-model download|remove --yes` is for the person |

### Recommended flow

1. `sift_scan` the folder the user named.
2. Show the user what will change, or decide yourself only if they asked you to. `check` items carry a
   specific doubt ("Two totals found") — prefer to ask about those.
3. `sift_apply` with `changes` for anything you or the user adjusted.
4. Report the `batch.id`. `sift_undo` restores everything if the user changes their mind.

Cleanup and Tidy follow the same shape: `sift_cleanup` / `sift_tidy` return a report and change nothing; show it,
then pass the chosen paths or groups to `sift_cleanup_apply` / `sift_tidy_apply`. `largest` items are never
preselected. Prefer `hold: true` unless the user asked for the Trash.

For questions, call `sift_ask` and relay `text` with its citations. Quote the `quote` and name the file; if
`answered` is false, say Sift couldn't find it rather than answering from memory.

### Index access

The user can turn off agent access to the index (Settings → Privacy). Then `sift_ask`, `sift_summarize`,
`sift_similar`, `sift_search`, `sift_read` (and CLI `search`/`read` with `--json`) fail with code
`index_access_off`. Tell the user; don't work around it by reading files another way.

## CLI with JSON

Every command accepts `--json`. Data goes to stdout; errors go to stderr as `{"error": "...", "code": "..."}`.

| Exit code | Meaning |
|---|---|
| 0 | ok |
| 1 | error |
| 2 | usage error, or a change was requested without `--yes` while not interactive |
| 3 | nothing to do (nothing to sort, undo, or match) |
| 4 | done, but some files were skipped |

```sh
sift scan ~/Downloads --json > plan.json          # a reviewable plan; nothing changes
jq '(.items[] | select(.file.original_name == "invoice.pdf") | .new_name) = "Nimbus October.pdf"' plan.json > edited.json
sift apply edited.json --yes --json               # {"batch": {"id": …}, "moved": 6, "skipped": []}
sift undo --json                                  # {"batch": {...}, "problems": []} — same shape as MCP sift_undo
sift search "electricity bill" --json
sift why ~/Downloads/Finance/Nimbus*.pdf --json
sift watch ~/Downloads --json                     # one JSON line per burst of arrivals

sift ask "how much did I spend at Daily Basket in November"   # {"text": "₹1,486 across 1 receipt…", "route": "computed", "citations": […], "rows": […]}
sift summarize ~/Downloads/Finance/Brightwave*.pdf --sentences 2
sift similar ~/Pictures/IMG_4471.jpg --limit 5
sift index                                        # what Sift has read, per folder
sift index-crawl ~/Documents                      # read a folder into the index; moves nothing
sift index-exclude ~/Documents/Private --yes      # --undo to include it again
sift forget ~/Documents/Old --yes

sift cleanup ~/Downloads --only installers,similar_photos --months 6 --top 20
sift cleanup-apply ~/Downloads/old.dmg ~/Downloads/IMG_4472.jpg --hold --yes
sift tidy ~/Desktop                               # proposed groups; nothing changes
sift tidy-apply ~/Desktop --groups paper-era --yes     # or --plan edited.json
sift duplicates-collect ~/Downloads --yes         # extras → Downloads/Duplicates (--trash for the Trash)
sift bundle-receipts ~/Downloads --period 2026-10 --yes

sift rule-parse "anything from Lumen over \$500 goes in Work/Big invoices"
sift rule-add "anything from Lumen over \$500 goes in Work/Big invoices" --yes
sift agent install --yes                          # sort while Sift is closed; `uninstall`, `status`
sift commands --json                              # [{name, summary, mutates}] for the commands above
```

The commands from `ask` onward always print JSON. Those that change something (`mutates: true` in
`sift commands --json`) need `--yes` when stdin is not a terminal, otherwise they exit 2
(`sift agent status` is read-only and doesn't).

A plan's items are `{path, new_name, category, include, size, modified, file}`. Edit `new_name` (extension
optional), `category` (any relative folder, e.g. `Work/Clients/Lumen`) or `include`. `size`/`modified` let
`apply` refuse files that changed since the scan. `file` is read-only context; since 0.2.0 it includes `due`
(yyyy-MM-dd, for bills, invoices and statements) and `financial_year` ("FY 2025-26") when Sift read them.

## Isolation

Set `SIFT_DATA_DIR=/some/dir` to give a run its own history, index, inbox and settings (useful for tests
and sandboxes). Without it, the CLI, MCP server and app share `~/Library/Application Support/Sift`.

## Safety guarantees

- Nothing moves until an apply (`apply`, `sort`, `cleanup-apply`, `tidy-apply`, `duplicates-collect`, `trash`) is called; `scan`, `why`, `search`, `read`, `ask`, `summarize`, `similar`, `duplicates`, `cleanup`, `tidy`, `rule-parse` are read-only.
- Every change is one batch and is undoable forever, even if the user moved the file afterwards.
- Files are never deleted; "trash" moves to the macOS Trash, and Cleanup can hold files in `Cleanup/` instead.
- Tidy moves folders whole. It never reads or changes anything inside a git repository, package or bundle.
- Index commands (`forget`, `index-exclude`, `index-erase`) change only Sift's index, never the user's files.
- Ask answers only from files Sift has read and always cites them; `answered` is false when there is nothing to cite.
- Git repositories, app bundles and code files are never touched. Names a person typed are kept.
- Name edits can't contain `/` or `:` or start with `.`; categories can't escape the folder (`..`, absolute paths).
