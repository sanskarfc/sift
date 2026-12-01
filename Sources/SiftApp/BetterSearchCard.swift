import SwiftUI
import SiftCore

/// Better search in the app: the Settings › Engine card, the one nudge, and the "still getting ready" caption.
/// Spec: docs/design/2026-12-01-better-search.md. The model's name appears only in Details.
@MainActor final class BetterSearchUI: ObservableObject {
    static let shared = BetterSearchUI()
    @Published private(set) var status: BetterSearch.Status?
    /// Set when the card's check should draw (preparing just finished while the card was on screen).
    @Published private(set) var justFinished = false
    /// The nudge shows at most once per launch (for the query that raised it, while it is being typed), and either
    /// of its buttons retires it for good.
    private var nudgeQuery: String?
    @Published private(set) var nudgeRetired = UserDefaults.standard.bool(forKey: "betterSearchNudgeRetired")
    private var observer: UUID?

    private init() {}

    func start() {
        guard observer == nil else { return }
        Task {
            let bs = BetterSearch.shared
            await bs.startIfNeeded()
            observer = await bs.observe { s in Task { @MainActor in BetterSearchUI.shared.update(s) } }
            update(await bs.status())
        }
    }

    func refresh() async { update(await BetterSearch.shared.status()) }

    private func update(_ s: BetterSearch.Status) {
        if let old = status, old.phase != .ready, s.phase == .ready { justFinished = true }
        status = s
    }

    var isReady: Bool { status?.phase == .ready }
    var isPreparing: Bool { [.preparing, .preparingPaused, .waiting].contains(status?.phase) }

    func download() { Task { await BetterSearch.shared.download() } }
    func pause() { Task { await BetterSearch.shared.pause() } }
    func resume() { Task { await BetterSearch.shared.resume() } }
    func cancel() { Task { await BetterSearch.shared.cancel() } }
    func remove() { Task { await BetterSearch.shared.remove(); justFinished = false } }

    // MARK: Nudge

    /// Scripts Better search was evaluated on (docs/accuracy/2026-12-01-search.md).
    nonisolated static func hasEvaluatedScript(_ s: String) -> Bool {
        s.unicodeScalars.contains { c in
            switch c.value {
            case 0x0900...0x097F, 0x0980...0x09FF, 0x0A00...0x0A7F, 0x0A80...0x0AFF, 0x0B80...0x0BFF, 0x0C00...0x0C7F, 0x0C80...0x0CFF, 0x0D00...0x0D7F: true
            default: false
            }
        }
    }

    /// Off, a query in an evaluated script, and the built-in model found nothing related (or Ask said Not found).
    func shouldNudge(query: String, servedNothing: Bool) -> Bool {
        guard BetterSearch.supported, !nudgeRetired, servedNothing, Self.hasEvaluatedScript(query) else { return false }
        guard let s = status, [.off, .noSpace].contains(s.phase) else { return false }
        let q = query.trimmingCharacters(in: .whitespaces)
        guard let first = nudgeQuery else { nudgeQuery = q; return true }
        return q.hasPrefix(first) || first.hasPrefix(q)
    }

    func retireNudge() {
        nudgeRetired = true
        UserDefaults.standard.set(true, forKey: "betterSearchNudgeRetired")
    }

    /// "Better search is still getting ready: 1,240 of 3,812 files." while preparing, for a query in an evaluated script.
    func preparingCaption(query: String) -> String? {
        guard isPreparing, let s = status, Self.hasEvaluatedScript(query) else { return nil }
        return L("Better search is still getting ready: %@ of %@ files. Until then this search is by keyword.", s.prepared.formatted(), s.total.formatted())
    }
}

/// Settings › Engine › Search: one card, not a radio card (it is independent of the naming engine).
struct BetterSearchCard: View {
    @ObservedObject private var ui = BetterSearchUI.shared
    @State private var confirmRemove = false
    @State private var details = false

    var body: some View {
        let s = ui.status
        let unsupported = !BetterSearch.supported
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L("Better search")).typo(.name).foregroundStyle(unsupported ? .secondary : .primary)
                Spacer()
                Text(statusText(s)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Text(L("Finds files by what they mean, in Hindi and other Indian languages as well as English. Search and Ask use it."))
                .typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !unsupported, let s { controls(s).padding(.top, Theme.Space.xs) }
        }
        .padding(Theme.Space.l)
        .opacity(unsupported ? 0.6 : 1)
        .surface(.card, radius: Theme.Radius.card)
        .cardShadow()
        .accessibilityElement(children: .contain)
        .task {
            ui.start()
            while !Task.isCancelled { await ui.refresh(); try? await Task.sleep(for: .seconds(2)) }
        }
        .confirmationDialog(L("Remove Better search?"), isPresented: $confirmRemove) {
            Button(L("Remove"), role: .destructive) { ui.remove() }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("This frees %@. Search and Ask go back to the built-in English search straight away. Your files and what Sift has read are not touched. You can download it again at any time.", size(s?.diskBytes ?? 0)))
        }
    }

    /// "425 MB", "1.4 GB": whole megabytes, like the spec's sizes.
    private func size(_ b: Int64) -> String {
        b >= 1_000_000_000 ? String(format: "%.1f GB", Double(b) / 1e9) : "\(Int((Double(b) / 1e6).rounded())) MB"
    }

    private func statusText(_ s: BetterSearch.Status?) -> String {
        guard BetterSearch.supported else { return L("Needs a Mac with Apple silicon") }
        guard let s else { return "" }
        switch s.phase {
        case .off, .noSpace, .unsupported: return size(s.downloadBytes)
        case .downloading: return L("Downloading")
        case .paused, .offline, .preparingPaused: return L("Paused")
        case .verifying: return L("Checking")
        case .failed, .mismatch: return L("Not ready")
        case .preparing: return L("Preparing")
        case .waiting: return L("Waiting")
        case .ready: return L("Ready")
        }
    }

    private func eta(_ s: BetterSearch.Status) -> String {
        guard let e = s.eta, e.isFinite, e > 0 else { return "" }
        if e < 60 { return " · " + L("less than a minute") }
        let m = Int((e / 60).rounded())
        return " · " + (m == 1 ? L("about 1 minute") : L("about %d minutes", m))
    }

    private var detailsButton: some View {
        Button(L("Details")) { details = true }.buttonStyle(QuietButtonStyle())
            .popover(isPresented: $details, arrowEdge: .bottom) {
                let s = ui.status
                let fp = s.map { String($0.sha256.prefix(4)) + "…" + String($0.sha256.suffix(4)) } ?? ""
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Model: EmbeddingGemma 2 by Google, Apache 2.0, converted for the Mac by Sift."))
                    Text(L("From: github.com/sanskarfc/sift/releases, served from release-assets.githubusercontent.com."))
                    Text(L("Checked against a fingerprint built into Sift: %@.", fp)).textSelection(.enabled)
                    Text(L("Kept at ~/Library/Application Support/Sift/Models."))
                }
                .typo(.caption).fixedSize(horizontal: false, vertical: true).frame(width: 320, alignment: .leading)
                .padding(Theme.Space.l).background(.thickMaterial)
            }
    }

    private func progressLine(_ value: Double?, _ text: String, button: (String, () -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let value { ProgressView(value: value).tint(Theme.accent) } else { ProgressView().progressViewStyle(.linear).tint(Theme.accent) }
            HStack {
                Text(text).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                if let button { Button(button.0, action: button.1).buttonStyle(QuietButtonStyle()) }
            }
        }
    }

    @ViewBuilder private func controls(_ s: BetterSearch.Status) -> some View {
        let done = size(s.downloadedBytes), total = size(s.downloadBytes)
        switch s.phase {
        case .off, .unsupported:
            HStack(alignment: .firstTextBaseline) {
                Text(L("One download from GitHub. After that it runs on this Mac and nothing is sent anywhere.")).typo(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Theme.Space.m)
                detailsButton
                Button(L("Download")) { ui.download() }.buttonStyle(PrimaryButtonStyle())
            }
        case .noSpace:
            HStack {
                Text(L("Needs %@. This Mac has %@ free.", size(s.neededBytes), size(s.freeBytes))).typo(.caption).foregroundStyle(Theme.warn)
                Spacer()
                Button(L("Download")) {}.buttonStyle(QuietButtonStyle()).disabled(true)
            }
        case .downloading:
            VStack(alignment: .leading, spacing: 6) {
                progressLine(Double(s.downloadedBytes) / Double(max(s.downloadBytes, 1)), L("%@ of %@", done, total) + eta(s), button: (L("Pause"), ui.pause))
                Text(L("From GitHub. Search works as usual meanwhile.")).typo(.caption).foregroundStyle(.secondary)
            }
        case .paused:
            HStack {
                Text(L("Paused at %@", done)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button(L("Cancel")) { ui.cancel() }.buttonStyle(QuietButtonStyle())
                Button(L("Resume")) { ui.resume() }.buttonStyle(PrimaryButtonStyle())
            }
        case .offline:
            HStack {
                Text(L("Paused at %@. This Mac is offline.", done)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button(L("Cancel")) { ui.cancel() }.buttonStyle(QuietButtonStyle())
            }
        case .verifying:
            progressLine(nil, L("Checking the download…"), button: nil)
        case .failed:
            HStack {
                Text(L("The download did not finish.")).typo(.caption).foregroundStyle(Theme.danger)
                Spacer()
                Button(L("Try Again")) { ui.resume() }.buttonStyle(QuietButtonStyle())
            }
        case .mismatch:
            HStack {
                Text(L("The download did not match what Sift expected, so it was discarded.")).typo(.caption).foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(L("Try Again")) { ui.download() }.buttonStyle(QuietButtonStyle())
            }
        case .preparing:
            VStack(alignment: .leading, spacing: 6) {
                progressLine(Double(s.prepared) / Double(max(s.total, 1)),
                             L("Preparing %@ of %@ files", s.prepared.formatted(), s.total.formatted()) + eta(s), button: (L("Pause"), ui.pause))
                Text(L("Search and Ask work as before until this finishes.")).typo(.caption).foregroundStyle(.secondary)
            }
        case .preparingPaused:
            HStack {
                Text(L("Paused at %@ of %@ files", s.prepared.formatted(), s.total.formatted())).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button(L("Resume")) { ui.resume() }.buttonStyle(PrimaryButtonStyle())
            }
        case .waiting:
            Text(L("Waiting until this Mac is plugged in. %@ of %@ files.", s.prepared.formatted(), s.total.formatted()))
                .typo(.caption).foregroundStyle(.secondary).monospacedDigit()
        case .ready:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    DrawnCheck(animate: ui.justFinished)
                    Text(L("In use for Search and Ask.")).typo(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Remove…")) { confirmRemove = true }.buttonStyle(QuietButtonStyle())
                }
                if s.updateAvailable {
                    HStack {
                        Text(L("A newer version came with this update. %@.", total)).typo(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("Update")) { ui.download() }.buttonStyle(QuietButtonStyle())
                    }
                }
            }
        }
    }
}

/// The one nudge (Search 4.6, Ask 4.16): only for a query in a script Better search was evaluated on, when the
/// built-in model served nothing. Consent happens only on the card.
struct BetterSearchNudge: View {
    @ObservedObject private var ui = BetterSearchUI.shared
    let query: String
    let servedNothing: Bool

    var body: some View {
        if ui.shouldNudge(query: query, servedNothing: servedNothing) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(L("Sift's built-in search understands meaning in English only. Better search adds Hindi and other Indian languages."))
                    .typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Theme.Space.s) {
                    Spacer()
                    Button(L("Not Now")) { ui.retireNudge() }.buttonStyle(QuietButtonStyle())
                    Button(L("See Better Search")) { ui.retireNudge(); AppDelegate.shared.showSettings(tab: .engine) }.buttonStyle(QuietButtonStyle())
                }
            }
            .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s)
        }
    }
}
