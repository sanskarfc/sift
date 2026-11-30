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
| `sift_search {query}` | no | Find files Sift has read, by meaning ("flight to Tokyo") or words |
| `sift_why {path}` | no | Evidence for a name: the text behind each field, page, normalized box, reasons, doubts |
| `sift_read {path}` | no | The text Sift reads from a file (OCR, PDF text) |
| `sift_inbox` | no | Files auto-sort held back as unsure |
| `sift_duplicates {paths}` | no | Identical and near-identical sets with the copy to keep |
| `sift_trash {paths}` | yes | Move files to the Trash as one undoable batch (never deletes) |
| `sift_rules {op, rule?, id?}` | settings | List/add/remove rules (aliases, routes, ignores) |
| `sift_status` | no | Version, data folder, which engines are available |

### Recommended flow

1. `sift_scan` the folder the user named.
2. Show the user what will change, or decide yourself only if they asked you to. `check` items carry a
   specific doubt ("Two totals found") — prefer to ask about those.
3. `sift_apply` with `changes` for anything you or the user adjusted.
4. Report the `batch.id`. `sift_undo` restores everything if the user changes their mind.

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
```

A plan's items are `{path, new_name, category, include, size, modified, file}`. Edit `new_name` (extension
optional), `category` (any relative folder, e.g. `Work/Clients/Lumen`) or `include`. `size`/`modified` let
`apply` refuse files that changed since the scan. `file` is read-only context.

## Isolation

Set `SIFT_DATA_DIR=/some/dir` to give a run its own history, index, inbox and settings (useful for tests
and sandboxes). Without it, the CLI, MCP server and app share `~/Library/Application Support/Sift`.

## Safety guarantees

- Nothing moves until `apply`/`sort` is called; `scan`, `why`, `search`, `read`, `duplicates` are read-only.
- Every change is one batch and is undoable forever, even if the user moved the file afterwards.
- Files are never deleted; "trash" moves to the macOS Trash.
- Git repositories, app bundles and code files are never touched. Names a person typed are kept.
- Name edits can't contain `/` or `:` or start with `.`; categories can't escape the folder (`..`, absolute paths).
