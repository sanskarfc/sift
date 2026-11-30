# Sift — Design Spec

Sift reads the files piling up in Downloads, Desktop and Documents, gives each one a name that says what it is, and files it into a folder beside where it landed. Everything runs on the Mac. This document is the single source of truth for product behaviour, visuals, copy and motion. Where it says a number, use that number.

Platform constraints: macOS 14+, SwiftUI + AppKit, SwiftPM only (no asset catalog, no storyboards, no app extensions). All colours, icons and the app icon are defined in code. Build against the installed SDK: use `Material` and `NSVisualEffectView`, not the macOS 26 glass APIs.

---

## 1. Principles

1. **Show the evidence.** Every word in a new name is linked to the place on the page it came from. Sift never asks to be trusted; it shows its work.
2. **Nothing moves until you say so, and everything can come back.** Review is a preview. Undo works per file and per batch, and never expires.
3. **Sure or silent.** Sift acts only when confident. When it is unsure it waits in the Inbox; when it has nothing useful to add it leaves the file alone.
4. **Feels like part of the Mac.** System materials, system type, one accent, standard shortcuts, Quick Look, drag and drop. No texture, no mascot, no decoration.
5. **It learns from corrections.** Editing a name once is enough for Sift to offer a rule.

### Sift vs File Florist

| Feature | File Florist | Sift |
|---|---|---|
| Rename by content | Who, what, how much; date sometimes missing; keeps `Inc.` and ALL CAPS | Who, what, date and amount on every name that has them; legal suffixes dropped, casing fixed, one predictable order |
| Evidence | Static boxes on a marketing-style card | Linked name: hover a word in the name and its box lights up on the real page, and the reverse; multi-page |
| Editing a name | Free text | Token editor: click a word to pick another candidate Sift read on the page, or type |
| Sorting | 4 folders | 10 categories, user rules for custom folders, live folder shelf showing counts before anything moves |
| Unsure files | Sorted anyway | Held in the Inbox with the specific doubt stated ("Two totals found") |
| Undo | Whole batch | Per file, per batch, forever; handles moved or edited files; Redo |
| Auto-sort | Notification | Notch toast with Undo, coalesced bursts, waits for downloads to finish, unsure files go to Inbox |
| Search | Semantic box | Semantic + keyword, field filters, live totals ("3 invoices · $416.40"), global panel from any app |
| Why sheet | Thumbnail, was-name, tag, what it saw | Full page with highlight boxes, per-field confidence, reasons, extracted text, alternative names |
| Photos | Not covered | Scene + place + date |
| Duplicates | None | Exact and near-duplicate review, extras go to Trash, undoable |
| Rules | None | Aliases, routes, ignores; learned suggestions |
| Naming control | None | Template editor with tokens and per-kind overrides |
| Engine | One | Built-in (instant), Apple Intelligence when available, optional 1.1 GB local model |
| Finder | Two services | Two services that act instantly when confident, otherwise a compact review panel |
| Extras | — | `sift` CLI, Quick Look everywhere, full keyboard control, VoiceOver |
| Price | Paid | Free, open source |

---

## 2. Naming

### Decision

Readable, who-first, date before amount, plain spaces:

```
{who} {what} {date} {amount}
Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf
```

Who comes first because names are read and type-ahead-searched far more often than they are sorted. The date is ISO so it sorts within a sender and is unambiguous worldwide. No separators other than spaces, so every name is easy to type and search. The Settings template editor offers this as **Readable** (default) plus **Date first** (`{date} {who} {what} {amount}`) and **Compact** (`{who} {what} {date}`).

### Per kind

`{what}` defaults to the kind word. If the document has a specific title that already says what it is, the title replaces the kind word.

| Kind | Pattern | Example |
|---|---|---|
| invoice | who Invoice date amount | `Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf` |
| receipt | who Receipt date amount | `ZipRide Receipt 2026-11-03 $15.20.pdf` |
| bill | who Bill date amount | `Daily Basket Bill 2026-11-09 ₹1,284.jpg` |
| statement | who Statement month | `HDFC Bank Statement 2026-10.pdf` |
| payslip | who Payslip month | `Lumen Studio Payslip 2026-10.pdf` |
| tax | who/form title year | `Form 1040 2025.pdf` |
| ticket | who Ticket origin to destination date | `Indus Airways Ticket Delhi to Tokyo 2026-11-16.png` |
| boarding pass | who Boarding Pass codes date | `Indus Airways Boarding Pass DEL-NRT 2026-11-16.pdf` |
| booking | who Booking place date | `Hotel Kanra Booking Kyoto 2026-11-18.pdf` |
| itinerary | title/place Itinerary start date | `Japan Itinerary 2026-11-16.pdf` |
| contract | who title date | `Lumen Studio Master Services Agreement 2026-09-01.pdf` |
| resume | person Resume year | `Rohan Mehta Resume 2026.pdf` |
| letter | who Letter subject date | `Greenfield School Letter Fee Revision 2026-08-12.pdf` |
| screenshot | Screenshot app subject date time | `Screenshot Figma Checkout Flow 2026-11-01 14.32.png` |
| photo | scene place date | `Beach Sunset Goa 2026-01-04.heic` |
| scan | named as the kind it contains; else Scan subject date | `Scan Handwritten Notes 2026-11-02.pdf` |
| audio | Voice Memo/Recording subject date | `Voice Memo Standup Notes 2026-11-05.m4a` |
| video | Screen Recording/Video subject date | `Screen Recording Onboarding Demo 2026-11-07.mov` |
| ebook | title - author | `Designing Data-Intensive Applications - Martin Kleppmann.epub` |
| document | title date | `Q3 Roadmap Draft 2026-10-14.docx` |
| archive | not renamed, sorted only | `brand-assets-v3.zip` |
| installer | not renamed, sorted only | `Figma.dmg` |
| code | never renamed, never sorted | `server.py` |

### Rules

- **Date:** `yyyy-MM-dd`. Statements and payslips use the period, `yyyy-MM`. Tax and resumes use the year. Screenshots add local time as `HH.mm`. The date is the one printed on the document (issue date, travel date). File creation date is used only for screenshot, photo, audio and video. If no date is found, the name has none; Sift never invents one.
- **Amount:** the total paid or due, with the currency symbol as printed, grouping separators, two decimals except zero-decimal currencies (`¥4,200`) and whole amounts in rupees (`₹1,284`). Ambiguous dollar currencies use the ISO code: `CAD 138.80`. No amount found means no amount in the name.
- **Who:** the issuer, not the recipient. Legal suffixes dropped (`Inc.`, `LLC`, `Ltd`, `LLP`, `GmbH`, `Pvt`, `Co.`). Trailing punctuation dropped.
- **Casing:** Title Case for kind words. Proper nouns keep the casing on the page, except ALL CAPS runs longer than 4 letters, which become Title Case (`DAILY BASKET` → `Daily Basket`; `HDFC`, `IRS` stay).
- **Characters:** `/` and `:` are never used. Whitespace collapsed. Unicode kept. No leading dot.
- **Length:** 80 characters before the extension. Over that: trim `{what}` to 40 at a word boundary, then drop `{place}`, then cut `{who}` to its first three words. Date and amount are never dropped.
- **Extension:** unchanged, including case.
- **Collisions:** append ` 2`, ` 3`. An identical file already at the destination is a duplicate, not a collision (section 4.10).
- **Photos:** bursts and same-scene same-day photos get ` 1`, ` 2`… in capture order. No GPS means no place.

### When Sift does not rename

- Confidence below 0.60. The file is left alone and listed under Left Alone.
- The name already looks chosen by a person: two or more real words and no generic pattern (`IMG_`, `Screenshot`, `Scan`, `document`, `untitled`, `download`, digits only, trailing ` (1)`, hashes).
- Archives, installers, code, and audio with artist and title tags.
- Anything inside a git repository, a package or bundle (`.app`, `.photoslibrary`, `.xcodeproj`), or a folder Sift created.
- Folders, aliases, symlinks, hidden files, iCloud placeholders that are not downloaded.
- Files still arriving: `.crdownload`, `.part`, `.download`, or size changed in the last 2 seconds.
- Files or senders covered by an Ignore rule, or a file the user marked **Keep name**.

### Confidence bands

| Band | Range | Behaviour |
|---|---|---|
| Sure | ≥ 0.85 | Checked by default in review. Auto-sort acts on it. |
| Check | 0.60 – 0.85 | Amber dot and a stated doubt. Unchecked by default. Auto-sort sends it to the Inbox. |
| Left alone | < 0.60 | No new name. May still be sorted by file type (archives, installers, audio, video). |

Percentages are never shown in lists. The Why view shows per-field confidence as three-step bars.

### Categories and folders

Folders are created on demand inside the scanned folder (`~/Downloads/Finance`). Names are fixed English, Title Case.

| Category | Kinds | Symbol | Colour |
|---|---|---|---|
| Finance | invoice, receipt, bill, statement, payslip, tax | `banknote` | `.green` |
| Travel | ticket, boarding pass, booking, itinerary | `airplane` | `.blue` |
| Work | contract, resume, document | `briefcase` | `.indigo` |
| Personal | letter, scan (unclassified) | `person.text.rectangle` | `.pink` |
| Screenshots | screenshot | `camera.viewfinder` | `.purple` |
| Photos | photo | `photo` | `.orange` |
| Audio | audio | `waveform` | `.red` |
| Video | video | `film` | `.yellow` |
| Books | ebook | `book.closed` | `.brown` |
| Installers | installer, archive | `shippingbox` | `.gray` |

Code has no category and never moves. User rules can add any folder, including nested ones (`Work/Clients/Lumen`); custom folders use `folder` and the accent colour.

---

## 3. Design tokens

Define all of these in one `Theme` enum. Views never use literal colours, sizes or fonts.

### Colour

| Token | Light | Dark | Use |
|---|---|---|---|
| `accent` | `#087A80` | `#4CD6D0` | Primary buttons, selection, focus ring, links, progress. White text on light accent (5.1:1); black 85% on dark accent. |
| `accentSoft` | accent at 12% | accent at 18% | Selected row fill, token hover |
| `warn` | `.orange` | `.orange` | Check band only |
| `danger` | `.red` | `.red` | Destructive and error only |
| `textPrimary` / `Secondary` / `Tertiary` | `.primary` / `.secondary` / `.tertiary` | same | |
| `hairline` | black 8% | white 10% | 0.5 pt separators and card strokes |

Set the accent app-wide with `.tint(Theme.accent)`. The accent is the only brand colour. Category colours appear only as 22 pt glyph chips (symbol in the colour on a 14% fill of the same colour, radius 6) and on the shelf tiles. Never use a category colour for text.

**Field colours** link a word in a name to its box on the page. Always paired with a text label.

| Field | Colour | Label |
|---|---|---|
| who | `.blue` | From |
| what | `.purple` | What |
| date | `.orange` | When |
| amount | `.green` | How much |
| place | `.pink` | Where |

### Surfaces

| Surface | Material |
|---|---|
| Window background | `NSVisualEffectView` `.underWindowBackground`, behind-window blending |
| Sidebar | system sidebar material (default `NavigationSplitView`) |
| Content cards, rows on hover | `.regularMaterial` + hairline stroke |
| Inspector (Why), popover, compact panel | `.thickMaterial` |
| Shelf and bottom action bar | `.ultraThinMaterial`, content scrolls under them |
| Page preview | white (`#FFFFFF`) in both appearances, it is paper |
| Notch toast | pure black on notched displays; `.ultraThinMaterial` forced dark elsewhere |

With Reduce Transparency on, every material becomes `Color(nsColor: .windowBackgroundColor)` and cards use `.controlBackgroundColor`.

### Shape, spacing, shadow

- Radii (all `style: .continuous`): 6 chip · 10 control and row · 14 card · 20 sheet and panel · 28 onboarding hero. Thumbnails radius 4.
- Spacing scale: 2, 4, 8, 12, 16, 24, 32, 48. Row padding 12 horizontal, 8 vertical. Card padding 16. Window content margins 24.
- Shadows: `card` black 6%, radius 8, y 2 · `lifted` black 18%, radius 24, y 12 (flying files, dragged items) · `page` black 12%, radius 16, y 6 (document preview). Dark mode: same values, opacity × 1.6.
- Minimum hit target 28 × 28.

### Typography

| Token | SwiftUI | Use |
|---|---|---|
| `display` | `.system(size: 34, weight: .semibold, design: .serif)` | Onboarding headlines |
| `title` | `.system(size: 24, weight: .semibold, design: .serif)` | Page titles, empty states |
| `heading` | `.system(size: 15, weight: .semibold)` | Section and card headings |
| `name` | `.system(size: 13, weight: .medium)` | New file names |
| `body` | `.system(size: 13)` | Everything else |
| `was` | `.system(size: 11, design: .monospaced)` | Old file names, always monospaced |
| `caption` | `.system(size: 11)` | Metadata, hints |
| `label` | `.system(size: 10, weight: .semibold)` + `.tracking(0.6)` + uppercase | Field labels, section headers |
| `count` | `.system(size: 13, weight: .semibold, design: .rounded)` + `.monospacedDigit()` | Badges, shelf counts |
| `bigNumber` | `.system(size: 44, weight: .semibold, design: .rounded)` + `.monospacedDigit()` | Totals on Done screens |

Serif is for headlines only, at most one per screen. New names are proportional and medium; old names are small and monospaced, so the before and after read differently at a glance. Amounts and dates in lists use `.monospacedDigit()`.

### Kind symbols

invoice `doc.text` · receipt `receipt` · bill `scroll` · statement `tablecells` · payslip `dollarsign.square` · tax `percent` · ticket `ticket` · boarding pass `airplane.departure` · booking `bed.double` · itinerary `map` · contract `signature` · resume `person.crop.rectangle` · letter `envelope` · screenshot `camera.viewfinder` · photo `photo` · scan `doc.viewfinder` · audio `waveform` · video `film` · archive `doc.zipper` · installer `shippingbox` · code `chevron.left.forwardslash.chevron.right` · ebook `book.closed` · document `doc`

Check each name with `NSImage(systemSymbolName:)` at launch in debug builds and fall back to `doc`.

Other symbols: Inbox `tray` · History `clock.arrow.circlepath` · Duplicates `square.on.square` · Rules `slider.horizontal.3` · Undo `arrow.uturn.backward` · Why `sparkle.magnifyingglass` · Auto-sort `bolt` · Left alone `minus.circle`.

---

## 4. Surfaces

### 4.1 App shell

Regular app with a Dock icon while a window is open; when the last window closes, switch to `.accessory` so only the menu bar item remains. Main window default 1120 × 720, minimum 880 × 560, unified toolbar, full-size content view.

```
┌───────────────┬──────────────────────────────────────────────┬──────────────┐
│ ● ● ●         │  Downloads                 [ Search      ⌘F ] │  [i] Why     │
│               ├──────────────────────────────────────────────┤              │
│ ▸ Inbox    4  │                                              │  Inspector   │
│               │                                              │  320 pt,     │
│ SORT          │              Content                         │  toggled     │
│   Downloads   │                                              │  with ⌘I     │
│   Desktop     │                                              │              │
│   Documents   │                                              │              │
│   + Add Folder│                                              │              │
│               │                                              │              │
│ LIBRARY       │                                              │              │
│   All Files   │                                              │              │
│   Finance  82 │                                              │              │
│   Travel   14 │                                              │              │
│   …           │                                              │              │
│               │                                              │              │
│ Duplicates  6 │                                              │              │
│ History       │                                              │              │
│ Rules         │                                              │              │
├───────────────┤                                              │              │
│ ⚡ Auto-sort ◯ │                                              │              │
└───────────────┴──────────────────────────────────────────────┴──────────────┘
```

- Sidebar 220 pt. Section headers use `label`. Counts use `count` in `textSecondary`; the Inbox count is an accent capsule.
- Library categories with zero files are hidden.
- The sidebar footer is the Auto-sort switch, always visible. Subtitle under it: `Off` / `Watching 3 folders`.
- Search is the toolbar field on every screen; typing replaces the content area with results (4.6).
- Settings is the standard Settings window (⌘,).

### 4.2 Onboarding

One window, 720 × 540, not resizable, three steps, page dots at the bottom, content cross-slides. No sign-in, no account, no carousel of features.

**Step 1 — Choose folders**

```
              [ app icon 96 ]

        Every file, named for what it is.            ← display
   Sift reads your files on this Mac, names them
   clearly, and files them away. Nothing leaves
   your computer.                                    ← body, secondary

   ┌──────────────────────────────────────────────┐
   │ ☑  Downloads            1,284 files          │
   │ ☑  Desktop                 96 files          │
   │ ☐  Documents              412 files          │
   │ +  Add another folder…                       │
   └──────────────────────────────────────────────┘

                          [  Take a look  ]          ← primary, ↩
       Nothing will be renamed or moved yet.         ← caption
```

Downloads and Desktop are checked by default. Checking a folder triggers the system permission prompt. Denied state replaces the count with `No access` in `warn` and shows `Open Privacy Settings` (opens Files and Folders).

**Step 2 — Live preview on the user's own files**

Sift reads the 12 most recent readable files in the chosen folders and runs the scan reveal (5.1) on a large card, one file at a time, 1.4 s each, while a list builds underneath.

```
        Here is what Sift sees.                      ← display

   ┌───────────────────────┐   FROM
   │                       │   Nimbus Cloud Services
   │   real page render    │   WHAT
   │   with boxes drawing  │   Invoice
   │   in as fields land   │   WHEN
   │                       │   2026-10-02
   └───────────────────────┘   HOW MUCH
                               $138.80

   Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf
   was invoice (3).pdf

   ● ● ● ○ ○ ○ ○ ○ ○ ○ ○ ○   3 of 12            [ Skip ]  [ Continue ]
```

If fewer than 3 readable files exist, use three bundled sample documents drawn in code and add the caption `Sample files. Yours will look like this.`

**Step 3 — Auto-sort and Finder**

```
        Keep it tidy from here.                      ← display

   ┌──────────────────────────────────────────────┐
   │ ⚡  Sort new files as they arrive       [ ◯ ] │
   │    When Sift is sure, it files the file and  │
   │    tells you. When it is not, it waits in    │
   │    your Inbox. One click undoes anything.    │
   ├──────────────────────────────────────────────┤
   │ ☰  Start Sift at login                 [ ● ] │
   ├──────────────────────────────────────────────┤
   │ ◎  Right-click in Finder                     │
   │    Quick Actions › Rename with Sift          │
   └──────────────────────────────────────────────┘

                    [  Review 1,380 files  ]
                    Open Sift without sorting
```

Auto-sort is off by default; turning it on plays the notch toast once as a demo with the text `This is how Sift will tell you.` The primary button opens the main window on the first folder's review. (In the wireframe, ⚡ is `bolt`, ☰ is `power`, ◎ is `cursorarrow.click.2`.)

### 4.3 Sort and review

Selecting a folder under SORT opens its review. This is the heart of the app.

```
┌────────────────────────────────────────────────────────────────────────┐
│ Downloads                                       148 files · 3 to check  │  ← title + caption
├────────────────────────────────────────────────────────────────────────┤
│ [▣ Finance 82] [✈ Travel 14] [▢ Screenshots 31] [♪ Audio 9] [… 12]     │  ← shelf, sticky
├────────────────────────────────────────────────────────────────────────┤
│ FINANCE                                                          82  ☑ │
│ ☑ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf     Finance   │
│     was invoice (3).pdf                                                │
│ ☑ ▯ ZipRide Receipt 2026-11-03 $15.20.pdf                    Finance   │
│     was Your ZipRide receipt (15).pdf                                  │
│ ☐ ▯ Daily Basket Bill 2026-11-09 ₹1,284.jpg   ● Two totals   Finance   │
│     was IMG_2231.JPG                                                   │
│ TRAVEL                                                           14  ☑ │
│ ☑ ▯ Indus Airways Ticket Delhi to Tokyo 2026-11-16.png        Travel   │
│     was IMG_0412.PNG                                                   │
│ LEFT ALONE                                                        21   │
│   ▯ brand-assets-v3.zip                        Already named           │
├────────────────────────────────────────────────────────────────────────┤
│ 127 selected · nothing has moved yet                [ Sort 127 files ] │  ← action bar, sticky
└────────────────────────────────────────────────────────────────────────┘
```

**Shelf.** A horizontal row of destination tiles, 44 pt tall, radius 10: category chip, folder name, count. It is both the target that files fly into and the filter (click a tile to show only that category; click again to clear). New custom folders appear here as they are created by rules or by dragging.

**Row.** 56 pt tall. Checkbox · thumbnail 34 × 44 (real page render, radius 4, hairline) · new name in `name` · old name below, prefixed `was `, in `was` and `textSecondary` · doubt chip (Check band only) · destination chip, right-aligned. On hover the row gets `.regularMaterial`, radius 10, and two trailing icon buttons: Why (`sparkle.magnifyingglass`) and Leave Alone (`minus.circle`).

- The new name is rendered as tokens. Hovering a token tints it with its field colour at 14% and, if the inspector is open, pulses the matching box.
- Return or double-click edits the name inline as a token field. Clicking a token opens a menu of other candidates Sift read (`$138.80 · Total`, `$0.00 · Amount due`), plus `Type something else…` and `Remove`. Free typing is always allowed.
- The destination chip is a menu: all categories, custom folders, `New Folder…`, `Keep in Downloads`. Rows can also be dragged onto a shelf tile.
- Doubt chips state the specific problem in at most three words: `Two totals`, `No date found`, `Sender unclear`, `Hard to read`, `Looks like a copy`.
- After the user edits a name or destination, the row counts as Sure and is checked.

**Left Alone** is collapsed by default and lists files Sift will not touch, each with a reason: `Already named` · `Inside a project` · `Still downloading` · `Could not read` · `Ignored by rule`. Each has a `Rename anyway` hover action.

**States**

| State | Content |
|---|---|
| Never scanned | Centred: `folder` glyph 40 pt, title `Downloads has 1,284 files.`, body `Sift will read them and suggest names. Nothing moves until you say so.`, button `Read Downloads` |
| Scanning | Rows appear as files are found, name area shimmering, then each resolves with the name morph (5.2). Shelf counts tick up. Toolbar shows a determinate ring and `Reading 42 of 310` with a `Stop` button. Rows are usable while scanning continues. The action bar reads `Sort 38 files so far`. |
| Ready | As wireframe |
| All sure | Caption becomes `148 files · all clear` |
| Nothing to do | `checkmark.circle` glyph, title `Downloads is in order.`, body `New files will show up here.` If auto-sort is off, add button `Sort new files automatically` |
| No access | `lock` glyph, title `Sift cannot open Downloads.`, body `Allow it in System Settings › Privacy & Security › Files and Folders.`, button `Open Privacy Settings` |
| Folder missing | title `This folder is gone.`, body `It may have been moved or its drive is disconnected.`, buttons `Locate…` and `Remove from Sift` |
| Sorting | Files fly (5.3). Action bar shows a progress bar and `Sorting 64 of 127`. |
| Done | The list is replaced by a result card (below) |
| Partial failure | Result card with a `warn` section: `3 files could not be moved.` and a per-file reason (`In use by Preview`, `No permission`, `Disk is full`), plus `Try Again` |

**Result card** (centred, 420 wide, `.regularMaterial`, radius 20):

```
              127                         ← bigNumber
        files named and sorted            ← heading
   Finance 82 · Travel 14 · Screenshots 31
   21 left alone · 3 waiting in Inbox

   [ Undo ]   [ Show in Finder ]   [ Done ]
```

### 4.4 Inbox

Files that auto-sort or a Finder service held back because Sift was unsure. Same row design as review, one flat list, newest first, with the source folder in the caption. Selecting a row always opens the inspector, since every Inbox file needs a look.

- Row hover actions: `File It` (A) and `Leave Alone` (X). Bottom bar: `File 4`, `Leave All Alone`.
- Empty: `tray` glyph, title `Nothing needs you.`, body `Files Sift is unsure about will wait here.`

### 4.5 Why this name (inspector)

Opens with ⌘I, the Why hover button, or by selecting a row while it is open. 320 pt inspector in the main window; in the compact panel and from the menu bar it is a 760 × 560 sheet with the page on the left and fields on the right.

```
┌─────────────────────────────────┐
│ ┌─────────────────────────────┐ │
│ │                             │ │
│ │   Page render, white,       │ │   ← page shadow, fits width,
│ │   highlight boxes on top    │ │     pinch or ⌘+/− to zoom
│ │                             │ │
│ └─────────────────────────────┘ │
│        ‹  Page 1 of 3  ›        │
│                                 │
│ Nimbus Cloud Services Invoice   │   ← name, wraps, tokens
│ 2026-10-02 $138.80.pdf          │
│ was invoice (3).pdf             │
│ [doc.text Invoice] [Finance]    │
│                                 │
│ FROM                      ▮▮▮   │
│ Nimbus Cloud Services           │
│ WHEN                      ▮▮▮   │
│ 2 Oct 2026 · "Issued"           │
│ HOW MUCH                  ▮▮▯   │
│ $138.80 · "Total"               │
│   also seen: $0.00 "Amount due" │
│                                 │
│ WHY                             │
│ • The word INVOICE is at the    │
│   top of the page.              │
│ • The total is next to "Total". │
│ • "Amount due" is $0.00 because │
│   it was paid, so Sift used the │
│   total.                        │
│                                 │
│ ▸ All text Sift read            │
│ ▸ Other names                   │
└─────────────────────────────────┘
```

- **Highlight boxes:** one per evidence item, drawn over the page from its normalised rect. Rounded rect radius 3, inset −2 pt, stroke 1.5 pt in the field colour, fill field colour at 16%. A small tag above each box holds the field label in `label`, white on the field colour, radius 3.
- **Linking:** hovering a field row, a name token or a box brightens that box (fill 30%, stroke 2 pt) and dims the others to 35% opacity. Clicking a field row scrolls and zooms the page to its box and flips to its page.
- **Per-field confidence:** three bars, filled in the field colour. One bar is shown in `warn`.
- **Editing:** each field value is editable in place. Clicking a different text region on the page while a field is in edit mode assigns that text to the field. The name updates live.
- **Other names:** up to three alternatives, each a one-click replacement.
- **All text Sift read:** selectable monospaced text, with `Copy`.
- Photos show the image, detected scene labels as chips, and a 120 pt map snapshot when a location exists. Audio shows a waveform and the transcript excerpt Sift used.
- States: loading shows the page with a shimmer band; unreadable shows `Sift could not read this file.` with the reason and `Open in Preview`.

### 4.6 Search

Toolbar field on every screen (⌘F), placeholder `Search by what it is`. A global panel opens from any app with ⌃⌥S: a 640 pt wide `.thickMaterial` panel, radius 20, centred in the upper third of the screen, the same field at 20 pt and the top 6 results.

```
┌────────────────────────────────────────────────────────────────────────┐
│ ⌕ nimbus invoices october                                          ✕  │
│ [From: Nimbus Cloud Services ✕] [Invoice ✕] [Oct 2026 ✕]   + Filter    │
├────────────────────────────────────────────────────────────────────────┤
│ 3 files · $416.40 total                                    Sort: Best ▾│
│ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf                 │
│   …Managed PostgreSQL db.m3 · 744 hrs · $107.88…        Downloads/Finance │
│ ▯ Nimbus Cloud Services Invoice 2026-10-16 $138.80.pdf                 │
│ ▯ Nimbus Cloud Services Invoice 2026-10-30 $138.80.pdf                 │
└────────────────────────────────────────────────────────────────────────┘
```

- Results update as the user types, debounced 120 ms. Keyword matches appear first and instantly; meaning matches merge in below under the divider label `Related`.
- Sift turns recognised parts of the query into removable filter chips (sender, kind, month or year, category, place). `+ Filter` adds one manually.
- Each result shows a one-line excerpt with matched words in `name` weight and accent colour, and the current location.
- When every result has an amount in one currency, the summary line shows the total. Mixed currencies show one total per currency.
- Return opens the file; Space is Quick Look; ⌘↩ reveals in Finder; ⌘I opens Why. Rows drag out as files.
- Empty field: `Recent` (last 8 files Sift handled) and `Try` with three example queries built from the user's own library (`receipts over $100`, `flight to Tokyo`, `screenshots from last week`).
- No results: `Nothing matches "…".` and, if unscanned folders exist, `Sift has not read Documents yet.` with `Read Documents`.
- Index building: a thin progress line under the field and `Still reading 212 files. Results may be incomplete.`

### 4.7 History and undo

A timeline of batches grouped by day (`Today`, `Yesterday`, then dates), newest first.

```
TODAY
┌────────────────────────────────────────────────────────────────────────┐
│ 2:14 PM   Sorted 127 files from Downloads                    [ Undo ]  │
│           Finance 82 · Travel 14 · Screenshots 31                      │
│ ▾ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf   [ Put Back ]│
│     was invoice (3).pdf · Downloads → Downloads/Finance                │
│   ▯ …                                                                  │
├────────────────────────────────────────────────────────────────────────┤
│ 11:02 AM  ⚡ Auto-sorted 1 file                                [ Undo ]  │
│ 9:40 AM   Renamed 4 files from Finder                         Undone · Redo │
└────────────────────────────────────────────────────────────────────────┘
```

- Sources are labelled: manual sort, `Auto-sorted` (bolt), `from Finder`, `Duplicates cleaned`.
- **Undo** restores every file in the batch to its original folder and original name, runs the fly animation in reverse, and removes folders Sift created that are now empty. The card then reads `Undone` with `Redo`.
- **Put Back** does the same for one file.
- ⌘Z in the main window undoes the most recent batch; ⇧⌘Z redoes it.
- Conflicts are handled without a dialog and reported on the card: original name taken → restored as `name (restored).ext`; file moved or renamed by the user since → found by file identity and still restored; file gone → row shows `Missing` with `Locate…`; in Trash → `In Trash` with `Put Back`.
- History never expires. Settings has `Clear History…` (confirmation: `Clear history? Files stay where they are, but you will no longer be able to undo these changes.`).
- Empty: `clock.arrow.circlepath` glyph, title `No changes yet.`, body `Everything Sift does is listed here, and can be undone.`

### 4.8 Rules

Rules are written as sentences with editable parts. Three types.

```
Rules                                                         [ + New Rule ]

SUGGESTED
┌────────────────────────────────────────────────────────────────────────┐
│ You changed "HDFC Bank Limited" to "HDFC" 3 times.                     │
│ Always call it HDFC?                           [ Not Now ] [ Always ]  │
└────────────────────────────────────────────────────────────────────────┘

NAMES
  Call [Nimbus Cloud Services] → [Nimbus]                            ●
ROUTES
  When [From] [is] [Lumen Studio] file under [Work/Clients/Lumen]    ●
  When [Kind] [is] [Screenshot] and [older than] [30 days] move to [Trash]  ○
IGNORE
  Never touch files [in] [~/Downloads/Torrents]                      ●
  Never rename files [from] [Figma]                                  ●
```

- Bracketed parts are inline menus or text fields. Conditions: From, Kind, Category, Name contains, Text contains, Amount over/under, Older than, In folder. Actions: file under, name with template, move to Trash, leave alone.
- Each rule has an enable switch, drag-to-reorder within its section (first match wins), and delete on ⌫.
- A new or edited rule shows a live line beneath it: `Matches 14 files Sift has read.` with `Show`.
- Suggestions appear after the same correction is made 3 times. `Not Now` hides the suggestion for that pair permanently.
- Empty: title `No rules yet.`, body `Sift works without any. Add one when you want something handled your way.`

### 4.9 Settings

Standard Settings window, 560 wide, five tabs.

**General** — Start at login · Show Sift in the menu bar (always on, disabled, with caption `Sift lives in the menu bar so auto-sort can run.`) · Show notifications at the top of the screen · Play a sound when files are sorted (off) · Global search shortcut recorder · `Clear History…`.

**Folders** — the watched folder list with per-folder switches `Sort new files automatically` and `Include subfolders` (off), `+` and `−`, and a `Where sorted files go` note: `Into folders beside the originals, like Downloads/Finance.` with an `Edit folder names…` sheet (one text field per category).

**Naming**

```
Template   [ {who} ][ {what} ][ {date} ][ {amount} ]            Preset: Readable ▾
Add        {who} {what} {amount} {date} {place} {original}

Preview    Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf
           Indus Airways Ticket Delhi to Tokyo 2026-11-16.png
           Beach Sunset Goa 2026-01-04.heic
           Screenshot Figma Checkout Flow 2026-11-01 14.32.png

Date       2026-10-02 ▾        Separator   Space ▾
▸ Different templates for some kinds
```

Tokens are draggable capsules in their field colour; literal text can be typed between them. The preview uses the user's own files once any have been read. A token with no value is dropped along with adjacent literal text. Date menu: `2026-10-02`, `2026-10`, `2 Oct 2026`. Separator menu: Space, ` - `, `_`. An empty template or one with no tokens shows `A name needs at least one token.` in `danger` and disables saving.

**Engine** — three stacked cards, radio-selected.

```
◉ Built in                                                    Always available
  Reads text and layout with Apple Vision. Instant.

○ Apple Intelligence                                              Available
  Uses the model already on this Mac for harder documents.

○ Sift Model                                                       1.1 GB
  Smarter names for messy scans, letters and long documents.
  Runs entirely on this Mac.                               [ Download ]
```

Sift Model card states:

| State | Card content |
|---|---|
| Not downloaded | `1.1 GB` · `Download` |
| Not enough space | `Needs 1.1 GB. This Mac has 640 MB free.` in `warn`, button disabled |
| Downloading | Linear progress, `412 MB of 1.1 GB · about 2 minutes`, `Pause` |
| Paused | `Paused at 412 MB`, `Resume`, `Cancel` |
| Verifying | Indeterminate bar, `Checking the download…` |
| Ready | `Ready` with `checkmark.circle.fill` in accent, `Remove…` |
| Failed | `The download did not finish.` in `danger`, `Try Again` |
| In use | `Ready` + caption `Using about 1.4 GB of memory while reading.` |

Apple Intelligence shows `Requires macOS 26` or `Turn on Apple Intelligence in System Settings` when unavailable, and cannot be selected. Footer for the tab: `Whichever engine you choose, your files never leave this Mac.` After switching engines, offer `Re-read 38 files Sift was unsure about`.

**Shortcuts** — the table from section 6, with the global ones editable.

### 4.10 Duplicates

```
Duplicates                                   6 sets · 48 MB to recover

┌────────────────────────────────────────────────────────────────────────┐
│ Identical · 3 copies                                                   │
│ ◉ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf    Keep       │
│      Downloads/Finance · 84 KB · 2 Oct                                 │
│ ○ ▯ invoice (3).pdf                                         To Trash   │
│      Desktop · 84 KB · 2 Oct                                           │
│ ○ ▯ invoice (4).pdf                                         To Trash   │
├────────────────────────────────────────────────────────────────────────┤
│ Same content · 2 versions                                              │
│ ◉ ▯ Beach Sunset Goa 2026-01-04.heic       4032 × 3024      Keep       │
│ ○ ▯ IMG_4471.jpg                           1280 × 960       To Trash   │
└────────────────────────────────────────────────────────────────────────┘
                              [ Keep All ]   [ Move 7 Copies to Trash ]
```

- `Identical` means byte-for-byte. `Same content` means the same document or picture in a different file (re-download, re-export, resized); these are never pre-selected for Trash beyond Sift's pick, and each set can be compared side by side with Space.
- Sift's pick to keep, in order: already sorted by Sift, highest resolution or largest, has a real name, oldest.
- Copies go to the Trash, never deleted. The batch appears in History and can be undone.
- A `Keep Both` action on a set dismisses it permanently.
- Empty: title `No duplicates.`, body `Sift checks as it reads.`

### 4.11 Menu bar popover

Menu bar item: the Sift glyph (section 7) as a template image. While reading or sorting, its dots fall through the bar in a 1.2 s loop. When the Inbox is not empty, a 5 pt accent dot sits at the top right.

Popover: 340 wide, `.thickMaterial`, radius 14, opens with `MenuBarExtra(.window)`.

```
┌──────────────────────────────────────────┐
│ ⚡ Auto-sort                        [ ● ] │
│   Watching Downloads and Desktop         │
├──────────────────────────────────────────┤
│ ⌕ Search by what it is                  │
├──────────────────────────────────────────┤
│ NEEDS A LOOK                           4 │
│ ▯ Daily Basket Bill 2026-11-09 ₹1,284    │
│   ● Two totals                [ Review ] │
├──────────────────────────────────────────┤
│ JUST NOW                                 │
│ ▯ Nimbus Cloud Services Invoice 2026…    │
│   Finance · 2 min ago            [ Undo ]│
│ ▯ Screenshot Figma Checkout Flow 2026…   │
│   Screenshots · 1 hr ago         [ Undo ]│
├──────────────────────────────────────────┤
│ Sort Downloads Now                 148   │
│ Open Sift                           ⌘O   │
│ Settings…                           ⌘,   │
│ Quit Sift                           ⌘Q   │
└──────────────────────────────────────────┘
```

- `Needs a look` shows at most 2 files, then `2 more…`. `Just now` shows the last 3 handled files. Rows drag out as files; clicking reveals in Finder.
- Files can be dropped on the menu bar item to rename and sort them (same flow as the Finder service).
- Fresh state: `Nothing yet. New files will show up here.`
- Auto-sort off: subtitle `Off. New files stay where they land.`
- Working: a row under the header with a determinate bar, `Reading 12 of 40 in Downloads`.

### 4.12 Notch toast

A borderless, non-activating `NSPanel` at status-bar level, on the screen with the menu bar, visible on all Spaces. It never takes focus.

- **Notched displays:** a pure black shape that grows out of the notch to 440 × 68, bottom corners radius 22, top edge flush with the screen so it reads as the notch expanding. Text is white.
- **Other displays:** a 440 × 56 capsule, dark `.ultraThinMaterial` with a white 12% hairline, 8 pt below the menu bar.

```
   ╭────────────────────────────────────────────────────────╮
   │ ▯  Nimbus Cloud Services Invoice 2026-10-02 $138.80    │
   │    Filed in Finance                          [ Undo ]  │
   ╰────────────────────────────────────────────────────────╯
```

| Event | Line 1 | Line 2 | Button |
|---|---|---|---|
| One file sorted | new name (middle-truncated) | `Filed in Finance` | `Undo` |
| Several within 3 s | `6 new files sorted` | `Finance 4 · Screenshots 2` | `Undo` |
| Unsure | old name | `Sift is not sure about this one` | `Review` |
| Finder rename | `4 files renamed` | first new name | `Undo` |
| Undone | `Put back` | original name | — |
| Failed | file name | `Could not be moved. It is open in Preview.` | `Retry` |

Shows for 5 s; hovering pauses the timer; clicking the body reveals the file in Finder; swiping up or pressing Esc while hovered dismisses. Undo from the toast shows the `Undone` variant for 2 s. Toasts are suppressed while a full-screen app is frontmost or when notifications are off in Settings; the menu bar dot still appears. Never more than one toast on screen; later events replace the current one with a cross-fade.

Auto-sort waits until a new file's size has been stable for 2 s before reading it.

### 4.13 Finder services

Two macOS Services, shown in Finder's right-click menu under Quick Actions or Services, for files and folders: **Rename with Sift** and **Sort with Sift**.

- **Instant path:** 1–5 files, all Sure. Sift acts immediately and shows the notch toast with Undo. No window.
- **Review path:** more than 5 files, any file in the Check band, or a folder. A compact floating panel opens near the pointer: 560 × 480, `.thickMaterial`, radius 20, the same rows as review, a title (`Rename 12 files` / `Sort 12 files`), and one primary button (`Rename 9` / `Sort 9`). Esc cancels. Why opens as a sheet.
- **Rename** changes names in place. **Sort** renames and files into category folders beside the files' current location.
- Nothing readable: toast `Sift left these alone` / `They already have clear names.`
- If the app is not running, the service launches it without showing the main window.
- Services can be hidden by macOS until enabled. Onboarding step 3 and Settings › General show `Not seeing it? Turn on Sift in System Settings › Keyboard › Keyboard Shortcuts › Services.` with an `Open Keyboard Settings` button.

### 4.14 Command line

The `sift` executable mirrors the app: `sift scan <folder>`, `sift sort <folder> [--dry-run]`, `sift why <file>`, `sift undo [batch]`, `sift search "<query>"`. Output is plain aligned text, old name → new name, one file per line; `--json` for scripts. `--dry-run` is the default for `sort` unless `--yes` is passed. CLI batches appear in History.

---

## 5. Motion

Four named springs, defined once in `Theme.Motion`.

| Token | Value | Use |
|---|---|---|
| `snap` | `.spring(response: 0.28, dampingFraction: 0.86)` | Hover, selection, chips, toggles |
| `glide` | `.spring(response: 0.45, dampingFraction: 0.84)` | Panels, inspector, list insertions, name morph |
| `fly` | `.spring(response: 0.55, dampingFraction: 0.80)` | Files travelling to folders |
| `settle` | `.spring(response: 0.50, dampingFraction: 0.62)` | Landing bounce on shelf tiles, toast arrival |

Fades without movement use `.easeOut(duration: 0.18)`. Nothing in the app animates longer than 2.4 s in total, and nothing loops except the menu bar glyph while working.

### 5.1 Scan reveal

Used in onboarding step 2 and when a page first appears in the Why inspector.

1. The page fades in at scale 0.97 → 1 (`glide`).
2. A soft light band, 22% of page height, white at 35% with feathered edges and blend mode `.plusLighter`, sweeps top to bottom once in 0.9 s, linear.
3. As the band passes each evidence box, the box draws on: stroke `trim` 0 → 1 in 0.25 s ease-out, then fill fades in over 0.15 s, then its label tag pops in with `snap`. The page order of boxes drives the timing, so discovery reads top to bottom.
4. Each field on the right fades up 6 pt (`glide`) 80 ms after its box completes.
5. When the last field lands, the name morph runs.

### 5.2 Name morph

Used whenever a file gets its new name (scan rows, onboarding, Finder panel).

1. The old name, in `name` position, shrinks and moves to the `was` line: font cross-fades to `was`, colour to `textSecondary`, y +18 pt, `glide`. The prefix `was ` fades in.
2. The new name arrives token by token, 45 ms apart: each token starts at opacity 0, y +8 pt, blur 4, and resolves with `glide`.
3. Each token carries a 2 pt underline in its field colour that holds for 0.6 s and then fades over 0.3 s.
4. When a user changes one token, only that token cross-fades with `.contentTransition(.interpolate)`; numbers use `.contentTransition(.numericText())`.

In long lists, only rows on screen animate; rows that resolve off screen appear in their final state.

### 5.3 Files fly into folders

Runs when the user presses Sort.

1. The action bar button morphs into a progress bar (`glide`).
2. Each checked row's thumbnail lifts out of its row into a window-level overlay layer: scale 1 → 1.08, `lifted` shadow, 0.12 s.
3. It travels to its shelf tile along a curved path (a quadratic curve whose control point is 80 pt above the midpoint), scaling to 0.3 and rotating by a fixed ±4° derived from its index. Position uses `fly`. Opacity drops to 0 over the last 15% of the path.
4. On landing, the tile bounces 1 → 1.10 → 1 (`settle`), its glyph chip flashes to 30% fill for 0.2 s, and its count rolls up with `.numericText()`.
5. The source row collapses (height → 0, opacity → 0, `glide`).
6. Flights are staggered 40 ms. At most 24 thumbnails fly individually; the rest go as one stack of three offset thumbnails per category with a `+103` badge. Total duration is capped at 2.2 s whatever the batch size.
7. When the last flight lands, a `.alignment` haptic fires, the optional sound plays, and the list cross-fades to the result card, whose big number counts up from 0 in 0.6 s.

Positions come from anchor preferences on rows and tiles. Flights are purely visual and start at once; the real file moves run concurrently, and a failed move sends that thumbnail back along its path to a restored row marked in `warn`.

Undo plays the same flight from tile to list, at 0.8× duration.

### 5.4 Notch toast

- **In (notched):** the black shape starts at the notch's exact width and 0 extra height, then expands to full size with `settle`; content fades in 0.12 s after the shape starts, thumbnail first (scale 0.6 → 1), then text.
- **In (other displays):** the capsule drops from y −20 with opacity 0 → 1, `settle`.
- **Out:** content fades in 0.1 s, then the shape retracts into the notch (`glide`) or lifts and fades.
- **Undo pressed:** the button text swaps to a checkmark (`snap`), the lines cross-fade to the `Put back` variant, and the toast leaves after 2 s.

### 5.5 Smaller moments

- Inspector slides in from the trailing edge with `glide`; the list reflows rather than being covered.
- Shelf tile under a dragged row scales to 1.06 and gains an accent ring (`snap`).
- Shimmer on unread rows: a 1.1 s linear gradient pass, `textTertiary` at 20% → 40% → 20%.
- Onboarding steps: outgoing content moves −40 pt and fades; incoming arrives from +40 pt (`glide`).
- Model download completing: the progress bar fills, then the card's status swaps to `Ready` with a checkmark drawn by `trim` in 0.3 s.

### 5.6 Reduce Motion

All movement becomes a 0.2 s cross-fade. Files do not fly: rows fade out and counts update in place. The scan band and token stagger are skipped; boxes and names appear together. The toast fades in place. The menu bar glyph does not animate; it shows a static filled variant while working.

---

## 6. Keyboard and accessibility

### Shortcuts

| Keys | Action |
|---|---|
| ⌃⌥S (global, editable) | Search panel |
| ⌘1 – ⌘6 | Inbox, first folder, All Files, Duplicates, History, Rules |
| ⌘F | Focus search |
| ⌘R | Read the current folder again |
| ⌘↩ | Sort / File / confirm the primary action |
| ↑ ↓ | Move through rows; ⇧ extends selection |
| Space | Quick Look |
| ↩ | Edit name; Tab and ⇧Tab move between tokens; Esc cancels |
| ⌘I | Why this name |
| ⌘D | Choose destination (opens the chip menu) |
| X | Check or uncheck the row |
| A | File it (Inbox) |
| ⌘⌫ | Leave alone |
| ⌘Z / ⇧⌘Z | Undo / redo the last batch |
| ⌘⇧R | Reveal in Finder |
| ⌘O | Open the file |
| ⌘, | Settings |
| ⌘. | Stop reading |

Every action is also in the menu bar menus (File, Edit, View, Go, Window, Help) and every row has a context menu with the same items.

### Accessibility

- **VoiceOver:** each row is one element: `Nimbus Cloud Services Invoice, 2 October 2026, 138 dollars 80. Was invoice 3 dot pdf. Going to Finance. Selected.` Custom actions: Edit Name, Why This Name, Change Folder, Leave Alone. Doubt chips are read as part of the row (`Needs a look: two totals found`).
- **Evidence:** the page is an image labelled `Page 1 of 3`; each highlight box is a child element (`From: Nimbus Cloud Services`). The field list is the primary, fully equivalent path, so nothing depends on seeing the boxes.
- **Announcements:** post on scan complete (`148 files read, 3 need a look`), on sort complete, and on undo. The notch toast posts an announcement and its Undo is reachable from the menu bar popover, since the panel never takes focus.
- **Colour:** field and category colours are always paired with a text label or symbol. Check uses a dot plus words. All text meets 4.5:1; the accent meets it on both appearances.
- **Increase Contrast:** hairlines go to 30% opacity, highlight strokes to 2.5 pt, materials become solid.
- **Reduce Transparency / Reduce Motion:** as specified in sections 3 and 5.6.
- **Text size:** all type tokens are scaled through `@ScaledMetric`; rows grow in height rather than truncating. Names middle-truncate only as a last resort and show the full name in a tooltip.
- **Keyboard:** Full Keyboard Access reaches every control; focus rings use the accent. Token menus open with ↓.
- **Hit targets:** 28 × 28 minimum, including hover-only buttons, which are also in the context menu and reachable by keyboard.

---

## 7. App icon and menu bar glyph

**Concept: loose dots above a line become ordered names below it.** That is the product in one picture, with no folder, no document and no sparkle.

Draw on a 1024 × 1024 canvas.

1. **Plate:** rounded rect 824 × 824 centred, continuous corner radius 185. Vertical gradient `#0E9AA0` (top) → `#06565C` (bottom). Drop shadow black 30%, radius 20, y 10.
2. **Top sheen:** the plate shape filled with a radial gradient centred at (512, 120), radius 620, white 28% → 0%.
3. **Loose dots (upper half):** seven white circles at 70% opacity, at fixed positions, deliberately uneven:
   (300, 250, r 34) · (430, 205, r 22) · (560, 275, r 40) · (700, 225, r 26) · (370, 365, r 26) · (505, 400, r 18) · (650, 375, r 32).
4. **The sieve:** a capsule from x 190 to 834, centred on y 500, height 28, white at 22%, with a 2 pt white 55% top-edge highlight. A blurred copy beneath it (black 18%, blur 14, y +10) gives the glass bar depth.
5. **Ordered names (lower half):** three white capsules at 96% opacity, height 54, left-aligned at x 270: widths 484 (y 610), 360 (y 700), 420 (y 790). Each has a white circle of r 27 to its left at x 222, the dot that came through and became a name.
6. **Inner edge:** 2 pt inside stroke on the plate, white 25% at the top fading to 0% by mid-height.

Render at 16, 32, 64, 128, 256, 512 and 1024 (plus @2x) and pack with `iconutil`. At 32 px and below, draw the simplified version: three dots, the bar, two capsules, all at 100% white.

**Menu bar glyph:** 18 × 18 pt template image, drawn in code: three dots (r 1.4) at (4.5, 3.5), (9, 4.5), (13.5, 3), a 14 × 1.5 capsule at y 8, and two capsules of height 2.2 at y 11.5 (width 12) and y 15 (width 8), left-aligned at x 3. Working state: the dots translate downward through the bar and fade, 1.2 s loop. Inbox state: add a 5 pt accent dot at the top right, drawn as a separate non-template layer.

**In-app use:** the same drawing at 96 pt on onboarding step 1 and at 64 pt in the About panel. No other logo lockups.

---

## 8. Voice

- Plain, short, calm. Sentences end with full stops. No exclamation marks, no "Oops", no "AI", no "magic", no emoji.
- Sift is named when it acts or cannot act (`Sift is not sure about this one`). The user's things are theirs (`your Inbox`).
- Verbs: **read** (not scan or analyse), **name** (not smart rename), **file** or **sort**, **put back**, **leave alone**.
- Buttons are verbs with a count when one applies: `Sort 127 files`, `Move 7 Copies to Trash`.
- Errors say what happened and what to do, in that order, in one or two sentences.
- Privacy is stated once in onboarding and once in Settings › Engine. It is not repeated on every screen.
