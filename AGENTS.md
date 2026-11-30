# Working on Sift

Sift is an on-device macOS file sorter: SwiftPM, Swift 5 language mode, macOS 14+.

- `Sources/SiftCore` — the engine (extraction, analysis, naming, rules, history, search, agent API, MCP). Everything testable lives here.
- `Sources/sift` — the CLI (`sift`), a thin layer over `AgentAPI`/`MCPServer`.
- `Sources/SiftApp` — the SwiftUI/AppKit app. `DESIGN.md` is the source of truth for its behaviour, visuals and copy.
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
- Nothing may move or rename a file outside `Library.apply`/`trash`, so every change stays undoable.
- Don't commit `dist/`, `.build/` or `.build-core/`.
