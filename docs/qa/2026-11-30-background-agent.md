# Background agent QA, 2026-11-30

Setup: `dist/Sift.app` (xcodebuild, arm64), `SIFT_DATA_DIR` and a watched `Downloads` in a scratch folder, agent installed with
`SIFT_DATA_DIR=… sift-cli agent install --app dist/Sift.app --yes` (the plist carries `SIFT_DATA_DIR`). The user's own Sift kept running
on its own data the whole time and was never touched (test app quit by pid, not by bundle id).

| Check | Result |
|---|---|
| App quit, file dropped (`invoice.pdf`) | Sorted into `Finance/` **3 s** after the drop, batch origin `agent` |
| Toast from the agent | A 480×128 panel at status-bar level owned by the `--agent` process while it ran |
| App open, file dropped (`brand-assets-final.zip`) | **Exactly one batch** (origin `auto`, from the app); every agent launch logged "the app (or another agent) is sorting; exiting" |
| Agent mid-run, app opens | Agent logged "the app opened; handing over", exited `yielded`; app took `watcher.lock`; next drop handled by the app only |
| Agent stays loaded across app open/quit | `launchctl print` shows the job before and after (fixed a bootout→bootstrap race that unloaded it) |
| `sift agent uninstall` | Plist removed from `~/Library/LaunchAgents`, `launchctl print` → not found |

Engine tests: `BackgroundAgentTests` (lock exclusivity, plist install/uninstall in a temp LaunchAgents dir, only new arrivals sorted,
agent exits when the app holds the lock).

Not tested here: real `~/Downloads` (TCC prompts for an ad-hoc app run by launchd; by rule, no LaunchAgent on real folders in QA).
