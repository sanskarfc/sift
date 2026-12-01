# Sift

**Your Mac's messy folders, read and filed. Free, open source, and nothing leaves your Mac.**

Sift reads every download, screenshot, scan and voice memo, renames it by what's inside, and files it into a folder beside where it landed. Then you can search it, ask questions about it, and clear out the clutter around it.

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
- **Auto-sort** new arrivals in Downloads/Desktop, with a quiet notch toast and an Undo button. Optional background sorting keeps going after you quit Sift. Quiet during a Focus.
- **Ask your files.** "How much did I spend at Daily Basket in November?", "When is the electricity bill due?" Totals are added up from rows you can see, quotes are word for word, and every answer cites the file, page and line. When your files don't say, Sift says so.
- **Search everything Sift has read**, sorted or not: by words (full text), by meaning ("flight to delhi", "groceries") and by what a photo shows. Optional **Better search** (one 425 MB download, Apple silicon) adds meaning in Hindi and other Indian languages: "बिजली का बिल", "bijli ka bill october". Find similar pictures. Summarise a document, each sentence linked to its source.
- **⌘K command bar** for files, commands and questions; ⌃⌥S from any app.
- **Cleanup** finds installers you've already installed, old screenshots, files not opened in months, the largest files, and near-identical photos (keeping the best shot). Send them to the Trash or hold them in a `Cleanup/` folder. One undoable batch; nothing is automatic.
- **Tidy** groups sibling project folders (`paper-era-api`, `paper-era-web` → `paper-era/`). Folders move whole; a git repository moves as one and nothing inside it is opened or changed.
- **Duplicates** found by content; extras move to a `Duplicates/` folder beside them (or the Trash), as one undoable batch.
- **Folders that follow real life**: tax documents by financial year (`Finance/FY 2025-26`; April start for India, January for the US, or your own), trips (`Travel/Tokyo 2026-11`), busy photo days (`Photos/2026-01-04 Goa`), and a month or year of receipts bundled into a ZIP with a `summary.csv`.
- **Reads** PDFs, scans, photos, screenshots, text, Word, Excel, PowerPoint, Pages, Numbers, Keynote, ebooks, voice memos and recordings. Documents in English, Spanish, German, French and Japanese; Hindi and Marathi for digital documents (text layer).
- **Rules in plain English** ("anything from Lumen over $500 goes in Work/Big invoices"), with AND conditions, shown back to you before saving. Plus suggestions after you correct the same thing three times.
- **Finder right-click**: *Rename with Sift* and *Sort with Sift*. **Shortcuts**: Sort Folder, Sort Downloads, Undo Last Sort, Find Files, Ask Sift, Clean Up, Open Sift.
- **Photos** named by scene and place (offline place lookup), **voice memos** by what was said (on-device speech).
- **Private by construction.** Sift goes online only for a download you start (the optional models), from a source it names, checked against a fingerprint built into the app. The search index is one SQLite file on your Mac. Settings → Privacy shows what's in it and lets you forget a folder, exclude one, erase everything, or keep agents out of it.
- **Agent-ready**: an MCP server and a JSON CLI covering all of the above.

## Built for agents too

Everything Sift does is available to AI agents, on-device:

```sh
claude mcp add sift -- sift mcp        # Claude Code; Codex, Cursor and Claude Desktop in docs/agents.md
sift scan ~/Downloads --json           # a reviewable plan, nothing changes
sift apply plan.json --yes --json      # one undoable batch
sift ask "when is the electricity bill due"    # answer + citations (file, page, quote, box)
sift cleanup ~/Downloads               # clutter report, nothing changes
sift commands                          # every registry command
```

34 MCP tools, each also a CLI command with stable JSON and exit codes:

- **Sort**: `scan`, `apply`, `sort`, `undo`, `redo`, `history`, `watch`, `inbox`, `why`, `read`, `status`
- **Ask and search**: `ask`, `summarize`, `search`, `similar`
- **Index and privacy**: `index`, `index-crawl`, `forget`, `index-exclude`, `index-erase`
- **Better search**: `search-model status|download|remove` (download and remove need `--yes`; agents get status only)
- **Clean up**: `cleanup`, `cleanup-apply`, `tidy`, `tidy-apply`, `duplicates`, `duplicates-collect`, `trash`
- **Rules and files**: `rules`, `rule-parse`, `rule-add`, `bundle-receipts`, `folder-presets`, `ocr-languages`
- **System**: `agent install|uninstall|status` (background sorting), `version`, `mcp`

Everything that changes files is review-first (a plan or a report, then an apply) and lands in the app's History as one undoable batch. Agent access to the index can be switched off in Settings → Privacy. See [docs/agents.md](docs/agents.md), [llms.txt](llms.txt) and the [Sift skill](skills/sift/SKILL.md).

## How it reads files

All on your Mac:

| Engine | What | Size |
|---|---|---|
| Built-in (default) | Apple Vision OCR, PDFKit, NaturalLanguage, on-device speech | 0 MB extra |
| Apple Intelligence | Apple's on-device foundation model, used automatically on macOS 26 | already on your Mac |
| Sift Model (optional) | Qwen2.5 1.5B via llama.cpp on `127.0.0.1` | 1.1 GB, one-time |

## Install

Download [Sift.dmg](https://github.com/sanskarfc/sift/releases/latest/download/Sift.dmg) (macOS 14+, Apple silicon and Intel), open it and drag Sift to Applications.

Command line: **Settings → Agents → Install Command-Line Tool**, or `sudo ln -sf /Applications/Sift.app/Contents/MacOS/sift-cli /usr/local/bin/sift`.

<details><summary>macOS says it can't verify Sift?</summary>

Sift isn't notarized by Apple yet. Open **System Settings → Privacy & Security** and click **Open Anyway** next to Sift. You only do this once.
</details>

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

## What's new

[CHANGELOG.md](CHANGELOG.md).

## Design

[DESIGN.md](DESIGN.md) is the source of truth for naming rules, visuals, copy and motion.

## Credits

Place names from [GeoNames](https://www.geonames.org) (CC BY 4.0).

## License

MIT
