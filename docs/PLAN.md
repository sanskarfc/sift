# Sift plan: File Florist parity and beyond

Status as of 0.1.0. Decisions here are final unless a spike gate (marked **Gate**) fails; each gate names its fallback.
Principles from DESIGN.md still rule: show the evidence, nothing moves without review or Undo, sure or silent, never delete.

## 1. Parity matrix

Status: **have** / **partial** / **missing**. WS = owning workstream. Wave = release (2 = 0.2.0, 3 = 0.3.0).

### Smart Rename

| File Florist feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Reads PDFs, scans, phone photos, screenshots, photos, recordings | have | Add Office (xlsx, pptx) and iWork (pages, numbers, key) reading; PDF reads all pages for the index (first 3 for naming) | W2 | 2 |
| Own trained model, 14 doc types, English + Hindi | partial (heuristics, 16 kinds) | Ship a Core ML text classifier as a second voter beside the heuristics, never instead of them (2d). Claim "trained on-device model, 16 types" only if it passes its gate | W2 | 3 |
| Sender / amount / date | have | Add `due` date (bills, invoices) for Upcoming | W2 | 2 |
| Rename from Finder right-click | have (Services) | Keep Services; add Finder Sync menu (Rename, Sort, Why, Undo) | W3 | 3 |
| Explains why | have, better | Linked evidence boxes stay our lead feature; every new feature (Ask, Tidy, Cleanup) must state its reason too | all | 2 |
| Names photos from Calendar and Contacts events | missing | EventKit only: match capture time to a calendar event (the Birthdays calendar already carries Contacts birthdays), so no Contacts permission. Opt-in; evidence reads "Calendar: Priya's Wedding" | W2 | 3 |
| Naming preferences incl. date placement, rules | have | Add `{fy}` and `{event}` tokens | W2 | 2 |
| Reads English, Japanese, Spanish, German | partial (OCR auto-detects; analysis is English-only) | Per-language lexicons for kind words, month names, date and amount formats (`1.234,56 €`, `令和`, `¥`): en, es, de, ja, fr | W2 | 2 |
| Reads Hindi, Marathi | missing | Three steps. (1) Wave 2: Devanagari text layers (digital PDFs, text, Office) fully supported: Hindi/Marathi lexicon, Devanagari digits, ₹. Bilingual scans still yield sender/amount/date from Latin text. (2) OCR languages come from `supportedRecognitionLanguages()` at runtime, so a macOS that adds Devanagari is picked up with no release. (3) Wave 3: optional "Indic Scan Pack" download (Tesseract CLI + hin/mar data, about 15 MB, run as a subprocess, boxes feed evidence), same pattern as the Sift Model. **Gate:** under 85% character accuracy on 20 sample scans means we don't ship the pack and say "digital Hindi documents" honestly | W2 | 2, 3 |

### Smart Sorting

| Feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Sort whole folders in one click, names proposed first | have | — | — | — |
| Auto-sorts new files even when the app is closed | partial (app must run) | LaunchAgent, on demand (2b) | W3 | 2 |
| Sort from Finder right-click | have | As Rename above | W3 | 3 |
| Sorting rules in plain English | partial (sentence builder) | Free-text field ("anything from Lumen over $500 goes in Work/Big invoices") parsed deterministically into the structured rule, model-assisted when available; always shows the parsed rule before saving. Rules gain AND conditions (`also:`) | W2 engine, W4 UI | 2 |
| Learns where files belong from your actions | partial (suggests after 3 corrections) | Also count Finder moves of sorted files as corrections; add "files like this live in X" suggestions by similarity to a folder's contents. Suggestions only, never silent | W2 | 3 |
| Organises Mail attachments | missing | Mail Downloads as a copy-in source: Sift copies into Downloads/<Category>, never mutates Mail's container; hash dedupe; Undo trashes the copy. Needs the "data from other apps" consent; explain before asking | W2 | 3 |
| Organises iCloud Drive Downloads | missing | One-click folder preset in Folders settings and onboarding | W2 engine, W4 UI | 2 |
| Imports, renames, sorts photos/videos from camera cards | missing | Detect DCIM volumes; toast "Import 214 photos from EOS_DIGITAL"; copy only (card untouched) into `~/Pictures/Sift Imports/<day> <place>/`; ledger skips already-imported files | W2 engine, W4 UI | 3 |
| Collects duplicates into a Duplicates folder without deleting | partial (Trash) | Default becomes "Move extras to `Duplicates/`" beside them, one undoable batch; Trash stays as the second option | W2 | 2 |
| Leaves code projects and apps untouched | have | — | — | — |
| Leaves iCloud-only files untouched | partial (spec says so; untested) | Check `ubiquitousItemDownloadingStatus`; never trigger a download; test with a dataless fixture | W2 | 2 |
| Shortcuts: Sort Folder, Sort Downloads, Find Files | missing | App Intents in the main app: those three plus Ask Sift, Rename File, Undo Last Sort, Tidy Folder | W3 | 2 |
| *Owner ask:* Tidy folders (group `paper-era-*`, `supahealth-*`) | missing | `FolderTidy`: clusters sibling folders by shared name prefix (split on `-`, `_`, space, camelCase), 2+ members; proposes "Group 4 folders into paper-era/". Folders move whole, contents and names untouched, git repos move as a unit, review-first, one undoable batch. Model-suggested semantic groups appear as Check, never preselected | W2 engine, W4 UI | 2 |

### Smart Search

| Feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Search by meaning, type, date | have (sorted files only) | Index everything Sift reads (2g), SQLite + FTS5 + chunk vectors. Meaning in Hindi and Indian languages: optional Better search download (EmbeddingGemma 2, Core ML, 425 MB, Apple silicon), passed its gates (docs/accuracy/2026-12-01-search.md) | W1 | 2 |
| Search by visual content | partial (scene labels) | Query words map to Vision's label vocabulary by embedding neighbours; OCR text on photos; "Find similar" by feature print. No CLIP download (size, licence). The one model download is Better search (text only, opt-in, pinned GitHub release asset, Apache 2.0); its EmbeddingGemma 2 image encoder shares the text space and is the route to visual search later, as an explicit `Update` on the same card | W1 | 2 |
| Ask questions, verify answers against documents | missing | Ask (2c): every answer cites files, pages and boxes; computed answers show their rows | W1 engine, W4 UI | 2 |
| Find moments inside videos and recordings | missing | Timestamped transcripts + frame labels/OCR (2e); results open at the timestamp | W1 engine, W4 UI | 3 |
| ⌘K command bar | partial (global search panel) | One bar: files, commands (Sort Downloads, Undo, Tidy Desktop, Find duplicates), and questions routed to Ask. ⌘K in app, global hotkey outside | W4 | 2 |
| Preview bulk operations, undo together | have (review + batch undo) | Extend to multi-select in search/browser: bulk rename, move, trash with preview, one batch | W4 | 2 |
| Browser/viewer, Quick Look, keyboard nav | have | — | — | — |
| Summarise documents | missing | Apple Intelligence or Sift Model when present; extractive fallback (top sentences) so it always works. Summary sentences link to their source passage | W1 engine, W4 UI | 2 |
| Translate documents | missing | Apple Translation framework hosted in the app (macOS 15+); hidden on 14 unless Sift Model is on | W4 (W1 supplies text) | 3 |
| Open file in Finder | have | — | — | — |
| *Owner ask:* search over everything Sift reads | missing | Same index; a filter chip distinguishes Sorted / Not sorted | W1 | 2 |

### Document Intelligence

| Feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Sender / amount / date; currencies $, ₹, €, £ | have (also ¥, A$, C$, S$, AED) | Add European number format and AccuracyTests per currency | W2 | 2 |
| Tax documents by financial year | missing | `financialYearStart` (default from region: IN Apr, US Jan, UK Apr, AU Jul); tax docs file under `Finance/FY 2025-26/`; option to apply to all Finance | W2 | 2 |
| Bundle monthly/yearly receipts into ZIPs | missing | `Receipts 2026-10.zip` plus a `summary.csv` inside (date, sender, amount, currency, file): better than a bare ZIP. Originals stay; Undo trashes the ZIP | W2 engine, W4 UI | 2 |
| Group travel tickets and bookings | missing | Trips: cluster Travel docs by date window + destination into `Travel/Tokyo 2026-11/` | W2 | 2 |
| Group study notes, documents | missing | Topic groups by embedding clusters + shared title tokens; always a suggestion to review | W2 (reads W1 index) | 3 |
| Organise photos into days | missing | `Photos/2026-01-04 Goa/`; on by default for 6+ photos in a day | W2 | 2 |

### Smart Cleanup (all review-first; action is Trash or a `Cleanup/` hold folder, one undoable batch; nothing automatic)

| Feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Installers already installed | missing | Match dmg/pkg/zip to an installed app by name and version | W2 engine, W4 UI | 2 |
| Old forgotten screenshots | missing | Older than 30 days and not opened since (`kMDItemLastUsedDate`) | W2, W4 | 2 |
| Files not opened in months | missing | Last-used date, threshold setting (default 6 months) | W2, W4 | 2 |
| Largest files | missing | Top N by size with reclaimable total | W2, W4 | 2 |
| Near-identical photos with best shot | partial (near-dupes, simple rank) | Best shot by sharpness, face capture quality, resolution; reason shown ("Sharpest, eyes open") | W2, W4 | 2 |

### Native

| Feature | Status | Decision | WS | Wave |
|---|---|---|---|---|
| Dynamic notch notifications | have | The background agent shows the same toast | W3 | 2 |
| Quiet under Focus | missing | Focus on: no toast, no sound, one passive system notification (macOS applies Focus rules to it). Focus status unavailable or denied: toast without sound | W3 | 2 |
| Optional water-drop sounds | partial (`playSound` flag) | Three soft sounds (filed, held, undo) synthesised in code, off by default. No water theme | W3 | 2 |
| Widgets (pond / upcoming activity) | missing | Today (filed today, waiting in Inbox), Inbox list, Upcoming (bills due, flights, bookings in the next 14 days). No pond: principle 4, no mascot | W3 (data from W1/W2) | 3 |
| Menu bar when window closed | have | — | — | — |
| Indicators on sorted files in Finder | partial (Finder tags) | Finder Sync badges (sorted, waiting) in watched folders; tags remain the fallback and cover iCloud-managed folders where badges can't draw | W3 | 3 |
| Icon styles (default, dark, tinted, clear) | missing | macOS 26: layered `.icon` compiled by Xcode 26 so the system renders all four. macOS 14/15: in-app picker sets the running Dock icon | W4 art, W3 packaging | 3 |
| Keyboard navigation | have | New panes must meet DESIGN §6 | W4 | 2 |
| Adjustable text size | partial (`@ScaledMetric`) | Settings → Appearance text size, 85–130% | W4 | 2 |
| VoiceOver | partial (spec'd; unaudited) | Audit every pane against DESIGN §6 with Accessibility Inspector; fix | W4 | 3 |
| Seasonal interface | missing | Deliberately smaller: opt-in "Seasonal accent" (four palettes, hemisphere-aware), default off, no illustrations. Principle 4 keeps one accent by default | W4 | 3 |
| Localized en, ja, hi, es, de | missing | All five (2f). Folder names stay as the user has them; new installs may pick localized folder names in onboarding | W4 | 3 |

**Won't do:** pond widget and water theme (principle 4); automatic deletion of anything; a CLIP-style image model download (for now; Better search's model may grow an image encoder later, by an explicit update); Contacts permission (EventKit covers it). Notarization: done in 0.2.2 (Developer ID; `scripts/make-dmg --notarize`).

## 2. Architecture decisions

**(a) Extensions: keep SwiftPM, add an XcodeGen project for the app bundle.** `swift build` cannot produce `.appex` bundles, App Intents metadata, or compile a layered icon, so the shipping app moves to `xcodebuild`. `project.yml` is committed; the `.xcodeproj` is generated (`brew install xcodegen`) and stays gitignored. Targets: `Sift` (compiles `Sources/SiftApp`, links the local package product `SiftCore`, embeds `sift-cli`), `SiftFinder` (Finder Sync), `SiftWidgets` (WidgetKit). SwiftPM remains the source of truth for the engine, CLI, tests and CI, and `swift build` of `SiftApp` keeps working for fast iteration. Signing stays ad hoc (`CODE_SIGN_IDENTITY=-`). **No App Group**: it needs a team ID, and macOS 15 prompts on group containers it can't verify. Data stays in `~/Library/Application Support/Sift`. The app, CLI and agent are unsandboxed and use it directly. The two extensions must be sandboxed, so each gets `com.apple.security.temporary-exception.files.home-relative-path.read-only` for `/Library/Application Support/Sift/shared/` only; the app writes two small snapshots there (`badges.json`: path → state for watched folders; `widget.json`: counts, inbox, upcoming). Extensions never see the index and never write; they act by opening `sift://` URLs (scheme already registered). App Intents live in the main app target and call SiftCore in-process. **Gate (W3 day 1, on this Mac and on a quarantined copy opened via Open Anyway):** ad-hoc Finder Sync appears in `pluginkit -m` and draws a badge; the widget appears in the gallery; intents appear in Shortcuts. Fallback per piece: badges stay as Finder tags + Services; widgets wait for a Developer ID (tell the owner it costs $99/year); Shortcuts fall back to documented `sift` CLI shell actions. Known ad-hoc cost, documented in release notes: macOS re-asks for folder access after each update.

**(b) Background sorting: a plain per-user LaunchAgent, launched on demand, running the app binary headless.** `~/Library/LaunchAgents/dev.sift.agent.plist` with `WatchPaths` = auto-sort folders and `RunAtLoad`, running `Sift.app/Contents/MacOS/Sift --agent`. It drains new arrivals through `AutoSorter`, shows the notch toast, and exits after 30 s of quiet, so nothing idles in memory. Running the bundle's own executable (not `sift-cli`) means it carries the app's identity: the folder permissions the user already granted apply, and Login Items shows "Sift". A `watcher.lock` (flock) in the data dir guarantees one sorter: if the app is open it holds the lock and the agent exits at once. Chosen over `SMAppService` because that ties registration to a stable signature (ours changes every build), fails opaquely, and can't be driven from the CLI; a plain plist is inspectable and removable. `sift agent install|uninstall|status` and a Settings toggle manage it; the plist is rewritten when watched folders change. "Open at login" keeps using `SMAppService.mainApp`.

**(c) Ask: retrieval first, arithmetic done by code, generation optional and checked.** Pipeline: parse the question (dates, kinds, senders, intent: total / count / when / which / open) → hybrid retrieval over the index (FTS5 BM25 + chunk vectors, filtered by parsed fields) → answer by the cheapest reliable route. *Computed*: totals, counts, latest/earliest, lists come from `Analysis` fields with code, grouped by currency, and return the rows used. *Quoted*: the best passages, verbatim. *Generated*: only when Apple Intelligence (macOS 26, `#available`) or the Sift Model is on, constrained to retrieved passages, then verified: every number, date and name in the answer must occur in a cited passage or the answer drops to Quoted. Every answer carries citations `{path, page, quote, box}` reusing the evidence model, plus a label saying which route produced it. No retrieval hit means "I couldn't find that in your files", never a guess. One engine call (`Ask.answer`) serves the app, `sift ask`, MCP `sift_ask` and the Ask Sift shortcut.

**(d) Doc-type model: classifier as a second voter; heuristics stay.** Heuristics give the evidence phrase and the "why", which a classifier cannot, and they are already tested. A classifier trained only on generated text can be confidently wrong on real paper. So: `scripts/train-classifier` generates a corpus (templates + `Samples` + local-model paraphrases; en, hi, es, de, ja; all kinds), trains a Create ML `MLTextClassifier` (maxEnt, well under 1 MB), and commits the compiled `.mlmodelc` as a SiftCore resource loaded with `NLModel`. Use: break ties when heuristic scores are close, classify when heuristics find nothing, and cap confidence at Check with a stated doubt ("Reads like a receipt or an invoice") when the two disagree. **Gate:** no AccuracyTests regression and at least +3 points kind accuracy on a held-out set of 150 hand-written (not generated) documents; otherwise it does not ship and the marketing line stays "16 document types".

**(e) Moments: timestamped chunks in the same index.** Audio and video audio tracks: `SFSpeechRecognizer` on-device with segment timestamps (macOS 14+), `SpeechAnalyzer` behind `#available(macOS 26)` for long files. Video frames: one sample per 5 s (cap 240), `VNClassifyImageRequest` labels plus OCR for slides and screen recordings, consecutive identical frames merged. Each becomes a chunk row with `t0/t1`, searchable like a page. Hits return `moment {start, end, text}`; the app opens the player at `start`. Moment indexing is lazy and background (idle, on power, cancellable, 2 h per file cap), separate from naming, which keeps its 10-minute transcript limit so scans stay fast.

**(f) Localization: `.lproj` + `Localizable.strings`, not String Catalogs.** `swift build` does not compile `.xcstrings`; `.strings` works identically under SwiftPM and Xcode. `Package.swift` gets `defaultLocalization: "en"`; strings live in `Sources/SiftApp/Resources/<lang>.lproj` and `Sources/SiftCore/Resources/<lang>.lproj` (doubts, reasons, kind labels), reached through one helper `L("key")` that picks `Bundle.module` or `Bundle.main`. English keys are extracted once by W4; ja, hi, es, de are translated by agents with a glossary (Inbox, Sure, Check, Left Alone are fixed terms) and a pseudo-locale test that fails on any hard-coded string or truncation. Generated file names keep their language-neutral shape (ISO dates); kind words in names follow the document's language only if the user turns that on.

**(g) Index everything, locally, with visible limits.** `index.sqlite` (system SQLite, FTS5) replaces `index.json`, migrated on first open: `files` (path, size, mtime, state sorted/seen/held, analysis JSON), `chunks` (file, page or t0/t1, text, vector blob), FTS5 over chunks; vector search is brute force with Accelerate, fine to about 200k chunks. A file enters the index whenever Sift reads it (scan, auto-sort, Finder service, agent), sorted or not, plus an opt-in low-priority crawl of the folders the user added. Scope is only those folders; never inside git repos, bundles, hidden files, ignore-rule matches or iCloud-only files. Full text is stored (cap 200k characters per file) because Ask needs it; thumbnails are not. Privacy: file mode 0600, nothing leaves the Mac, Settings → Privacy shows what is indexed (counts per folder) with Forget file / Forget folder / Erase index, a per-folder "Don't index" switch, and a switch for agent access to the index (`sift_search`, `sift_ask`, `sift_read`), default on as today.

## 3. Workstreams

**Every workstream uses its own git worktree and branch** (`ws/w1-intelligence`, …): SwiftPM holds a build lock per checkout, so a shared checkout cannot build in parallel. Rebase on `main` after every merged task; small PRs; `scripts/check` green before merge. A file has exactly one owner; needing a change in someone else's file means asking that owner, not editing it.

### W0 Contracts (one agent, serial, merged before anyone branches)

1. `Package.swift`: `defaultLocalization`, `Resources` dirs for SiftCore and SiftApp, link `sqlite3`.
2. Settings split: `Settings.intelligence / sorting / system / appearance`, each a Codable struct with defaults in its own file (`Settings+Intelligence.swift` …) owned by W1 / W2 / W3 / W4. Existing keys keep decoding.
3. Command registry: `AgentCommand {name, summary, schema, mutates, run}`; CLI `main.swift` and `MCP.swift` fall through to `AgentCommands.all`, assembled from `Commands+Intelligence.swift` (W1), `Commands+Sorting.swift` (W2), `Commands+System.swift` (W3). After this, nobody edits `main.swift`, `MCP.swift` or `AgentAPI.swift` except to fix bugs.
4. Hooks: `Scanner.propose` calls `SearchIndex.shared.observe(extraction, analysis, url)` (stub; W1 fills). `Batch.Origin` gains `agent, shortcut, tidy, cleanup, bundle, cardImport`. `Move` gains `kind: move | copy | create` and directory support in `Library` (W2 finishes behaviour).
5. App seams: `Pane` gains `.ask, .cleanup, .tidy`; `Sources/SiftApp/System/SystemHooks.swift` with `start(model:)`, `notify(_:)`, called once from `App.swift`; `L()` helper.
6. DESIGN.md: drop "SwiftPM only … no app extensions"; `--agent` flag parsed in `main.swift` and routed to `SystemHooks`.

Accept: `scripts/check` green; no behaviour change; a `Commands+*.swift` stub command appears in both `sift help` and MCP `tools/list`.

### File ownership

| WS | Owns (only these) |
|---|---|
| W1 | `SiftCore/SearchIndex.swift`, new `SiftCore/Index/`, `Ask/`, `Moments/`, `Summary/`; `Intelligence.swift`, `AppleIntelligence.swift`, `LocalEngine.swift`, `Kev.swift`; `Settings+Intelligence.swift`; `Commands+Intelligence.swift`; `Tests/SiftCoreTests/Intelligence/` |
| W2 | `SiftCore/Extraction.swift`, `Analyzer.swift`, `Namer.swift`, `Parse.swift`, `Models.swift`, `Scanner.swift`, `Rules.swift`, `Library.swift`, `AutoSort.swift`, `Watcher.swift`, `DuplicateSets.swift`, `Samples.swift`; new `SiftCore/Cleanup/`, `Tidy/`, `Grouping/`, `Sources/` (Mail, iCloud, cards), `Readers/` (Office, iWork, Indic), `Classifier/`, `SiftCore/Resources/`; `scripts/train-classifier`; `Settings+Sorting.swift`; `Commands+Sorting.swift`; `AccuracyTests.swift`, `SiftCoreTests.swift`, `Tests/SiftCoreTests/Sorting/` |
| W3 | `project.yml`, new `Extensions/` (SiftFinder, SiftWidgets), `Sources/SiftApp/System/` (agent mode, notifications, Focus, sounds, snapshots writer, `Intents/`), new `SiftCore/Agent/` (LaunchAgent plist, lock), `scripts/package-app`, `scripts/make-dmg`, `scripts/dmg/`, `.github/workflows/`; `Settings+System.swift`; `Commands+System.swift` |
| W4 | everything else in `Sources/SiftApp/` (existing files plus new `Ask/`, `Cleanup/`, `Tidy/`, `CommandBar/`, `Resources/*.lproj`), `SiftCore/Resources/*.lproj` strings (content only; W2 owns the folder's other files), `DESIGN.md`; `Settings+Appearance.swift` |
| W5 | `README.md`, `llms.txt`, `docs/agents.md`, `docs/` (except this plan's decisions), `skills/`, `site/`, `Sift.version` constant, release notes |

Cross-stream requests: W1 needs a new `Extraction`/`Analysis` field → W2 adds it. W4 needs an engine call → the engine WS adds it; W4 never reaches into engine internals. W3's `SystemHooks` is the only way app code posts notifications or sounds.

### W1 Engine intelligence

1. SQLite index + migration from `index.json`; `observe()` ingests every read; existing `search` API and JSON unchanged. *Accept:* AgentTests pass untouched; 50k synthetic files search in under 150 ms; a scanned-but-not-applied file is found by `sift search`.
2. Chunking + full-text storage; crawl of added folders with pause/resume and progress; Forget/Erase/exclusion APIs. *Accept:* forgetting a folder removes its rows and vectors; index file is 0600; excluded folder never appears.
3. Ask: question parser, Computed and Quoted routes, citations. `sift ask`, `sift_ask`. *Accept:* fixture set of 40 questions over `Samples` ("how much did I spend at Daily Basket in November", "when is my flight to Tokyo") at 90% correct or more, zero answers without a citation, unanswerable questions say so.
4. Generated route with verification, Apple Intelligence and Sift Model. *Accept:* an injected hallucinated number is rejected to Quoted in tests.
5. Summarise (model + extractive fallback) with source links. `sift summarize`. *Accept:* works with engine = builtIn; each sentence maps to a passage.
6. Visual search: label vocabulary expansion, "find similar". *Accept:* "beach", "whiteboard", "receipt photo" return expected fixtures.
7. (Wave 3) Moments: timestamped transcripts, frame labels/OCR, lazy queue, `moment` in hits. *Accept:* a phrase spoken at 02:10 in a fixture video is returned within ±5 s.
8. (Wave 3) `Upcoming.items(days:)` from `date`/`due` for the widget; translation text provider for W4.

Depends on: W0. Task 8 needs W2's `due` field.

### W2 Engine sorting and cleanup

1. Library: directory moves, copy and create kinds, all undoable. *Accept:* undo/redo tests for a moved folder, a copied file, a created ZIP.
2. Tidy folders: prefix clustering, plan, apply. `sift tidy`. *Accept:* fixture Desktop with `paper-era-web`, `paper-era-api`, `supahealth-ios`, `supahealth-web`, `notes` yields exactly two groups, `notes` untouched, repo contents byte-identical after apply and after undo.
3. Cleanup finders (installers, old screenshots, unopened, largest, best shot). `sift cleanup --json`. *Accept:* each finder has a fixture test; nothing is moved by the finder itself.
4. Duplicates folder action; iCloud-only skip + test; iCloud Drive Downloads preset.
5. Financial year, `{fy}` token, `due` date; trips; photos by day; receipt bundles with `summary.csv`. *Accept:* AccuracyTests cases for FY folders (IN and US) and a bundle whose CSV total equals the sum of names.
6. Readers: xlsx, pptx (small ZIP + XML reader on Compression, no dependencies), iWork (embedded preview, else Quick Look thumbnail + OCR). *Accept:* sample of each named correctly.
7. Languages: lexicons and formats for es, de, ja, fr, hi, mr; runtime OCR language list. *Accept:* 5 AccuracyTests per language, including a Devanagari text-layer invoice.
8. Plain-English rules parser + AND conditions. *Accept:* 30 sentence fixtures parse to the expected rule or return a clear "couldn't understand" with the nearest rule.
9. (Wave 3) Classifier: generator, training script, voter, gate report committed to `docs/qa/`.
10. (Wave 3) Indic Scan Pack; Mail copy-in source; camera-card import; Calendar event names; learning from Finder moves and folder similarity; topic groups.

Depends on: W0. Task 10's folder similarity and topic groups read W1's index (after W1 task 2).

### W3 Mac integration

1. **Gate spike** (2a) in a throwaway branch: XcodeGen project, ad-hoc signed app with stub Finder Sync, widget and one intent; record results in `docs/qa/`. Decide fallbacks the same day.
2. `project.yml` + `scripts/package-app` on `xcodebuild` (universal, ad hoc, embeds `sift-cli`, Info.plist keys moved out of the script, `NSCalendarsFullAccessUsageDescription`, `NSFocusStatusUsageDescription`). CI builds both paths. *Accept:* `dist/Sift.app` passes the existing click-through QA; Services still registered; DMG builds.
3. Background agent: `--agent` mode, lock, plist writer, `sift agent …`, Settings toggle hook. *Accept:* app quit, file dropped in Downloads is sorted within 15 s with a toast; with the app open, exactly one batch is created; uninstall removes the plist.
4. Notifications, Focus behaviour, synthesised sounds behind `SystemHooks`. *Accept:* with a Focus on, no panel and no sound; one notification in Notification Center.
5. App Intents (seven actions) with parameter summaries and results that Shortcuts can chain (files out of Find Files, text out of Ask). *Accept:* a Shortcut "Sort Downloads, then show result" runs from the Shortcuts app and from `shortcuts run`.
6. (Wave 3) Finder Sync: badges from `badges.json`, context menu via `sift://`, enablement guide in onboarding/Settings. *Accept:* badge appears within 2 s of a sort and clears on undo.
7. (Wave 3) Widgets: Today, Inbox, Upcoming from `widget.json`; deep links. Layered icon packaging with W4's art.

Depends on: W0. Tasks 6–7 depend on the gate; Upcoming widget on W1 task 8.

### W4 App UI

1. DESIGN.md sections first for each new surface (Ask, Command Bar, Cleanup, Tidy, Privacy settings), then build. Same tokens, no new colours.
2. ⌘K command bar replacing the global search panel: files, commands, questions. *Accept:* every menu command reachable; Return on a question opens Ask with the answer streaming in.
3. Ask pane: answer, route label (Computed / Quoted / Written by Apple Intelligence), citations that open the evidence inspector at the box, rows table for computed answers.
4. Cleanup pane (five sections, reclaimable size, Trash or hold, one batch) and Tidy pane (groups as shelves, drag a folder between groups, rename group, apply with the existing fly animation).
5. Settings: Privacy (index contents, forget, exclusions, agent access), Background sorting toggle, Focus and sounds, financial year, text size, iCloud Downloads preset; plain-English rule field in Rules with parsed-rule confirmation; Duplicates default action; bulk actions in search results; receipt bundle command.
6. (Wave 3) Moments in search results with scrubber; Translate sheet; camera-card import sheet; Finder Sync and widget enablement screens.
7. (Wave 3) String extraction, `L()` everywhere, five languages, pseudo-locale test; VoiceOver audit; icon styles art + picker; seasonal accent.

*Accept (all):* keyboard-only walkthrough of each new pane; screenshots in `docs/qa/shots`; Reduce Motion and Increase Contrast honoured.
Depends on: W0; each pane needs its engine call (W1 tasks 3, 5; W2 tasks 2, 3, 5, 8). Build against the agreed signatures with fixture data until they land.

### W5 Release

1. Version constant and `SIFT_VERSION` from one place; changelog discipline (one line per merged PR).
2. `docs/agents.md`, `llms.txt`, skill: new commands and tools generated from the registry (`sift commands --markdown`).
3. README + site: new sections (Ask, Cleanup, Tidy, runs when closed, Shortcuts), updated comparison table, honest language notes for Hindi/Marathi, Open Anyway and "macOS re-asks for folder access after updating" FAQ.
4. Release checklist: `scripts/check`, click-through QA on a clean user account, DMG on a second Mac (quarantined), tag, GitHub Release with launch notes.
5. Launch notes for each wave: three headline features, one GIF each, upgrade notes (index migration, new LaunchAgent).

Depends on: all. Owns nothing in `Sources/` except the version constant.

## 4. Shipping waves

**0.2.0 "Ask, Clean up, Tidy" — ships as soon as its list is green.** Anything that misses its acceptance check slips to 0.3.0; the release does not wait.
- Index everything + search over it; Ask (computed, quoted, generated-verified); summarise; visual label search.
- Cleanup (five finders); Tidy folders; Duplicates folder; financial year; receipt ZIP + CSV; trips; photos by day; iCloud Downloads; iCloud-only skip.
- Office and iWork reading; es, de, ja, fr lexicons; Hindi/Marathi digital documents; plain-English rules.
- Sorting while the app is closed; Shortcuts actions; Focus-aware notifications and sounds.
- ⌘K command bar; Privacy settings; text size; bulk actions in search.
- Built with `xcodebuild` if W3 task 2 is green; otherwise the current script build ships and only Shortcuts slip.

**0.3.0 "Everywhere on the Mac".**
- Finder badges and menu; widgets (Today, Inbox, Upcoming); icon styles.
- Moments in video and recordings; translate.
- Doc-type classifier (if it passes its gate); Indic Scan Pack (if it passes its gate).
- Mail attachments; camera-card import; photos named from Calendar events; learning from Finder moves; topic groups.
- UI in English, Japanese, Hindi, Spanish, German; VoiceOver audit; seasonal accent.

**Order of work:** W0 (hours) → W1–W4 in parallel, W3 starting with its gate spike → W5 cuts 0.2.0 → wave 3 tasks continue in the same worktrees.

## W1 API

What the app (W4), intents (W3) and other engine streams call. All in `SiftCore`; JSON for agents is snake_case and only grows.

**Index** — `actor SearchIndex` (`.shared` follows `SIFT_DATA_DIR`; `init(directory:)` for tests). File `index.sqlite`, mode 0600; `index.json` is migrated once and kept as `index.json.migrated` until Erase.
- `search(_ q: String, limit: Int = 40, scope: Scope = .all) -> [SearchHit]` — words (FTS5) + meaning; `.sorted` / `.notSorted` back the filter chip. `SearchHit.passage` (page, lines with boxes) is new.
- `observe(_ x: Extraction, _ a: Analysis, at: URL)` — every file Sift reads; stores full text (≤200k chars) as passages. `record(...)`, `moved(from:to:)`, `entry(for:)`, `recent(limit:)`, `count` unchanged; `flush()` is now a no-op.
- `IndexedFile.state` / `.isSorted` — "sorted" or "seen". Agent hits (`AgentSearchHit.sorted`) carry it.
- `similar(to: URL, limit: Int = 20) -> [SearchHit]` — Find similar (Vision feature prints).
- `passages(for: URL) -> [Passage]` — a file's text in reading order (for Translate and the viewer).
- `entries(kinds:from:to:) -> [IndexedFile]`, `senders() -> [String]`, `termWeights(_:)`, `passages(matching:in:limit:)` — retrieval used by Ask; W2 may read them for topic groups.
- Privacy: `status() -> IndexStatus` (files, sorted, seen, passages, bytes, per-folder counts, exclusions), `forget(_ url:)`, `forget(folder:)`, `erase()`, `exclude(folder:)` (also forgets it), `include(folder:)`, `exclusions()`, `isExcluded(_:)`, `needsIndexing(_:)`. `stats(under: folder) -> (files, bytes)` counts a folder at any depth (Settings → Privacy); `moved(folder:to:)` follows a whole folder (Tidy and its Undo).

**Crawl** — `actor IndexCrawler` (`.shared`): `start(folders:settings:index:)`, `pause()`, `resume()`, `cancel()`, `wait()`, `progress: Progress {state, done, total, indexed, unchanged, current, fraction}`, `observe(_ f: (Progress) -> Void) -> UUID`, `stopObserving(_:)`. Restarting skips unchanged files, so it resumes across launches. Opt-in via `settings.intelligence.crawlFolders`; the app starts it with `settings.watchedFolders`.

**Ask** — `Ask.answer(_ question: String, index: = .shared, writer: AnswerWriter? = nil, now: Date = Date()) async -> Answer`.
`Answer {question, text, route (.computed/.quoted/.generated/.none), routeLabel ("Computed", "Quoted", "Written by Apple Intelligence", "Written by Sift Model", "Not found"), answered, citations [Citation {path, name, page (0-based), quote, box [x,y,w,h] top-left normalized, field}], rows [AnswerRow {path, name, kind, who, date, amount, value, currency}], totals [currency: Double], intent, filters, notes}`. `answered == !citations.isEmpty`, always. `QuestionParser.parse(_:senders:now:)` exposes the parse for a "Sift read this as…" line. "When is … due" (`Question.asksDue`) answers from `Analysis.due`, citing the due line with `field: "due"`; otherwise the document date.

**Generation** — `Writers.available(settings:) async -> AnswerWriter?` (Apple Intelligence when `engine == "apple"` on macOS 26, Sift Model when `engine == "local"` and reachable, else nil). `Verifier.unsupported(_ text:, sources:, question:) -> [String]` — numbers, dates and names not in the sources.

**Summarise** — `Summarizer.summarize(_ url: URL, sentences: Int = 3, index: = .shared, writer: AnswerWriter? = nil) async -> Summary {path, name, route ("extractive"|"generated"), routeLabel, sentences [{text, source: Citation}], notes, text}`. Reads and indexes the file if Sift hasn't yet.

**Visual** — `Visual.labels(for: String) -> [(label, weight)]` maps a word onto Vision's scene labels (search uses it automatically).

**Better search** — `actor BetterSearch` (`.shared`): `status() -> Status {phase (off, unsupported, no_space, downloading, paused, offline, verifying, failed, mismatch, preparing, preparing_paused, waiting, ready), download_bytes, downloaded_bytes, needed_bytes, free_bytes, prepared, total, eta, disk_bytes, update_available, source, sha256, path}`, `download()`, `pause()`, `resume()`, `cancel()`, `remove() -> freed bytes`, `startIfNeeded()` (app launch), `observe(_:)`, `wait()`. `ModelStore` (pinned asset: URL, bytes, SHA-256; `<data dir>/Models/<name>`; Range resume; verify before unpack). Engine: `TextEmbedder` (`AppleEmbedder` default and fallback, `Gemma2Embedder` on Core ML); vectors of other models live in `vectors(file_id, model, doc_key, vector)`, never mixed with Apple's `files.vector`; `meta.semantic_model` is the one switch; `SemanticCalibration {floor, weight, askFloor}` per model. Ask answers from meaning alone only with a Better-search model, above its Ask floor, by describing the one closest file. Eval: `sift bench <dir> --search`.

**Settings** — `settings.intelligence`: `crawlFolders` (false), `agentIndexAccess` (true; gates `sift_ask`, `sift_summarize`, `sift_similar`, `sift_search`, `sift_read`, and CLI `search`/`read` with `--json`, via `AgentCommands.indexAccess()`), `generateAnswers` (true), `summarySentences` (3).

**Commands** (CLI `sift <name>`, MCP `sift_<name>`): `ask`, `summarize`, `similar`, `index`, `index-crawl`, `forget`*, `index-erase`*, `index-exclude`*, `search-model status|download|remove` (download and remove always need `--yes`; MCP `sift_search_model` is status only) (* mutates: needs `--yes` when not interactive).

## W2 API (0.2.0)

Engine calls the app (W4), the agent (W3) and Ask/Upcoming (W1) use. All in `SiftCore`; every change goes through `Library`, so it is one undoable batch.

**History (`Library`)**
- `Library.perform([FileOp], origin:) -> (Batch?, failures)`: `FileOp.move(from, to:)` (files or whole folders), `.copy(from, to:)`, or `FileOp(kind: .create, …)` for a file Sift wrote. Undo trashes copies and created files (never deletes); redo brings them back. `Move.kind`, `Move.trashed` are additive.
- `Library.create(named:in:category:origin:write:) -> (batch, url)`: write a new file at a free name and record it.
- `Library.trash(_:origin:)` (origin defaults to `.duplicates`). `Library(directory:trashDirectory:)`: tests pass a trash folder.

**Tidy** — `FolderTidy.plan(folder, settings:) -> TidyPlan {folder, groups: [TidyGroup {name, members: [TidyMember {path, name, isRepository}], existing, reason, suggested, include}], untouched}`; `TidyGroup.sentence` = "Group 4 folders into paper-era/". `TidyPlan.init(folder:groups:untouched:)` builds an edited plan; `FolderTidy.leavesAlone(settings:)` names the folders Tidy never groups. Edit `name`, move members between groups, set `include`, then `FolderTidy.apply(plan, library:) async -> TidyResult {batch, moved, skipped}` (origin `.tidy`). CLI/MCP: `tidy`, `tidy-apply`.

**Cleanup** — `Cleanup.report([folders], options: CleanupOptions(settings: settings.sorting)) -> CleanupReport {sections: [CleanupSection {kind, title, items: [CleanupItem {path, name, size, reason, lastUsed, keep, include}], reclaimableBytes}], reclaimableBytes}`. Kinds: `installers`, `old_screenshots`, `unopened`, `largest` (never preselected), `similar_photos` (`keep` = best shot; reason names why, e.g. "Sharpest, highest resolution"). Finders only read. `Cleanup.apply(urls, action: .trash | .hold, library:) async -> ApplyResult` (`.hold` = `Cleanup/` beside each file; origin `.cleanup`). `BestShot.pick(urls) -> (index, reason)`. CLI/MCP: `cleanup --json`, `cleanup-apply`.

**Duplicates** — `Duplicates.collect(sets, library:)` moves extras to `Duplicates/` beside them (origin `.duplicates`); `Duplicates.extras(sets)` for the Trash path. Default from `settings.sorting.duplicatesAction` (`"folder"` | `"trash"`). CLI/MCP: `duplicates-collect`.

**iCloud** — `CloudFiles.isCloudOnly(url)` (metadata only, never downloads); Scanner, Cleanup and bundles skip such files. `FolderPreset.all()` / `FolderPreset.iCloudDownloads()` → `{id, title, path, available, detail}` for Settings → Folders and onboarding. CLI/MCP: `folder-presets`.

**Finance and grouping**
- `Analysis.due: Date?` (invoices, bills, statements) for Upcoming; `Analysis.financialYear: String?` ("FY 2025-26" / "FY 2025"). In agent JSON as `AgentFile.due` (yyyy-MM-dd) and `financial_year`.
- `{fy}` naming token. `FinancialYear.label(for:startMonth:)`, `FinancialYear.defaultStart(region:)`.
- Settings (`settings.sorting`): `financialYearStart` (month, region default IN/UK 4, AU 7, else 1), `financialYearFolders` (tax → `Finance/FY …`, default on), `financialYearAllFinance` (off), `groupTrips` (on), `photosByDay` (on), `photosByDayMinimum` (6), `unopenedMonths` (6), `duplicatesAction`.
- `Grouping.apply(&proposals, settings:)` runs inside `Scanner.scan`: trips → `Travel/Tokyo 2026-11`, busy days → `Photos/2026-01-04 Goa`. Rules and edits win.
- `ReceiptBundler.bundle(files: [(url, analysis)], period: "2026-10" | "2026", into: folder, kinds:, library:) async throws -> Result {batch, path, rows, totals}`; `ReceiptBundler.rows(…)` / `.csv(rows)` to preview. CLI/MCP: `bundle-receipts`.

**Reading** — `Extractor.extract` now reads xlsx/pptx/docx (`OfficeReader`) and Pages/Numbers/Keynote (`IWorkReader`: embedded preview, else Quick Look + OCR). `Zip.write/read/names` (no dependencies). Languages es, de, fr, ja, hi, mr via `Lexicon` (names stay ISO/English); `Indic.fixVisualOrder` repairs Devanagari text layers. `Lexicon.ocrLanguages()` / `hasDevanagariOCR` (run time). CLI/MCP: `ocr-languages`.

**Rules** — `RuleParser.parse(sentence) -> RuleParse {understood, rule, nearest, message}`; show `message` (= `rule.sentence`) before saving. `Rule.also: [Rule.Condition]` (AND; every one must match), `Rule.sentence`. CLI/MCP: `rule-parse`, `rule-add` (JSON adds `also` and `sentence` beside the flat `AgentRule`). `AgentRule.also: [{subject, value}]?` (omitted when empty) in `sift rules` / `sift_rules`, list and add.
