import AppKit

// Top-level entry point. `Sift --render-icon <dir>` writes an .iconset for packaging and exits.
let arguments = CommandLine.arguments
if let i = arguments.firstIndex(of: "--render-icon"), i + 1 < arguments.count {
    SiftIcon.writeIconset(to: URL(fileURLWithPath: arguments[i + 1]))
    exit(0)
}
// `Sift --agent`: the LaunchAgent's headless sorter (docs/PLAN.md §2b). Never returns.
if arguments.contains("--agent") { MainActor.assumeIsolated { SystemHooks.runAgent() } }

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
}
