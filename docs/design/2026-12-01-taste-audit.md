# Sift 0.2.0 taste audit · 1 December 2026

**The product is sound and the pieces are good; it did not yet feel like one app.** 0.2.0 merged four workstreams, and each solved the same problems (the bottom bar, the result, loading, button wording) its own way. This pass unifies them. The rest is ranked below with what was fixed on `ux/taste` and what is left.

Method: built `dist/Sift.app` and ran it only against a scratch data directory and synthetic folders (`sift-cli samples`, the `fixdocs` / `fixclutter` / `fixprojects` fixtures). Every pane was walked in dark at 100%; Review, Cleanup, Tidy, Ask and Settings also in light at 130%. Judged against Things, Linear, Raycast, Craft and Apple's own apps. Shots: `docs/design/shots/before-*.jpg` and `after-*.jpg`.

Not covered by the first pass (round 2, further down, covers most of it): a full keyboard-only walk (the 30 November QA covered the 0.2.0 panes; I re-checked ⌘↩ paths in code only), Reduce Motion and Increase Contrast on screen, VoiceOver, 85% text, and the notch toast, Finder panel, Bulk sheets, Rules editor, History and Settings › Privacy / Agents / Shortcuts beyond a look at their shots.

## Findings, ranked

### 1. Four action bars, three result cards, two loading patterns · fixed

The bar at the bottom of Review, Cleanup, Tidy, Duplicates and Inbox was written five times. They disagreed on everything a user reads:

| Pane | Left side | Primary |
|---|---|---|
| Review | `7 selected` / `Nothing has moved yet.` (two lines) | `Sort 7 files` |
| Cleanup | `Nothing selected · nothing has moved yet` (one line) | `Move 0 Files to Trash` |
| Tidy | `5 folders into 2 groups · nothing has moved yet` + a second grey sentence | `Tidy 5 Folders` |
| Duplicates | a sentence, then an unlabelled chevron | `Move 6 Copies to Duplicates` |
| Inbox | a sentence | `File 3` |

Each also set `.background(.ultraThinMaterial)` directly, so none of them went solid under Reduce Transparency as DESIGN.md requires. The result card and its failure box were copy-pasted three times.

**Now:** `Sources/SiftApp/Kit.swift` holds `ActionBar`, `BarStatus`, `BarOutcome`, `OutcomeCard`, `FailureList`, `SkeletonRows`, `LookingNote` and `Theme.Layout`. All five panes use them. DESIGN.md has a new section 4.0, Pane anatomy, that the next feature has to follow.

### 2. Every action ended in a card that had to be dismissed · fixed

Sort seven files with one left to check and the list was replaced by a centred card; the file still needing attention was hidden until `Done`. Cleanup did the same after every apply, although the other lists were still there to work through. Things and Linear never put an interstitial between two steps of the same job.

**Now:** while rows remain, the list stays and the action bar reports (`7 files sorted · Finance 3 · Travel 2`, `Undo`, `Show in Finder`). The card appears only when the pane is finished or something failed. View-only change: `scan.result` and the undo path in `AppModel` are untouched.

### 3. Cleanup felt slow and its skeleton lied · fixed in the view, engine part left

- Looking showed five titled sections with a grey block each, including `Installers already installed` and `Largest files` that then turned out empty, plus a spinner in the toolbar and another in the sidebar.
- Looking again (⌘R, changing the month threshold, coming back after Undo) blanked a perfectly good list back to that skeleton.
- Apply left the checked rows sitting there until the engine returned.
- With nothing checked the button read `Move 0 Files to Trash`.

**Now:** plain skeleton rows with no section titles; the last list stays on screen while Sift looks again and keeps the user's checks; rows leave the moment the button is pressed and come back if a move fails; the button is `Move to Trash` (disabled) at zero; one spinner (the sidebar's). **Left:** `CleanupEngine.find` returns everything at once, so sections cannot stream in as each finder finishes, which is what DESIGN.md asked for. That is an engine change for the perf track: an `AsyncStream` per section.

### 4. Onboarding: the fastest path to the "wow" was an 11 pt link · fixed

`Try it on sample files` was a caption-sized text link under the primary button. In an isolated or permission-denied first run no folder is checked, so the only large button on the screen was disabled. On the preview step the first new name took about 1.8 s to start, and the `HOW MUCH` tag ran off the edge of the page.

**Now:** sample files are a large button beside `Take a Look`, and the primary (with ↩) when nothing is checked. The first name starts to morph at about 1.2 s. Tags that do not fit beside their box sit above it. From click to seeing a real document read and renamed is under two seconds; to a sorted folder is three clicks. **Left:** the spec's list that builds under the preview is not implemented (the app shows `3 of 12` instead), and the sample path still passes through the Auto-sort step before the first sort. I would let sample users sort first and meet step 3 afterwards.

### 5. Button and label wording drifted between workstreams · fixed where found

`Sort 7 files`, `Take a look`, `Review 8 files`, `Sort new files automatically`, `Open Sift without sorting` beside `Tidy 5 Folders`, `Put Back`, `Keep Both`, `Show in Finder`. DESIGN.md's own voice section showed both. **Now:** buttons are title case, sentences are sentence case, and section 8 says so. Button type was a literal 13 / 15 pt and ignored Settings › Text size; it now scales, and labels no longer wrap (Duplicates' primary wrapped to two lines once the bar gained a control).

### 6. Command bar had two highlights · fixed

Selection (accent) and hover (grey) were separate, so the bar regularly showed two lit rows and Return did not run the one under the pointer. Raycast has one. **Now:** moving the pointer moves the selection; a resting pointer does not steal it. `Sort Desk  Sort` no longer repeats its menu title. **Left:** the field is a literal 20 pt that ignores text size; the last visible row is cut mid-row with no fade; `Recent` has no empty state of its own.

### 7. Menu bar extra · fixed

`Just now` headed files of any age and sat above rows that each said `just now` again. A sort of seven files could only be undone one file at a time. The search field was a second, weaker search next to ⌘K. **Now:** `Recently filed`, `Undo All 7` for the latest batch, and the search row opens the command bar. **Left (QA P2, core):** a created receipts ZIP is still labelled `Renamed`; the label comes from `Move.label`.

### 8. Ask · partly fixed

- The question was a 15 pt heading while asking and an 11 pt caption once answered, so it visibly shrank as the answer landed. **Fixed:** caption in both.
- With the inspector open the date column wrapped (`2026-10-0` / `2`). **Fixed.**
- On an opened citation the `Cited` tag and the field's own tag overlapped. **Fixed:** dimmed boxes hide their tags.
- **Left:** `Ask about your files` appears three times on the empty pane (title, placeholder, headline). The field keeps the placeholder after asking rather than the question, so there is no way to edit and re-ask. The citation zoom can crop the page so its left edge shows a stray fragment. The `Σ Computed` chip floats at the right, far from the number it qualifies.

### 9. Left as found

Ranked by how much they would change the feel. Items 1 to 5 were fixed in round 2 (below).

1. **Similar photos has two selectors per row** (a radio for "keep" and a checkbox for "remove") plus `Keep` and `Best shot`. It is the busiest thing in the app. One control should do: pick the keeper, the rest go.
2. **Layout widths.** History, Duplicates, Rules, Ask and Tidy now share the 760 column (Tidy was 860). Review and Cleanup are full-width lists whose trailing controls sit 1,000 pt from the name on a wide window. They should cap too, but the flight animation's anchors need checking first.
3. **History shows `Put Back` on every row at all times.** Hover or selection would be calmer; the context menu and keyboard already cover it.
4. **Rules has two ways to add a rule at two heights:** a primary `New Rule` floating top right and the plain-English field under it. The field should be the way; `New Rule` belongs at its trailing edge as a quiet button.
5. **Settings › Engine says `Kev second opinion` and `jaredpalmer/kev-0.8b`.** A model's name is not a feature name. `Second opinion` is enough; the model id belongs in a tooltip.
6. **Settings › General** leaves an orphan `Not installed` status under a disabled switch.
7. **Inspector on a file with no evidence** (a ZIP) shows `WHEN · Not found` and two empty disclosure rows. It should say why the name is kept and stop.
8. **Search results** preselect rows with the same fill as a picked row, and snippets shout matches in accent capitals.
9. **Token violations.** About 60 literal `.font(.system(size:))` and 35 literal corner radii remain in views (Inspector and Lists most). I added `Radius.button` / `buttonLarge` and `ScaledFont` and fixed the button styles; the rest is mechanical and best done once the perf branch has merged.
10. **Toolbar spinner in Review** (`Reading 3 of 8`) plus the sidebar spinner plus the row shimmer: three signals for one thing.

## Round 2 · the parts the first pass skipped

Done in the packaged app, isolated, on synthetic folders. Keys were posted to Sift's own process and the accessibility tree was read through the AX API (`AXUIElement`), which is what Accessibility Inspector shows.

**Not done: VoiceOver itself.** Turning it on is a system-wide setting that would speak on this Mac, so I did not. Labels, roles, values, actions and order below come from the AX tree; how they sound is unverified. Reduce Motion, Increase Contrast and Reduce Transparency were checked through the app's own hooks (a `SIFT_REDUCE_TRANSPARENCY` hook is new), not the system settings, so the window backdrop's own behaviour under the real Reduce Transparency setting is unverified.

### Keyboard-only

| Surface | Result |
|---|---|
| ⌘1 – ⌘9, ⌘F, ⌘K, Esc | All land where the spec says. |
| Onboarding | ↩ takes sample files, ↩ again opens the review. Two keys from launch to a list ready to sort. |
| Review | ↑ ↓, X, Space, ⌘I work. **Fixed:** ⌘↩ did nothing once a result was showing in the bar. |
| Cleanup | ↑ ↓, X, ⌘↩ work. **Fixed:** ⌘Z after an apply put the files back but left `4 files moved to Trash` in the bar and the rows missing (a regression from round 1). The pane now watches History and looks again. |
| Tidy | ↑ ↓ ← →, ⌘] ⌘[, ⌫, X work. |
| Duplicates | **Fixed:** the keeper could only be chosen with the pointer. ↑ ↓ now walk every copy and ↩ keeps one. |
| History | **Fixed:** no keys at all beyond ⌘Z. ↑ ↓, → ←, ↩, ⌫ (undo batch or put back file), Space now work. |
| Ask | **Fixed:** ⌘7 did not put the cursor in the field, so typing went nowhere. ↓ into Sources and ↩ to open a citation work. |
| Rules | Tab reaches the field and each rule's fields. |

### Accessibility tree

Fixed: the toolbar search field had no label; the folder chip on every Review row was three identical menu buttons; section checkboxes all said `Included in the sort`; Duplicates rows were static text with no way to choose the keeper; onboarding folders were a checkbox labelled `Not included in the sort` beside an unrelated image and text; decorative glyphs were announced (`Flash`, `Move`, `Go Down`); Cleanup labels had a doubled full stop; action bars were read before the list they act on.

Left: rule fields in the Rules editor expose a value but no label (`Nimbus Cloud Services` with nothing saying it is the sender); the folder chip repeats its help text three times in `AXHelp`; the menu extra's popover was not reachable through the app's window list, so it was not inspected.

### Display settings

- **85% text:** nothing clips or collides in Review, Cleanup, History or the command bar.
- **Increase Contrast + solid surfaces, light and dark:** hairlines and card strokes strengthen, bars go solid. Four places set a material directly and ignored Reduce Transparency (Review shelf, Bulk sheet footer, Compare window, Why window); they now go through the surface tokens.
- **Reduce Motion:** a nine-file sort shows its result with the number already final inside 0.55 s, no flights; an answer appears whole.

### The panes skipped in round 1

- **Notch toast:** right as it is.
- **Finder panel:** the name was truncated to `Lumen S…01-05.txt` in a 490 pt panel because the doubt chip sat beside it; the button read `Sort 0`. **Fixed:** chip under the name; `Sort` disabled at zero.
- **Bulk sheets:** `Rename 0 Files`, `Move 0 Files`. **Fixed.** The bundle sheet is fine.
- **Rules editor:** see finding below, fixed.
- **Settings › Privacy, Agents, Shortcuts:** clear and consistent. Privacy prints the raw data path, which is honest but long. Shortcuts does not yet list the new History and Duplicates keys.

### Fixed from the "left" list

1. **Similar photos:** one radio per shot, one checkbox per set. Clicking a row picks the keeper.
2. **Onboarding:** the list builds under the preview; the sample path skips the Auto-sort step and no longer switches on Start at login for someone who never saw the switch.
3. **History:** `Put Back` shows on hover or selection.
4. **Rules:** the field is the one way to add a rule; the three by-hand shapes are a menu at its trailing edge.
5. **Settings › Engine:** `Second opinion`, with the model id as a tooltip.
6. **Ask empty pane:** `Ask about your files` is said once.
7. **Column width:** Review, Cleanup and Inbox cap at 960 with shelf and bar contents aligned to the column. Checked at 1,560 wide: thumbnails still fly to their tiles.
8. **`Renamed` for a created ZIP:** the menu extra already said `Created` on this branch (`Move.label` handles `.create`; the QA build predated that fix). The History card still said `Renamed 1` because it had its own fallback; it now uses the move's label.

### Seen, not fixed

- In the command bar `nimbus` returned the Desk photos above the Nimbus invoices after a Desk sort and undo. I did not find the cause; it is in search, not the view.
- On the Daily Basket sample receipt the `What` box lands on `Sub total` and the `From` box covers half the shop name. Evidence geometry, engine side.
- An isolated instance reports the second opinion as `Running`: it found something already listening on 127.0.0.1:8009 on this Mac.

## Round 3 · after the perf merge (branch `ux/sweep`)

### Token sweep

About 55 literal font sizes and 38 literal corner radii in views are now tokens. Symbols get a seven-step glyph scale (`.glyph(.chevron … .hero)`) that scales with text size, which they did not before. Four type tokens were added (`field`, `answer`, `badge`, `key`) and two radii (`line`, `tag`). Sizes that were one point apart were folded together on purpose: 7, 8 and 9 pt chevrons are all 8; 5 and 6 pt radii are 6; 7 and 8 are 8. What is left is by design: two glyphs sized from a parameter, and the app icon's geometry. Checked on screen in Review, Ask, Rules, the command bar, Settings and the sheets; nothing moved that I could see, but I did not diff pixels.

### Cleanup streams

`Cleanup.report` takes an `onSection` callback, called once per finder in display order, empty or not. `CleanupEngine.find` is now a stream of sections, and the pane fills in as they arrive, with one line under the list naming what is still running. A core test covers the callback (order, empty sections, switched-off finders, same result with and without it).

On the synthetic folders a whole look takes under half a second, so on screen the sections arrive nearly together: one captured frame shows three sections with `Still looking: similar photos` beneath them. The benefit on a real, large folder is expected but not measured here.

Fixed on the way: since round 2, installers were no longer checked for the user on a first look (the "already known" set was computed after the list was replaced).

### The three "seen, not fixed" items

- **Rules editor:** every field and menu now has a label (`Name on the page`, `Call it`, `Sender is`, `Condition: sender is`, `What to do: file under`). Read back from the AX tree.
- **Settings › Shortcuts:** lists ↩ (keep this one), → ← and ⌫ for History, and describes ⌘↩ as the pane's main action.
- **`What` box on `Sub total`:** not a geometry bug. The kind was inferred from body phrases and the box went on whichever phrase came first in the list. It now goes on the matching line with the fewest digits, so the sample receipt's box is on `Thank you! Visit again`. Kinds and names are unchanged; only the box and its reason move. The other half of that note, the `From` box covering half the shop name, is untouched.

### Re-checked from round 2

| Item | Result |
|---|---|
| Finder panel | Name has the row's width, doubt chip under it, `Sort` disabled at zero. |
| Bulk sheets | `Rename` and `Move` (disabled) at zero. |
| ⌘↩ with a result in the bar | ⌘↩ sorted 7 of 8; with `7 files sorted` showing, X then ⌘↩ sorted the last one. |
| History ⌫ | **Was broken.** The Delete key was not matched as `.delete`. It is now matched by character: ⌫ on a batch undid 7 files, ⌫ on a file put it back. Tidy had the same fault and the same fix. |
| Reading order | In Review the row precedes `7 files sorted`, `Undo` and `Sort` in the AX tree. |

The command bar oddity from round 2 (`nimbus` returning photos) did not reproduce on this branch.

## Latency perception

Measured by eye on synthetic folders, so small numbers. Reading eight files resolves in well under a second per file with rows shimmering in place: good, honest, no change. Sort is optimistic already (flights start at once, moves run alongside). Ask answered in under 200 ms on 15 indexed files, faster than its skeleton can be seen. Cleanup and Tidy were the two places that blocked on the engine with a spinner; both now show their own list or skeleton rows instead. Nothing here was verified at 5,000 files; the perf track owns that.

## Verification

`SIFT_CORE_ONLY=1 scripts/toolchain swift test --scratch-path .build-core --skip DumpTests --skip CropOCR`: 102 tests, 0 failures, exit 0. `scripts/toolchain swift build`: exit 0. The changed panes were then driven in the packaged app on synthetic folders: sort with one file left, Undo from the bar, Cleanup hold and trash with Undo (the four synthetic screenshots were put back), Tidy, Duplicates, the command bar and the menu extra.
