# Spec: Better search (optional on-device multilingual search)

## Things that differ from the brief
- **There is no Settings › Intelligence tab.** The tabs are General, Folders, Naming, Engine, Privacy, Agents, Shortcuts, so this goes in Engine.
- **"The app's only network fetch" is not true today.** The Sift Model already downloads from `huggingface.co` and `github.com/ggml-org` (`Sources/SiftCore/LocalEngine.swift:30-31`), with no host named in the UI. A grep found no hash check there. The copy below is written to be true of both downloads; bringing the Sift Model card to the same standard is a follow-up.
- **"Similar" is not affected yet.** It is Vision feature prints for pictures (`sift similar`), which a text model does not touch until the image phase. The strings say "Search and Ask" only.
- **Sizes below are examples.** Every size string is read from the pinned asset's byte count, never hardcoded.

## 1. Discovery
- **Home:** Settings › Engine, in a new `Search` section label after `Double-check`, holding one card. It is not a radio card and has no accent stroke, because it is independent of the naming engine.
- **⌘K:** one command, `Better Search…`, under Settings. Synonyms: `hindi`, `languages`, `multilingual`, `semantic`. It opens the card and never starts a download.
- **One inline nudge, only in reply to a query the built-in model cannot serve.** All three conditions must hold:
  - Better search is off.
  - The query contains letters in a script we evaluated: Devanagari, Bengali, Gurmukhi, Gujarati, Tamil, Telugu, Kannada or Malayalam.
  - Search has no `Related` rows, or Ask returned Not found.
- **Nudge placement:** a caption row under the results in Search (4.6), and under the Not found body in Ask (4.16).
- **Nudge copy:** `Sift's built-in search understands meaning in English only. Better search adds Hindi and other Indian languages.` Buttons: `Not Now` · `See Better Search`.
- **Nudge lifetime:** at most once per launch, and either button retires it for good. `See Better Search` opens the card; consent happens only there, with size and host in view.
- **Never unprompted.** No onboarding step, toast, notification, badge, menu bar item or command bar nudge. No "weak results" trigger for English either: Sift cannot judge that honestly (principle 3).
- **Agents cannot start the download.** The CLI gets `sift search-model status|download|remove`, and `download` needs `--yes`. MCP exposes `status` only.

## 2. Copy
The card title is `Better search`. The detail line is the same in every state:

`Finds files by what they mean, in Hindi and other Indian languages as well as English. Search and Ask use it.`

| State | Status (right) | Card content |
|---|---|---|
| Off | `620 MB` | `One download from GitHub. After that it runs on this Mac and nothing is sent anywhere.` · `Details` · `Download` |
| Unsupported | `Needs a Mac with Apple silicon` | No button; the card is dimmed like Apple Intelligence when unavailable |
| No space | `620 MB` | `Needs 1.4 GB. This Mac has 640 MB free.` in `warn`; `Download` disabled |
| Downloading | `Downloading` | Bar · `212 MB of 620 MB · about 2 minutes` · `Pause`. Caption: `From GitHub. Search works as usual meanwhile.` |
| Paused by user | `Paused` | `Paused at 212 MB` · `Cancel` · `Resume` |
| Offline | `Paused` | `Paused at 212 MB. This Mac is offline.` · `Cancel`. Resumes by itself when the connection returns |
| Verifying | `Checking` | Indeterminate bar · `Checking the download…` |
| Failed | `Not ready` | `The download did not finish.` in `danger` · `Try Again`. Resumes from the bytes it has |
| Hash mismatch | `Not ready` | `The download did not match what Sift expected, so it was discarded.` in `danger` · `Try Again` |
| Preparing | `Preparing` | Determinate bar · `Preparing 1,240 of 3,812 files · about 6 minutes` · `Pause`. Caption: `Search and Ask work as before until this finishes.` |
| Preparing, paused | `Paused` | `Paused at 1,240 of 3,812 files` · `Resume` |
| Preparing, low power | `Waiting` | `Waiting until this Mac is plugged in. 1,240 of 3,812 files.` |
| Ready | `Ready` | `DrawnCheck` · `In use for Search and Ask.` · `Remove…` |
| Newer pinned version | `Ready` | Adds `A newer version came with this update. 640 MB.` · `Update`. Never automatic |

- **Remove dialog:** title `Remove Better search?`. Message: `This frees 842 MB. Search and Ask go back to the built-in English search straight away. Your files and what Sift has read are not touched. You can download it again at any time.` Buttons: `Remove`, `Cancel`. The size is the model plus its vectors.
- **`Details` popover** (`.thickMaterial`, `caption`), four lines:
  - `Model: EmbeddingGemma 2 by Google, Apache 2.0, converted for the Mac by Sift.`
  - `From: github.com/sanskarfc/sift/releases, served by GitHub's file host.`
  - `Checked against a fingerprint built into Sift: 3f9a…c21e.`
  - `Kept at ~/Library/Application Support/Sift/Models.`
- **Engine tab footer** becomes: `Whichever engine you choose, your files never leave this Mac. Sift goes online only for a download you start.`
- **Privacy tab header caption** gains `· Better search 620 MB` when installed. No other privacy copy is added (voice rule: privacy is stated once per place).
- **Banned words in this UI:** AI, embedding, vector, semantic, multilingual, re-index. The model's name appears only in `Details`.

## 3. Behaviour while preparing
- **Two vector sets, never mixed.** Apple's vectors are always kept and kept current, since they are cheap. Better-search vectors are a second set.
- **One atomic switch.** Queries use Apple's set until every indexed file has a Better-search vector, then all of Search and Ask switch together. In-flight queries finish on the old set, and a result list already on screen is not reshuffled.
- **Removal, failure or a missing model** falls back to Apple's set instantly, with no rebuild.
- **Preparing works from the text already in the index.** It does not re-read files, so it works for files on a disconnected drive. Most recently handled files go first.
- **It never competes with reading.** It runs only when no scan is in progress, at utility priority, and pauses on Low Power Mode or thermal pressure. It resumes across launches.
- **The background helper never loads the model.** Files it sorts get Better-search vectors the next time the app is open.
- **After the switch,** a new file is found by keyword until its vector lands a few seconds later.
- **No ambient progress.** The menu bar glyph does not animate, and there is no sidebar spinner or toast. Progress lives on the card.
- **One exception:** while preparing, a query that meets the nudge's script rule shows this caption under the field: `Better search is still getting ready: 1,240 of 3,812 files. Until then this search is by keyword.`
- **Completion:** the card's check draws (5.5) when preparing finishes, not when the download does. `Ready` means in use. No notification.
- **Thresholds are per model.** The `Related` cutoff and Ask's "no hit means Not found" floor must be calibrated separately for each model; do not reuse Apple's numbers.
- **Forget, Index off and Erase Index** remove both vector sets.
- **Memory:** the model loads on first query and unloads after 5 minutes idle. There is no standing memory cost while Sift sits in the menu bar.

## 4. Download source
**Our own GitHub release asset.**
- **Why GitHub:** we run converted weights anyway, so Hugging Face's original is not what executes. The user already trusted this host to get the app. One named host and one fingerprint compiled into open source is a claim anyone can verify.
- **Stable tag:** `model-embeddinggemma2-v1` in `sanskarfc/sift`, separate from app releases.
- **Asset contents:** weights, `LICENSE`, `NOTICE` stating the conversion, the conversion script, and the upstream revision hash.
- **Pinned in the binary:** URL, byte count and SHA-256. A new model arrives only with a new app version. No update checks, ever.
- **Request hygiene:** ephemeral `URLSession`, no cookies, no token, User-Agent `Sift/<version>`. Use Range resume into a `.part` file and verify before first load.
- **Engineering to confirm:** the exact redirect host for the `Details` line, and the 2 GB asset limit.
- **Fallback if GitHub is infeasible:** Hugging Face at a pinned commit, same hash check, with the copy changed to `huggingface.co`. Never two hosts, and never a host the UI does not name.

## 5. The bar
- **Eval set to build first:** 200 queries over about 1,500 fixture documents with distractors. Split: 80 English, 60 Hindi in Devanagari, 30 romanised or mixed (`bijli ka bill october`), 30 other Indic. Include cross-language pairs (Hindi query to English document and the reverse) and 30 unanswerable Ask questions.
- **What is measured:** the shipped hybrid pipeline (keyword plus vectors), not vectors alone.

| Gate | Threshold | If missed |
|---|---|---|
| Hindi, Indic and mixed Recall@5 | At least 0.80, and at least 0.25 above today | Do not ship |
| Cross-language Recall@5 | At least 0.70 | Do not ship |
| English nDCG@10 | No worse than 0.01 below today | Do not ship |
| English nDCG@10 gain | At least 0.05 above today | Ship as `Search in more languages` |
| Ask on unanswerable questions | Not found at least as often as today | Do not ship |
| Warm query p95, base M1 8 GB | At most 150 ms | Do not ship |
| Preparing 5,000 files, plugged in | At most 15 minutes | Do not ship |
| Peak memory | At most 1 GB | Do not ship |
| First-scan time | Within 3% of today | Do not ship |

- **If English gain is missed:** the card title becomes `Search in more languages`, and the detail becomes `Finds files by what they mean in Hindi and other Indian languages. Search and Ask use it.` The nudge changes its second sentence to match.
- **If the multilingual gates are missed:** do not ship, despite "ship this". Send the numbers to the owner. The README says: `Search by meaning is English only. Hindi and other languages are found by keyword.` Nothing appears in the app.
- **Either way,** publish the table in `docs/accuracy/`.

## 6. Taste
- **No trace in results.** No "Better" badge, no new section, and `Related` and the placeholder are unchanged. The feature shows itself by working.
- **Reuse, do not invent.** Use the Sift Model card's state machine and layout, `DrawnCheck`, `SettingsCard`, `QuietButtonStyle` and `PrimaryButtonStyle`. Every string goes through `L()`.
- **Image search later** arrives as an explicit `Update` on the same card. Promise nothing about it now.
- **DESIGN.md edits:** add the `Search` section and state table to 4.9 Engine, the nudge and caption to 4.6 and 4.16, the command to 4.15, and the footer sentence to section 8's privacy rule. In the File Florist table, the Search row gains `Hindi and Indian languages with an optional download`.