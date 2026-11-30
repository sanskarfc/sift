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
- **Finder right-click**: *Smart Rename with Sift* and *Sort with Sift*.
- **Rules** written as sentences, plus suggestions after you correct the same thing three times.
- **Duplicates** found by content; extras go to the Trash as one undoable batch.
- **Photos** named by scene and place (offline place lookup), **voice memos** by what was said (on-device speech).
- **`sift` CLI** for scripting: `scan`, `sort`, `undo`, `redo`, `watch`, `search`, `why`.

## How it reads files

All on your Mac:

| Engine | What | Size |
|---|---|---|
| Built-in (default) | Apple Vision OCR, PDFKit, NaturalLanguage, on-device speech | 0 MB extra |
| Apple Intelligence | Apple's on-device foundation model, used automatically on macOS 26 | already on your Mac |
| Sift Model (optional) | Qwen2.5 1.5B via llama.cpp on `127.0.0.1` | 1.1 GB, one-time |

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
