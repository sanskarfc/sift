# Working on Sift

Sift is an on-device macOS file organiser (sort, ask, search, clean up): SwiftPM, Swift 5 language mode, macOS 14+.

- `Sources/SiftCore` — the engine (extraction, analysis, naming, rules, history, agent API, MCP). Everything testable lives here. Since 0.2.0: `Index/` (SQLite FTS index, crawler, visual labels), `Ask/`, `Summary/`, `Cleanup/`, `Tidy/`, `Grouping/` (trips, photo days, financial year, receipt bundles), `Readers/` (Office, iWork), `Agent/` (background LaunchAgent).
- `Sources/SiftCore/Commands+*.swift` — the command registry. A command added there appears as `sift <name>` and MCP `sift_<name>` with no other change.
- `Sources/sift` — the CLI (`sift`), a thin layer over `AgentAPI`/`MCPServer`.
- `Sources/SiftApp` — the SwiftUI/AppKit app (`System/Intents` holds the Shortcuts actions). `DESIGN.md` is the source of truth for its behaviour, visuals and copy.
- `Extensions/` — Finder Sync groundwork (not shipped as a feature yet).
- `site/` — the landing page (Next.js static export). Copy lives in `site/content/*.ts` and must match `site/DESIGN.md`; `cd site && npm run build`.
- `Tests/SiftCoreTests` — engine tests, including `AccuracyTests` (expected names for realistic documents) and `AgentTests` (CLI/MCP contract).

## Commands

- Build everything: `scripts/toolchain swift build` (uses Xcode's toolchain even if CLT is selected)
- Engine only, fast: `SIFT_CORE_ONLY=1 scripts/toolchain swift test --scratch-path .build-core --skip DumpTests`
- App bundle: `scripts/package-app` → `dist/Sift.app`
- Full check before handing off: `scripts/check`

## Rules

- Never write to the user's real data in tests: use `SIFT_DATA_DIR` or pass `directory:` to stores.
- A naming change must come with an `AccuracyTests` case showing the expected name.
- The agent JSON (`AgentAPI.swift`) is a public contract: add fields, don't rename or remove them; bump `Plan.currentVersion` for breaking plan changes and update `docs/agents.md`.
- Nothing may move or rename a file outside `Library` (`apply`, `perform`, `create`, `trash`), so every change stays undoable. Nothing is ever deleted.
- Finders and planners (`Cleanup.report`, `FolderTidy.plan`, `scan`) only read. Changes happen in a separate apply step.
- Ask never answers without a citation; generated text must pass `Verifier` or be dropped.
- Index-reading commands for agents go through `AgentCommands.indexAccess()` so the user's Privacy switch holds.
- User-visible changes get a line in `CHANGELOG.md`; new or changed commands get a row in `docs/agents.md`.
- Don't commit `dist/`, `.build/` or `.build-core/`.
