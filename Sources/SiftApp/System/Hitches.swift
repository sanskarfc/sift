import AppKit
import os
import SiftCore

/// Main-thread hitch meter for `scripts/bench-ui` (SIFT_DEBUG commands `hitches`, `scroll`, `bartype`).
/// A run-loop observer times every busy stretch of the main thread (after waking → before sleeping); stretches
/// over 8 ms are hitches and are also marked as os_signpost intervals ("app.sift", "hitches") for Instruments.
@MainActor
enum Hitches {
    private static var observer: CFRunLoopObserver?
    private static var started: UInt64 = 0
    private static var busy: [Double] = []
    /// Hitches over 50 ms: (ms since process start, duration).
    private static var long: [(Double, Double)] = []
    private static var label = ""
    private static var startedAt = 0.0
    private static let signposter = OSSignposter(subsystem: "app.sift", category: "hitches")

    static func start(_ name: String) {
        stop(write: false)
        label = name; busy = []; long = []; started = 0; startedAt = Perf.msSinceProcessStart()
        let o = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { _, activity in
            let now = DispatchTime.now().uptimeNanoseconds
            if activity == .afterWaiting { started = now; return }
            guard started > 0 else { return }
            let ms = Double(now - started) / 1e6
            busy.append(ms)
            if ms > 50 { long.append((Perf.msSinceProcessStart() - ms, ms)) }
            if ms > 8 { signposter.emitEvent("hitch", "\(ms, format: .fixed(precision: 1)) ms") }
            started = 0
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
        observer = o
    }

    /// Stop and append "<label> busy=<n> over8=<n> p50 p95 max" to <SIFT_DEBUG>.hitches.
    static func stop(write: Bool = true) {
        guard let o = observer else { return }
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), o, .commonModes)
        observer = nil
        guard write, let path = ProcessInfo.processInfo.environment["SIFT_DEBUG"] else { return }
        let s = busy.sorted()
        func p(_ q: Double) -> Double { s.isEmpty ? 0 : s[min(s.count - 1, Int(Double(s.count - 1) * q))] }
        let worst = s.suffix(5).map { String(format: "%.1f", $0) }.joined(separator: ",")
        let line = String(format: "%@ turns=%d over8ms=%d p50=%.2f p95=%.2f p99=%.2f max=%.1f worst=[%@] window_ms=%.0f-%.0f\n",
                          label, s.count, s.filter { $0 > 8 }.count, p(0.5), p(0.95), p(0.99), s.last ?? 0, worst, startedAt, Perf.msSinceProcessStart())
            + (long.isEmpty ? "" : "  over50ms_at=" + long.map { String(format: "%.0f:%.0f", $0.0 - startedAt, $0.1) }.joined(separator: ",") + "\n")
        let url = URL(fileURLWithPath: path + ".hitches")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }

    /// Scroll the main window's tallest scroll view down `ticks` × 40 pt at 120 Hz, then back up.
    static func scroll(ticks: Int) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 800 }),
              let sv = scrollViews(in: window.contentView).max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return }
        var i = 0
        Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { t in
            MainActor.assumeIsolated {
                let down = i < ticks
                let y = sv.contentView.bounds.origin.y + (down ? 40 : -40)
                sv.contentView.scroll(to: NSPoint(x: 0, y: max(0, y)))
                sv.reflectScrolledClipView(sv.contentView)
                i += 1
                if i >= ticks * 2 { t.invalidate() }
            }
        }
    }

    private static func scrollViews(in view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        let own: [NSScrollView] = (view as? NSScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap { scrollViews(in: $0) }
    }

    /// Open the command bar and type `text` one character every 90 ms (a quick typist).
    static func type(_ text: String) {
        CommandBar.shared.show("")
        var chars = Array(text)
        Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { t in
            MainActor.assumeIsolated {
                guard !chars.isEmpty else { t.invalidate(); return }
                CommandBarState.shared.query.append(chars.removeFirst())
            }
        }
    }
}
