# Contributing to Sift

Thanks for helping. Sift reads people's private files, so the bar is: on-device, review-first, undoable.

## Setup

macOS 14+, Xcode 16+.

```sh
git clone https://github.com/sanskarfc/sift.git && cd sift
SIFT_CORE_ONLY=1 scripts/toolchain swift test --scratch-path .build-core --skip DumpTests   # engine tests
scripts/package-app && open dist/Sift.app                                                    # the app
```

Read [AGENTS.md](AGENTS.md) for the layout and rules, and [DESIGN.md](DESIGN.md) before changing anything visible.

## Pull requests

- One change per PR, with a test. A naming change needs an `AccuracyTests` case showing the expected name.
- Use synthetic fixtures (`Samples.make`). **Never commit real documents, screenshots of your files, names, emails or keys.**
- Nothing may move or rename a file outside `Library.apply`/`trash`, so every change stays undoable.
- The agent JSON in `AgentAPI.swift` is a public contract: add fields, don't rename or remove them.
- No network calls from the app unless the user turns on a feature that needs one.

## Bad names

The most useful bug report is a wrong name. Open an issue with the original name, what Sift proposed, and what it should be. If you can, describe the document's layout instead of attaching it, or attach a redacted copy.
