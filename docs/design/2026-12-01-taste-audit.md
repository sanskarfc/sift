# Sift 0.2.0 taste audit · 1 December 2026

**The product is sound and the pieces are good; it did not yet feel like one app.** 0.2.0 merged four workstreams, and each solved the same problems (the bottom bar, the result, loading, button wording) its own way. This pass unifies them. The rest is ranked below with what was fixed on `ux/taste` and what is left.

Method: built `dist/Sift.app` and ran it only against a scratch data directory and synthetic folders (`sift-cli samples`, the `fixdocs` / `fixclutter` / `fixprojects` fixtures). Every pane was walked in dark at 100%; Review, Cleanup, Tidy, Ask and Settings also in light at 130%. Judged against Things, Linear, Raycast, Craft and Apple's own apps. Shots: `docs/design/shots/before-*.jpg` and `after-*.jpg`.

Not covered by this pass, so not claimed: a full keyboard-only walk (the 30 November QA covered the 0.2.0 panes; I re-checked ⌘↩ paths in code only), Reduce Motion and Increase Contrast on screen, VoiceOver, 85% text, and the notch toast, Finder panel, Bulk sheets, Rules editor, History and Settings › Privacy / Agents / Shortcuts beyond a look at their shots.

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

Ranked by how much they would change the feel.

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

## Latency perception

Measured by eye on synthetic folders, so small numbers. Reading eight files resolves in well under a second per file with rows shimmering in place: good, honest, no change. Sort is optimistic already (flights start at once, moves run alongside). Ask answered in under 200 ms on 15 indexed files, faster than its skeleton can be seen. Cleanup and Tidy were the two places that blocked on the engine with a spinner; both now show their own list or skeleton rows instead. Nothing here was verified at 5,000 files; the perf track owns that.

## Verification

`SIFT_CORE_ONLY=1 scripts/toolchain swift test --scratch-path .build-core --skip DumpTests --skip CropOCR`: 102 tests, 0 failures, exit 0. `scripts/toolchain swift build`: exit 0. The changed panes were then driven in the packaged app on synthetic folders: sort with one file left, Undo from the bar, Cleanup hold and trash with Undo (the four synthetic screenshots were put back), Tidy, Duplicates, the command bar and the menu extra.
