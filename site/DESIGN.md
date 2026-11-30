# Sift — Website Design Spec

One page that sells Sift by letting people use it. This is the single source of truth for the marketing site: copy, layout, demos, tokens, motion. Where it says a number or a sentence, use that number or sentence. The app spec (`../DESIGN.md`) wins on anything about the product itself; this file wins on anything about the site.

Stack: Next.js 15 (App Router, TypeScript, React Server Components), deployed on Vercel, statically generated. Tailwind v4 with the tokens below declared in `@theme`. No component library, no animation library, no analytics.

---

## 1. Idea

**The page shows its work.** Every other site in this category plays looping videos of cards. Sift's site is the product running in the browser: the visitor picks a messy file, watches Sift read it, hovers a word in the new name and sees the box light up on the page. Then they press Sort, press Undo, search, and watch an agent do the same from a terminal. Five things to touch, each under ten seconds, each a real interaction with the app's real behaviour.

Three rules follow from that:

1. **Demos are DOM, screenshots are proof.** Every demo is HTML, SVG and CSS so it is sharp, themed, accessible and weighs almost nothing. Real screenshots appear once, in section 6, to show the demos were not flattering.
2. **The visitor starts every animation.** One reveal plays on load (the hero, 2.4 s). Everything else waits for a press, a hover or a keystroke. Nothing loops.
3. **The page behaves like Sift.** Calm, system type, one accent, field colours only where a name is linked to evidence. It has no tracking and says so.

### What we learned from the paid competitor, and what we do instead

| They do | We do |
|---|---|
| Cream paper, brown accent, drifting leaves, a red stamp | Cool neutral window grey, teal accent, no texture, no decoration |
| Two-tone serif headlines (black, then brown) on every section | One ink colour per headline. Colour is reserved for linked names |
| Auto-playing looped cards the visitor watches | Demos the visitor operates, and can undo |
| A laptop frame with a notch drawn inside the page | The toast drops from the top of the visitor's real viewport |
| Static highlight boxes beside a field list | Linked name: word ↔ box ↔ field, in both directions |
| "Three readers" diagram to explain trust | The source code. Each privacy claim links to the file that proves it |
| Four-column comparison ending in a price | Two columns ending in `$0` |
| No agent story | A terminal that sorts a folder and fires the same toast |

Never on this page: the competitor's name, the words "AI", "magic", "smart", "effortless", "revolutionary", exclamation marks, emoji, testimonials we do not have, a made-up download count.

---

## 2. Positioning and voice

**Position:** the open file sorter for the Mac. It reads the file, shows where every word of the new name came from, and can always put things back. Free, MIT, on-device.

**One-line pitch (meta description, GitHub description, OG alt):**
`Sift reads your downloads, screenshots, scans and voice memos on your Mac, names each one by what's inside, and files it away. Free and open source.`

**`<title>`:** `Sift — Every file, named for what it is`

Voice is the app's (`../DESIGN.md` §8): plain, short, calm, full stops. Verbs: **read**, **name**, **file**, **sort**, **put back**, **leave alone**. "Apple Intelligence" is a product name and is allowed. US spelling in site copy ("license", "organizers").

---

## 3. Tokens

All in `app/globals.css` as CSS variables. Components never use literal colours, sizes or easings.

### 3.1 Colour

| Token | Light | Dark | Use |
|---|---|---|---|
| `--bg` | `#F4F6F6` | `#0B0F10` | Page |
| `--bg-raised` | `#FFFFFF` | `#14191A` | Solid cards, table, terminal chrome (light) |
| `--card` | `rgba(255,255,255,.72)` + `backdrop-filter: blur(24px) saturate(1.4)` | `rgba(255,255,255,.05)` + same blur | Demo stages, floating cards |
| `--text` | `#0C1213` | `#F2F5F5` | Headlines, names |
| `--text-2` | `#4F595A` | `#A3ADAE` | Body, captions |
| `--text-3` | `#6B7576` | `#7F8A8B` | Old names, hints, eyebrows |
| `--hairline` | `rgba(0,0,0,.08)` | `rgba(255,255,255,.10)` | 1 px borders and rules |
| `--accent` | `#087A80` | `#4CD6D0` | Primary button, links, focus ring, selection |
| `--on-accent` | `#FFFFFF` | `rgba(0,0,0,.85)` | Text on accent |
| `--accent-soft` | accent 12% | accent 18% | Selected row, hover fill |
| `--warn` | `#C76A00` (text) / `#FF9500` (dot) | `#FF9F0A` | Check band only |
| `--paper` | `#FFFFFF` | `#FFFFFF` | Document pages. Paper is white in both themes |
| `--paper-ink` | `#16191A` | `#16191A` | Text printed on paper |
| `--notch` | `#000000` | `#000000` | Toast |
| `--term-bg` | `#0E1314` | `#070A0B` | Terminal body, dark in both themes |

Field colours link a word to its box. Always paired with a text label. Never used as text colour.

| Field | Label | Light / on paper | Dark | Tag text |
|---|---|---|---|---|
| who | From | `#007AFF` | `#0A84FF` | white |
| what | What | `#AF52DE` | `#BF5AF2` | white |
| date | When | `#FF9500` | `#FF9F0A` | `#1F1400` |
| amount | How much | `#34C759` | `#30D158` | `#04220D` |
| place | Where | `#FF2D55` | `#FF375F` | white |

Category chips (22 px glyph tile, glyph in the colour on a 14% fill, radius 6): Finance green, Travel blue, Work indigo `#5856D6`, Personal pink, Screenshots purple, Photos orange, Audio red `#FF3B30`, Video yellow `#FFCC00`, Books brown `#A2845E`, Installers gray `#8E8E93`.

**Atmosphere.** One element, in the hero only: a radial sheen, `radial-gradient(720px 480px at 50% -80px, color-mix(in srgb, var(--accent) 16%, transparent), transparent)`. It is the top sheen of the app icon. No grain, no noise, no gradient text, no glow on buttons.

### 3.2 Type

| Token | Stack | Notes |
|---|---|---|
| `--serif` | `"Source Serif 4", "New York", ui-serif, Georgia, serif` | New York's nearest open relative. Self-hosted variable woff2 via `next/font/local`, latin subset, weights 400–700, `opsz` axis on, `display: swap`. The only web font on the page. |
| `--sans` | `-apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, "Segoe UI", Roboto, sans-serif` | San Francisco on the Macs we are selling to. No web font. |
| `--mono` | `ui-monospace, "SF Mono", Menlo, Consolas, monospace` | Old names, terminal, commands |
| `--rounded` | `ui-rounded, "SF Pro Rounded", var(--sans)` | Big numbers. Always `font-variant-numeric: tabular-nums` |

| Role | Desktop | Mobile | Style |
|---|---|---|---|
| `h1` | 68 / 1.04 | 40 / 1.08 | serif 600, tracking −0.022em, `text-wrap: balance` |
| `h2` | 44 / 1.1 | 30 / 1.15 | serif 600, tracking −0.018em, balance |
| `lede` | 20 / 1.5 | 17 / 1.5 | sans 400, `--text-2`, max 56ch |
| `eyebrow` | 11 / 1 | 11 | sans 600, uppercase, tracking 0.08em, `--text-3` |
| `h3` | 17 / 1.35 | 17 | sans 600 |
| `body` | 15 / 1.55 | 15 | sans 400, `--text-2` |
| `name-xl` | 30 / 1.25 | 20 / 1.3 | sans 500, `--text`. The hero name |
| `name` | 15 / 1.3 | 14 | sans 500. Names in lists |
| `was` | 12 / 1.3 | 12 | mono 400, `--text-3`, prefixed `was ` |
| `caption` | 13 / 1.4 | 13 | sans 400, `--text-3` |
| `big` | 96 / 1 | 64 | rounded 600, tabular |
| `code` | 13.5 / 1.6 | 12.5 | mono |

Serif is for `h1` and `h2` only. One serif line per section. The before/after contrast is typographic, as in the app: old names small and monospaced, new names proportional and medium.

### 3.3 Shape, spacing, shadow

- Radii: 6 chip · 10 control and row · 14 card · 20 stage and panel · 28 hero stage. Paper pages radius 4.
- Spacing scale: 4, 8, 12, 16, 24, 32, 48, 64, 96, 128.
- Content width 1120 px (the app window's default width), 24 px gutters, 12 columns. Text blocks max 640 px.
- Section padding: 128 px top and bottom desktop, 80 mobile. Sections are separated by space, not rules.
- Shadows: `card` `0 2px 8px rgba(0,0,0,.06)` · `page` `0 6px 16px rgba(0,0,0,.12)` · `lifted` `0 12px 24px rgba(0,0,0,.18)`. Dark: opacity × 1.6.
- Buttons: height 44, radius 10, 15 px sans 600, padding 0 20. Primary: `--accent` fill. Secondary: `--card` fill, hairline border. Pressed: scale 0.97 with `snap`.
- Focus: `outline: 2px solid var(--accent); outline-offset: 2px` on `:focus-visible`, everywhere.

### 3.4 Motion tokens

The app's four springs, converted to CSS `linear()` easings. Use with CSS transitions or the Web Animations API.

```css
--snap:   330ms linear(0, .04, .134, .252, .377, .496, .603, .695, .771, .833, .882, .919, .947, .967, .981, .991, .998, 1.002, 1.004, 1.005, 1.005, 1.005, 1.004, 1.004, 1);
--glide:  530ms linear(0, .04, .134, .254, .381, .502, .61, .704, .781, .844, .892, .929, .956, .976, .989, .998, 1.003, 1.006, 1.007, 1.008, 1.007, 1.006, 1.006, 1.005, 1);
--fly:    680ms linear(0, .044, .148, .279, .415, .544, .657, .753, .83, .889, .934, .966, .988, 1.002, 1.01, 1.014, 1.015, 1.015, 1.013, 1.011, 1.009, 1.007, 1.005, 1.004, 1);
--settle: 800ms linear(0, .073, .242, .444, .64, .805, .929, 1.013, 1.061, 1.081, 1.082, 1.072, 1.056, 1.039, 1.024, 1.011, 1.002, .997, .994, .993, .993, .995, .996, .997, 1);
--fade:   180ms ease-out;
```

| Token | Use |
|---|---|
| `snap` | Hover, chips, tags popping in, button press |
| `glide` | Name morph, panels, list reflow, section reveal |
| `fly` | Files travelling to folders |
| `settle` | Landing bounce on shelf tiles, toast arrival |

Page-level motion: each section's heading block fades up 12 px with `glide`, once, when 20% visible. That is all. No parallax, no pinned sections, no scroll-jacking, no smooth-scroll library. Anchor links use `scroll-behavior: smooth` with `scroll-margin-top: 88px`.

Only `transform`, `opacity`, `filter` and `stroke-dashoffset` are animated. Nothing animates longer than 2.4 s.

---

## 4. Sample data

One fixed set of 17 files drives every demo, so the page tells one consistent story. Put it in `content/samples.ts`. Sums must hold: the three Nimbus invoices total `$416.40`.

| # | Was | New name | Folder | Band |
|---|---|---|---|---|
| 1 | `invoice (3).pdf` | `Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf` | Finance | sure |
| 2 | `download (12).pdf` | `Nimbus Cloud Services Invoice 2026-10-16 $138.80.pdf` | Finance | sure |
| 3 | `Nimbus_INV_8630.pdf` | `Nimbus Cloud Services Invoice 2026-10-30 $138.80.pdf` | Finance | sure |
| 4 | `Your ZipRide receipt (15).pdf` | `ZipRide Receipt 2026-11-03 $15.20.pdf` | Finance | sure |
| 5 | `document.pdf` | `Brightwave Energy Bill 2026-11-04 ₹2,304.pdf` | Finance | sure |
| 6 | `Scan 4.pdf` | `Form 1040 2025.pdf` | Finance | sure |
| 7 | `IMG_4100.JPG` | `Daily Basket Receipt 2026-11-09 ₹1,486.JPG` | Finance | check · `Two totals` |
| 8 | `IMG_5019.PNG` | `Indus Airways Boarding Pass BOM-DEL 2026-11-16.PNG` | Travel | sure |
| 9 | `IMG_0412.png` | `Indus Airways Ticket Delhi to Tokyo 2026-11-16.png` | Travel | sure |
| 10 | `booking-confirmation.pdf` | `Hotel Kanra Booking Kyoto 2026-11-18.pdf` | Travel | sure |
| 11 | `Screenshot 2026-11-13 at 09.41.22.png` | `Screenshot Flight Status 2026-11-13 09.41.png` | Screenshots | sure |
| 12 | `Screenshot 2026-11-01 at 14.32.07.png` | `Screenshot Figma Checkout Flow 2026-11-01 14.32.png` | Screenshots | sure |
| 13 | `untitled.txt` | `Lumen Studio Offer Letter 2027-01-05.txt` | Personal | sure |
| 14 | `IMG_4471.HEIC` | `Beach Sunset Goa 2026-01-04.HEIC` | Photos | sure |
| 15 | `New Recording 14.m4a` | `Voice Memo Standup Notes 2026-11-05.m4a` | Audio | sure |
| 16 | `brand-assets-v3.zip` | not renamed | — | left alone · `Already named` |
| 17 | `server.py` | not renamed | — | left alone · `Inside a project` |

14 sure, 1 check, 2 left alone. Shelf counts after sorting: Finance 6 · Travel 3 · Screenshots 2 · Personal 1 · Photos 1 · Audio 1.

Each file also carries `tokens: {text, field}[]` (so names render as linked tokens), `kind`, `thumb` (a 34 × 44 inline SVG page miniature, drawn per kind, not a raster) and `searchText` (section 5.5).

---

## 5. Sections

Order: Nav · Hero · Sort · Sure or silent · Auto-sort · Search · Ask · Clean up · The app · Agents · On this Mac · Compare · Free · FAQ · Footer.

Every section: `eyebrow`, one serif `h2`, one `lede`, then the demo. Heading blocks are left-aligned on a 7-column measure, except Hero and Free, which are centred.

### 5.0 Nav

Sticky, 56 px, `--bg` at 80% with `backdrop-filter: blur(20px)`, hairline bottom border that appears after 8 px of scroll.

```
[glyph] Sift          How it works   Ask   Agents   Compare   FAQ        ★ 1,204   [ Download ]
```

- Glyph: the menu bar glyph (`../DESIGN.md` §7) as inline SVG, 18 px, `currentColor`.
- Links (14 px, `--text-2`, hover `--text`): `#sort`, `#ask`, `#agents`, `#compare`, `#faq`.
- Star pill: GitHub mark + count, links to `https://github.com/sanskarfc/sift`. Count is fetched server-side from the GitHub API with `revalidate: 3600`; if the fetch fails or the count is under 50, show `Star` with no number.
- `Download`: small primary button, 32 px high. Hidden while the hero CTA is on screen.
- Under 768 px: glyph, wordmark, `Download` only.
- Phones and tablets: the button reads `Send to Mac` and opens the share sheet (section 6.1).

### 5.1 Hero — the reader

```
                    FREE AND OPEN SOURCE · MACOS 14 OR LATER

                   Every file, named for what it is.

      Sift reads your downloads, screenshots, scans and voice memos, names
      each one by what's inside, and files it in a folder beside where it
                 landed. All of it happens on your Mac.

            [  Download for Mac ]   [ ★ Star on GitHub  1,204 ]

                  $ brew install --cask sift            [copy]
                  Free. MIT license. No account.

┌──────────────────────────────────────────────────────────────────────────────┐
│ DOWNLOADS              ┌───────────────────────┐   FROM                 ▮▮▮  │
│                        │ [Nimbus Cloud Serv…]  │   Nimbus Cloud Services     │
│ ▯ invoice (3).pdf  ◀   │            [INVOICE]  │   "Inc." dropped            │
│ ▯ IMG_5019.PNG         │      [Issued 02 Oct]  │   WHAT                 ▮▮▮  │
│ ▯ IMG_4100.JPG         │                       │   Invoice                   │
│ ▯ Screenshot 2026-…    │  Support        $29   │   WHEN                 ▮▮▮  │
│ ▯ New Recording 14.m4a │  Compute       $1.92  │   2 Oct 2026 · "Issued"     │
│ ▯ server.py            │  PostgreSQL  $107.88  │   HOW MUCH             ▮▮▯  │
│                        │    Total  [$138.80]   │   $138.80 · "Total"         │
│ Pick a file.           └───────────────────────┘   also seen: $0.00          │
│                                                     "Amount due"             │
├──────────────────────────────────────────────────────────────────────────────┤
│  Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf          [▣ Finance]   │
│  ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾                             │
│  was invoice (3).pdf                    Hover a word to see where it came from│
└──────────────────────────────────────────────────────────────────────────────┘
```

**Copy**

- Eyebrow: `FREE AND OPEN SOURCE · MACOS 14 OR LATER`
- H1: `Every file, named for what it is.`
- Lede: `Sift reads your downloads, screenshots, scans and voice memos, names each one by what's inside, and files it in a folder beside where it landed. All of it happens on your Mac.`
- Primary: `Download for Mac` (Apple glyph left). Secondary: `Star on GitHub` with the count.
- Command line: `brew install --cask sift`, mono, in a 40 px `--card` pill with a copy button. On copy the icon becomes a check for 1.6 s and a live region says `Copied`.
- Caption: `Free. MIT license. No account.`

**Stage.** `--card`, radius 28, hairline, 1120 × 600, starts 56 px below the caption. On a 1440 × 900 viewport at least 180 px of the stage is above the fold. Three columns (280 · 440 · 1fr) over a 112 px name bar.

- **Pile (left).** Label `DOWNLOADS`. Six file chips, 44 px high, radius 10: kind thumbnail, old name in `mono` 13. Chips sit at fixed small rotations (−2°, 1.5°, −1°, 2°, −1.5°, 1°) and x-offsets (0, 10, 4, 14, 2, 8 px), so the pile looks dropped, not listed. Hover straightens the chip (`snap`). The active chip has `--accent-soft` fill and an accent ring. Hint below: `Pick a file.`
- **Page (centre).** A white page, 360 × 466 (letter ratio), radius 4, `page` shadow, drawn in HTML with real text in `--paper-ink`. Each sample has its own page component (below).
- **Fields (right).** One block per field: label in `eyebrow` style with a 3 px field-colour bar at its left, three-step confidence bars at the right, value in 17 px sans 500, source quote in `caption`. Then `WHY` with up to three bullets in `body`.
- **Name bar (bottom).** New name in `name-xl`, rendered as tokens. Each field token has a 2 px underline in its field colour, offset 6 px. Extension in `--text-3`. `was …` line beneath. Destination chip right-aligned. Hint, right-aligned, `caption`: `Hover a word to see where it came from.` The hint fades out for good after the first token hover.

**The six samples**

| Chip | Page | Evidence (field → text on the page) | Result |
|---|---|---|---|
| `invoice (3).pdf` | Invoice. Header `Nimbus Cloud Services, Inc.` · `410 Townsend St, Suite 300, San Francisco, CA 94107` · right `INVOICE` · `Invoice no. NIM-2026-8602` · `Issued 02 Oct 2026` · `Due 16 Oct 2026` · `BILL TO Lumen Studio LLP` · lines `Support — Developer plan $29.00`, `Compute — 4 vCPU general instances $1.92`, `Managed PostgreSQL — db.m3 $107.88` · `Subtotal $138.80` · `Sales tax $0.00` · `Total $138.80` · `Amount due $0.00 · Paid in full` | who → `Nimbus Cloud Services, Inc.` · what → `INVOICE` · date → `Issued 02 Oct 2026` · amount → `Total $138.80` | Row 1. Fields note `"Inc." dropped`, `also seen: $0.00 "Amount due"`. Why: `The word INVOICE is at the top of the page.` · `The total is next to "Total".` · `"Amount due" is $0.00 because it was paid, so Sift used the total.` |
| `IMG_5019.PNG` | Boarding pass, landscape card centred on the page. `INDUS AIRWAYS` · `BOARDING PASS` · `BOM → DEL` large · `16 NOV 2026` · `IA 204 · Gate 14 · Seat 12A` · `MEHTA/ROHAN` · a barcode of plain bars | who → `INDUS AIRWAYS` · what → `BOARDING PASS` · place → `BOM → DEL` · date → `16 NOV 2026` | Row 8. Note `Casing fixed`. Why: `The words BOARDING PASS are on the page.` · `Two airport codes sit either side of an arrow.` |
| `IMG_4100.JPG` | A photographed till receipt: narrow strip, rotated 1.5°, on a `#D9D6D0` desk. `DAILY BASKET` · `09/11/2026 18:42` · four item lines · `Items total ₹1,284.00` · `Delivery ₹140.00` · `GST ₹62.00` · `TOTAL ₹1,486.00` | who → `DAILY BASKET` · what → (none, inferred) · date → `09/11/2026` · amount → `TOTAL ₹1,486.00`, plus a dashed box on `Items total ₹1,284.00` | Row 7. HOW MUCH shows two of three bars, the second in `--warn`, and `also seen: ₹1,284 "Items total"`. Amber doubt chip `● Two totals` beside the name. Destination chip reads `Inbox`. Why: `Two lines look like a total.` · `Sift picked the larger one, and is waiting for you to confirm.` |
| `Screenshot 2026-…` | A phone-shaped screenshot: status bar `09:41`, title `Flight Status`, card `IA 204 · Mumbai to Delhi · On time` | what → `Flight Status` · date → from the file, shown as a field with source `file date` and no box | Row 11. Why: `macOS marked this as a screenshot.` · `The largest text on screen is "Flight Status".` |
| `New Recording 14.m4a` | No page. A waveform (48 bars, SVG) and a transcript card: `…okay, standup notes for Thursday. Search index is done, the Finder service goes out tomorrow…` | what → `standup notes` highlighted in the transcript · date → file date | Row 15. Why: `Sift listened on this Mac and used the first thing said.` |
| `server.py` | No page. Centred: `minus.circle` glyph 40 px, title `Left alone.`, body `Sift never renames or moves code.` | none | Name bar shows `server.py` unchanged in `mono`, no underline, no chip |

The last chip is deliberate. Restraint is a feature, and showing it in the hero is something the paid competitor cannot copy without changing their product.

**Evidence boxes.** Each evidence phrase on a page is a `<mark data-field="who">` with `position: relative; background: none`. Inside it, an absolutely positioned SVG (`inset: -2px`) holds one `<rect rx="3" pathLength="1">`: stroke 1.5 px field colour, fill field colour 16%. A tag sits above the top-left corner: the field label in 9 px sans 600 uppercase, field-colour fill, radius 3. Because boxes belong to their own text, no measuring is needed and they survive resize.

**Reveal** (the app's scan reveal 5.1 and name morph 5.2). Runs once on load for the invoice, and each time a chip is chosen.

| t | Step |
|---|---|
| 0 | Chosen chip lifts (scale 1.04, `lifted` shadow) and its thumbnail crosses to the page position with `fly`. Previous page fades out (`fade`). |
| 200 ms | New page fades in, scale 0.97 → 1, `glide`. |
| 350 ms | Light band sweeps top to bottom: 22% of page height, `linear-gradient` white 0 → 35% → 0, `mix-blend-mode: plus-lighter`, 900 ms linear. |
| as the band passes each box | Stroke draws on: `stroke-dashoffset` 1 → 0, 250 ms ease-out. Fill fades in over 150 ms. Tag pops in, scale 0.6 → 1, `snap`. Page order drives timing. |
| +80 ms after each box | Its field block fades up 6 px, `glide`. |
| after the last field | Name morph. Old name (shown in `name-xl` position in `mono`) shrinks to the `was` line: font size and colour cross-fade, y +30 px, `glide`; `was ` fades in. New name arrives token by token, 45 ms apart: opacity 0, y +8 px, `blur(4px)` → resolved, `glide`. Underlines draw left to right, 200 ms each. |
| end | Destination chip pops in with `settle`. Total ≤ 2.4 s. |

On load the reveal starts when fonts are ready or after 400 ms, whichever is first. The H1, lede and buttons never wait for it.

**Linking.** Hovering or focusing a name token, a field block or a box sets `data-active="who"` on the stage. CSS does the rest: the active box goes to fill 30% and stroke 2 px, other boxes drop to 35% opacity, the active token gets a field-colour 14% background (radius 4), the active field block gets the same. `fade` for all of it. Works in all three directions. On touch, tapping toggles and tapping elsewhere clears.

**Idle nudge.** If nothing in the stage has been touched 3 s after the first reveal, the amount token's underline pulses once (opacity 1 → 0.3 → 1, 600 ms) and its box brightens for 900 ms. Once. Then the page is still.

**Interaction.** Chips are buttons in a `role="listbox"`; ↑ ↓ move, ↩ or Space reads the file. Chips can also be dragged onto the page (pointer events; the page shows an accent ring while a chip is over it). Choosing a chip during a reveal cancels the running animations (`animation.finish()`) and starts the new one.

**Non-Mac visitors.** The server-rendered default is the Mac layout. Phones and tablets are detected before first paint; other desktops after hydration.
- Phones and tablets: the hero is rewritten around getting the page onto the visitor's Mac. See section 6.1.
- Windows and Linux desktops: primary stays `Download for Mac`; caption becomes `Sift needs a Mac with macOS 14 or later.`

### 5.2 Sort — `#sort`

- Eyebrow: `SORT`
- H2: `A messy folder, filed in one press.`
- Lede: `Sift shows every new name and where each file will go. Nothing moves until you press Sort. Undo puts every file back, under its old name.`

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ Downloads                                           17 files · 1 to check    │
├──────────────────────────────────────────────────────────────────────────────┤
│ [▣ Finance 0] [✈ Travel 0] [▢ Screenshots 0] [☺ Personal 0] [◐ Photos 0] [♪ Audio 0] │
├──────────────────────────────────────────────────────────────────────────────┤
│ FINANCE                                                              6   ☑  │
│ ☑ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf          Finance   │
│     was invoice (3).pdf                                                     │
│ ☑ ▯ ZipRide Receipt 2026-11-03 $15.20.pdf                         Finance   │
│     was Your ZipRide receipt (15).pdf                                       │
│ ☐ ▯ Daily Basket Receipt 2026-11-09 ₹1,486.JPG   ● Two totals     Finance   │
│     was IMG_4100.JPG                                                        │
│ TRAVEL                                                               3   ☑  │
│ …                                                          (list scrolls)   │
├──────────────────────────────────────────────────────────────────────────────┤
│ 14 selected · Nothing has moved yet.                      [ Sort 14 files ]  │
└──────────────────────────────────────────────────────────────────────────────┘
```

A recreation of the app's review screen (`../DESIGN.md` §4.3), without the sidebar. `--card`, radius 20, 1120 × 640. Shelf and action bar are sticky inside it; the list scrolls (`overscroll-behavior: contain`). Rows are 56 px. Shelf tiles are 44 px, radius 10: category chip, folder name, count in `--rounded`.

Behaviour:

1. Checkboxes work. The count in the button and the line beside it update live: `13 selected`. With none selected the button is disabled and reads `Sort 0 files`.
2. Hovering a row's name tokens tints them, as in the app. No inspector here; the hero already did that.
3. **Press `Sort 14 files`** (the app's 5.3):
   - Button morphs to a progress bar, `glide`. Text: `Sorting 6 of 14`.
   - Each checked row's thumbnail is cloned into a fixed overlay layer, lifts (scale 1.08, `lifted`, 120 ms), then travels to its shelf tile along a quadratic curve whose control point is 80 px above the midpoint. Scale → 0.3, rotation a fixed ±4° by index, position eased with `fly`, opacity → 0 over the last 15%. Implement as one Web Animations call per thumbnail with 12 precomputed keyframes along the curve. Stagger 40 ms.
   - On landing: tile scales 1 → 1.10 → 1 (`settle`), its chip flashes to 30% fill for 200 ms, its count ticks up (old digit slides up and out, new digit slides in, 200 ms).
   - Source row collapses: height → 0, opacity → 0, `glide`.
   - Rows scrolled out of view do not fly individually. They go as one stack of three offset thumbnails per category.
   - Total ≤ 2.2 s. Then the list cross-fades to the result card and its number counts up from 0 in 600 ms.

```
                 14
        files named and sorted
  Finance 6 · Travel 3 · Screenshots 2 · Personal 1 · Photos 1 · Audio 1
        2 left alone · 1 waiting in your Inbox

            [ Undo ]        [ Show the folders ]
```

4. **`Undo`** plays every flight in reverse at 0.8× duration, tile counts tick down, rows re-expand, the bar returns to `14 selected · Nothing has moved yet.` A caption fades in under the stage for 4 s: `Put back. Every name, every folder.` The demo can then be run again.
5. **`Show the folders`** replaces the card with a Finder-style column: `Downloads ▸` six folders with counts; clicking a folder lists its new names. Read-only. A `Back` link returns to the card.

The demo does nothing until pressed. If it scrolls fully out of view mid-flight, let it finish.

### 5.3 Sure or silent — `#sure`

- Eyebrow: `SURE OR SILENT`
- H2: `When it is not sure, it says so.`
- Lede: `A file Sift doubts waits in your Inbox with the reason. Files you named yourself, code, and anything inside a git repository are left alone.`

Two cards side by side (7 + 5 columns), each `--card`, radius 20, 420 px tall.

```
┌ INBOX ─────────────────────────────────────┐  ┌ LEFT ALONE ──────────────────┐
│ ▯ Daily Basket Receipt 2026-11-09 [₹1,486]▾│  │ ▯ server.py                  │
│   was IMG_4100.JPG          ● Two totals   │  │   Inside a project           │
│   ┌──────────────────────────────┐         │  │ ▯ brand-assets-v3.zip        │
│   │ ₹1,486 · "Total"           ✓ │         │  │   Already named              │
│   │ ₹1,284 · "Items total"       │         │  │ ▯ Q3 Roadmap Draft.docx      │
│   │ Type something else…         │         │  │   Already named              │
│   │ Remove                       │         │  │ ▯ report.pdf.crdownload      │
│   └──────────────────────────────┘         │  │   Still downloading          │
│                                            │  │ ▯ IMG_0098.JPG               │
│              [ Leave Alone ]  [ File It ]  │  │   Could not read             │
└────────────────────────────────────────────┘  └──────────────────────────────┘
```

- **Inbox card.** One row at 1.25× the list row size, plus the receipt strip from the hero at 120 px wide on the right, with both totals boxed (one solid, one dashed). The amount token has a small chevron and a soft pulse ring that plays once when the card enters view. Clicking it opens the candidate menu (the app's token editor). Choosing `₹1,284` swaps the solid and dashed boxes on the receipt and rolls the digits in the name (per-digit vertical slide, 200 ms). `Type something else…` turns the token into a text field. `Remove` drops the token and the name closes up with `glide`.
- After any choice the doubt chip fades out and `File It` gains the primary style. Pressing `File It` collapses the row and shows the app's empty state in the card: `tray` glyph, `Nothing needs you.`, `Files Sift is unsure about will wait here.`, with a small `Start over` link.
- **Left alone card.** Static list. File name in `mono` 13, reason in `caption`. Footer line in `caption`: `Sift acts only when it is confident. Below that, it does nothing.`

### 5.4 Auto-sort — `#auto`

- Eyebrow: `AUTO-SORT`
- H2: `New files sort themselves. Quietly.`
- Lede: `Turn on Auto-sort and each new file is read, named and filed a moment after it lands. A note at the top of your screen tells you, with Undo.`

```
        [ Send a file to Downloads ]                       ← primary button
        Watch the top of this page.                        ← caption

┌ Downloads ───────────────────────────────── ⚡ Auto-sort on ┐
│ ▯ invoice (3).pdf            ▓▓▓▓▓▓▓▓▓░░░  Downloading…     │
│                                                            │
└────────────────────────────────────────────────────────────┘
```

The toast is not drawn inside a laptop frame. **It drops from the top of the visitor's own viewport**, over the nav, exactly as it does on a Mac.

**Toast.** `position: fixed; top: 0; left: 50%`, above everything. Pure black, 440 × 68, bottom corners radius 22, top edge flush with the viewport. In dark theme add a `rgba(255,255,255,.12)` hairline on the sides and bottom so it separates from the page. Content: thumbnail 34 × 44 · line 1 white 14 px sans 600, middle-truncated · line 2 `rgba(255,255,255,.62)` 13 px · button (white 16% fill pill, white text, 28 px high).

- **In:** shape starts 200 × 0 at top centre and grows to 440 × 68 with `settle` (animate `clip-path: inset()` and `transform`, not width). Content fades in 120 ms after the shape starts, thumbnail first (scale 0.6 → 1), then text.
- **Out:** content fades in 100 ms, shape retracts with `glide`.
- Stays 5 s. Hover or focus pauses the timer. Esc dismisses. One toast at a time; a new one cross-fades the content.
- Under 520 px wide: `calc(100vw - 24px)` wide, 8 px below the top, fully rounded (radius 22). This is the app's capsule variant for displays without a notch, and it clears a phone's own notch (`top: max(8px, env(safe-area-inset-top))`).

**Sequence.** Each press of the button plays the next of three, then cycles.

| Press | Tray | Toast line 1 | Line 2 | Button |
|---|---|---|---|---|
| 1 | `invoice (3).pdf` with a progress bar (900 ms), then `Waiting for the download to finish` (600 ms), then the row morphs to the new name (name morph) and moves under a `Finance` folder row | `Nimbus Cloud Services Invoice 2026-10-02 $138.80` | `Filed in Finance` | `Undo` |
| 2 | Six chips arrive within 600 ms | `6 new files sorted` | `Finance 4 · Screenshots 2` | `Undo` |
| 3 | `IMG_4100.JPG` arrives and stays as it is | `IMG_4100.JPG` | `Sift is not sure about this one` | `Review` |

- `Undo` in the toast: the button text swaps to a check (`snap`), lines cross-fade to `Put back` / `invoice (3).pdf`, the tray row returns to its old name and place, toast leaves after 2 s.
- `Review` scrolls to `#sure` and opens the amount menu.
- The button is disabled while a sequence is running. Its label after the first press: `Send another`.
- A live region announces each toast: `Nimbus Cloud Services Invoice, filed in Finance. Undo available.`

### 5.5 Search — `#search`

- Eyebrow: `SEARCH`
- H2: `Find it by what it is.`
- Lede: `Search by words, by meaning, or by what a photo shows, across every file Sift has read, sorted or not. Amounts add themselves up.`

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ ⌕ nimbus invoices october                                                ✕  │
│ [From: Nimbus Cloud Services ✕] [Invoice ✕] [Oct 2026 ✕]                     │
├──────────────────────────────────────────────────────────────────────────────┤
│ 3 files · $416.40 total                                                      │
│ ▯ Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf                       │
│   …Managed PostgreSQL db.m3 · 744 hrs · $107.88…           Downloads/Finance │
│ ▯ Nimbus Cloud Services Invoice 2026-10-16 $138.80.pdf                       │
│ ▯ Nimbus Cloud Services Invoice 2026-10-30 $138.80.pdf                       │
└──────────────────────────────────────────────────────────────────────────────┘
   Try   [ nimbus invoices october ]  [ flight to tokyo ]  [ groceries ]  [ what did I say at standup ]
```

The app's global search panel (`../DESIGN.md` §4.6): 720 px wide, centred, `--card`, radius 20, `lifted` shadow. Field text 20 px, placeholder `Search by what it is`. It is a real, working search over the 15 named sample files.

**Engine** (client-side, about 60 lines, no library):

- Each file has `searchText` (name, a two-line excerpt, kind, category) and `related: string[]` (hand-written meaning terms: the Daily Basket receipt has `groceries, supermarket, food, shopping`; the ticket has `flight, plane, japan, trip, travel`; the voice memo has `standup, meeting, said, notes`; the hotel booking has `kyoto, japan, stay, trip`; and so on, 6–10 per file).
- Tokenise the query, lower-case, drop stop words (`to, the, my, a, did, i, what, in, at, from, over`).
- Keyword hits (every token matches `searchText`) are listed first. Files matching only through `related` follow under a divider labelled `Related`.
- Recognised parts become removable chips: a sender name → `From: …`, a kind word → `Invoice`, a month name → `Oct 2026`, a category → `Travel`. Removing a chip removes that word from the query.
- Summary line: `{n} files`, plus `· ${sum} total` when every result has an amount in one currency.
- Debounce 120 ms. Results cross-fade and reflow with `glide`. The total uses the per-digit roll.

Required results for the four presets:

| Query | Chips | Summary | Results |
|---|---|---|---|
| `nimbus invoices october` | From: Nimbus Cloud Services · Invoice · Oct 2026 | `3 files · $416.40 total` | rows 1, 2, 3 |
| `flight to tokyo` | — | `1 file` | row 9, then `Related`: rows 8, 10, 11 |
| `groceries` | — | `1 file · ₹1,486 total` | under `Related`: row 7 |
| `what did I say at standup` | — | `1 file` | row 15, excerpt `…standup notes for Thursday. Search index is done…` |

- Clicking a preset types it into the field at 28 ms per character, then runs. Presets are buttons.
- Empty field: `Recent` (rows 1, 11, 15) and the four presets inside the panel under `Try`.
- No results: `Nothing matches "…".`
- When the section enters view for the first time, the first preset types itself once. This is the only self-starting demo below the hero, and it stops for good on any keystroke.
- Caption under the panel: `One bar for files, commands and questions. ⌘K in Sift, ⌃⌥S from any app.` with the keys drawn as keycaps.

### 5.5b Ask — `#ask` (0.2.0)

- Eyebrow: `ASK`
- H2: `Ask your files. Check the answer.`
- Lede: `Ask in plain words. Sift adds up the amounts or quotes the line, and every answer points to the exact line it came from. When your files do not say, Sift tells you so.`

One panel, `--card`, radius 20, `lifted` shadow, 960 wide, 468 high, two columns (answer · 340 px source). It is the app's Ask screen (`../DESIGN.md` 4.16) reduced to what proves the claim: an answer, how it was made, and the line it came from.

- **Field row**, 64 px: the `questionmark.bubble` glyph and the question at 20 px. It is not an input; the visitor picks one of three questions below the panel. A page that cannot really answer must not offer a free field.
- **Answer.** The number or date in `--rounded` 52 px, a route chip at the trailing edge (neutral capsule, words only), one `--text` sentence, one `caption` saying how it was made.
- **Rows** (computed answers only): Date · From · What · Amount, tabular digits, a total line, and a numbered citation button per row. Pressing one selects that row's source. The selected row takes `--accent-soft`.
- **Source column**, `WHERE THIS CAME FROM`: a paper page (`--paper`, radius 4, `page` shadow) with four lines of the document at 60%, the cited line at full strength in an accent ring with the tag `CITED`; under it the quote in quotation marks and `Page 1 · file name`.
- Presets under the panel, as in Search, with `aria-pressed` on the current one. Picking one types the question at 22 ms per character while the old answer dims to 35%, then the answer and source fade in together. Reduce Motion: no typing.
- Resting state, server-rendered: the first answer, complete. Nothing self-starts.

| Question | Answer | Chip · caption | Source |
|---|---|---|---|
| `How much did I pay Nimbus in October?` | `$416.40` · `Three files from Nimbus Cloud Services dated October 2026.` · rows 1, 2, 3 | `Computed` · `Added up by Sift from the rows below.` | `"Total $138.80"`, one per invoice |
| `When is the electricity bill due?` | `18 Nov 2026` · `Brightwave Energy bill, ₹2,304.` | `Computed` · `Read from the line on the right.` | `"Pay before 18 Nov 2026 to avoid late fee."` |
| `What is my passport number?` | `Sift could not find that in your files.` · `Sift only answers from files it has read. Try other words, or read more folders.` | `Not found` | `No sources, no guess.` |

Caption under the presets, centred: `Longer answers can be written by Apple Intelligence or the Sift Model, on this Mac, and are checked against the passages they came from. If a number, date or name is not in your files, you get the passages instead.`

A live region reads the answer, the chip and the first source when an answer arrives.

### 5.5c Clean up — `#cleanup` (0.2.0)

- Eyebrow: `CLEAN UP`
- H2: `Clutter found. Nothing thrown away.`
- Lede: `Cleanup finds installers you have already installed, old screenshots, files not opened in months, the largest files, and near-identical photos. You choose what goes, to the Trash or into a Cleanup folder to hold. One Undo brings it all back.`

Two cards side by side (stacked under 900 px), `--card`, radius 20, drawn at rest with no script: both are review screens, and the point is that nothing has moved yet. Each is one `role="img"` with a full text alternative.

- **Cleanup** (`../DESIGN.md` 4.17): the five finder chips with `Similar photos` selected; one set, `3 shots`: `IMG_4471.jpg` with the accent `Best shot` tag, `Sharpest, highest resolution` and `Keep`; `IMG_4472.jpg` `Slightly blurred` 196 KB and `IMG_4473.jpg` `Smaller copy` 88 KB, both checked. Footer: `2 selected · 284 KB · nothing has moved yet` and a `Trash | Hold` control with Hold selected.
- **Tidy** (`../DESIGN.md` 4.18): a checked shelf `paper-era/` · `3 folders` with tiles `paper-era-api` and `paper-era-web` (branch glyph) and `paper-era-docs`, reason `They all start with “paper-era”.`; an unchecked shelf `Lumen/` with the amber `Suggested` chip, `brand refresh lumen` and `invoices-lumen`, reason `These look related, but their names do not match.`; `LEFT AS THEY ARE`: `Archive`, `Finance`, `notes`. Footer: `3 folders into 1 group · nothing has moved yet` and the key `Git repository. It moves as one.`

Under the cards, three notes in a row (hairline above each, `h3` + body):

| Title | Body |
|---|---|
| `Tidy a Desktop of project folders.` | `Folders that start the same way are gathered into one. They move whole. A git repository moves as one, and nothing inside it is opened or changed.` |
| `The best shot is kept.` | `From a burst of near-identical photos Sift keeps the sharpest, and says why it chose it.` |
| `Duplicates get a folder.` | `Extra copies move to a Duplicates folder beside them, or to the Trash if you prefer. Sift never deletes.` |

### 5.6 The app — `#app`

- Eyebrow: `THE APP`
- H2: `Part of your Mac, not another place to check.`
- Lede: `Everything above is the real behaviour. These are the real windows.`

One full-width window screenshot (S1), then a bento grid, 3 columns × 2 rows, gap 16, each tile `--card`, radius 20, with the screenshot bleeding off the bottom or right edge. Tile text: `h3` title, `body` caption.

```
┌───────────────────────── S1: review + inspector, full width ─────────────────┐
└──────────────────────────────────────────────────────────────────────────────┘
┌──────────────────────┬──────────────────────┬──────────────────────┐
│ Right-click in       │ Rules in plain       │ Copies, found by     │
│ Finder.          S2  │ English.         S4  │ what's inside.   S5  │
├──────────────────────┼──────────────────────┴──────────────────────┤
│ Photos and voice     │ Undo, forever.                          S6  │
│ memos too.     S7+S8 │                                             │
└──────────────────────┴─────────────────────────────────────────────┘
```

| Tile | Title | Caption |
|---|---|---|
| S2 | `Right-click in Finder.` | `Smart Rename with Sift and Sort with Sift act at once when Sift is sure. Otherwise a small panel asks first.` |
| S4 | `Rules in plain English.` | `Type “anything from Lumen over $500 goes in Work/Big invoices”. Sift shows what it understood before it saves.` |
| S5 | `Copies, found by what's inside.` | `Identical files and re-exports. Extras move to a Duplicates folder, or the Trash, as one batch you can undo.` |
| S7 + S8 | `Photos and voice memos too.` | `Photos are named by scene and place. Voice memos by what was said. Both on this Mac.` |
| S6 | `Undo, forever.` | `Per file or per batch, with Redo. Sift finds a file even if you moved it since.` |

Screenshots swap with the theme (`<picture>` with `media="(prefers-color-scheme: dark)"`, plus a class override when the visitor forces a theme). Hover on a tile: the screenshot moves up 4 px (`snap`). Nothing else.

Under the grid (0.2.0), eight short notes in four columns (two under 1024 px, one under 600 px), each a hairline, an `h3` and a body line. No icons, no cards: these are true and useful but none of them is the headline.

| Title | Body |
|---|---|
| `Folders by financial year.` | `Tax documents file under Finance/FY 2025‑26. The year starts in April for India, January for the US, or any month you set.` |
| `Trips and photo days.` | `Tickets and bookings for one trip share a folder, like Travel/Tokyo 2026‑11. A busy day of photos gets one too.` |
| `A month of receipts, zipped.` | `One ZIP with a summary.csv inside: date, sender, amount, file. Your originals stay where they are.` |
| `Office and iWork.` | `Word, Excel, PowerPoint, Pages, Numbers and Keynote are read like any PDF.` |
| `Seven languages.` | `English, Spanish, German, French and Japanese. Hindi and Marathi for digital documents.` |
| `Sorts while Sift is closed.` | `Turn on background sorting and new files are filed even after you quit the app.` |
| `Shortcuts.` | `Seven actions for the Shortcuts app, from Sort Downloads to Ask Sift.` |
| `Quiet when you are.` | `With a Focus on, Sift skips the toast and the sound and leaves one notification for later.` |

Then one line of `caption`, centred: `Also: your own naming template, ten categories, nested folders, adjustable text size, full keyboard control, VoiceOver.`

### 5.7 Agents — `#agents`

- Eyebrow: `AGENTS`
- H2: `Your agent can use it too.`
- Lede: `Everything Sift does is an MCP tool and a JSON command line. An agent gets a plan to review before anything moves, and whatever it does shows up in your History, where you can undo it.`

Two columns (7 + 5).

**Left: terminal.** `--term-bg`, radius 14, hairline, 560 px tall, three traffic-light dots in `rgba(255,255,255,.18)` (not coloured). Tabs in the title bar: `Claude Code` · `Command line` · `Connect`. A `Run` button (accent, small) sits at the bottom right until pressed, then becomes `Run again` when the script ends.

Tab 1, `Claude Code`. Lines appear one at a time. User lines type at 24 ms per character. Tool lines appear whole after a 500 ms `⠋` spinner. Colours: user text white, tool names `#4CD6D0`, results `rgba(255,255,255,.62)`, the doubt `#FF9F0A`.

```
> tidy up ~/Desktop/samples

● sift_scan(paths: ["~/Desktop/samples"])
  ⎿ 8 files · 6 sure · 1 check · 1 left alone. Nothing has changed yet.

● Six files are ready to file. One needs you:
    download (28).png → Arijit Live Ticket 2026-12-06 ₹24,998.png
    Doubt: check the amount.

> leave that one

● sift_apply(plan_id: "…", changes: [{path: "download (28).png", include: false}])
  ⎿ batch … · moved 6 · skipped 0

● Done. Six files named and filed. Say "undo" and I will put them back.
```

When the `sift_apply` result line lands, **the page's toast fires**: `An agent sorted 6 files` / `Finance 3 · Screenshots 1 · Travel 1 · Installers 1` / `Undo`. Pressing `Undo` there appends two lines to the terminal: `● sift_undo()` and `  ⎿ Put back 6 files.`

Before shipping, run this flow for real against `sift samples ~/Desktop/samples` and replace the plan id, batch id and counts with the actual output. The script above is the shape, not the data.

Tab 2, `Command line`. Static, with a copy button per command:

```
$ sift scan ~/Downloads --json > plan.json      # a plan to review. Nothing changes.
$ sift apply plan.json --yes --json             # one batch
{"batch": {"id": …}, "moved": 14, "skipped": []}
$ sift undo --json                              # puts the batch back
$ sift ask "when is the electricity bill due"   # an answer, with the line it read
$ sift cleanup ~/Downloads                      # clutter found. Nothing changes.
$ sift search "electricity bill" --json
```

Tab 3, `Connect`. Four rows, each with a copy button:

| Client | Shown |
|---|---|
| Claude Code | `claude mcp add sift -- sift mcp` |
| Codex | `[mcp_servers.sift]` · `command = "sift"` · `args = ["mcp"]` |
| Cursor | `{"mcpServers": {"sift": {"command": "sift", "args": ["mcp"]}}}` |
| Claude Desktop | `{"mcpServers": {"sift": {"command": "/usr/local/bin/sift", "args": ["mcp"]}}}` |

**Right: three facts**, stacked, separated by hairlines. Number in `--rounded` 44 px, then `h3`, then `body`.

| | Title | Body |
|---|---|---|
| `34` | `MCP tools.` | `Scan, apply, sort and undo, and now ask, summarize, search, cleanup, tidy, receipts and rules in plain English. Each one is a command too.` |
| `0` | `Files moved blindly.` | `Scan returns a plan. Nothing moves until apply, and files that changed since the scan are skipped.` |
| `1` | `History, and one switch.` | `The app, the command line and your agent share one History, so anything one does another can undo. One switch in Settings keeps agents out of what Sift has read.` |

Links beneath, accent, 14 px: `Agent guide` → `/docs/agents` (repo `docs/agents.md`) · `llms.txt` → `/llms.txt` · `Sift skill` → repo `skills/sift/SKILL.md`.

The site serves the repo's `llms.txt` at `/llms.txt`, copied at build time.

### 5.8 On this Mac — `#private`

- Eyebrow: `ON THIS MAC`
- H2: `Nothing leaves your Mac. Read the code.`
- Lede: `No account, no cloud, no tracking. Sift is open source, so none of this has to be taken on trust.`

Left (5 columns): five claims. Each is an `h3`, a `body` line, and an **evidence link**: mono 12 px, `--text-3`, hover accent, with a `↗`, pointing to the file on GitHub that backs the claim. This is the linked-name idea applied to the page's own promises.

| Claim | Body | Evidence link |
|---|---|---|
| `Read with Apple's frameworks.` | `Vision, PDFKit, NaturalLanguage and on-device speech. Nothing to install.` | `Sources/SiftCore/Extraction.swift` |
| `Models stay on this Mac.` | `The optional Sift Model answers on 127.0.0.1, an address that only this Mac can reach.` | `Sources/SiftCore/LocalEngine.swift` |
| `Never deletes.` | `Cleanup and extra copies go to a folder you can open or to the macOS Trash, as one batch you can undo.` | `Sources/SiftCore/Library.swift` |
| `What Sift has read is yours to erase.` | `The search index is one file on this Mac. Forget a folder, exclude one, or erase it all in Settings → Privacy.` | `Sources/SiftCore/SearchIndex.swift` |
| `Online for one thing.` | `Fetching the optional Sift Model (1.1 GB) and the runtime it needs, and only if you ask for it.` | `Sources/SiftCore/LocalEngine.swift` |

Link base: `https://github.com/sanskarfc/sift/blob/main/`. Before launch, confirm each file still backs its sentence, and that the app makes no other outbound request (no update check, no telemetry). If it does, change the fourth claim to say so plainly.

Right (7 columns): the engine cards from Settings › Engine, stacked, `--card`, radius 14, hairline. Not interactive. The first has an accent ring, as the selected default.

```
◉ Built in                                              Always available
  Reads text and layout with Apple Vision. Instant.

○ Apple Intelligence                                    On macOS 26
  Uses the model already on your Mac for harder documents.

○ Sift Model                                            1.1 GB, once
  Better names for messy scans, letters and long documents.
  Runs entirely on this Mac.

＋ Kev second opinion                                    Optional
  Already run a Kev decision model on this Mac? Sift can ask it to
  double-check which folder a file belongs in.
```

Footer line under the cards, `caption`: `Whichever engine you choose, your files never leave this Mac.`

And the site keeps the same promise. One line, `caption`, centred, at the bottom of the section: `This page has no analytics, no cookies and no third-party scripts.` It must be true (section 9).

### 5.9 Compare — `#compare`

- Eyebrow: `COMPARE`
- H2: `The open alternative.`
- Lede: `Sift beside the paid file organizers for the Mac.`

A real `<table>`, `--bg-raised`, radius 20, hairline row rules, 3 columns (26% · 32% · 42%). The Sift column has an `--accent-soft` background from header to last row and a glyph beside its header. Row labels are `h3`. Paid cells are `--text-2`. Sift cells are `--text`, each starting with a small accent check.

| | Paid file organizers | Sift |
|---|---|---|
| Price | A paid license | Free. No trial, no tiers |
| Source | Closed | Open, MIT. Read it, build it, change it |
| Names | Who, what and how much. Dates can be missing. `Inc.` and ALL CAPS are kept | Who, what, when and how much, in one order you can change. Suffixes dropped, casing fixed |
| Evidence | A summary of what was seen | Every word in the name linked to its box on the page |
| Fixing a name | Retype it | Click a word and pick another value Sift read, or type |
| Unsure files | A general "not sure" | Held in your Inbox with the specific doubt: "Two totals" |
| Undo | The whole batch | One file or the whole batch, forever, with Redo |
| Folders | A fixed handful | Ten categories, your own rules, nested folders |
| Duplicates | Set aside for you | Compared side by side. Extras to a Duplicates folder or the Trash, undoable |
| Rules and templates | Rules in plain English, naming preferences | Rules in plain English with "and" conditions, shown back before saving. A naming template, learned suggestions |
| Search | By meaning and by what a photo shows | By meaning, by words and by what a photo shows, with filters and running totals |
| Questions | Answers checked against your documents | Every answer cited to the exact line, with the rows behind each total |
| Cleanup | Installers, old screenshots, unused and large files, similar photos | The same five, plus Tidy for project folders. Hold or Trash, one Undo |
| Agents and scripts | None | MCP server with 34 tools, a JSON command line, Shortcuts |
| Online for | License checks and updates | Only the optional model, if you ask for it |

Caption under the table: `Based on the paid Mac file organizers we tried in November 2026. If something has changed,` [`tell us`](https://github.com/sanskarfc/sift/issues/new)`.`

The owner signs off every cell in the middle column before launch. Each must be true of the leading paid app on the day of launch. Delete any row that cannot be defended. No product is named anywhere on the page, in the source, in alt text or in metadata.

Under 768 px the table becomes one card per row: label, then `Paid` and `Sift` lines.

### 5.10 Free — `#download`

Centred. The teal sheen returns here, mirrored (from the bottom).

```
                                 $0

                        Free. Not a trial.

      No license key, no account, no limit on files. The source is on
                GitHub under the MIT license.

            [  Download for Mac ]   [ ★ Star on GitHub  1,204 ]

                  $ brew install --cask sift            [copy]
                  Needs macOS 14 or later. Version 0.1.0.
```

- `$0` in `big`, `--text`. Static. No count-down from an invented price.
- H2: `Free. Not a trial.`
- Body: `No license key, no account, no limit on files. The source is on GitHub under the MIT license.`
- Version is read at build time from the latest GitHub release tag. If there is none, the line is `Needs macOS 14 or later.`

### 5.11 FAQ — `#faq`

Eyebrow `QUESTIONS`. H2: `Fair questions.` Native `<details>` elements, hairline between, `h3` summary with a chevron that rotates 90° (`snap`). 640 px measure. First item open.

| Question | Answer |
|---|---|
| `Is it really free?` | `Yes. Sift is open source under the MIT license. There is no paid tier, no trial and no account.` |
| `Do my files leave my Mac?` | `No. Sift reads files with Apple's on-device frameworks, and the optional model runs on your Mac too. The only thing Sift ever fetches is that model, and only if you ask for it.` |
| `What if it names something wrong?` | `Click the word that is wrong and pick another value Sift read on the page, or type your own. Undo puts any file, or any whole batch, back where it was under its old name. Undo never expires.` |
| `Will it rename files I already named?` | `No. If a name looks like a person chose it, Sift keeps it. It also never touches code, app bundles, or anything inside a git repository.` |
| `What can it read?` | `PDFs, scans, photos of paper, screenshots, photos, text and office documents, ebooks, voice memos and recordings. Archives and installers are sorted but not renamed.` |
| `Where do my files go?` | `Into folders beside where they were, like Downloads/Finance. Sift has no library of its own and nothing is copied, so your files stay ordinary files in Finder.` |
| `Can my agent use it?` | `Yes. Run sift mcp for Claude Code, Codex, Cursor or Claude Desktop, or use the command line with --json. Agents get a plan to review before anything moves.` |
| `What does it need?` | `A Mac with macOS 14 or later. Apple Intelligence is used when your Mac has it, and is not required.` |

0.2.0 adds four questions and widens three answers (`Do my files leave my Mac?`, `What can it read?`, `Can my agent use it?`); `content/faq.ts` is the source for the exact wording. Added: `Can I ask it questions?` · `What does Sift remember about my files?` · `Does it sort when the app is closed?` · `Does Cleanup delete anything?`

Emit the same pairs as `FAQPage` JSON-LD.

### 5.12 Footer

```
[glyph] Sift                 GitHub   Releases   Agent guide   llms.txt   Design spec   License

Place names from GeoNames (CC BY 4.0).                              Theme: [System] Light  Dark
This page has no analytics, no cookies and no third-party scripts.
```

`--text-3`, 13 px. Theme control is a three-way segmented control (section 7).

---

## 6. Calls to action

| Thing | Value |
|---|---|
| `DOWNLOAD_URL` | `https://github.com/sanskarfc/sift/releases/latest/download/Sift.dmg` (placeholder until the first release; the asset must keep this exact name) |
| `REPO_URL` | `https://github.com/sanskarfc/sift` |
| `BREW_CMD` | `brew install --cask sift` (placeholder until the cask exists; hide the pill behind a `SHOW_BREW` flag until then) |

All three live in `content/links.ts`. The download button is a plain `<a href download>`. No modal, no email gate, no interstitial. After the click, the button label becomes `Downloading…` for 3 s, then `Download again`, and a caption appears beneath: `Open the disk image and drag Sift to Applications.`

Primary and secondary CTAs appear exactly three times: hero, nav (after scroll), section 5.10.

### 6.1 On a phone: send it to the Mac

Launch traffic came from Twitter and was almost all phones. A phone cannot install Sift, so on a phone the page stops asking for a download and asks for the one thing a phone can do: get this page onto the Mac. The page says plainly that Sift is a Mac app, lets the visitor try it by touch, and makes sending it a single tap.

**Who gets it.** iPhone, iPad and Android. An inline script in `<head>` (beside the theme script, about 150 bytes) sets `data-device="touch"` on `<html>` before first paint when the user agent says iPhone, iPad, iPod or Android, or says Mac while `navigator.maxTouchPoints > 1` (iPadOS reports itself as a Mac; no Mac has a touch screen). Both sets of calls to action are in the server-rendered HTML and CSS shows one (`.on-mac`, `.on-touch`), so a Mac never sees the phone version and a phone never sees `Download`, not even for a frame. Without JavaScript everyone gets the Mac page. Windows and Linux desktops are unchanged.

**Hero.**

```
          FREE AND OPEN SOURCE · FOR MAC
        Every file, named for what it is.
  Sift is a Mac app. It reads your downloads, screenshots
  and scans, names each one by what's inside, and files it
  away. Try it here, then send it to your Mac.

  [            ⇪ Send to my Mac             ]     primary, 48 px
  [    Copy link     ] [   Email myself    ]     secondary, 44 px
   AirDrop this page to your Mac, or save it
            to Notes or Reminders.
  ┌ DOWNLOADS ─────────────────────────────┐     the reader starts on the first screen
```

- Spacing is tightened (28 px above the eyebrow, 16 px around the lede, 20 px above the stage) so the top of the reader and its file chips are on the first screen of a 390 × 664 in-app browser. The requirements line and `Star on GitHub` leave the hero; the star button stays in section 5.10.
- Column is at most 400 px wide, centred, so it holds on a tablet.
- Android caption: `Send yourself this page, then open it on your Mac.`

**What each control does.** Nothing here needs a server.

| Control | Action | Caption afterwards |
|---|---|---|
| `Send to my Mac` | `navigator.share({ title: "Sift", url })`. The address only: with a text beside it AirDrop delivers a note, not a page. Where there is no share sheet it copies the link | `Sent. Open it on your Mac and Sift is one click away.` Cancelling the sheet changes nothing |
| `Copy link` | Copies the address | `Link copied. Paste it somewhere your Mac will see it.` |
| `Email myself` | `mailto:` with no recipient, subject `Sift, to open on my Mac`, body `Open this on your Mac:`, the address, then `Sift names each file by what's inside and files it away. Free and open source.` | `Address it to yourself and press send.` |

The caption is `aria-live="polite"` and keeps a two-line minimum height, so nothing moves when it changes.

- **Nav:** `Send to Mac`, same action as the primary. If it had to copy, the label reads `Link copied` for 1.6 s.
- **Section 5.10:** the same three controls, then `Star on GitHub`, then the caption and the requirements line.
- **No calendar reminder.** An `.ics` download fails silently in the in-app browsers this traffic arrives in, and the share sheet already offers Reminders. A control that sometimes does nothing is worse than no control.

**The link says how it travelled.** The address sent is the page's own origin plus `/?via=share`, `?via=copy` or `?via=email`. When a Mac opens it, the hero caption reads `Here from your phone. Sift is one click away.` The canonical URL stays `/`.

**Events** (PostHog, through `lib/analytics.ts`):

| Event | When | Properties |
|---|---|---|
| `send_to_mac_shown` | Once per page view on a phone or tablet | `can_share`, `os` (`ios` or `android`) |
| `send_to_mac` | A send control is used | `method` (`share`, `copy`, `email`), `location` (`hero`, `nav`, `free`), `outcome` (`sent`, `cancelled`, or `opened` for email, where sending cannot be seen), `fallback: true` when the primary had to copy |
| `send_to_mac_arrived` | A desktop opens a `?via=` link | `method` |

The funnel is `send_to_mac_shown` → `send_to_mac` (outcome `sent`) → `send_to_mac_arrived` → `download_click`. `download_click` no longer fires on phones.

**Touch fixes to the reader made with this.** The bubble above a tapped word was clipped by the name's `overflow: hidden`; under 768 px the name no longer clips. Tapping a second word closed the bubble because focus had already lit it; a second tap now closes only the word that was pinned.

---

## 7. Light and dark

- Follows `prefers-color-scheme`. The footer control can force `light` or `dark`; store the choice in `localStorage` as `sift-theme` and set `data-theme` on `<html>` from a 200-byte inline script in `<head>`, before paint.
- Paper pages, the toast and the terminal body keep their own colours in both themes.
- `<meta name="theme-color">` is `#F4F6F6` / `#0B0F10` with `media` queries. `color-scheme: light dark` on `:root`.
- Dark is the canonical look for the OG image and any press shots. The teal reads strongest there.

---

## 8. Responsive

| Width | Layout |
|---|---|
| ≥ 1200 | As specified |
| 768 – 1199 | Content width 100% − 48 px. Hero stage: pile becomes a horizontal chip row across the top; page and fields side by side beneath. Two-column sections stack at 900. Bento becomes 2 columns |
| < 768 | Single column, 16 px gutters. Details below |

Under 768 px:

- **Hero.** On phones and tablets, section 6.1 replaces the buttons and the lede. Otherwise: buttons stack, full width, 48 px high. Brew pill hidden (nobody installs a Mac app from a phone). Stage: chip row scrolls horizontally with snap, straight (no rotation); page at full width; name bar beneath, name wraps to two or three lines. The field list is hidden; tapping a name token lights its box and shows the field label and value in a small bubble above the token. Hint: `Tap a word to see where it came from.`
- **Sort.** Stage height 520. Shelf scrolls horizontally. Flights are capped at 8 individual thumbnails; the rest go as stacks.
- **Sure.** Cards stack, Inbox first.
- **Auto-sort.** Toast uses the capsule variant.
- **Search.** Panel full width. Presets wrap.
- **App.** S1 is cropped to the review list (art-directed `<picture>` source). Bento is one column.
- **Agents.** Terminal first, 420 px tall, 12.5 px text, horizontal scroll inside for long lines. Facts beneath.
- **Compare.** Cards, as in 5.9.

Touch targets are at least 44 × 44. Nothing depends on hover: every hover behaviour has a tap and a focus equivalent. No horizontal page scroll at 320 px.

---

## 9. Performance budget

| Metric | Budget (Moto G-class phone, slow 4G) |
|---|---|
| LCP | ≤ 1.8 s. The LCP element is the H1, which is text |
| CLS | 0. Every stage has fixed dimensions or an `aspect-ratio` |
| INP | ≤ 100 ms |
| HTML + CSS, compressed | ≤ 46 KB (was 40 before 0.2.0 added Ask and Clean up; both are server-rendered and add no first-load script) |
| JavaScript on first load, compressed | ≤ 130 KB including the framework. Site code ≤ 35 KB of that |
| Fonts | One file, ≤ 60 KB (Source Serif 4 variable, latin). Preloaded |
| Images above the fold | 0 |
| Images in total | ≤ 700 KB at desktop widths, all lazy |
| Video | None. Every moving thing is DOM |
| Third-party requests | 0 |
| Lighthouse | 100 / 100 / 100 / 100 on mobile |

How:

- Everything is a Server Component except six client islands: `Reader`, `SortDemo`, `InboxDemo`, `AutoSortDemo` (with the global `Toast`), `SearchDemo`, `Terminal`. `Reader` hydrates at once. The rest are `next/dynamic` imports triggered by an `IntersectionObserver` with a 600 px root margin; each renders its resting state on the server so there is no pop-in and no layout shift.
- No Framer Motion, GSAP, Lottie, Three.js or scroll library. Motion is CSS transitions and the Web Animations API with the easings in 3.4.
- Icons are a single inline SVG sprite of about 30 glyphs, drawn to match the SF Symbols the app uses (do not ship Apple's SF Symbols files).
- Screenshots go through `next/image`: AVIF with WebP fallback, `sizes` set per tile, widths 640 / 960 / 1280 / 1920 / 2240, quality 60, `loading="lazy"`, blurred 16 px placeholder.
- The star count and version are fetched at build and revalidated hourly on the server. The browser never calls GitHub.
- No analytics script, no cookie, no web font from a third party, no embed. If traffic numbers are wanted, use Vercel's server-side request logs.
- `content-visibility: auto` with `contain-intrinsic-size` on sections 5.6 onward.

---

## 10. Accessibility

Target: WCAG 2.2 AA.

- **Structure.** One `h1`. Each section is a `<section aria-labelledby>` with an `h2`. Landmarks: `header`, `main`, `footer`. A `Skip to content` link is the first focusable element.
- **Every demo has a complete non-visual path.** The hero's field list is real text and is the primary route; boxes are decoration on top of it (`aria-hidden` on the SVG, the `<mark>` text stays readable). Each name is one accessible string: `Nimbus Cloud Services Invoice, 2 October 2026, 138 dollars 80. Was invoice 3 dot pdf. Going to Finance.`
- **Keyboard.** Every demo works with Tab, arrows, Space, ↩ and Esc. The pile is a listbox. Name tokens are buttons. The amount menu is a `menu` with arrow keys. Terminal tabs are a `tablist`. Focus is never trapped; the Sort stage's inner scroll area is focusable and labelled.
- **Announcements.** One polite live region per demo: `Read. Nimbus Cloud Services Invoice, going to Finance.` · `14 files sorted.` · `Put back.` · `3 files, 416 dollars 40 total.` The toast is `role="status"`, and its Undo is also reachable as a normal button in the Auto-sort stage, since a five-second control cannot be the only way.
- **Terminal.** The full script is in the DOM from the start inside a `<pre>`; typing is a visual clip, so screen readers and search engines get all of it at once. Its `Run` button is labelled `Play the terminal demo`.
- **Reduced motion** (`prefers-reduced-motion: reduce`). All movement becomes a 200 ms cross-fade. Hero: page, boxes, fields and name appear together. Sort: rows fade out, counts update in place. Toast fades in place. Typed text appears whole. No count-up, no digit roll, no nudge, no self-starting search.
- **Contrast.** All text ≥ 4.5:1 on its background in both themes; check `--text-3` on `--bg` and on `--card` in CI with an automated contrast test. Field colours carry no meaning alone: each has a label. The Check state is a dot plus words.
- **`prefers-contrast: more`.** Hairlines go to 30%, box strokes to 2.5 px, `--card` becomes solid `--bg-raised`.
- **`prefers-reduced-transparency`.** `backdrop-filter` off, `--card` solid.
- **Zoom.** Usable at 200% and at 320 px wide. Names wrap; they never truncate in the hero. Truncated names elsewhere carry a `title`.
- **Timing.** The only timed element is the toast: 5 s, paused by hover and focus, dismissed with Esc.
- **Images.** Each screenshot has alt text that says what the window shows: `Sift's review window. A list of files with their new names, and a panel showing an invoice with the sender, date and total highlighted.`

---

## 11. Screenshots to capture

Use the sample set from `sift samples`. Capture each window on its own with its shadow and a transparent background (`screencapture -o` off, `-l <window id>`), at 2× on a Retina display, in **both** appearances, accent teal, sidebar icons at default size, no personal paths visible (name the folder `Downloads`, not `samples`). Save as PNG to `site/public/shots/{id}-{light|dark}.png`; the build converts them.

| ID | Surface and exact state | Window size (pt) | Export (px) | Used in |
|---|---|---|---|---|
| S1 | Main window, `Downloads` review, scan finished. Inspector open on the Nimbus invoice row (row selected). Pointer resting on `HOW MUCH`, so the Total box is bright and the others dimmed. Shelf shows Finance, Travel, Personal, Screenshots. One row in the Check band visible with its doubt chip. Auto-sort on | 1120 × 720 | 2240 × 1440 + shadow | 5.6 lead |
| S1m | The same, cropped to the review list only (no sidebar, no inspector) | — | 1280 × 1440 | 5.6 lead, mobile |
| S2 | Finder window, list view, 8 files with messy names, 4 selected, context menu open with `Smart Rename with Sift` highlighted and `Sort with Sift` beneath it | 760 × 520 | 1520 × 1040 | Bento |
| S4 | Rules screen. `SUGGESTED` card visible (`You changed "HDFC Bank Limited" to "HDFC" 3 times.`), one Names rule, two Routes, two Ignores, and the live line `Matches 14 files Sift has read.` under one rule. Crop to the content column | 900 × 600 | 1800 × 1200 | Bento |
| S5 | Duplicates. One `Identical · 3 copies` set and one `Same content · 2 versions` set, Sift's pick marked `Keep`. Button `Move 3 Copies to Trash` visible. Crop to the content column | 900 × 600 | 1800 × 1200 | Bento |
| S6 | History. `TODAY` with three batches: a manual sort expanded to show two files with `Put Back`, an `Auto-sorted 1 file` row, and an `An agent sorted 6 from Downloads` row. One older batch reading `Undone · Redo` | 900 × 600 | 1800 × 1200 | Bento, wide tile |
| S7 | Inspector only, on the voice memo: waveform, transcript excerpt, name `Voice Memo Standup Notes 2026-11-05.m4a` | 320 × 640 | 640 × 1280 | Bento, left half |
| S8 | Inspector only, on a photo: the picture, scene chips, the map snapshot, name `Beach Sunset Goa 2026-01-04.HEIC` | 320 × 640 | 640 × 1280 | Bento, right half |
| S9 | Notch toast on a notched display, `An agent sorted 6 files`, with 40 pt of wallpaper around it (use a plain dark wallpaper) | — | 1040 × 240 | Reference for the DOM toast; README |
| S10 | App icon, from `Icon.swift` | 1024 × 1024 | 1024, 512, 180 | OG image, `apple-icon` |

Reference states already captured during app development (for composition only, they are not final assets): the `inspector.png`, `agent-toast.png`, `rules.png`, `dupes.png`, `audio.png`, `agent-history.png` and `gsearch.png` shots in the UI scratchpad.

S2 is the only shot that includes Apple's own UI. Keep the Finder window generic and its sidebar collapsed to Favorites.

---

## 12. OG image, favicon, metadata

### OG image

1200 × 630, generated at build with `next/og` from `app/opengraph-image.tsx`, so it never drifts from the tokens. Dark.

```
┌──────────────────────────────────────────────────────────────────────┐
│  (teal sheen from the top edge)                                      │
│  [icon 88]  Sift                                                     │
│                                                                      │
│  was invoice (3).pdf                              ← mono 26, #7F8A8B │
│                                                                      │
│  Nimbus Cloud Services Invoice                    ← sans 600, 58,    │
│  ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾                      white, 4 px      │
│  2026-10-02 $138.80.pdf                             field underlines │
│  ‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾                                                  │
│                                                                      │
│  Every file, named for what it is.                ← serif 600, 34    │
│  Free and open source for Mac.                    ← sans 24, #A3ADAE │
└──────────────────────────────────────────────────────────────────────┘
```

Background `#0B0F10` with the hero sheen. Underlines: blue under the sender, purple under `Invoice`, orange under the date, green under the amount. `next/og` has no system fonts: bundle Source Serif 4 SemiBold, Inter SemiBold and JetBrains Mono Regular for this route only (they never reach the browser). Alt: the one-line pitch. The same image serves Twitter with `summary_large_image`.

### Favicon

The simplified icon from `../DESIGN.md` §7 (three dots, the bar, two names), full-bleed so it holds at 16 px. Ship as `app/icon.svg`:

```svg
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#0E9AA0"/><stop offset="1" stop-color="#06565C"/>
  </linearGradient></defs>
  <rect width="32" height="32" rx="7.2" fill="url(#g)"/>
  <g fill="#fff">
    <circle cx="9" cy="8.6" r="2.2"/><circle cx="16.2" cy="6.8" r="1.6"/><circle cx="23" cy="9.2" r="2.4"/>
    <rect x="5" y="14.2" width="22" height="1.6" rx=".8"/>
    <circle cx="7.4" cy="20.6" r="1.7"/><rect x="11" y="18.9" width="16" height="3.4" rx="1.7"/>
    <circle cx="7.4" cy="26" r="1.7"/><rect x="11" y="24.3" width="11" height="3.4" rx="1.7"/>
  </g>
</svg>
```

Also: `app/apple-icon.png` (180 px, the full seven-dot icon from S10, full-bleed square since iOS rounds it) and a 32 px `favicon.ico` fallback rendered from the SVG. The nav glyph is the 18 px menu bar glyph, not the favicon.

### Metadata

- `description`: the one-line pitch.
- Canonical URL, `og:type=website`, `og:site_name=Sift`.
- JSON-LD: `SoftwareApplication` (`operatingSystem: "macOS 14+"`, `applicationCategory: "UtilitiesApplication"`, `offers.price: "0"`, `license` MIT URL, `codeRepository`) and `FAQPage`.
- `robots.txt` allows everything. `sitemap.xml` has the one URL. `/llms.txt` is served.

---

## 13. Build notes

```
site/
  app/
    layout.tsx  page.tsx  globals.css
    icon.svg  apple-icon.png  opengraph-image.tsx
    llms.txt/route.ts           # serves ../llms.txt
  components/
    sections/   Hero.tsx Sort.tsx Sure.tsx Auto.tsx Search.tsx AppShots.tsx
                Agents.tsx Private.tsx Compare.tsx Free.tsx Faq.tsx Footer.tsx Nav.tsx
    demos/      Reader.tsx SortDemo.tsx InboxDemo.tsx AutoSortDemo.tsx
                SearchDemo.tsx Terminal.tsx Toast.tsx        # "use client"
    pages/      InvoicePage.tsx BoardingPassPage.tsx ReceiptPage.tsx
                ScreenshotPage.tsx VoiceMemoPage.tsx
    ui/         Name.tsx (tokens + underlines) FieldBox.tsx Chip.tsx Button.tsx
                CopyPill.tsx Icon.tsx Digits.tsx (per-digit roll)
  content/      samples.ts  links.ts  copy.ts  compare.ts  faq.ts
  lib/          motion.ts (flyTo, curve keyframes, reveal timeline)  search.ts  github.ts
  public/shots/
```

- All copy lives in `content/copy.ts`. No sentence in this spec is paraphrased in code.
- `Name.tsx` is the one place names are rendered, on every surface, so tokens, underlines and the accessible string are always consistent.
- `Toast.tsx` is mounted once in `layout.tsx` and driven by a tiny event bus (`toast.show({...})`), so both the Auto-sort demo and the terminal can fire it.
- Build order: tokens and type → Hero with `Reader` (this is the page; do not move on until hover-linking and the reveal feel right at 60 fps) → Sort → Toast and Auto-sort → Search → Terminal → static sections → screenshots → OG and favicon → accessibility and performance pass.
- Tests: Playwright checks for each demo's end state (after Sort the result card reads `14`; after Undo the button reads `Sort 14 files`; `nimbus invoices october` shows `$416.40`), an axe run in both themes, and a Lighthouse CI budget from section 9.

### Not in the first version

- Reading a visitor's own dropped file in the browser. It would need a JavaScript port of the naming engine, and a wrong name on the marketing page costs more than the trick earns. The samples are labelled as samples.
- Video, a changelog, a blog, docs pages (link to GitHub instead), localisation, a newsletter form.

### Acceptance

The page is done when a first-time visitor on a MacBook can, without scrolling back or reading instructions: hover a word in the hero name and see its box light up within 5 seconds of landing; sort and undo a folder; see the toast drop from the top of their own screen; get `$416.40` from a search; and watch an agent do it. And when the network panel shows one document, one font, the site's own scripts and nothing else.
