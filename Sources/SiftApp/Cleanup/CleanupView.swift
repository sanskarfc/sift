import SwiftUI
import AppKit
import SiftCore

extension CleanupSection {
    var title: String {
        switch self {
        case .installers: L("Installers already installed")
        case .screenshots: L("Old screenshots")
        case .unopened: L("Not opened")
        case .largest: L("Largest files")
        case .similarPhotos: L("Similar photos")
        }
    }
    var short: String {
        switch self {
        case .installers: L("Installers")
        case .screenshots: L("Screenshots")
        case .unopened: L("Not opened")
        case .largest: L("Largest")
        case .similarPhotos: L("Similar photos")
        }
    }
    var symbol: String {
        switch self {
        case .installers: "shippingbox"
        case .screenshots: "camera.viewfinder"
        case .unopened: "clock"
        case .largest: "chart.bar"
        case .similarPhotos: "photo.on.rectangle"
        }
    }
}

func byteText(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }

struct CleanupResult: Equatable {
    var batch: UUID?
    var count = 0
    var bytes: Int64 = 0
    var action: CleanupAction = .trash
    var failures: [String] = []
}

@MainActor final class CleanupState: ObservableObject {
    static let shared = CleanupState()
    enum Phase: Equatable { case idle, looking, ready, working, done, failed(String) }

    @Published var phase: Phase = .idle
    @Published var items: [CleanupItem] = []
    @Published var checked: Set<URL> = []
    @Published var action: CleanupAction = .trash
    @Published var filter: CleanupSection?
    @Published var cursor: String?
    /// Similar photos: the shot kept in each set.
    @Published var keep: [String: URL] = [:]
    @Published var result: CleanupResult?

    var fileCount: Int { Set(items.map(\.url)).count }
    var totalBytes: Int64 { unique(items).reduce(0) { $0 + $1.size } }
    var chosen: [CleanupItem] { unique(items.filter { checked.contains($0.url) }) }

    func unique(_ list: [CleanupItem]) -> [CleanupItem] { var seen = Set<URL>(); return list.filter { seen.insert($0.url).inserted } }
    func section(_ s: CleanupSection) -> [CleanupItem] { items.filter { $0.section == s } }

    func look() {
        let m = AppModel.shared
        guard phase != .looking, phase != .working, !m.folders.isEmpty else { return }
        result = nil
        withAnimation(Theme.Motion.fade) { phase = .looking }
        let hidden = Set(m.prefs.cleanupHidden), months = m.prefs.engine.cleanupUnopenedMonths, folders = m.folders
        Task {
            do {
                let found = try await EngineHub.cleanup.find(in: folders, unopenedMonths: months).filter { !hidden.contains($0.url.path) }
                withAnimation(Theme.Motion.glide) {
                    items = found
                    // Only installers are checked for the user: the app is provably installed.
                    checked = Set(found.filter { $0.section == .installers }.map(\.url))
                    keep = Dictionary(found.filter { $0.best }.compactMap { i in i.set.map { ($0, i.url) } }, uniquingKeysWith: { a, _ in a })
                    phase = .ready
                }
            } catch { phase = .failed(error.localizedDescription) }
        }
    }

    func toggle(_ url: URL) { if checked.contains(url) { checked.remove(url) } else if !keep.values.contains(url) { checked.insert(url) } }

    func toggle(_ s: CleanupSection) {
        let urls = section(s).map(\.url).filter { !keep.values.contains($0) }
        if urls.allSatisfy(checked.contains) { checked.subtract(urls) } else { checked.formUnion(urls) }
    }

    func keepShot(_ item: CleanupItem) {
        guard let set = item.set else { return }
        withAnimation(Theme.Motion.snap) { keep[set] = item.url; checked.remove(item.url) }
    }

    func notThis(_ item: CleanupItem) {
        AppModel.shared.prefs.cleanupHidden.append(item.url.path)
        withAnimation(Theme.Motion.glide) { items.removeAll { $0.url == item.url }; checked.remove(item.url) }
    }

    func apply() {
        let list = chosen
        guard phase == .ready, !list.isEmpty else { return }
        let action = action
        phase = .working
        Task {
            do {
                let r = try await EngineHub.cleanup.apply(list.map(\.url), action: action)
                let moved = Set(r.batch?.moves.map(\.from) ?? [])
                let bytes = list.filter { moved.contains($0.url) }.reduce(Int64(0)) { $0 + $1.size }
                withAnimation(Theme.Motion.glide) {
                    items.removeAll { moved.contains($0.url) }; checked.subtract(moved)
                    result = CleanupResult(batch: r.batch?.id, count: moved.count, bytes: bytes, action: action, failures: r.failures)
                    phase = .done
                }
                await AppModel.shared.refreshHistory()
                for s in AppModel.shared.scans { s.refreshCount(settings: AppModel.shared.settings) }
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: L("%@ moved, %@ recovered", countText(moved.count, "file"), byteText(bytes)), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
            } catch { phase = .failed(error.localizedDescription) }
        }
    }

    func undo() {
        guard let id = result?.batch else { return }
        AppModel.shared.undo(batch: id)
        result = nil; phase = .idle
        Task { try? await Task.sleep(for: .milliseconds(400)); look() }
    }
}

struct CleanupTitle: View {
    @ObservedObject private var state = CleanupState.shared
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Text(L("Cleanup")).typo(.heading)
        switch state.phase {
        case .looking:
            HStack(spacing: Theme.Space.s) {
                ProgressView().controlSize(.small)
                Text(L("Looking through %@", ListFormatter.localizedString(byJoining: model.folders.map(\.lastPathComponent)))).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        case .ready where !state.items.isEmpty:
            Text(L("%@ · %@ could be recovered", countText(state.fileCount, "file"), byteText(state.totalBytes))).typo(.caption).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
            IconButton(symbol: "arrow.clockwise", help: L("Look again (⌘R)")) { state.look() }
        default: EmptyView()
        }
    }
}

struct CleanupView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = CleanupState.shared
    @FocusState private var listFocus: Bool

    var body: some View {
        Group {
            if model.folders.isEmpty {
                EmptyState(symbol: "archivebox", title: L("Add a folder first."), message: L("Cleanup looks in the folders Sift sorts.")) {
                    Button(L("Add Folder…")) { model.chooseFolder() }.buttonStyle(PrimaryButtonStyle())
                }
            } else if case .failed(let why) = state.phase {
                EmptyState(symbol: "exclamationmark.triangle", title: L("Sift could not look for things to clean up."), message: why) {
                    Button(L("Try Again")) { state.phase = .idle; state.look() }.buttonStyle(QuietButtonStyle())
                }
            } else if state.phase == .done, let r = state.result {
                resultCard(r).transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if state.phase == .looking || state.phase == .idle {
                looking
            } else if state.items.isEmpty {
                EmptyState(symbol: "checkmark.circle", title: L("Nothing to clean up."),
                           message: L("Sift looks for installers you have installed, old screenshots, files you have not opened, the largest files and near-identical photos."))
            } else {
                list
            }
        }
        .onAppear { if state.phase == .idle { state.look() } }
    }

    private var looking: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            ForEach(CleanupSection.allCases, id: \.self) { s in
                Text(s.title).labelStyle().padding(.top, Theme.Space.m)
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(Color.primary.opacity(0.06)).frame(height: 44).modifier(Shimmer())
            }
        }
        .padding(Theme.Space.xl).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore).accessibilityLabel(L("Looking for things you no longer need"))
    }

    private var sections: [CleanupSection] { CleanupSection.allCases.filter { !state.section($0).isEmpty && (state.filter == nil || state.filter == $0) } }
    private var order: [CleanupItem] { sections.flatMap { state.section($0) } }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(sections, id: \.self) { s in
                        header(s)
                        if s == .similarPhotos {
                            let sets = Dictionary(grouping: state.section(s)) { $0.set ?? "" }
                            ForEach(sets.keys.sorted(), id: \.self) { key in photoSet(key, sets[key] ?? []) }
                        } else {
                            ForEach(state.section(s)) { CleanupRow(item: $0).id($0.id) }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.m).padding(.top, 64).padding(.bottom, 84)
            }
            .onChange(of: state.cursor) { _, c in if let c { withAnimation(Theme.Motion.snap) { proxy.scrollTo(c, anchor: .center) } } }
        }
        .focusable().focusEffectDisabled().focused($listFocus)
        .onKeyPress { keys($0) }
        .onAppear { listFocus = true }
        .overlay(alignment: .top) { shelf }
        .overlay(alignment: .bottom) { actionBar }
    }

    private func keys(_ press: KeyPress) -> KeyPress.Result {
        let all = order
        guard !all.isEmpty else { return .ignored }
        let i = all.firstIndex { $0.id == state.cursor }
        func select(_ n: Int) { state.cursor = all[n].id; model.selection = all[n].url }
        switch press.key {
        case .downArrow: select(i.map { min($0 + 1, all.count - 1) } ?? 0); return .handled
        case .upArrow: select(i.map { max($0 - 1, 0) } ?? 0); return .handled
        case .space: if let i { QuickLook.shared.toggle(all[i].url) }; return .handled
        default: break
        }
        if press.characters == "x", let i { withAnimation(Theme.Motion.snap) { state.toggle(all[i].url) }; return .handled }
        return .ignored
    }

    private var shelf: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(CleanupSection.allCases.filter { !state.section($0).isEmpty }, id: \.self) { s in
                    let rows = state.section(s), active = state.filter == s
                    Button { withAnimation(Theme.Motion.snap) { state.filter = active ? nil : s } } label: {
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: s.symbol).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                                .frame(width: 22, height: 22).background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
                            Text(s.short).typo(.name)
                            Text("\(rows.count) · \(byteText(rows.reduce(0) { $0 + $1.size }))").typo(.count).foregroundStyle(.secondary).contentTransition(.numericText())
                        }
                        .padding(.horizontal, Theme.Space.m).frame(height: 44)
                        .background { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(active ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(.regularMaterial)) }
                        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(active ? Theme.accent : Theme.hairline, lineWidth: active ? 1.5 : 0.5) }
                        .cardShadow().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(state.filter != nil && !active ? 0.55 : 1)
                    .help(active ? L("Show every list") : L("Show only %@", s.short))
                    .accessibilityLabel("\(s.short), \(countText(rows.count, "file"))")
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.Space.xl).padding(.vertical, Theme.Space.s)
        }
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Theme.hairline.frame(height: 0.5) }
    }

    private func header(_ s: CleanupSection) -> some View {
        let rows = state.section(s)
        let pickable = rows.map(\.url).filter { !state.keep.values.contains($0) }
        let n = pickable.filter(state.checked.contains).count
        return HStack(spacing: Theme.Space.s) {
            if s == .unopened {
                Menu {
                    ForEach([3, 6, 12], id: \.self) { m in
                        Button(L("%d months", m)) { model.prefs.engine.cleanupUnopenedMonths = m; state.look() }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(L("Not opened in %d months", model.prefs.engine.cleanupUnopenedMonths)).labelStyle()
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            } else { Text(s.title).labelStyle() }
            Spacer()
            Text("\(rows.count) · \(byteText(rows.reduce(0) { $0 + $1.size }))").typo(.caption).foregroundStyle(.secondary).monospacedDigit()
            Checkbox(on: n == pickable.count && n > 0, mixed: n > 0) { withAnimation(Theme.Motion.snap) { state.toggle(s) } }
                .accessibilityLabel(L("Check everything in %@", s.short))
        }
        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xs)
    }

    private func photoSet(_ key: String, _ shots: [CleanupItem]) -> some View {
        let kept = state.keep[key]
        return VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Text(L("%d shots", shots.count)).typo(.name)
                Spacer()
                Button(L("Compare")) { QuickLook.shared.show(shots.map(\.url)) }.buttonStyle(QuietButtonStyle())
                Button(L("Check the Rest")) { withAnimation(Theme.Motion.snap) { state.checked.formUnion(shots.map(\.url).filter { $0 != kept }) } }.buttonStyle(QuietButtonStyle())
            }
            .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s)
            ForEach(shots) { CleanupRow(item: $0, keeping: kept == $0.url, inSet: true).id($0.id) }
            Color.clear.frame(height: Theme.Space.xs)
        }
        .surface(.card, radius: Theme.Radius.card).cardShadow().padding(.vertical, Theme.Space.xs)
    }

    private var actionBar: some View {
        let list = state.chosen
        let n = list.count
        return HStack(spacing: Theme.Space.m) {
            Text(n == 0 ? L("Nothing selected · nothing has moved yet") : L("%d selected · %@ · nothing has moved yet", n, byteText(list.reduce(0) { $0 + $1.size })))
                .typo(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Spacer()
            Picker(L("Where they go"), selection: $state.action) {
                Text(L("Trash")).tag(CleanupAction.trash)
                Text(L("Hold")).tag(CleanupAction.hold)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .help(L("Hold moves them into a Cleanup folder beside where they were, so you can decide later."))
            Button(state.action == .trash ? L("Move %@ to Trash", countText(n, "File")) : L("Hold %@", countText(n, "File"))) { state.apply() }
                .buttonStyle(PrimaryButtonStyle(large: true)).disabled(n == 0 || state.phase == .working)
        }
        .padding(.horizontal, Theme.Space.xl).frame(height: 64).frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
    }

    private func resultCard(_ r: CleanupResult) -> some View {
        VStack(spacing: Theme.Space.l) {
            VStack(spacing: Theme.Space.s) {
                Text(byteText(r.bytes)).typo(.bigNumber)
                Text(r.count == 0 ? L("Nothing was moved") : r.action == .trash ? L("%@ moved to Trash", countText(r.count, "file")) : L("%@ held in Cleanup", countText(r.count, "file"))).typo(.heading)
                Text(r.action == .trash ? L("They stay in the Trash until you empty it.") : L("They are in a Cleanup folder beside where they were.")).typo(.caption).foregroundStyle(.secondary)
            }
            if !r.failures.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Label(L("%@ could not be moved.", countText(r.failures.count, "file")), systemImage: "exclamationmark.triangle.fill").typo(.name).foregroundStyle(Theme.warn)
                    ForEach(r.failures.prefix(4), id: \.self) { Text($0).typo(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                }
                .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            }
            HStack(spacing: Theme.Space.s) {
                if r.batch != nil { Button(L("Undo")) { state.undo() }.buttonStyle(QuietButtonStyle()) }
                Button(L("Done")) { withAnimation(Theme.Motion.glide) { state.result = nil; state.phase = .ready } }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xxl).frame(width: 420)
        .surface(.card, radius: Theme.Radius.sheet).cardShadow()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct CleanupRow: View {
    let item: CleanupItem
    var keeping = false
    var inSet = false
    @ObservedObject private var state = CleanupState.shared
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hover = false

    var body: some View {
        let on = state.checked.contains(item.url)
        let selected = state.cursor == item.id
        HStack(spacing: Theme.Space.m) {
            if inSet {
                Button { state.keepShot(item) } label: {
                    Image(systemName: keeping ? "largecircle.fill.circle" : "circle").font(.system(size: 15)).foregroundStyle(keeping ? Theme.accent : .secondary).frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(L("Keep this one")).accessibilityLabel(keeping ? L("Kept") : L("Keep this one"))
            }
            if keeping { Color.clear.frame(width: 28, height: 28) } else { Checkbox(on: on) { withAnimation(Theme.Motion.snap) { state.toggle(item.url) } }.accessibilityLabel(on ? L("Selected for cleanup") : L("Not selected")) }
            Thumb(url: item.url, kind: item.section == .installers ? .installer : item.section == .screenshots ? .screenshot : .document)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 6) {
                    if keeping {
                        Text(L("Best shot")).typo(.caption).foregroundStyle(Theme.accent)
                            .padding(.horizontal, 6).frame(height: 18).background(Theme.accentSoft, in: Capsule())
                            .overlay { if contrast == .increased { Capsule().strokeBorder(Theme.accent, lineWidth: 1) } }
                    }
                    Text(item.reason).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Space.s)
            HStack(spacing: 0) {
                IconButton(symbol: "folder", help: L("Reveal in Finder")) { model.reveal(item.url) }
                IconButton(symbol: "hand.raised", help: L("Not This")) { state.notThis(item) }
            }
            .opacity(hover ? 1 : 0).allowsHitTesting(hover).accessibilityHidden(!hover)
            Text(keeping ? L("Keep") : byteText(item.size)).typo(.count).foregroundStyle(keeping ? Theme.accent : .secondary).frame(minWidth: 64, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Space.m).frame(minHeight: 56)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(selected ? AnyShapeStyle(Theme.accentSoft) : hover ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear))
        }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Theme.Motion.snap) { hover = h } }
        .onTapGesture { state.cursor = item.id; model.selection = item.url }
        .draggable(item.url)
        .contextMenu {
            Button(L("Quick Look")) { QuickLook.shared.toggle(item.url) }
            Button(L("Reveal in Finder")) { model.reveal(item.url) }
            Button(L("Not This")) { state.notThis(item) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.url.lastPathComponent). \(item.reason). \(byteText(item.size)). \(keeping ? L("Best shot, kept") : on ? L("Selected for cleanup") : L("Not selected"))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
