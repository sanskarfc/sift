# Main-thread hitches — 2026-12-01

`scripts/bench-ui [label]` opens a throwaway release build of the app on a copy of the 500-file bench corpus,
reads it cold, scrolls the review list (240 steps of 40 pt down and back at 120 Hz), then types
"invoice nimbus electricity bill" into ⌘K at one key per 90 ms. A run-loop observer (`Hitches`, SIFT_DEBUG
commands `hitches`, `scroll`, `bartype`) times every busy stretch of the main thread; over 8 ms is a hitch.
`SIFT_UI_SAMPLE=1` adds symbolicated `sample` call trees for each window (they perturb the timings, so the
numbers below come from runs without them); `SIFT_UI_TRACE=1` records the run under xctrace Time Profiler +
Hangs instead (on this machine its frames stay unsymbolicated, so attribution came from `sample`).

## Before / after (two runs each, interleaved)

| window | metric | before | after |
|---|---|---:|---:|
| typing in ⌘K | busy stretches > 8 ms | 90–116 | 60–92 |
| | p95 / p99 | 22.3–22.9 / 27.7–32.1 ms | 10.5–13.1 / 16.7–21.5 ms |
| | main thread busy (sampled) | 68 % | 32 % |
| reading 500 files | p99 | 61–65 ms | 37–38 ms |
| | longest | 313–388 ms | 303–450 ms |
| scrolling the list | p95 / p99 | 15.5–16.6 / 20.0–20.8 ms | 17.6–18.0 / 22.2–23.6 ms (no change) |

xctrace Hangs on the after build: one 252 ms microhang, at launch; none while reading, scrolling or typing.

## What was on the main thread, and what changed

- **⌘K, every keystroke and every result update: 21 % of the main thread** rebuilt `AppModel.libraryFolders`
  (5,000 library entries, a standardised URL each) and the set of senders, inside `SearchChip.parse` called from
  the bar's body. Both are now kept until the library or the added folders change.
- **Each review row's menu** rebuilt `knownFolders` by walking every row of every scan (O(rows²) per render):
  now cached until rows, rules or folder names change.
- **While reading**, each 50 ms batch changed the rows inside an animation and then the counters and the
  app-wide progress outside it: two list re-renders per batch, plus every view watching the model for the
  progress. Now rows and counters change in one transaction and the progress bar moves in 2 % steps
  (the batch handler went from 13 % to under 1 % of the main thread).
- Row identity in the list (`ReviewItem.path`) is computed once instead of per row per render.

## Left as is (view work, for the design track)

- **Scrolling** is SwiftUI layout of the review list: `LazyVStack` placement and row sizing (~57 % of the main
  thread in AttributeGraph updates while scrolling, ~20 % in lazy placement, ~11 % sizing rows); app code is a few
  percent. Fixed-height rows, fewer per-row `.onHover` tracking areas (5 %), and no move transition on every row
  would be the levers. Every scroll step costs 3–18 ms, so 120 Hz scrolling misses frames.
- **The "Reading" shimmer** (`Shimmer` in Theme.swift) is drawn on the CPU each frame (`CGDrawingLayer`; ~5–10 %
  of the main thread while a folder is read, gone with Reduce Motion). Masking instead of the `.sourceAtop`
  blend did not move it to the GPU; an opacity pulse would.
- The 150–450 ms stretch when a read starts is the list's first layout with 500 rows.
