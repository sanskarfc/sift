# Changelog

## 0.2.2 — Search in Hindi

### Signed and notarized
- Sift.dmg is now signed with a Developer ID and notarized by Apple: no more Open Anyway in Privacy & Security. The app runs with the hardened runtime. `scripts/package-app` signs with a Developer ID identity when one is in the keychain; `scripts/make-dmg --notarize` notarizes and staples.

### Better search (optional)
- Search and Ask can understand meaning in Hindi and other Indian languages as well as English: Settings › Engine › Search › Better search. One 425 MB download from Sift's own GitHub release (EmbeddingGemma 2 by Google, Apache 2.0, converted for the Mac), checked against a fingerprint built into Sift, kept in `~/Library/Application Support/Sift/Models`, removable at any time. Apple silicon and macOS 15; Intel Macs keep the built-in search.
- After the download Sift prepares the files it has already read (from the index, at low priority, never while it is reading, waiting in Low Power Mode) and switches Search and Ask over in one step when every file is ready. Until then, and after Remove, the built-in English search works exactly as before.
- On the eval (200 queries over 1,500 files, docs/accuracy/2026-12-01-search.md): Hindi, Indian-language and Hinglish Recall@5 0.55 → 0.90, cross-language 0.01 → 0.78, English nDCG@10 0.90 → 0.98; Ask finds a right file for 93 of 200 questions instead of 43 and says Not found to unanswerable ones as often as before. First scan unchanged (−0.2 %).
- `sift search-model status|download|remove` (download and remove need `--yes`); MCP `sift_search_model` shows status only, so agents cannot start a download.
- `sift bench <dir> --search` runs the eval; `scripts/make-model-asset` rebuilds the release asset from pinned upstream files.

## 0.2.1 — Faster, sharper, calmer

### Nicer to use
- One action bar across Review, Cleanup, Tidy, Duplicates and Inbox; results show inline ("7 files sorted · Undo") instead of a card you have to dismiss.
- Cleanup fills in section by section and rows leave the moment you press the button.
- First run: "Try It on Sample Files" is the big button; Return twice gets you to a sorted list.
- Keyboard everywhere: History (arrows, ⌫), Duplicates (↩ keeps this one), Ask (⌘7 focuses the field), Tidy (⌫). ⌘K has one highlight.
- Menu bar: "Undo All" for the latest batch; the search row opens ⌘K.
- VoiceOver labels for search, Review rows, checkboxes, Duplicates and the Rules editor; reading order fixed.
- Consistent type, radii and icon sizes that follow your text size.


### Faster
- Typing in ⌘K and reading a folder keep the main thread freer: the bar no longer recounts the whole library on every key (typing hitches p95 22 → 11 ms).
- Reading a folder is about 3× faster the first time and about 50× faster again when nothing changed (Sift keeps what it read, in the index, under the same privacy rules). Same names as before.
- Duplicates about 6× faster, Cleanup again about 20× faster, indexing after a sort about 5× faster, search about 1.7× faster per keystroke, and the window opens in under 0.2 s. Peak memory while reading is about a third.
- Scrolling a long review list is smooth (main-thread p95 about 21 → 7 ms on 500 files) and the list no longer stalls when a read starts (about 300 → 70 ms). A row's menus and buttons appear once the pointer rests on it, and rows no longer light up as they scroll past a still pointer.
- `scripts/bench` and `scripts/bench-launch` measure all of this on a synthetic corpus (docs/perf).

### Fixed
- Amounts in ₹ and ¥ on photos and scans get their currency right: OCR reads ₹ as ₴, { or a 7/2 glued to the number and ¥ as · or Y, so Sift reads the amount again on its own and uses lakh grouping and the page's currency (OCR accuracy set: amounts 59 % → 96 %, names 40 % → 94 %, docs/accuracy).
- Payment screenshots (UPI, GPay, PhonePe, Paytm, bank apps, Venmo, PayPal, Revolut) are named after who was paid: "Paid to …", "Sent to …", "Received from …", "… को भुगतान किया".
- A ₹ that OCR reads as a clean "$" is caught by re-reading the amount; when the currency still can't be told, the name is held for review instead of guessing.
- Duplicates in the app go beside the copy Sift keeps, as the preview says.
- Dates written day first with a day over 12 ("25/02/2026") are read.
- Faint text in photos (a sign, a label) is read again: a shortcut that skipped OCR when no text was detected missed it.
- Search found nothing for files put back by Undo when they lived under /private (temporary and isolated folders): the index stored such a path two ways and Undo could not find the row to move back.

## 0.2.0 — Ask, Clean up, Tidy

Everything below runs on your Mac. Nothing new goes online.

### Ask and search
- **Ask**: questions about your files, answered three ways. *Computed* (totals, due dates, with the rows used), *Quoted* (word for word), or *Written* by Apple Intelligence or the Sift Model and checked against the passages; an answer with a number, date or name that isn't in your files is set aside and you get the passages instead. Every answer cites file, page, quote and box. "Not found" when your files don't say.
- **Search over everything Sift reads**, sorted or not: full text (SQLite FTS5), meaning, and visual content (query words mapped to Vision's labels). Sorted / Not sorted filter. Optional crawl of your added folders.
- **Find similar** pictures; **Summarise** a document with each sentence linked to its source.
- **⌘K command bar**: files, commands and questions in one bar (⌃⌥S from any app). Bulk rename, move and trash from search results, with a preview and one Undo.
- **Settings → Privacy**: see what the index holds per folder, forget a folder, exclude a folder, erase the index, and switch off index access for agents.

### Cleanup and Tidy
- **Cleanup**, five finders: installers already installed, old screenshots, files not opened in months, largest files, near-identical photos with the best shot kept and the reason shown. Trash or hold in `Cleanup/`. One undoable batch; nothing is automatic.
- **Tidy** groups sibling project folders by shared name (`paper-era-*` → `paper-era/`). Folders move whole; git repositories move as one and are never read or changed inside.
- **Duplicates** now move to a `Duplicates/` folder beside them by default (Trash still available).

### Sorting
- Financial-year folders for tax documents (`Finance/FY 2025-26`; start month from your region or set by you) and a `{fy}` naming token.
- Due dates read from bills, invoices and statements.
- Trip folders (`Travel/Tokyo 2026-11`) and photos by day (`Photos/2026-01-04 Goa`).
- Receipt bundles: a month or year of receipts in one ZIP with a `summary.csv`. Originals stay; Undo trashes the ZIP.
- Rules in plain English with AND conditions, shown back before saving.
- Background sorting while Sift is quit (a LaunchAgent that hands over to the app when it opens).
- iCloud Drive Downloads preset; files still in iCloud are left alone.

### Reading
- Word, Excel, PowerPoint, Pages, Numbers and Keynote.
- Spanish, German, French and Japanese documents; Hindi and Marathi documents with a text layer.

### Mac integration
- Shortcuts / App Intents: Sort Folder, Sort Downloads, Undo Last Sort, Find Files, Ask Sift, Clean Up, Open Sift.
- Focus-aware notifications: no toast or sound during a Focus, one notification for later. Optional sounds.
- Adjustable text size (85–130%).

### Agents
- 20 new commands, each a CLI command and an MCP tool (34 tools in all): `ask`, `summarize`, `similar`, `index`, `index-crawl`, `forget`, `index-erase`, `index-exclude`, `tidy`, `tidy-apply`, `cleanup`, `cleanup-apply`, `duplicates-collect`, `folder-presets`, `bundle-receipts`, `ocr-languages`, `rule-parse`, `rule-add`, `agent`, `version`. `sift commands` lists them.
- Plan items carry `due` and `financial_year`; search hits carry `sorted`; rules carry `also`.
- New error code `index_access_off` when the user has closed the index to agents.

## 0.1.2
- Never trade a meaningful name for a weaker one.
- The disk image opens to a drag-to-Applications window.

## 0.1.1
- Ships as `Sift.dmg`.
- Files you put back are never auto-sorted again; plan changes accept symlinked paths.

## 0.1.0
- First release: content-based names with linked evidence, review-first sorting, Inbox for unsure files, Undo forever, auto-sort with the notch toast, search by meaning, rules, duplicates, Finder services, MCP server and JSON CLI. Universal app (Apple silicon and Intel).
