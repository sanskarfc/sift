import SwiftUI
import AppKit
import SiftCore

struct TidyResult: Equatable {
    var batch: UUID?
    var count = 0
    var groups: [(String, Int)] = []
    var failures: [String] = []
    var reveal: URL?
    static func == (a: TidyResult, b: TidyResult) -> Bool { a.batch == b.batch && a.count == b.count }
}

@MainActor final class TidyState: ObservableObject {
    static let shared = TidyState()
    enum Phase: Equatable { case idle, looking, ready, working, done, failed(String) }

    @Published var phase: Phase = .idle
    @Published var root: URL?
    @Published var groups: [TidyGroup] = []
    @Published var others: [TidyFolder] = []
    @Published var cursor: URL?
    @Published var renaming: UUID?
    @Published var result: TidyResult?
    /// Folders that have flown into their shelf, and how many have landed on each.
    @Published var flown: Set<URL> = []
    @Published var landed: [UUID: Int] = [:]
    @Published var launch = 0

    var ready: [TidyGroup] { groups.filter { $0.checked && problem($0) == nil && $0.folders.count > 1 } }
    var groupCount: Int { phase == .ready ? groups.filter { !$0.suggested }.count : 0 }
    var folderCount: Int { ready.reduce(0) { $0 + $1.folders.count } }

    func problem(_ g: TidyGroup) -> String? {
        let name = g.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || name.contains("/") || name.contains(":") || name.hasPrefix(".") { return L("Choose another name.") }
        if groups.contains(where: { $0.id != g.id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return L("Choose another name.") }
        return nil
    }

    func look(in folder: URL? = nil) {
        let m = AppModel.shared
        guard phase != .looking, phase != .working, let folder = folder ?? root ?? m.folders.first else { return }
        root = folder; result = nil; flown = []; landed = [:]
        withAnimation(Theme.Motion.fade) { phase = .looking }
        Task {
            do {
                let plan = try await EngineHub.tidy.plan(for: folder)
                withAnimation(Theme.Motion.glide) { groups = plan.groups; others = plan.others; phase = .ready }
            } catch { phase = .failed(error.localizedDescription) }
        }
    }

    /// Moves a folder to a group, or out of every group when `group` is nil.
    func move(_ url: URL, to group: UUID?) {
        guard let f = (groups.flatMap(\.folders) + others).first(where: { $0.url == url }) else { return }
        if groups.first(where: { $0.id == group })?.folders.contains(f) == true { return }
        withAnimation(Theme.Motion.settle) {
            for i in groups.indices { groups[i].folders.removeAll { $0.url == url } }
            others.removeAll { $0.url == url }
            if let i = groups.firstIndex(where: { $0.id == group }) {
                groups[i].folders.append(f)
                if !groups[i].suggested { groups[i].reason = L("Grouped by you.") }
            } else { others.append(f) }
            // A group of one is not a group.
            for g in groups where g.folders.count < 2 && g.id != group { others += g.folders }
            groups.removeAll { $0.folders.count < 2 && $0.id != group }
            others.sort { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
        }
    }

    func newGroup(with url: URL?) {
        guard let name = Prompt.text(title: L("New group"), message: L("Folders you put in it will move into a folder with this name."), placeholder: L("Name")) else { return }
        let g = TidyGroup(name: name, folders: [], reason: L("Grouped by you."))
        withAnimation(Theme.Motion.glide) { groups.append(g) }
        if let url { move(url, to: g.id) }
    }

    /// ⌘] and ⌘[: send the focused folder to the next or previous group.
    func shift(_ by: Int) {
        guard let url = cursor, !groups.isEmpty else { return }
        let here = groups.firstIndex { $0.folders.contains { $0.url == url } }
        let next = here.map { $0 + by } ?? (by > 0 ? 0 : groups.count - 1)
        move(url, to: groups.indices.contains(next) ? groups[next].id : nil)
    }

    func apply() {
        let chosen = ready
        guard phase == .ready, !chosen.isEmpty, let root else { return }
        renaming = nil
        phase = .working
        launch += 1
        let flight = Theme.Motion.reduced ? 0.3 : min(2.2, 0.75 + Double(min(chosen.reduce(0) { $0 + $1.folders.count }, 24)) * 0.04)
        Task {
            async let applied = EngineHub.tidy.apply(chosen, in: root)
            try? await Task.sleep(for: .milliseconds(Int(flight * 1000)))
            do {
                let r = try await applied
                var res = TidyResult(batch: r.batch?.id, count: r.batch?.moves.count ?? 0, failures: r.failures, reveal: root)
                for g in chosen { let n = r.batch?.moves.filter { $0.category == g.name }.count ?? 0; if n > 0 { res.groups.append((g.name, n)) } }
                if !Theme.Motion.reduced { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default) }
                withAnimation(Theme.Motion.glide) { result = res; phase = .done }
                await AppModel.shared.refreshHistory()
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: L("%@ grouped", countText(res.count, "folder")), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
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

struct TidyTitle: View {
    @ObservedObject private var state = TidyState.shared
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Text(L("Tidy")).typo(.heading)
        if model.folders.count > 0 {
            Menu {
                ForEach(model.folders, id: \.self) { f in Button(f.lastPathComponent) { state.look(in: f) } }
            } label: {
                HStack(spacing: 4) {
                    Text(state.root?.lastPathComponent ?? model.folders[0].lastPathComponent).typo(.name)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8).frame(height: 24).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(L("Folder to tidy"))
        }
        switch state.phase {
        case .looking:
            HStack(spacing: Theme.Space.s) {
                ProgressView().controlSize(.small)
                Text(L("Looking at the folders in %@", state.root?.lastPathComponent ?? "")).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        case .ready where !state.groups.isEmpty:
            Text(L("%@ · %@", countText(state.groups.count, "group"), countText(state.groups.reduce(0) { $0 + $1.folders.count }, "folder"))).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
            IconButton(symbol: "arrow.clockwise", help: L("Look again (⌘R)")) { state.look() }
        default: EmptyView()
        }
    }
}

struct TidyView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = TidyState.shared
    @State private var flights: [Flight] = []
    @State private var frames = FrameBox()
    @FocusState private var listFocus: Bool

    var body: some View {
        Group {
            if model.folders.isEmpty {
                EmptyState(symbol: "rectangle.3.group", title: L("Add a folder first."), message: L("Tidy groups the folders inside a folder Sift sorts.")) {
                    Button(L("Add Folder…")) { model.chooseFolder() }.buttonStyle(PrimaryButtonStyle())
                }
            } else if case .failed(let why) = state.phase {
                EmptyState(symbol: "lock", title: L("Sift could not tidy %@.", state.root?.lastPathComponent ?? ""), message: why) {
                    Button(L("Try Again")) { state.phase = .idle; state.look() }.buttonStyle(QuietButtonStyle())
                }
            } else if state.phase == .done, let r = state.result {
                resultCard(r).transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if state.phase == .looking || state.phase == .idle {
                EmptyState(symbol: "rectangle.3.group", title: L("Looking at the folders in %@.", state.root?.lastPathComponent ?? ""), message: L("Folders move whole. Nothing inside them changes.")) { ProgressView().controlSize(.small) }
            } else if state.groups.isEmpty {
                EmptyState(symbol: "checkmark.circle", title: L("%@ is tidy.", state.root?.lastPathComponent ?? ""), message: L("Sift groups folders whose names start the same way.")) {
                    if !state.others.isEmpty { Button(L("New Group…")) { state.newGroup(with: nil) }.buttonStyle(QuietButtonStyle()) }
                }
            } else {
                board
            }
        }
        .onAppear { if state.phase == .idle { state.look() } }
    }

    private var board: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                ForEach(state.groups) { g in TidyShelf(group: g, hidden: Set(flights.map(\.id)).union(state.flown)) }
                HStack {
                    Text(L("Left as they are")).labelStyle()
                    Spacer()
                    Text("\(state.others.count)").typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(.top, Theme.Space.s).padding(.horizontal, Theme.Space.xs)
                FlowLayout(spacing: Theme.Space.s, lineSpacing: Theme.Space.s) {
                    ForEach(state.others) { f in FolderTile(folder: f, group: nil).opacity(f.siftCreated ? 0.55 : 1) }
                    Button { state.newGroup(with: nil) } label: {
                        Label(L("New Group"), systemImage: "plus").typo(.name).foregroundStyle(.secondary)
                            .padding(.horizontal, Theme.Space.m).frame(height: 36)
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .dropDestination(for: URL.self) { urls, _ in state.newGroup(with: urls.first); return true }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Space.s)
                .background(Color.primary.opacity(0.001))
                .dropDestination(for: URL.self) { urls, _ in for u in urls { state.move(u, to: nil) }; return true }
            }
            .padding(Theme.Space.xl).padding(.bottom, 76)
            .frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
        }
        .focusable().focusEffectDisabled().focused($listFocus)
        .onKeyPress { keys($0) }
        .onAppear { listFocus = true; flights = [] }
        .overlay(alignment: .bottom) { actionBar }
        .overlayPreferenceValue(FrameKey.self) { anchors in
            GeometryReader { g in
                let _ = { frames.rects = anchors.mapValues { g[$0] }; frames.size = g.size }()
                ZStack(alignment: .topLeading) {
                    Color.clear.onChange(of: state.launch) { _, _ in fly() }
                    ForEach(flights) { f in FlightView(flight: f) }
                }
            }
            .allowsHitTesting(false)
        }
    }

    /// Folder tiles travel into their shelf's header chip, as files fly to shelf tiles in review.
    private func fly() {
        let going = state.ready
        let all = going.flatMap { g in g.folders.map { ($0, g) } }
        guard !Theme.Motion.reduced else { withAnimation(Theme.Motion.fade) { state.flown = Set(all.map(\.0.url)) }; return }
        var out: [Flight] = []
        for (f, g) in all.prefix(24) {
            guard let from = frames.rects["tidy:" + f.url.path], let to = frames.rects["shelf:" + g.id.uuidString] else { continue }
            let i = out.count
            out.append(Flight(id: f.url, kind: .other, from: CGPoint(x: from.midX, y: from.midY), to: CGPoint(x: to.midX, y: to.midY), delay: Double(i) * 0.04, angle: i % 2 == 0 ? 4 : -4, folder: f.url.lastPathComponent))
        }
        flights = out
        let flying = Set(out.map(\.id))
        withAnimation(Theme.Motion.glide.delay(0.1)) { state.flown.formUnion(all.map(\.0.url).filter { !flying.contains($0) }) }
        for f in out {
            guard let g = going.first(where: { $0.folders.contains { $0.url == f.id } }) else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + f.delay + 0.42) { state.landed[g.id, default: 0] += 1 }
        }
    }

    private var tiles: [URL] { state.groups.flatMap { $0.folders.map(\.url) } + state.others.map(\.url) }

    private func keys(_ press: KeyPress) -> KeyPress.Result {
        guard state.renaming == nil else { return .ignored }
        let all = tiles
        guard !all.isEmpty else { return .ignored }
        let i = state.cursor.flatMap { all.firstIndex(of: $0) }
        let group = state.groups.first { g in g.folders.contains { $0.url == state.cursor } }
        switch press.key {
        case .rightArrow, .downArrow:
            if press.key == .downArrow, let group, let gi = state.groups.firstIndex(where: { $0.id == group.id }) {
                state.cursor = gi + 1 < state.groups.count ? state.groups[gi + 1].folders.first?.url : state.others.first?.url ?? state.cursor
            } else { state.cursor = all[i.map { min($0 + 1, all.count - 1) } ?? 0] }
            return .handled
        case .leftArrow, .upArrow:
            if press.key == .upArrow, let gi = group.flatMap({ g in state.groups.firstIndex { $0.id == g.id } }) ?? (state.cursor != nil ? state.groups.count : nil), gi > 0 {
                state.cursor = state.groups[gi - 1].folders.first?.url
            } else { state.cursor = all[i.map { max($0 - 1, 0) } ?? 0] }
            return .handled
        case .return: if let group { state.renaming = group.id; return .handled }
        case .delete, .deleteForward: if let c = state.cursor, group != nil { state.move(c, to: nil); return .handled }
        case .space: if let c = state.cursor { QuickLook.shared.toggle(c); return .handled }
        default: break
        }
        if press.modifiers.contains(.command), press.characters == "]" { state.shift(1); return .handled }
        if press.modifiers.contains(.command), press.characters == "[" { state.shift(-1); return .handled }
        if press.characters == "x", let group, let gi = state.groups.firstIndex(where: { $0.id == group.id }) { withAnimation(Theme.Motion.snap) { state.groups[gi].checked.toggle() }; return .handled }
        return .ignored
    }

    private var actionBar: some View {
        let n = state.folderCount, g = state.ready.count
        return HStack(spacing: Theme.Space.m) {
            Text(n == 0 ? L("Nothing selected · nothing has moved yet") : L("%@ into %@ · nothing has moved yet", countText(n, "folder"), countText(g, "group")))
                .typo(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            Text(L("Folders move whole. Nothing inside them changes.")).typo(.caption).foregroundStyle(.tertiary).lineLimit(1)
            Spacer()
            Button(L("Tidy %@", countText(n, "Folder"))) { state.apply() }.buttonStyle(PrimaryButtonStyle(large: true)).disabled(n == 0 || state.phase == .working)
        }
        .padding(.horizontal, Theme.Space.xl).frame(height: 64).frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
    }

    private func resultCard(_ r: TidyResult) -> some View {
        VStack(spacing: Theme.Space.l) {
            VStack(spacing: Theme.Space.s) {
                Text("\(r.count)").typo(.bigNumber)
                Text(r.count == 0 ? L("Nothing was moved") : r.count == 1 ? L("folder grouped") : L("folders grouped")).typo(.heading)
                Text(r.groups.map { "\($0.0) \($0.1)" }.joined(separator: " · ")).typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if !r.failures.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Label(L("%@ could not be moved.", countText(r.failures.count, "folder")), systemImage: "exclamationmark.triangle.fill").typo(.name).foregroundStyle(Theme.warn)
                    ForEach(r.failures.prefix(4), id: \.self) { Text($0).typo(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle) }
                }
                .padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            }
            HStack(spacing: Theme.Space.s) {
                if r.batch != nil { Button(L("Undo")) { state.undo() }.buttonStyle(QuietButtonStyle()) }
                if let u = r.reveal { Button(L("Show in Finder")) { NSWorkspace.shared.open(u) }.buttonStyle(QuietButtonStyle()) }
                Button(L("Done")) { state.result = nil; state.phase = .idle; state.look() }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.xxl).frame(width: 420)
        .surface(.card, radius: Theme.Radius.sheet).cardShadow()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct TidyShelf: View {
    let group: TidyGroup
    let hidden: Set<URL>
    @ObservedObject private var state = TidyState.shared
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var targeted = false
    @State private var draft = ""
    @State private var bump = false
    @State private var flash = false
    @FocusState private var nameFocus: Bool

    private var index: Int? { state.groups.firstIndex { $0.id == group.id } }

    var body: some View {
        let problem = state.problem(group)
        let landed = state.landed[group.id] ?? 0
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Checkbox(on: group.checked && problem == nil, enabled: problem == nil && group.folders.count > 1) { if let index { withAnimation(Theme.Motion.snap) { state.groups[index].checked.toggle() } } }
                    .accessibilityLabel(group.checked ? L("Included") : L("Not included"))
                GlyphChip(symbol: "folder", color: Theme.accent, flash: flash)
                    .scaleEffect(bump ? 1.18 : 1)
                    .anchorPreference(key: FrameKey.self, value: .bounds) { ["shelf:" + group.id.uuidString: $0] }
                if state.renaming == group.id {
                    TextField(L("Group name"), text: $draft)
                        .textFieldStyle(.plain).typo(.heading)
                        .padding(.horizontal, 8).frame(height: 28).frame(maxWidth: 280)
                        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5))
                        .focused($nameFocus)
                        .onAppear { draft = group.name; nameFocus = true }
                        .onSubmit { commit() }
                        .onExitCommand { state.renaming = nil }
                        .onChange(of: nameFocus) { _, f in if !f, state.renaming == group.id { commit() } }
                } else {
                    Button { state.renaming = group.id } label: {
                        HStack(spacing: 5) {
                            Text(group.name + "/").typo(.heading)
                            Image(systemName: "pencil").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(L("Rename the group (Return)")).accessibilityLabel(L("Group %@. Rename.", group.name))
                }
                if group.suggested {
                    HStack(spacing: 5) { Circle().fill(Theme.warn).frame(width: 6, height: 6); Text(L("Suggested")).typo(.caption).foregroundStyle(.secondary) }
                        .padding(.horizontal, 7).frame(height: 20).background(Theme.warn.opacity(0.12), in: Capsule())
                        .overlay { if contrast == .increased { Capsule().strokeBorder(Color.secondary, lineWidth: 1) } }
                        .help(L("Grouped by meaning, not by name. Check it if it is right."))
                }
                Spacer()
                Text(countText(group.folders.count + 0 * landed, "folder")).typo(.count).foregroundStyle(.secondary).contentTransition(.numericText())
            }
            .frame(minHeight: 44)
            FlowLayout(spacing: Theme.Space.s, lineSpacing: Theme.Space.s) {
                ForEach(group.folders) { f in FolderTile(folder: f, group: group.id).opacity(hidden.contains(f.url) ? 0 : 1) }
                if group.folders.isEmpty { Text(L("Drag folders here.")).typo(.caption).foregroundStyle(.tertiary).frame(height: 36) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let problem { Text(problem).typo(.caption).foregroundStyle(Theme.danger) } else { Text(group.reason).typo(.caption).foregroundStyle(.secondary) }
        }
        .padding(Theme.Space.l)
        .surface(.card, radius: Theme.Radius.card, stroke: !targeted)
        .overlay { if targeted { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5) } }
        .cardShadow()
        .scaleEffect(targeted ? 1.02 : 1)
        .animation(Theme.Motion.snap, value: targeted)
        .dropDestination(for: URL.self) { urls, _ in for u in urls { state.move(u, to: group.id) }; return true } isTargeted: { targeted = $0 }
        .onChange(of: landed) { _, _ in
            bump = true; flash = true
            withAnimation(Theme.Motion.settle) { bump = false }
            withAnimation(.easeOut(duration: 0.2).delay(0.2)) { flash = false }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Group %@, %@. %@", group.name, countText(group.folders.count, "folder"), group.reason))
    }

    private func commit() {
        if let index { state.groups[index].name = draft.trimmingCharacters(in: .whitespaces) }
        state.renaming = nil
    }
}

private struct FolderTile: View {
    let folder: TidyFolder
    let group: UUID?
    @ObservedObject private var state = TidyState.shared
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    var body: some View {
        let selected = state.cursor == folder.url
        HStack(spacing: 6) {
            Image(systemName: "folder").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            Text(folder.url.lastPathComponent).typo(.name).lineLimit(1)
            if folder.isRepository {
                Image(systemName: "arrow.triangle.branch").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    .help(L("Git repository. It moves as one.")).accessibilityLabel(L("Git repository"))
            }
        }
        .padding(.horizontal, Theme.Space.m).frame(height: 36)
        .background { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(selected ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(Color.primary.opacity(hover ? 0.10 : 0.06))) }
        .overlay { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(selected ? Theme.accent : Theme.hairline, lineWidth: selected ? 1.5 : 0.5) }
        .anchorPreference(key: FrameKey.self, value: .bounds) { ["tidy:" + folder.url.path: $0] }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { state.cursor = folder.url }
        .draggable(folder.url) {
            Label(folder.url.lastPathComponent, systemImage: "folder").typo(.name).padding(.horizontal, Theme.Space.m).frame(height: 36)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        }
        .contextMenu {
            Menu(L("Move to")) {
                ForEach(state.groups.filter { $0.id != group }) { g in Button(g.name) { state.move(folder.url, to: g.id) } }
            }
            Button(L("New Group…")) { state.newGroup(with: folder.url) }
            if group != nil { Button(L("Leave Where It Is")) { state.move(folder.url, to: nil) } }
            Divider()
            Button(L("Reveal in Finder")) { model.reveal(folder.url) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder.url.lastPathComponent + (folder.isRepository ? ", " + L("Git repository") : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
