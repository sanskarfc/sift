# Extension gate (PLAN §2a), 2026-11-30

Host: macOS 15.3.1 (24D70), Xcode 26.6 (17F113, macOS 26.5 SDK), XcodeGen 2.45.2. Signing: ad hoc (`CODE_SIGN_IDENTITY=-`), no team.
Build: `xcodegen && xcodebuild -project Sift.xcodeproj -scheme Sift -configuration Release` from `project.yml`
(targets `Sift`, `sift-cli`, `SiftFinder`, `SiftWidgets`).

## Results

| Piece | This Mac | Quarantined copy | Verdict |
|---|---|---|---|
| Build (app + 2 appex + intents metadata, ad hoc) | `BUILD SUCCEEDED`; `codesign --verify --deep --strict` ok | — | **Pass** |
| Finder Sync (sandboxed, ad hoc) | Listed by `pluginkit -m`; after `pluginkit -e use` the `SiftFinder` process starts; it read `~/Library/Application Support/Sift/shared/badges.json` through the home-relative read-only exception (2 badges, 1 folder); Finder called `requestBadgeIdentifier` and the extension answered `sorted` (diagnostics in its container's `status.json`) | Registered from a quarantined, unapproved copy: launched from App Translocation, then **AMFI rejected** the appex (`not valid`) and it exited. That is Gatekeeper doing its job before Open Anyway | **Pass** here. After Open Anyway: **needs a human** (one click in System Settings) |
| Widget (WidgetKit, sandboxed, ad hoc) | Listed by `pluginkit -m`; `chronod` sees it but logs `Requested to add extension, but purging instead because we shouldn't cache it`; the extension process was never launched. Same from `~/Applications` | Not tried further | **Inconclusive, leaning fail.** Gallery must be checked by a human |
| App Intent (`OpenSiftIntent` + `AppShortcutsProvider`) | `Contents/Resources/Metadata.appintents/extract.actionsdata` lists `OpenSiftIntent` and the auto shortcut; app launches with it | — | **Pass (build side).** Shortcuts app visibility **needs a human**: the Shortcuts tool database is TCC-protected and there is no CLI to list actions |

Gotchas found:
- Run-script phases run before Xcode signs, and arm64 refuses unsigned code (`Killed: 9`). The icon render step signs a temporary copy of the executable first.
- Finder reports `/private/tmp/...` paths; `standardizedFileURL` turns them into `/tmp/...`. Badge keys are compared as `resolvingSymlinksInPath()`.
- Xcode injects `get-task-allow` into ad-hoc builds; `CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO` keeps it out.
- `swift build` still compiles the app (App Intents source compiles under SwiftPM; it just has no metadata there).

Cleanup after the test: plug-ins unregistered (`pluginkit -m | grep dev.sift` is empty), copies removed from `~/Applications` and
the scratch folder, the test `shared/badges.json` removed. Nothing was written to real watched folders.

## Decisions

1. **Ship with `xcodebuild`** (W3 task 2): `scripts/package-app` uses it when Xcode + XcodeGen are present and falls back to the SwiftPM path otherwise (`SIFT_BUILD=swiftpm` forces the old path).
2. **App Intents: go** (W3 task 5). They live in the app target, need no extension and no entitlement. Fallback if the human check fails: documented `sift` CLI shell actions.
3. **Finder Sync: go for wave 3** (task 6), behind the human check after Open Anyway. Finder tags + Services stay the fallback and remain on.
4. **Widgets: wait.** The target stays in `project.yml` (it costs nothing), but widget work (task 7) waits for a human gallery check. If the gallery does not show "Sift Today", widgets wait for a Developer ID ($99/year), per the plan's fallback.

Human checks still owed (5 minutes, one Mac): open the packaged app from a quarantined DMG with Open Anyway, then (a) System Settings → Login Items & Extensions → Finder: enable Sift, confirm a badge on a file listed in `badges.json`; (b) Edit Widgets: look for "Sift Today"; (c) Shortcuts: search actions for "Sift", run "Open Sift".

## Follow-up: App Intents (W3 task 5)

`dist/Sift.app/Contents/Resources/Metadata.appintents` lists all seven actions: Sort Folder (folder), Sort Downloads, Find Files
(query, limit → files), Ask Sift (question → text; closest files until W1's `Ask.answer` lands), Undo Last Sort, Open Sift,
Clean Up (folder → extra identical copies; W2's Cleanup finders join later), plus 4 App Shortcuts phrases. Running them from the
Shortcuts app and `shortcuts run` still needs the human check above (a shortcut has to be built in the Shortcuts app first).
