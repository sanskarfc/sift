# OCR accuracy set and the cold-scan strategies — 2026-12-01

Round 2 of the performance work: can cold scans get faster by reading less, without reading worse?
Short answer: **no strategy tested is both faster and free of regressions**, and the round-1 shortcut that
skipped OCR on pictures "without text" drops real faint text, so it is switched off. Cold scans stay OCR-bound.

## The accuracy set

`sift bench <dir> --accuracy <set-dir> [--strategies a,b]` (`Sources/SiftCore/Bench/AccuracySet.swift`) builds,
once, 168 labelled documents plus 30 photos with faint signs, all synthetic (made-up senders and amounts):

- **4 templates**: receipt, invoice, e-ticket, payment-app screenshot, each with its true sender, date, amount,
  currency and kind in `labels.json`.
- **7 conditions**, 6 documents each per template: clean; Gaussian blur (σ 2.2); skew (2.5–4.5°); low resolution
  (38 %, about 450×690 px); faint ink (68 % grey on off-white); heavy JPEG (quality 0.15); and a phone photo of
  the page on a table (4032×3024, turned up to ±3°, uneven light).
- **Currencies** ₹ (with lakh grouping), € (European style, `4.955,57 €`), ¥, $ and £; four date styles.
- **Formats** as people get them: invoices as scanned PDFs (image only), receipts as JPEGs, tickets and
  payment screenshots as PNGs (the latter flagged as screen captures), page photos as camera JPEGs.
- **Faint signs**: 30 photos of a scene with a sign whose lettering is 4–35 % lighter than its panel, at 48 and
  110 px, to check what a "no text detected" shortcut throws away.

Each strategy reads every file with no cache and no index (extract → analyse → name), and is compared with
plain accurate OCR field by field (sender, date, amount with currency, kind) and by the final name.

## What Sift reads today (accurate OCR)


| degradation | files | sender | date | amount | kind |
|---|---:|---:|---:|---:|---:|
| clean | 24 | 18 | 23 | 14 | 24 |
| blur | 24 | 18 | 22 | 15 | 24 |
| skew | 24 | 17 | 22 | 12 | 22 |
| lowres | 24 | 18 | 22 | 15 | 24 |
| faint | 24 | 18 | 23 | 14 | 24 |
| jpeg | 24 | 18 | 22 | 14 | 24 |
| photo | 24 | 18 | 23 | 15 | 24 |

Across the set: sender 74 %, date 93 %, amount 59 %, kind 99 %. Most amount misses are the currency sign read
as a digit (`₹1,36,243.65` → `$7,136,243.65`, `¥51,163` → `·51,163`) and payment screenshots, where "Paid to X"
isn't taken as the sender. These are naming issues, not speed issues; they are listed here for the naming work.

## Strategies


| strategy | name same as accurate | sender | date | amount | kind | fields lost vs accurate | fields gained | OCR wall s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| accurate | 168/168 | 74% | 93% | 59% | 99% | 0 | 0 | 18.7 |
| reuse | 168/168 | 74% | 93% | 59% | 99% | 0 | 0 | 12.6 |
| lowRes1600 | 159/168 | 74% | 93% | 59% | 99% | 0 | 0 | 12.6 |
| lowRes1200 | 153/168 | 74% | 93% | 59% | 99% | 1 | 0 | 14.5 |
| roi | 127/168 | 74% | 79% | 52% | 91% | 49 | 0 | 14.2 |
| topHalfFirst | 157/168 | 74% | 93% | 60% | 99% | 0 | 1 | 18.2 |
| fastFirst | 141/168 | 75% | 93% | 62% | 99% | 6 | 12 | 11.3 |
| fastFirstLines | 98/168 | 69% | 81% | 37% | 87% | 89 | 2 | 19.5 |
| gpu | 154/168 | 74% | 93% | 60% | 99% | 1 | 2 | 15.0 |
| cpu | 154/168 | 74% | 93% | 60% | 99% | 1 | 2 | 13.7 |
| split | 164/168 | 74% | 93% | 60% | 99% | 0 | 1 | 14.3 |


"OCR wall" is the whole set read in one process; the first strategy (accurate) pays Vision's warm-up, so it
is not a fair speed figure. Speed in a real scan was measured separately (below).

| strategy | verdict |
|---|---|
| reuse (one request per worker) | Identical on all 168. In the bench scan no faster: 22.6 vs 22.7 s (two runs each). Not shipped; kept as an option. |
| lowRes1600 / lowRes1200 | No sender, date or kind lost, but 9 / 15 names change (amounts read differently, one file no longer renamed). And no faster: one accurate request costs ~65–75 ms at 1200, 1600 or 2400 px. Rejected. |
| roi (text-rectangle area only) | Loses 49 fields (dates and amounts outside the detected area). Rejected. |
| topHalfFirst | 11 names change; rarely complete from the top half (totals are at the bottom), so slower overall. Rejected. |
| fastFirst (accurate only when fast is incomplete) | Fastest, but loses 6 fields (`$3,333.19` → `$3.33`, `Coho` → `oho`). Rejected. |
| fastFirstLines (accurate per line) | Loses 89 fields: a line on its own loses context. Rejected. |
| gpu / cpu / split (other compute devices) | Different numerics: 14 / 14 / 4 names change, one field lost. Rejected. |

Why reading less doesn't pay: in isolation an accurate request costs ~70 ms almost regardless of image size, and
throughput stops growing past two concurrent requests (the accuracy set: 16.8 s at width 1, 12.9 s at 2, 12.6 s at 4, 6 or 10).
The cost is per request, so the only big lever is fewer requests, and every way of making fewer changed names.

## Faint text and the round-1 "no text detected" rule


| contrast, text size | photos | text gate let OCR run | sign read with the gate (0.2.1 round 1) | sign read without it (shipped) |
|---|---:|---:|---:|---:|
| contrast 0.04, 110 px | 3 | 0 | 0 | 3 |
| contrast 0.04, 48 px | 3 | 0 | 0 | 3 |
| contrast 0.08, 110 px | 3 | 0 | 0 | 0 |
| contrast 0.08, 48 px | 3 | 0 | 0 | 0 |
| contrast 0.15, 110 px | 3 | 0 | 0 | 3 |
| contrast 0.15, 48 px | 3 | 0 | 0 | 2 |
| contrast 0.25, 110 px | 3 | 3 | 3 | 3 |
| contrast 0.25, 48 px | 3 | 3 | 3 | 3 |
| contrast 0.35, 110 px | 3 | 3 | 3 | 3 |
| contrast 0.35, 48 px | 3 | 3 | 3 | 3 |


The rule (Vision's text-rectangle detector, then the fast recogniser; skip accurate OCR when both see nothing)
never let OCR run below 25 % contrast, yet accurate OCR reads the sign in 14 of those 18 photos. On the bench
corpus it also dropped real text in 3 of 116 pictures. **It is off** (`Extractor.useTextGate`, kept only for this
bench), the extraction cache version is bumped so pictures read under it are read again, and
`FaintTextTests.testFaintSignInPhotoIsRead` fails if it comes back. A cheaper gate doesn't exist here: accurate OCR at
1200 px reads the same signs but costs as much as at full size.

## Cold scan (bench corpus, 500 files)

| | 0.2.0 | round 1 (with the gate) | round 2 (shipped) |
|---|---:|---:|---:|
| cold scan | 57.5–71.8 s | 16.2–25.2 s | 22.3–22.7 s |
| files/s | 7.0–8.7 | 19.9–30.9 | 22.0–22.2 |
| propose p50 | 490 ms | 147–156 ms | 251 ms |
| rescan, nothing changed | 56.7 s | 1.2 s | 1.2 s |
| peak memory | 2.8 GB | 1.0 GB | 1.0 GB |
| Cleanup, first report | 15.1–16.7 s | 5.8–12.7 s | 11.6–12.7 s (one run 38.7 s) |
| Duplicates | 20.2–23.4 s | 3.5 s | 3.6–3.7 s |

Three runs of round 2; names, duplicate sets and Cleanup suggestions identical to 0.2.0 on all 500 files.
Cleanup's first report reads the grey-zone photos with accurate OCR again (round 1 skipped text-free ones);
the 38.7 s run is Vision's occasional multi-second request landing on several of them. Round 2 is ~3× faster than 0.2.0 on a cold scan, a little slower than
round 1's best run because the 42 text-free pictures are read again, and 48× on a rescan.

**Decision:** ship accurate OCR on every picture (no gate), no OCR strategy change. A 10× cold scan needs
fewer accurate requests per file, which on this set always cost accuracy.
