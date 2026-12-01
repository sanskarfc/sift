# Sift — Design Spec

Sift reads the files piling up in Downloads, Desktop and Documents, gives each one a name that says what it is, and files it into a folder beside where it landed. Everything runs on the Mac. This document is the single source of truth for product behaviour, visuals, copy and motion. Where it says a number, use that number.

Platform constraints: macOS 14+, SwiftUI + AppKit. SwiftPM builds the engine, CLI and app; an XcodeGen project packages the app and its extensions (docs/PLAN.md 2a). No asset catalog, no storyboards. All colours, icons and the app icon are defined in code. Build against the installed SDK: use `Material` and `NSVisualEffectView`, not the macOS 26 glass APIs.

---

## 1. Principles

1. **Show the evidence.** Every word in a new name is linked to the place on the page it came from. Every answer cites its page, every cleanup suggestion and folder group states its reason. Sift never asks to be trusted; it shows its work.
2. **Nothing moves until you say so, and everything can come back.** Review is a preview. Undo works per file and per batch, and never expires. Sift never deletes: the furthest anything goes is the Trash.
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
| Search | Semantic box | Semantic + keyword, field filters, live totals ("3 invoices · $416.40"), bulk actions with preview; Hindi and Indian languages with an optional download |
| Command bar | ⌘K | One bar for files, commands and questions, from any app |
| Ask | Answers | Answers that cite the page and box they came from; totals done by arithmetic and shown with their rows; says so when it cannot find it |
| Cleanup | Five lists | Five lists, each file with its reason, Trash or hold, one Undo |
| Tidy | None | Groups sibling folders by name, review first, one Undo |
| Why sheet | Thumbnail, was-name, tag, what it saw | Full page with highlight boxes, per-field confidence, reasons, extracted text, alternative names |
| Photos | Not covered | Scene + place + date |
| Duplicates | Duplicates folder | Exact and near-duplicate review, extras go to a Duplicates folder or the Trash, undoable |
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

- Radii (all `style: .continuous`): 1.5 line (field ticks) · 3 tag (labels on the page) · 4 thumb · 6 chip · 8 button · 10 control and row · 12 large button · 14 card · 20 sheet and panel · 28 onboarding hero. Thumbnails radius 4.
- Spacing scale: 2, 4, 8, 12, 16, 24, 32, 48. Row padding 12 horizontal, 8 vertical. Card padding 16. Window content margins 24.
- Shadows: `card` black 6%, radius 8, y 2 · `lifted` black 18%, radius 24, y 12 (flying files, dragged items) · `page` black 12%, radius 16, y 6 (document preview). Dark mode: same values, opacity × 1.6.
- Minimum hit target 28 × 28.
- Layout (`Theme.Layout`): reading column 760 (History, Duplicates, Rules, Ask, Tidy: centred, never wider) · list column 960 (Review, Cleanup, Inbox: rows, shelf and action-bar contents centred and never wider, so a name and its folder stay in one glance on a wide window; the bar and shelf materials still span the pane) · window margin 24 · action bar and shelf 64 minimum · result card 420. No pane invents its own width.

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

| `field` | `.system(size: 20)` | The command bar's field |
| `answer` | `.system(size: 15)` | An answer's sentence in Ask |
| `badge` | `.system(size: 11, weight: .semibold, design: .rounded)` + `.monospacedDigit()` | Counts in capsules and citation marks |
| `key` | `.system(size: 12, weight: .medium, design: .rounded)` | Key caps |

**Glyphs.** SF Symbols used as controls and marks take one of seven sizes through `.glyph(_:)`, and scale with text size like type: `chevron` 8 bold (disclosure chevrons, small plus and close marks) · `mark` 10 semibold (inline marks, checkbox ticks, arrows) · `small` 12 medium (sidebar and field glyphs) · `body` 13 (row glyphs) · `control` 15 (radios, option glyphs) · `large` 18 medium (the command bar and Settings tabs) · `hero` 40 light (empty states). Field tags drawn on the page use `Theme.tag(small:)` (7.5 or 6 pt bold) and do not scale, because the page does not.

No view writes a font size or a corner radius. The only literals left are sizes derived from a parameter (a glyph that fills a chip of a given size) and the app icon's geometry in section 7.

Serif is for headlines only, at most one per screen. New names are proportional and medium; old names are small and monospaced, so the before and after read differently at a glance. Amounts and dates in lists use `.monospacedDigit()`.

### Kind symbols

invoice `doc.text` · receipt `receipt` · bill `scroll` · statement `tablecells` · payslip `dollarsign.square` · tax `percent` · ticket `ticket` · boarding pass `airplane.departure` · booking `bed.double` · itinerary `map` · contract `signature` · resume `person.crop.rectangle` · letter `envelope` · screenshot `camera.viewfinder` · photo `photo` · scan `doc.viewfinder` · audio `waveform` · video `film` · archive `doc.zipper` · installer `shippingbox` · code `chevron.left.forwardslash.chevron.right` · ebook `book.closed` · document `doc`

Check each name with `NSImage(systemSymbolName:)` at launch in debug builds and fall back to `doc`.

Other symbols: Inbox `tray` · Ask `questionmark.bubble` · Cleanup `archivebox` · Tidy `rectangle.3.group` · Command bar `command` · History `clock.arrow.circlepath` · Duplicates `square.on.square` · Rules `slider.horizontal.3` · Undo `arrow.uturn.backward` · Why `sparkle.magnifyingglass` · Auto-sort `bolt` · Left alone `minus.circle`.

---

## 4. Surfaces

### 4.0 Pane anatomy

Every pane that moves files is built from the same four parts, defined once in `Kit.swift`. A pane does not draw its own.

- **Action bar** (`ActionBar`). Pinned to the bottom, 64 pt minimum, bar material with a hairline above, solid under Reduce Transparency. Left: `BarStatus`, two lines — what is selected in `name` (`7 selected`, `4 selected · 5.4 MB`, `5 folders into 2 groups`, `Nothing selected`), and the promise in `caption` (`Nothing has moved yet.`). Right: at most one choice control, at most one quiet button, and exactly one primary button. ⌘↩ presses the primary button in every pane.
- **Primary button.** A verb with its count, in title case: `Sort 7 Files`, `Move 4 Files to Trash`, `Hold 4 Files`, `Tidy 5 Folders`, `Move 6 Copies`, `File 3 Files`. With nothing selected it keeps the verb, drops the count and is disabled (`Sort`, `Move to Trash`); it never reads `Move 0 Files` or turns into a status (`Nothing selected` belongs on the left). Button labels never wrap and scale with text size.
- **Outcome.** What happened is reported where the user is looking and never blocks work that remains.
  - *Rows remain* (files still to check, other Cleanup lists): the list stays. The left of the action bar becomes `BarOutcome` — an accent `checkmark.circle.fill`, `7 files sorted`, the breakdown in `caption`, then `Undo` and, where it helps, `Show in Finder`. It stays until the next action.
  - *Nothing remains*: the list gives way to `OutcomeCard` (centred, 420 wide, radius 20): one `bigNumber` that counts up in 0.6 s (a count) or appears whole (a size), a `heading`, an optional breakdown and note, then `Undo` · `Show in Finder` · `Done`.
  - *Something failed*: always the card, with `FailureList` — `3 files could not be moved.` in `warn`, up to four reasons, `and 2 more`, `Try Again`.
- **Acting is immediate.** Rows leave the list as the button is pressed (`glide`); the file moves follow. Anything that could not move comes back to its row and is reported. No pane shows a spinner while it applies.
- **Looking.** A pane that has nothing yet shows `SkeletonRows`: plain shimmering rows that fade down the list. A skeleton promises rows, never section titles, counts or a layout Sift does not know yet. A pane that already has a list keeps it on screen while it looks again and swaps in the new one when ready; it is never blanked to refresh. The toolbar says what is happening in `caption` (`Looking through Downloads and Desktop`), and the pane's sidebar row carries the one spinner.
- **Empty.** `EmptyState`: 40 pt light glyph, serif `title` ending in a full stop, one sentence, at most two buttons.

### 4.1 App shell

Regular app with a Dock icon while a window is open; when the last window closes, switch to `.accessory` so only the menu bar item remains. Main window default 1120 × 720, minimum 880 × 560, unified toolbar, full-size content view.

```
┌───────────────┬──────────────────────────────────────────────┬──────────────┐
│ ● ● ●         │  Downloads                 [ Search      ⌘F ] │  [i] Why     │
│               ├──────────────────────────────────────────────┤              │
│ ▸ Inbox    4  │                                              │  Inspector   │
│   Ask         │                                              │  320 pt,     │
│               │                                              │  toggled     │
│ SORT          │              Content                         │  with ⌘I     │
│   Downloads   │                                              │              │
│   Desktop     │                                              │              │
│   + Add Folder│                                              │              │
│               │                                              │              │
│ LIBRARY       │                                              │              │
│   All Files   │                                              │              │
│   Finance  82 │                                              │              │
│   …           │                                              │              │
│               │                                              │              │
│ Duplicates  6 │                                              │              │
│ Cleanup    38 │                                              │              │
│ Tidy        2 │                                              │              │
│ History       │                                              │              │
│ Rules         │                                              │              │
├───────────────┤                                              │              │
│ ⚡ Auto-sort ◯ │                                              │              │
└───────────────┴──────────────────────────────────────────────┴──────────────┘
```

- Sidebar 220 pt. Section headers use `label`. Counts use `count` in `textSecondary`; the Inbox count is an accent capsule.
- Library categories with zero files are hidden.
- The sidebar footer is the Auto-sort switch, always visible. Subtitle under it: `Off` / `Watching 3 folders`.
- Search is the toolbar field on every screen; typing replaces the content area with results (4.6). ⌘K opens the command bar (4.15) over any screen.
- Cleanup and Tidy counts are what Sift last found (files, groups); they are `count` in `textSecondary`, never an accent capsule, because nothing there needs the user.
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

        [ Try It on Sample Files ]  [  Take a Look  ]   ← quiet + primary (↩), both large
       Nothing will be renamed or moved yet.         ← caption
```

Sample files are a first-class way in, not a footnote: a large quiet button beside the primary. When no folder is checked or readable, `Try It on Sample Files` is the only button, primary, and takes ↩, so there is always one obvious next step.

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

   ✓ Arijit Live Ticket 2026-12-06 ₹4,998.png  → Travel     ← the list: last 3 read, newest first,
   ✓ Brightwave Energy Bill 2026-11-04 ₹2,304.pdf  → Finance   each older row 30% fainter

   3 of 12                                       [ Back ]  [ Continue ]
```

The first file is the first impression: its page is up at once, its fields land from 0.35 s (110 ms apart), and its new name starts to morph by about 1.2 s. Later files wait 0.6 s before their fields. A field tag that does not fit beside its box sits above it; it never runs off the page.

The page is 200 × 232 so the list fits under the name. Each file joins the list (`glide`, from 10 pt above) as the next one takes the page.

**Sample files skip step 3.** On the sample path the dots show two steps and the primary button on this step is `Review 8 Files`, which opens the main window with the samples read and ready to sort. Auto-sort and Start at login are about the user's own folders; they are not asked about, and Start at login is not switched on, for someone who has not seen the switch. They meet Auto-sort in the sidebar footer and in the folder's empty state after the first sort.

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
│ 127 selected                                        [ Sort 127 Files ] │  ← action bar (4.0)
│ Nothing has moved yet.                                                 │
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
| Done, rows remain | The list stays with what is left to check. The action bar reports `7 files sorted` with `Undo` and `Show in Finder` (4.0) |
| Done, nothing left | The list is replaced by a result card (below) |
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

**Where the `What` box goes.** When a heading says what the page is (`INVOICE`), the box is on the heading. When the kind is inferred from phrases in the body, the box goes on the matching line that reads most like words, not on a row of figures: a receipt is evidenced by `Thank you! Visit again`, not by `Sub total 1,415.00`, where a `What` box looks as if it were pointing at the amount. The first match wins ties, and the reason names the phrase used (`It mentions “visit again”.`).

### 4.6 Search

Toolbar field on every screen (⌘F), placeholder `Search by what it is`. From any other app, ⌃⌥S opens the command bar (4.15), which searches the same index. Search covers every file Sift has read, sorted or not; a `Sorted` / `Not sorted` chip narrows it.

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
- ⌘-click, ⇧-click and ⌘A select several results; the bulk bar (4.19) appears with two or more.
- A query that reads as a question adds a first row `Ask “…”`, which opens Ask (4.16) with the answer.
- Empty field: `Recent` (last 8 files Sift handled) and `Try` with three example queries built from the user's own library (`receipts over $100`, `flight to Tokyo`, `screenshots from last week`).
- No results: `Nothing matches "…".` and, if unscanned folders exist, `Sift has not read Documents yet.` with `Read Documents`.
- Index building: a thin progress line under the field and `Still reading 212 files. Results may be incomplete.`
- **Better search nudge.** Only when Better search (4.9) is off, the query has letters in Devanagari, Bengali, Gurmukhi, Gujarati, Tamil, Telugu, Kannada or Malayalam, and there are no `Related` rows: a caption row under the results, `Sift's built-in search understands meaning in English only. Better search adds Hindi and other Indian languages.` with `Not Now` · `See Better Search` (opens the card). At most once per launch; either button retires it for good. Never for English, never unprompted.
- **While Better search prepares,** a query that meets the same script rule shows under the field: `Better search is still getting ready: 1,240 of 3,812 files. Until then this search is by keyword.` Results carry no trace of which model found them: no badge, no new section.

### 4.7 History and undo

A timeline of batches grouped by day (`Today`, `Yesterday`, then dates), newest first.

```
TODAY
┌────────────────────────────────────────────────────────────────────────┐
│ 2:14 PM   Sorted 127 files from Downloads                    [ Undo ]  │
│           Finance 82 · Travel 14 · Screenshots 31                      │
│ ▾ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf   [ Put Back ]│  ← on hover or selection only
│     was invoice (3).pdf · Downloads → Downloads/Finance                │
│   ▯ …                                                                  │
├────────────────────────────────────────────────────────────────────────┤
│ 11:02 AM  ⚡ Auto-sorted 1 file                                [ Undo ]  │
│ 9:40 AM   Renamed 4 files from Finder                         Undone · Redo │
└────────────────────────────────────────────────────────────────────────┘
```

- Sources are labelled: manual sort, `Auto-sorted` (bolt), `from Finder`, `Duplicates cleaned`.
- **Undo** restores every file in the batch to its original folder and original name, runs the fly animation in reverse, and removes folders Sift created that are now empty. The card then reads `Undone` with `Redo`.
- **Put Back** does the same for one file. Its button appears on the row under the pointer or the keyboard cursor, not on every row; it is also in the row's context menu (with Quick Look and Reveal in Finder) and is a VoiceOver action.
- Keys: ↑ ↓ move through batches and their files · → ← or ↩ open and close a batch · ⌫ undoes the batch (or redoes an undone one) or puts back the file · Space Quick Look.
- A batch's second line uses each move's own word: a folder name, `Trash`, `Created` for a file Sift made (a receipts ZIP), `Copied`, or `Renamed`.
- ⌘Z in the main window undoes the most recent batch; ⇧⌘Z redoes it.
- Conflicts are handled without a dialog and reported on the card: original name taken → restored as `name (restored).ext`; file moved or renamed by the user since → found by file identity and still restored; file gone → row shows `Missing` with `Locate…`; in Trash → `In Trash` with `Put Back`.
- History never expires. Settings has `Clear History…` (confirmation: `Clear history? Files stay where they are, but you will no longer be able to undo these changes.`).
- Empty: `clock.arrow.circlepath` glyph, title `No changes yet.`, body `Everything Sift does is listed here, and can be undone.`

### 4.8 Rules

Rules are written as sentences with editable parts. Three types.

```
Rules run before Sift's own choices. The first match wins.
┌────────────────────────────────────────────────────────────────────────┐
│ +  Describe a rule, like “anything from Lumen over $500 goes in …”  ☰ │  ← the one place to add a rule
└────────────────────────────────────────────────────────────────────────┘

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

- **Plain English.** A field above the list, placeholder `Describe a rule, like “anything from Lumen over $500 goes in Work/Big invoices”`. Return never saves: it shows what Sift understood as a card beneath the field, in the same sentence form, with `Matches 3 files Sift has read.`, and the buttons `Edit` (turns it into an editable row) and `Add Rule` (↩). A rule may have several conditions joined by `and`. If Sift cannot understand: `Sift could not turn that into a rule.` and the nearest rule it can offer under `Closest`, with `Use This`. A caption says when the model helped: `Read with the Sift Model.`

```
┌────────────────────────────────────────────────────────────────────────┐
│ ✎ anything from Lumen over $500 goes in Work/Big invoices          ↩  │
├────────────────────────────────────────────────────────────────────────┤
│ SIFT UNDERSTOOD                                                        │
│ When [sender is] [Lumen] and [amount over] [500]                       │
│ file under [Work/Big invoices]                                         │
│ Matches 3 files Sift has read.  Show              [ Edit ] [ Add Rule ]│
└────────────────────────────────────────────────────────────────────────┘
```
- Bracketed parts are inline menus or text fields. Conditions: From, Kind, Category, Name contains, Text contains, Amount over/under, Older than, In folder. Actions: file under, name with template, move to Trash, leave alone.
- Each rule has an enable switch, drag-to-reorder within its section (first match wins), and delete on ⌫.
- A new or edited rule shows a live line beneath it: `Matches 14 files Sift has read.` with `Show`.
- Suggestions appear after the same correction is made 3 times. `Not Now` hides the suggestion for that pair permanently.
- Empty: title `No rules yet.`, body `Sift works without any. Add one when you want something handled your way.`

**One way to add a rule.** The field at the top. Type it in plain words, or open the `slider.horizontal.3` menu at its trailing edge (`Build a rule by hand`) to start an empty Name, Route or Ignore rule. There is no separate `New Rule` button.

### 4.9 Settings

Standard Settings window, 560 wide, seven tabs: General, Folders, Naming, Engine, Privacy, Agents, Shortcuts.

**General** — Start at login · Show Sift in the menu bar (always on, disabled, with caption `Sift lives in the menu bar so auto-sort can run.`) · Command bar shortcut recorder · `Clear History…`, and three cards:

- **Background sorting.** `Sort new files when Sift is closed` (off). Caption: `A small helper wakes when a file arrives, sorts it and quits. It appears as Sift in Login Items.` Status line beneath: `Not installed` · `On. Last ran 2 minutes ago.` · `Sift could not install the helper.` in `danger` with `Try Again`. Disabled with the caption `Turn on Auto-sort first.` while Auto-sort is off.
- **Notifications and sounds.** `Show notifications at the top of the screen` · `Stay quiet during a Focus` (on; caption `No banner and no sound. One notification waits in Notification Centre.`) · `Sounds` menu: `Off` (default), `When files are filed`, `For everything`, with three small play buttons labelled `Filed`, `Held`, `Undone` to hear each.
- **Appearance.** `Text size` slider, 85% to 130% in steps of 5, default 100%, with the value beside it and a live sample row beneath (a new name over a `was` line). It multiplies every type token on top of the system text size.

**Folders** — also holds `Add iCloud Drive Downloads` (a one-click preset shown while that folder exists and is not yet listed; caption `Files still in iCloud are left alone until they are downloaded.`), a **Financial year** card (`Financial year starts` month menu, default from the region; `File tax documents by financial year` with the example `Finance/FY 2026-27`; `Do the same for everything in Finance`), a **Duplicates** row (`Extra copies go to`: `A Duplicates folder beside them` (default) or `Trash`), and a **Cleanup** row (`Suggest files not opened in`: 3, 6 or 12 months). Then the watched folder list with per-folder switches `Sort new files automatically` and `Include subfolders` (off), `+` and `−`, and a `Where sorted files go` note: `Into folders beside the originals, like Downloads/Finance.` with an `Edit folder names…` sheet (one text field per category).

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

**Second opinion** (under the label `Double-check`). An optional second model on this Mac that double-checks every folder choice; files only move when both agree. The interface never names the model: the switch is `Second opinion`, its status is `Running` (the model's id is the tooltip) or `Not running. It needs its helper started on this Mac.` with a `How to set it up` link.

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

**Search** (label after `Double-check`). One card, `Better search`, not a radio card and without the accent stroke: it is independent of the naming engine. Detail line in every state: `Finds files by what they mean, in Hindi and other Indian languages as well as English. Search and Ask use it.` Sizes are read from the pinned asset, never hardcoded. The model's name appears only in `Details`. Banned in this card: AI, embedding, vector, semantic, multilingual, re-index.

| State | Status | Card content |
|---|---|---|
| Off | `425 MB` | `One download from GitHub. After that it runs on this Mac and nothing is sent anywhere.` · `Details` · `Download` |
| Unsupported (Intel, or macOS 14) | `Needs a Mac with Apple silicon` | No button; dimmed |
| No space | size | `Needs 1.0 GB. This Mac has 640 MB free.` in `warn`; `Download` disabled |
| Downloading | `Downloading` | Bar · `212 MB of 425 MB · about 2 minutes` · `Pause`. Caption `From GitHub. Search works as usual meanwhile.` |
| Paused | `Paused` | `Paused at 212 MB` · `Cancel` · `Resume` |
| Offline | `Paused` | `Paused at 212 MB. This Mac is offline.` · `Cancel`; resumes by itself |
| Verifying | `Checking` | Indeterminate bar · `Checking the download…` |
| Failed | `Not ready` | `The download did not finish.` in `danger` · `Try Again` (resumes) |
| Fingerprint mismatch | `Not ready` | `The download did not match what Sift expected, so it was discarded.` in `danger` · `Try Again` |
| Preparing | `Preparing` | Bar · `Preparing 1,240 of 3,812 files · about 6 minutes` · `Pause`. Caption `Search and Ask work as before until this finishes.` |
| Preparing, paused | `Paused` | `Paused at 1,240 of 3,812 files` · `Resume` |
| Low Power Mode or thermal pressure | `Waiting` | `Waiting until this Mac is plugged in. 1,240 of 3,812 files.` |
| Ready | `Ready` | `DrawnCheck` (draws when preparing finishes, not when the download does) · `In use for Search and Ask.` · `Remove…` |
| Newer pinned version | `Ready` | adds `A newer version came with this update. 425 MB.` · `Update`; never automatic |

`Details` popover (`.thickMaterial`, `caption`): `Model: EmbeddingGemma 2 by Google, Apache 2.0, converted for the Mac by Sift.` · `From: github.com/sanskarfc/sift/releases, served by GitHub's file host.` · `Checked against a fingerprint built into Sift: d40f…1268.` · `Kept at ~/Library/Application Support/Sift/Models.` `Remove…` confirms `Remove Better search?` — `This frees 842 MB. Search and Ask go back to the built-in English search straight away. Your files and what Sift has read are not touched. You can download it again at any time.` (model plus its vectors). No ambient progress anywhere else.

Apple Intelligence shows `Requires macOS 26` or `Turn on Apple Intelligence in System Settings` when unavailable, and cannot be selected. Footer for the tab: `Whichever engine you choose, your files never leave this Mac. Sift goes online only for a download you start.` After switching engines, offer `Re-read 38 files Sift was unsure about`.

**Privacy** — what Sift remembers, and how to make it forget.

```
Everything Sift reads stays on this Mac.
1,284 files · 48 MB at ~/Library/Application Support/Sift

WHAT SIFT HAS READ
  ▤ Downloads        812 files · 31 MB     Index [ ● ]   Forget…
  ▤ Desktop           96 files ·  3 MB     Index [ ● ]   Forget…
  ▤ Documents          0 files             Index [ ○ ]   Not indexed

  Read every file in these folders           [ ○ ]
  Slowly, while the Mac is idle and plugged in.   Reading 212 of 1,940 · Pause

FORGET A FILE
  [ ⌕ Find a file Sift has read            ]
  ▯ HDFC Bank Statement 2026-10.pdf                         Forget

AGENTS
  Let agents search and ask                  [ ● ]
  sift_search, sift_ask and sift_read can see the index. Off: agents can still sort.

  [ Erase Index… ]
```

- The index holds the text Sift read from each file (up to 200,000 characters), its fields and where they were on the page. It holds no thumbnails. This sentence is shown as the caption under the header.
- With Better search installed the header caption gains `· Better search 842 MB` (model plus its vectors). Forget, Index off and Erase Index remove both sets of vectors. No other privacy copy is added.
- `Index` off for a folder removes what Sift read there and stops it reading for search and Ask; sorting still works. The row then reads `Not indexed`.
- `Forget…` confirms: `Forget everything Sift read in Downloads? The files are not touched. Search and Ask will no longer find them until Sift reads them again.` Buttons `Forget`, `Cancel`.
- `Erase Index…` confirms the same way for everything, and adds `History and Undo are kept.` It is the only `danger` control on the tab.
- Never inside the index: git repositories, packages, hidden files, anything matching an Ignore rule, files still in iCloud.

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
│ 7 copies in 3 sets              ( Duplicates | Trash )          │
│ Copies go to the Trash. …             [ Keep All ]   [ Move 7 Copies ] │
```

- `Identical` means byte-for-byte. `Same content` means the same document or picture in a different file (re-download, re-export, resized); these are never pre-selected for Trash beyond Sift's pick, and each set can be compared side by side with Space.
- Sift's pick to keep, in order: already sorted by Sift, highest resolution or largest, has a real name, oldest.
- Extra copies go to a `Duplicates` folder beside the one that is kept (the default) or to the Trash; nothing is deleted. Where they go is a two-part control in the action bar, `Duplicates` or `Trash`, the same control Cleanup uses for `Trash` or `Hold`; the primary button is `Move 7 Copies`, the second line of the bar says where, and the row labels read `To Duplicates` or `To Trash` to match. The default comes from Settings › Folders. The batch appears in History and can be undone.
- A `Keep Both` action on a set dismisses it permanently.
- Keys: ↑ ↓ walk every copy across sets · ↩ keeps the copy under the cursor · Space compares its set · ⌘↩ moves the copies. Each copy is a VoiceOver button (`IMG_4472.jpg, …, goes to Duplicates`) with a `Keep This One` action.
- Empty: title `No duplicates.`, body `Sift checks as it reads.`

### 4.11 Menu bar popover

Menu bar item: the Sift glyph (section 7) as a template image. While reading or sorting, its dots fall through the bar in a 1.2 s loop. When the Inbox is not empty, a 5 pt accent dot sits at the top right.

Popover: 340 wide, `.thickMaterial`, radius 14, opens with `MenuBarExtra(.window)`.

```
┌──────────────────────────────────────────┐
│ ⚡ Auto-sort                        [ ● ] │
│   Watching Downloads and Desktop         │
├──────────────────────────────────────────┤
│ ⌕ Search, ask, or run a command     ⌘K  │
├──────────────────────────────────────────┤
│ NEEDS A LOOK                           4 │
│ ▯ Daily Basket Bill 2026-11-09 ₹1,284    │
│   ● Two totals                [ Review ] │
├──────────────────────────────────────────┤
│ RECENT                       Undo All 7  │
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

- `Needs a look` shows at most 2 files, then `2 more…`. `Recent` shows the last 3 handled files (a file Sift made reads `Created`, not `Renamed`), each with its own `Undo`; when the latest batch moved more than one file, `Undo All 7` in the header puts the whole batch back. Rows drag out as files; clicking reveals in Finder.
- The search row is not a field. It opens the command bar (4.15), so there is one search in Sift and it is the same everywhere.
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

- **Panel rows.** In the compact panel a doubt chip sits under the name, not beside it, so the name keeps the row's width. The primary button follows 4.0: `Sort 3 Files` / `Rename 3 Files`, and plain `Sort` (disabled) with nothing checked. Bulk sheets do the same (`Rename`, `Move`, `Move to Trash`).

### 4.14 Command line

The `sift` executable mirrors the app: `sift scan <folder>`, `sift sort <folder> [--dry-run]`, `sift why <file>`, `sift undo [batch]`, `sift search "<query>"`. Output is plain aligned text, old name → new name, one file per line; `--json` for scripts. `--dry-run` is the default for `sort` unless `--yes` is passed. CLI batches appear in History.

### 4.15 Command bar

One bar for files, commands and questions. ⌘K inside Sift, ⌃⌥S (editable) from any app. It replaces the global search panel. A 640 pt wide `.thickMaterial` panel, radius 20, centred in the upper third of the screen, never taller than 500 pt. It closes on Esc, on losing focus, and after running anything.

```
┌────────────────────────────────────────────────────────────────┐
│ ⌕ nimbus                                                  esc  │  ← field, 20 pt, 60 pt tall
├────────────────────────────────────────────────────────────────┤
│ FILES                                                          │
│ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf         │  ← 48 pt
│   Downloads/Finance                                            │
│ ▯ Nimbus Cloud Services Invoice 2026-10-16 $138.80.pdf         │
│ COMMANDS                                                       │
│ ⟲ Undo Last Sort                                        ⌘ Z    │  ← 36 pt
│ ASK                                                            │
│ ? Ask “nimbus”                                            ↩    │
├────────────────────────────────────────────────────────────────┤
│ ↑↓ to choose   ↩ to open   ⌘↩ to show in Finder   ⌘I why      │  ← 28 pt, textTertiary
└────────────────────────────────────────────────────────────────┘
```

- Placeholder: `Search, ask, or run a command`.
- **Three kinds of row.** Files (up to 6, the search results of 4.6 with thumbnail and location), Commands (up to 5, symbol in a 22 pt neutral chip, title, shortcut as key caps), and one Ask row (`questionmark.bubble`, `Ask “…”`).
- **Order.** The section most likely meant comes first. A query that reads as a question (ends with `?`, or starts with how, what, when, where, which, who, did, do, does, is, are, total, count, list, show me, and has three or more words) puts Ask first, then Files, then Commands. A query that matches a command title from its first letters puts Commands first. Otherwise Files, Commands, Ask. The first row is always selected, so Return does the likeliest thing.
- **Prefixes.** `>` shows commands only. `?` asks without searching.
- **Empty field.** `Suggested` (four commands chosen from state: `Sort Downloads` when it has unread files, `Undo Last Sort` when there is one, `Find Duplicates`, `Tidy Desktop`, `Clean Up`) then `Recent` (last 5 files Sift handled).
- **Commands.** Every menu bar command is here under its menu title, plus one per watched folder (`Sort Downloads`, `Tidy Desktop`), one per Settings tab, `Bundle Receipts…`, `Better Search…` (under Settings; synonyms hindi, languages, multilingual, semantic; opens the card, never starts a download), and `Turn Auto-sort On` / `Off`. Matching is on words in any order, with a few plain synonyms (`prefs` → Settings, `dupes` → Find Duplicates, `revert` → Undo). A command that cannot run now is shown dimmed with the reason in place of its shortcut (`No folder open`), and Return does nothing.
- **Running.** A command that needs the main window brings it forward. A command that changes files (Undo, Redo) reports through the notch toast. A question opens the main window on Ask with the question already asked and the answer arriving.
- **One highlight.** There is no separate hover state. Moving the pointer over a row selects it, exactly as the arrow keys do; a bar that opens under a resting pointer keeps its first row selected. A command shows its menu title beside it unless its own title starts with that word (`Sort Desk`, not `Sort Desk · Sort`).
- **Keys.** ↑ ↓ choose (wrapping), ↩ runs or opens, ⌘↩ shows a file in Finder, ⌘I opens Why for a file, Esc clears the field first and closes second.
- **No results.** `Nothing matches “…”.` The Ask row is still offered.
- Reduce Motion: the panel fades in place instead of dropping 12 pt (`glide`).

### 4.16 Ask

Sift answers questions from the files it has read and shows where every answer came from. It never guesses. Sidebar row `Ask` (`questionmark.bubble`), ⌘7, under Inbox.

```
┌────────────────────────────────────────────────────────────────────────┐
│ ┌────────────────────────────────────────────────────────────────────┐ │
│ │ ? How much did I spend at Daily Basket in November?            ↩   │ │  ← field, 44 pt, radius 10
│ └────────────────────────────────────────────────────────────────────┘ │
│                                                                        │
│ ₹3,812                                                 [Σ Computed]    │  ← bigNumber · route chip
│ Three bills from Daily Basket dated November 2026. ¹ ² ³               │  ← body, citation marks
│ Added up by Sift from the rows below.                                  │  ← caption
│                                                                        │
│ ROWS                                                                   │
│ Date         From           What    Amount                             │
│ 2026-11-02   Daily Basket   Bill    ₹1,284                         ¹   │
│ 2026-11-09   Daily Basket   Bill    ₹1,284                         ²   │
│ 2026-11-23   Daily Basket   Bill    ₹1,244                         ³   │
│ Total                               ₹3,812                             │
│                                                                        │
│ SOURCES                                                                │
│ ¹ ▯ Daily Basket Bill 2026-11-02 ₹1,284.jpg                 Page 1     │  ← 56 pt row
│     “Grand Total ₹1,284.00”                                            │
│ ² ▯ …                                                                  │
│                                                                        │
│ EARLIER                                                                │
│ When is my flight to Tokyo?            16 Nov 2026 · Quoted            │
└────────────────────────────────────────────────────────────────────────┘
```

- Field placeholder: `Ask about your files`. ⌘7 lands in the field. Return asks. The field keeps focus so a follow-up can be typed at once.
- **Answer.** A computed number or date is shown in `bigNumber`; any other answer is `body` at 15 pt. Below it one sentence saying what the answer covers. Citation marks are small accent numerals after the sentence they support; each matches a row under Sources.
- **Route chip** (a 22 pt capsule, symbol plus words, never colour alone) says how the answer was made, with a caption beneath the answer:

| Route | Chip | Caption |
|---|---|---|
| Computed | `sum` Computed | `Added up by Sift from the rows below.` |
| Quoted | `quote.opening` Quoted | `Word for word from your files.` |
| Generated, Apple Intelligence | `text.alignleft` Written by Apple Intelligence | `Written from the passages below, then checked against them.` |
| Generated, Sift Model | `text.alignleft` Written by the Sift Model | same |

- **Rows** appear only for Computed answers: the exact rows Sift used, in a table with monospaced digits, sortable by clicking a header, one total line per currency. A row's citation mark selects its source. `Copy as CSV` sits at the trailing end of the `Rows` label.
- **Sources.** One row per citation: number, thumbnail, file name, the page (`Page 2`) or moment, and the quoted passage in quotation marks with the matched words in `name` weight. Clicking a source selects the file and opens the inspector on that page, zoomed to the cited box, which is drawn in the accent colour with the tag `Cited` (5.6). The inspector heading reads `Where this came from` and shows the passage above the name. A source with no geometry opens the inspector at `All text Sift read` with the passage selected.
- **Earlier.** The last 20 questions with their one-line answers. Clicking one shows its answer again without asking. `Clear` removes them.
- **States**

| State | Content |
|---|---|
| Empty | `questionmark.bubble` glyph, title `Answers, with the page they came from.`, body `Sift answers only from files it has read, and says so when it cannot find something.` (the phrase `Ask about your files` appears once, as the field's placeholder) and up to three questions built from the user's own library under `Try` (`How much did I spend at Daily Basket in November?`, `When is my flight to Tokyo?`, `Which invoices are over $100?`) |
| Asking | The question as heading, a shimmer line where the answer will be, `Looking through 1,284 files` |
| Arriving | The answer appears word by word (5.6). Rows and Sources follow once it is complete |
| Not found | `magnifyingglass` glyph, title `Sift could not find that in your files.`, body `Sift only answers from files it has read. Try other words, or read more folders.` No sources, no guess. Under the body, the Better search nudge of 4.6 when its script rule holds |
| Unverified generation | The Generated answer is replaced by the Quoted one and a caption reads `Sift could not confirm a written answer, so here are the passages.` |
| Index building | Caption under the field: `Still reading 212 files. Answers may be incomplete.` |
| Failed | `Sift could not answer just now.` and the reason, with `Try Again` |

- Keys: ↩ ask · ↓ from the field moves into Sources · ↑ ↓ move through sources · ↩ or ⌘I open the cited box · Space Quick Look · ⌘O open · ⌘⇧R reveal · Esc returns to the field.
- VoiceOver reads the answer, then `Computed. Added up by Sift from 3 rows.`, then each source as `Source 1: Daily Basket Bill, page 1, quote: Grand Total 1,284 rupees.` An announcement is posted when the answer is complete.

### 4.17 Cleanup

Five lists of things that are probably no longer needed. Sift only suggests; nothing here is ever automatic and nothing is deleted. Sidebar row `Cleanup` (`archivebox`), ⌘8, under Duplicates.

```
┌────────────────────────────────────────────────────────────────────────┐
│ Cleanup                           38 files · 2.4 GB could be recovered ⟳│
├────────────────────────────────────────────────────────────────────────┤
│ [▣ Installers 4 · 1.1 GB] [▢ Screenshots 12 · 86 MB] [◷ Not opened 9]  │  ← shelf, sticky
│ [▤ Largest 8 · 2.1 GB] [▨ Similar photos 5 · 64 MB]                    │
├────────────────────────────────────────────────────────────────────────┤
│ INSTALLERS ALREADY INSTALLED                             4 · 1.1 GB  ☑ │
│ ☑ ▯ Figma.dmg                                                  412 MB  │
│     Figma 124.3 is in Applications                                     │
│ OLD SCREENSHOTS                                         12 · 86 MB   ☐ │
│ ☐ ▯ Screenshot 2026-08-02 at 10.12.44.png                      1.2 MB  │
│     Taken 2 Aug, not opened since                                      │
│ NOT OPENED IN 6 MONTHS ▾                                 9 · 310 MB  ☐ │
│ LARGEST FILES                                            8 · 2.1 GB  ☐ │
│ SIMILAR PHOTOS                                           5 · 64 MB   ☐ │
│ ┌ 3 shots ──────────────────────────────────────────────── Compare ┐  │
│ │ ☐ 3 shots                                               Compare │  │
│ │ ◉ ▯ IMG_4471.heic   Best shot · Sharpest, eyes open        Keep   │  │
│ │ ○ ▯ IMG_4472.heic   Slightly blurred                     3.1 MB   │  │
│ └───────────────────────────────────────────────────────────────────┘  │
├────────────────────────────────────────────────────────────────────────┤
│ 4 selected · 1.1 GB                                                    │
│ Nothing has moved yet.        ( Trash | Hold )  [ Move 4 Files to Trash ] │
└────────────────────────────────────────────────────────────────────────┘
```

- **Sections**, in this order, each with a `label` header, its count and size, and a checkbox that checks or clears the whole section. Symbols: Installers `shippingbox` · Old screenshots `camera.viewfinder` · Not opened `clock` · Largest `chart.bar` · Similar photos `photo.on.rectangle`. Shelf tiles use neutral chips (`textSecondary` on 8% primary): Cleanup has no category colours.
- **Every row states its reason** on the second line, in `caption`: `Figma 124.3 is in Applications` · `Taken 2 Aug, not opened since` · `Last opened 14 Mar` (or `Never opened`) · `Largest file in Downloads` · `Slightly blurred`. The size is right-aligned in `count`.
- **What is checked.** Installers are checked, because the app is provably installed. Everything else starts unchecked. In Similar photos Sift marks one `Best shot` with its reason (`Sharpest, eyes open` · `Highest resolution` · `Sharpest`); choosing another radio changes which is kept, and the set's own checkbox decides whether the others go. **One control per row:** a shot has a radio and nothing else; clicking the row picks it as the keeper. The set header has one checkbox (`3 shots` → `3 shots · keeping 1`). Changing the keeper while the set is checked moves the check with it. Keys in a set: ↩ keeps the shot under the cursor, X checks or unchecks the set.
- A file that appears in two sections is one file: checking it in one checks it in the other, and it is counted once.
- **Not opened** has a threshold menu in its header: 3, 6 (default) or 12 months.
- **Where they go.** A two-part control in the action bar: `Trash` (default) or `Hold`. Hold moves the files into a `Cleanup` folder beside where they were, so the decision can wait. The primary button names the action and count: `Move 4 Files to Trash` / `Hold 4 Files`. Either way it is one batch in History (`Cleaned up 4 files`) and one Undo.
- **Row actions:** Space Quick Look, hover buttons Reveal and `Not This` (hides the file from Cleanup permanently). Context menu has the same.
- **States**

| State | Content |
|---|---|
| Looking, first time | `SkeletonRows` (4.0) until the first finder reports something. Then **sections fill in as each finder finishes**: installers, screenshots, not opened and largest as soon as the folders are listed, similar photos last because it reads pixels. Under what has arrived, one quiet line with a small spinner names what is still running: `Still looking: similar photos`. A section title appears only once its finder has found something. Header: `Looking through Downloads` |
| Looking again | The last list stays, checks included; each section is replaced as its finder reports. Installers found for the first time arrive checked |
| Ready | As wireframe |
| Nothing found | `checkmark.circle` glyph, title `Nothing to clean up.`, body `Sift looks for installers you have installed, old screenshots, files you have not opened, the largest files and near-identical photos.` |
| No folders | title `Add a folder first.`, body `Cleanup looks in the folders Sift sorts.`, button `Add Folder…` |
| Applying | The chosen rows leave at once (4.0); there is no working state to look at |
| Done, rows remain | The list stays. Action bar: `4 files moved to Trash` / `1.1 GB recovered once you empty the Trash.` (or `4 files held in Cleanup` / `1.1 GB, in a Cleanup folder beside where they were.`), `Undo`, dismiss |
| Done, nothing left | Result card: size in `bigNumber` (`1.1 GB`), `4 files moved to Trash` (or `held in Cleanup`), caption `They stay in the Trash until you empty it.`, buttons `Undo` · `Done` |
| Partial failure | Result card `warn` section as in 4.3 |

- Keys: ↑ ↓ rows · X check · Space Quick Look · ⌘↩ primary action · ⌘⇧R reveal · ⌘R look again.
- Engine: `Cleanup.report(_:options:onSection:)` calls back once per finder, in display order, empty or not; the app's `CleanupEngine.find` is an `AsyncThrowingStream` of those sections.

### 4.18 Tidy

Groups sibling folders that belong together (`paper-era-web`, `paper-era-api` → `paper-era/`). Folders move whole: nothing inside them changes, names stay, and a git repository moves as one. Sidebar row `Tidy` (`rectangle.3.group`), ⌘9, under Cleanup.

```
┌────────────────────────────────────────────────────────────────────────┐
│ Tidy   Desktop ▾                               2 groups · 5 folders   ⟳│
├────────────────────────────────────────────────────────────────────────┤
│ ┌──────────────────────────────────────────────────────────────────┐   │
│ │ ☑ ▣ [ paper-era ]                                    3 folders   │   │  ← shelf: header 44 pt
│ │ [▤ paper-era-web ⑂] [▤ paper-era-api ⑂] [▤ paper-era-docs]       │   │  ← folder tiles, 36 pt
│ │ They all start with “paper-era”.                                 │   │  ← reason, caption
│ └──────────────────────────────────────────────────────────────────┘   │
│ ┌──────────────────────────────────────────────────────────────────┐   │
│ │ ☑ ▣ [ supahealth ]                                   2 folders   │   │
│ │ [▤ supahealth-ios ⑂] [▤ supahealth-web ⑂]                        │   │
│ └──────────────────────────────────────────────────────────────────┘   │
│ ┌──────────────────────────────────────────────────────────────────┐   │
│ │ ☐ ▣ [ Lumen ]                        ● Suggested      2 folders   │   │  ← Check band, unchecked
│ │ [▤ invoices-lumen] [▤ brand refresh lumen]                       │   │
│ │ These look related, but their names do not match.                │   │
│ └──────────────────────────────────────────────────────────────────┘   │
│ LEFT AS THEY ARE                                                   4   │
│ [▤ notes] [▤ Archive] [▤ Finance] [▤ misc]          [ + New Group ]    │
├────────────────────────────────────────────────────────────────────────┤
│ 5 folders into 2 groups                            [ Tidy 5 Folders ]  │
│ Nothing has moved yet. Folders move whole; nothing inside them changes.│
└────────────────────────────────────────────────────────────────────────┘
```

- **Shelf.** One card per proposed group (`.regularMaterial`, radius 14). Header: checkbox, folder glyph chip in the accent, the group name as an inline field (click or Return to rename; an empty or clashing name shows `Choose another name.` in `danger` and unchecks the group), count. Body: its folders as tiles in a wrapping row. Footer: the reason, always.
- **Folder tile.** 36 pt tall, radius 10, `folder` glyph, name, and `arrow.triangle.branch` when it is a git repository (tooltip `Git repository. It moves as one.`). Tiles drag between shelves, into `Left as they are`, and onto `+ New Group` (which asks for a name). A shelf under a dragged tile takes the accent ring and scales to 1.02 (`snap`). A group left with fewer than two folders dissolves and its last folder returns to `Left as they are`.
- **Suggested groups** come from the model, by meaning rather than name. They show an amber `Suggested` chip, state their reason, and are never checked for the user.
- **Left as they are** lists the other folders. Folders Sift created (Finance, Travel…) and folders with a clear name of their own are listed but dimmed; they can still be dragged into a group.
- The folder picker in the header lists the folders Sift sorts. Tidy looks one level deep and never inside a git repository, package or bundle.
- **Applying.** `Tidy 5 Folders` runs the fly animation of 5.3 with folder tiles travelling into their shelf's header chip; the header count rolls up; then the result card: `5` in `bigNumber`, `folders grouped`, `paper-era 3 · supahealth 2`, buttons `Undo` · `Show in Finder` · `Done`. One batch in History (`Tidied 5 folders`), one Undo, which flies them back.
- **States:** looking (`SkeletonRows`, header `Looking at the folders in Desktop`), ready, nothing to tidy (`checkmark.circle`, `Desktop is tidy.`, `Sift groups folders whose names start the same way.`), no access and folder missing as in 4.3, done, partial failure.
- Keys: ↑ ↓ ← → move between tiles and shelves · ↩ on a shelf header renames · X checks or unchecks the shelf · ⌘] and ⌘[ send the focused folder to the next or previous group · ⌫ takes it out of its group · ⌘↩ tidies · ⌘R looks again. The tile context menu has `Move to ▸`, `New Group…`, `Leave Where It Is`, `Reveal in Finder`.

### 4.19 Bulk actions and receipt bundles

**Bulk actions.** Search results (4.6) and All Files accept a multiple selection: ⌘-click, ⇧-click, ⇧↑ ↓, ⌘A. With two or more files selected a bar rises from the bottom (`.ultraThinMaterial`, 56 pt): `6 selected` · `Rename…` · `Move…` · `Move to Trash` · `Deselect`.

- `Rename…` opens a sheet with three choices: `Sift's names` (re-name with the current template), `Find and replace`, `Add text` (before or after). `Move…` asks for one of the known folders or a new one.
- Every bulk action shows a preview sheet first, 560 × 480: each file as `old name → new name` or `Downloads/Finance → Downloads/Work`, unchanged files greyed with the reason (`Name is already taken`), and one primary button with the count (`Rename 6 Files`). Trash previews with the total size.
- One batch in History per action, one Undo, and the notch toast with Undo.

**Receipt bundles.** `Bundle Receipts…` (File menu and command bar) opens a sheet: period (`Month` or `Year`, then which), folder, and a live preview: `Receipts 2026-11.zip`, `14 receipts · $1,284.20 + ₹3,812`, the list of files, and a note `A summary.csv goes inside: date, sender, amount, currency, file. The originals stay where they are.` Primary button `Create ZIP`. The ZIP is created beside the receipts; Undo moves it to the Trash. Nothing to bundle: `No receipts dated November 2026.`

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

### 5.6 Ask, Cleanup and Tidy

- **Asking:** the question sits in `caption` exactly where it will sit above the answer, with two shimmer lines under it, so nothing moves when the answer lands.
- **Answer arriving:** words fade up 4 pt one after another, 30 ms apart, capped at 1.2 s in total however long the answer is. A computed number counts up from 0 in 0.6 s with `.numericText()`. Rows and Sources then fade in together (`glide`).
- **Opening a citation:** the inspector slides in if closed, the page flips to the cited page, and the view zooms to the cited box (scale 1.9, `glide`); the box draws on as in 5.1, the other boxes dim to 35% and their tags hide, so `Cited` is the only label on the page.
- **Cleanup:** applying collapses the chosen rows (`glide`) the moment the button is pressed and the section sizes roll down with `.numericText()`. Files do not fly: they are leaving, not being filed.
- **Tidy:** folder tiles fly into their shelf's header chip exactly as files fly to shelf tiles in 5.3 (same curve, stagger and cap). A tile dropped on another shelf settles with `settle`.
- **Command bar:** drops 12 pt and fades in (`glide`); the selection highlight moves between rows with `snap`.

### 5.7 Reduce Motion

All movement becomes a 0.2 s cross-fade. Files and folders do not fly: rows and tiles fade out and counts update in place. Answers appear whole. The command bar fades in place. The scan band and token stagger are skipped; boxes and names appear together. The toast fades in place. The menu bar glyph does not animate; it shows a static filled variant while working.

---

## 6. Keyboard and accessibility

### Shortcuts

| Keys | Action |
|---|---|
| ⌘K, and ⌃⌥S from any app (editable) | Command bar |
| ⌘1 – ⌘6 | Inbox, first folder, All Files, Duplicates, History, Rules |
| ⌘7 – ⌘9 | Ask, Cleanup, Tidy |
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
| ⌘A, ⌘-click, ⇧-click | Select several files (search, All Files) |
| ⌘] / ⌘[ | Tidy: send the folder to the next / previous group |
| ↩ | Duplicates and similar photos: keep the one under the cursor |
| → ← | History: open or close a batch |
| ⌫ | History: undo the batch, or put the file back · Tidy: take the folder out of its group |
| ⌘, | Settings |
| ⌘. | Stop reading |

Every action is also in the menu bar menus (File, Edit, View, Go, Window, Help) and every row has a context menu with the same items.

### Accessibility

- **VoiceOver:** each row is one element: `Nimbus Cloud Services Invoice, 2 October 2026, 138 dollars 80. Was invoice 3 dot pdf. Going to Finance. Selected.` Custom actions: Edit Name, Why This Name, Change Folder, Leave Alone. Doubt chips are read as part of the row (`Needs a look: two totals found`).
- **Evidence:** the page is an image labelled `Page 1 of 3`; each highlight box is a child element (`From: Nimbus Cloud Services`). The field list is the primary, fully equivalent path, so nothing depends on seeing the boxes.
- **Announcements:** post on scan complete (`148 files read, 3 need a look`), on sort complete, and on undo. The notch toast posts an announcement and its Undo is reachable from the menu bar popover, since the panel never takes focus.
- **Colour:** field and category colours are always paired with a text label or symbol. Check uses a dot plus words. All text meets 4.5:1; the accent meets it on both appearances.
- **Rules editor.** Every field says which part of the rule it is (`Name on the page`, `Call it`, `Sender is`, `File under`, `Files in`), and each menu says what it chooses (`Condition: sender is`, `What to do: file under`).
- **Order.** An action bar is drawn over its list but read after it (`accessibilitySortPriority(-1)`): VoiceOver meets the files before the button that moves them. Decorative glyphs (the Auto-sort bolt, chevrons, arrows) are hidden. A menu chip is one element, not one per glyph inside it. Section checkboxes say what they check (`Include everything in Finance`, `Include group paper-era`). The toolbar search field is labelled.
- **Checking without changing the Mac.** `SIFT_REDUCE_MOTION`, `SIFT_INCREASE_CONTRAST` and `SIFT_REDUCE_TRANSPARENCY` (and the debug commands `reducemotion`, `contrast`, `reducetransparency`) stand in for the system settings in one instance.
- **Increase Contrast:** hairlines go to 30% opacity, highlight strokes to 2.5 pt, materials become solid. Route, `Suggested` and `Best shot` chips gain a 1 pt stroke in their text colour.
- **New panes:** Ask, Cleanup, Tidy and the command bar are fully usable from the keyboard (keys listed in 4.15 – 4.18), and each list row is one VoiceOver element that includes its reason.
- **Reduce Transparency / Reduce Motion:** as specified in sections 3 and 5.6.
- **Text size:** all type tokens are scaled through `@ScaledMetric` and then by Settings › General › Text size (85–130%); rows grow in height rather than truncating. Names middle-truncate only as a last resort and show the full name in a tooltip.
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
- Buttons are verbs with a count when one applies, in title case like every other Mac button: `Sort 127 Files`, `Move 7 Copies`, `Take a Look`. Sentences (titles, captions, statuses) are sentence case and end with a full stop.
- A count is never zero in a button and a button is never a status. `Nothing selected` is said beside the button, not on it.
- Sift says what is true of the bytes: files in the Trash are `recovered once you empty the Trash`; held files are not `recovered`.
- Errors say what happened and what to do, in that order, in one or two sentences.
- Privacy is stated once in onboarding, once in Settings › Engine and at the top of Settings › Privacy. It is not repeated on every screen. Settings › Engine's footer adds the one network rule: `Sift goes online only for a download you start.`
- Sift does not say `I`. An answer it cannot give is `Sift could not find that in your files.`
- Suggestions say why: every Cleanup row, Tidy group and parsed rule carries its reason in plain words.
- Strings go through `L()` so they can be translated; folder and file names are never translated.
