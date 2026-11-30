# Sift

**Your Mac's messy folders, read and filed. Free, open source, and nothing leaves your Mac.**

Sift reads every download, screenshot, scan and voice memo, renames it by what's inside, and files it into a folder beside where it landed.

```
invoice (3).pdf        →  Finance/Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf
IMG_5019.PNG           →  Travel/Indus Airways Boarding Pass BOM-DEL 2026-11-16.PNG
IMG_4100.JPG           →  Finance/Daily Basket Receipt 2026-11-09 ₹1,486.JPG
Screenshot 2026-11-…   →  Screenshots/Screenshot Flight Status 2026-11-13 09.41.png
untitled.txt           →  Personal/Lumen Studio Offer Letter 2027-01-05.txt
```

## What it does

- **Renames by content.** Who it's from, what it is, when, and how much — read from the page, never invented. Legal suffixes and SHOUTING CAPS cleaned up. One predictable order you can change with a template.
- **Shows its work.** Every word in a new name is linked to the box on the page it came from. Hover a word, the box lights up.
- **Sure or silent.** Confident files are filed. Unsure ones wait in the Inbox with the reason ("Two totals found"). Files you named yourself, code, and git repos are left alone.
- **Undo forever.** Per file or per batch, with Redo. Finds files even if you moved them since.
- **Auto-sort** new arrivals in Downloads/Desktop, with a quiet notch toast and an Undo button.
- **Search by meaning** — "flight to delhi", "groceries" — across everything Sift has read.
- **Finder right-click**: *Rename with Sift* and *Sort with Sift*.
- **Rules** written as sentences, plus suggestions after you correct the same thing three times.
- **Duplicates** found by content; extras go to the Trash as one undoable batch.
- **Photos** named by scene and place (offline place lookup), **voice memos** by what was said (on-device speech).
- **Agent-ready**: MCP server and a JSON CLI (`scan`, `apply`, `sort`, `undo`, `redo`, `watch`, `search`, `why`, `read`, `duplicates`, `rules`).

## Built for agents too

Everything Sift does is available to AI agents, on-device:

```sh
claude mcp add sift -- sift mcp        # Claude Code; Codex, Cursor and Claude Desktop in docs/agents.md
sift scan ~/Downloads --json           # a reviewable plan, nothing changes
sift apply plan.json --yes --json      # one undoable batch
```

14 MCP tools (scan, apply, sort, undo, redo, history, search, why, read, inbox, duplicates, trash, rules, status), stable JSON and exit codes for every CLI command, and a review-first plan → apply flow so agents can't move files blindly. Agent changes show up in the app's History and undo there. See [docs/agents.md](docs/agents.md), [llms.txt](llms.txt) and the [Sift skill](skills/sift/SKILL.md).

## How it reads files

All on your Mac:

| Engine | What | Size |
|---|---|---|
| Built-in (default) | Apple Vision OCR, PDFKit, NaturalLanguage, on-device speech | 0 MB extra |
| Apple Intelligence | Apple's on-device foundation model, used automatically on macOS 26 | already on your Mac |
| Sift Model (optional) | Qwen2.5 1.5B via llama.cpp on `127.0.0.1` | 1.1 GB, one-time |

## Install

Download [Sift.dmg](https://github.com/sanskarfc/sift/releases/latest/download/Sift.dmg) (macOS 14+, Apple silicon and Intel), open it, and drag Sift to Applications. A [zip](https://github.com/sanskarfc/sift/releases/latest/download/Sift.zip) is there too.

Sift isn't notarized by Apple yet, so the first launch needs one extra step: right-click Sift → **Open**, or run
`xattr -dr com.apple.quarantine /Applications/Sift.app`.

Command line: `sudo ln -sf /Applications/Sift.app/Contents/MacOS/sift-cli /usr/local/bin/sift` (or use **Settings → Agents → Install Command-Line Tool**).

## Build

Requires macOS 14+ and Xcode 16+ (Swift 6 toolchain).

```sh
git clone https://github.com/sanskarfc/sift.git && cd sift
scripts/package-app          # builds dist/Sift.app
open dist/Sift.app
```

CLI only:

```sh
scripts/toolchain swift build -c release --product sift
.build/release/sift samples ~/Desktop/sift-samples
.build/release/sift scan ~/Desktop/sift-samples
```

Tests: `scripts/check` (or `SIFT_CORE_ONLY=1 scripts/toolchain swift test --skip DumpTests` for the engine alone).

## Design

[DESIGN.md](DESIGN.md) is the source of truth for naming rules, visuals, copy and motion.

## Credits

Place names from [GeoNames](https://www.geonames.org) (CC BY 4.0).

## License

MIT
