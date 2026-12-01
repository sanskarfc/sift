import SwiftUI
import AppKit
import SiftCore

enum SettingsTab: String, CaseIterable {
    case general, folders, naming, engine, privacy, agents, shortcuts
    var title: String { rawValue.capitalized }
    /// Privacy manages the index, which arrives with the 0.2.0 engine.
    @MainActor var isAvailable: Bool { self != .privacy || EngineHub.index.isAvailable }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .folders: "folder"
        case .naming: "textformat"
        case .engine: "cpu"
        case .privacy: "hand.raised"
        case .agents: "terminal"
        case .shortcuts: "keyboard"
        }
    }
}

@MainActor final class SettingsState: ObservableObject {
    static let shared = SettingsState()
    @Published var tab: SettingsTab = .general
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = SettingsState.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(SettingsTab.allCases.filter(\.isAvailable), id: \.self) { t in
                    Button { withAnimation(Theme.Motion.snap) { state.tab = t } } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.symbol).glyph(.large).frame(height: 24)
                            Text(t.title).typo(.caption)
                        }
                        .foregroundStyle(state.tab == t ? Theme.accent : .secondary)
                        .frame(width: 72, height: 50)
                        .background(Color.primary.opacity(state.tab == t ? 0.08 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(state.tab == t ? .isSelected : [])
                }
            }
            .padding(.top, 30).padding(.bottom, Theme.Space.s)
            Theme.hairline.frame(height: 0.5)
            ScrollView {
                Group {
                    switch state.tab {
                    case .general: GeneralTab()
                    case .folders: FoldersTab()
                    case .naming: NamingTab()
                    case .engine: EngineTab()
                    case .privacy: PrivacyTab()
                    case .agents: AgentsTab()
                    case .shortcuts: ShortcutsTab()
                    }
                }
                .padding(Theme.Space.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 560, height: 560)
        .background(WindowBackdrop(material: .windowBackground))
        .ignoresSafeArea()
        .tint(Theme.accent)
    }
}

struct SettingRow<T: View>: View {
    let title: String
    var caption: String? = nil
    @ViewBuilder var control: T
    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).typo(.body)
                if let caption { Text(caption).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: Theme.Space.m)
            control
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 10)
        .frame(minHeight: 44)
        // One element per row, so a switch is read with its title rather than as a bare "on" or "off".
        .accessibilityElement(children: .combine)
    }
}

struct SettingsCard<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        VStack(spacing: 0) { content }.surface(.card, radius: Theme.Radius.card).cardShadow()
    }
}

var rowLine: some View { Theme.hairline.frame(height: 0.5).padding(.leading, Theme.Space.l) }

// MARK: General

private struct GeneralTab: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            SettingsCard {
                SettingRow(title: "Start Sift at login") {
                    Toggle("", isOn: Binding(get: { model.prefs.startAtLogin }, set: { model.prefs.startAtLogin = $0; LoginItem.set($0) })).toggleStyle(.switch).labelsHidden()
                }
                rowLine
                SettingRow(title: "Show Sift in the menu bar", caption: "Sift lives in the menu bar so auto-sort can run.") {
                    Toggle("", isOn: .constant(true)).toggleStyle(.switch).labelsHidden().disabled(true)
                }
                rowLine
                SettingRow(title: "Add a Finder tag for the folder", caption: "Sorted files are tagged Finance, Travel and so on.") { Toggle("", isOn: $model.settings.addFinderTags).toggleStyle(.switch).labelsHidden() }
            }
            GeneralExtras()
            SettingsCard {
                SettingRow(title: "Command bar from any app", caption: "⌘K inside Sift. Click, then press the keys you want.") { ShortcutRecorder() }
                rowLine
                SettingRow(title: "Right-click in Finder", caption: "Not seeing it? Turn on Sift in System Settings › Keyboard › Keyboard Shortcuts › Services.") {
                    Button("Open Keyboard Settings") { model.openKeyboardSettings() }.buttonStyle(QuietButtonStyle())
                }
            }
            SettingsCard {
                SettingRow(title: "History", caption: "Sift keeps every change so it can be undone.") {
                    Button("Clear History…") {
                        let a = NSAlert()
                        a.messageText = "Clear history?"
                        a.informativeText = "Files stay where they are, but you will no longer be able to undo these changes."
                        a.addButton(withTitle: "Clear History"); a.addButton(withTitle: "Cancel")
                        a.buttons.first?.hasDestructiveAction = true
                        if a.runModal() == .alertFirstButtonReturn { model.clearHistory() }
                    }
                    .buttonStyle(QuietButtonStyle(tint: Theme.danger))
                }
            }
        }
    }
}

struct KeyCaps: View {
    let keys: [String]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(keys, id: \.self) { k in
                Text(k).typo(.key).frame(minWidth: 22, minHeight: 22).padding(.horizontal, k.count > 1 ? 5 : 0)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
            }
        }
    }
}

// MARK: Folders

private struct FoldersTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var editingNames = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            SettingsCard {
                if model.folders.isEmpty {
                    Text("No folders yet.").typo(.body).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Theme.Space.xl)
                }
                ForEach(model.folders, id: \.self) { f in
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.lastPathComponent).typo(.name)
                            Text(tildePath(f)).typo(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text("Sort new files").typo(.caption).foregroundStyle(.secondary)
                        Toggle("", isOn: Binding(get: { model.settings.autoSortFolders[f.path] ?? true }, set: { model.settings.autoSortFolders[f.path] = $0 }))
                            .toggleStyle(.switch).controlSize(.small).labelsHidden().disabled(!model.settings.autoSort)
                        IconButton(symbol: "minus.circle", help: "Remove from Sift") { model.removeFolder(f) }
                    }
                    .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.s).frame(height: 52)
                    rowLine
                }
                HStack {
                    Button { model.chooseFolder() } label: { Label("Add Folder…", systemImage: "plus") }.buttonStyle(QuietButtonStyle())
                    Spacer()
                    Toggle("Sort new files automatically", isOn: $model.settings.autoSort).toggleStyle(.switch).controlSize(.small).typo(.caption)
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 48)
            }
            FoldersExtras()
            SettingsCard {
                SettingRow(title: "Where sorted files go", caption: "Into folders beside the originals, like Downloads/Finance.") {
                    Button("Edit folder names…") { editingNames = true }.buttonStyle(QuietButtonStyle())
                }
            }
        }
        .sheet(isPresented: $editingNames) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Folder names").typo(.heading)
                ForEach(["Finance", "Travel", "Work", "Personal", "Screenshots", "Photos", "Audio", "Video", "Books", "Installers"], id: \.self) { c in
                    HStack {
                        CategoryChip(name: c).frame(width: 130, alignment: .leading)
                        TextField(c, text: Binding(get: { model.settings.folderNames[c] ?? "" }, set: { model.settings.folderNames[c] = $0.isEmpty ? nil : $0 }))
                            .textFieldStyle(.roundedBorder)
                    }
                }
                HStack { Spacer(); Button("Done") { editingNames = false }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction) }
            }
            .padding(Theme.Space.xl).frame(width: 380)
        }
    }
}

// MARK: Naming

private struct NamingTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var draft = ""
    @State private var showKinds = false
    private let tokens = ["{who}", "{what}", "{date}", "{amount}", "{place}", "{original}"]

    private func field(_ token: String) -> Field? {
        switch token {
        case "{who}": .who
        case "{what}": .what
        case "{date}": .date
        case "{amount}": .amount
        case "{place}": .place
        default: nil
        }
    }

    private func parts(_ template: String) -> [String] {
        var out: [String] = [], rest = Substring(template)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            let lit = rest[..<open].trimmingCharacters(in: .whitespaces)
            if !lit.isEmpty { out.append(lit) }
            out.append(String(rest[open...close]))
            rest = rest[rest.index(after: close)...]
        }
        let tail = rest.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { out.append(tail) }
        return out
    }

    private var valid: Bool { parts(draft).contains { tokens.contains($0) } }
    private func commit(_ t: String) { draft = t; if valid { model.settings.template = t } }

    var body: some View {
        let list = parts(draft)
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            SettingsCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    HStack {
                        Text("Template").labelStyle()
                        Spacer()
                        Menu {
                            ForEach(Namer.presets, id: \.name) { p in Button(p.name) { withAnimation(Theme.Motion.glide) { commit(p.template) } } }
                        } label: {
                            Text("Preset: \(Namer.presets.first { $0.template == draft }?.name ?? "Custom")").typo(.caption)
                        }
                        .fixedSize()
                    }
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, part in
                            capsule(part, removable: true) {
                                var l = list; l.remove(at: i); withAnimation(Theme.Motion.glide) { commit(l.joined(separator: " ")) }
                            }
                            .draggable(part)
                            .dropDestination(for: String.self) { dropped, _ in
                                guard let d = dropped.first, let from = list.firstIndex(of: d) else { return false }
                                var l = list; l.remove(at: from); l.insert(d, at: min(i, l.count))
                                withAnimation(Theme.Motion.glide) { commit(l.joined(separator: " ")) }
                                return true
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    if !valid { Text("A name needs at least one token.").typo(.caption).foregroundStyle(Theme.danger) }
                    Theme.hairline.frame(height: 0.5)
                    HStack(spacing: 6) {
                        Text("Add").labelStyle()
                        ForEach(tokens.filter { !list.contains($0) }, id: \.self) { t in
                            capsule(t, removable: false) { withAnimation(Theme.Motion.glide) { commit((list + [t]).joined(separator: " ")) } }
                        }
                        Spacer()
                    }
                    TextField("Template", text: Binding(get: { draft }, set: { commit($0) }))
                        .textFieldStyle(.roundedBorder).typo(.was)
                        .help("Type literal text between tokens.")
                }
                .padding(Theme.Space.l)
            }
            SettingsCard {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Preview").labelStyle()
                    ForEach(previews, id: \.self) { Text($0).typo(.name).lineLimit(1).truncationMode(.middle).contentTransition(.interpolate) }
                }
                .padding(Theme.Space.l).frame(maxWidth: .infinity, alignment: .leading)
            }
            SettingsCard {
                SettingRow(title: "Date") {
                    Picker("", selection: $model.settings.dateFormat) {
                        Text("2026-10-02").tag("yyyy-MM-dd")
                        Text("2026-10").tag("yyyy-MM")
                        Text("2 Oct 2026").tag("d MMM yyyy")
                    }
                    .labelsHidden().fixedSize()
                }
                rowLine
                SettingRow(title: "Separator") {
                    Picker("", selection: $model.settings.separator) {
                        Text("Space").tag(" ")
                        Text("Hyphen  ( - )").tag(" - ")
                        Text("Underscore  ( _ )").tag("_")
                    }
                    .labelsHidden().fixedSize()
                }
                rowLine
                SettingRow(title: "Rename files", caption: "Off: Sift only sorts files into folders.") { Toggle("", isOn: $model.settings.renameEnabled).toggleStyle(.switch).labelsHidden() }
                rowLine
                SettingRow(title: "Sort into folders", caption: "Off: Sift only renames files where they are.") { Toggle("", isOn: $model.settings.sortEnabled).toggleStyle(.switch).labelsHidden() }
            }
            kindOverrides
        }
        .onAppear { draft = model.settings.template }
    }

    private var kindOverrides: some View {
        let used = model.settings.kindTemplates.keys.sorted()
        let all: [DocKind] = [.invoice, .receipt, .bill, .statement, .payslip, .tax, .ticket, .boardingPass, .booking, .itinerary, .contract, .resume, .letter, .screenshot, .photo, .audio, .video, .document]
        return SettingsCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Button { withAnimation(Theme.Motion.glide) { showKinds.toggle() } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right").glyph(.chevron).foregroundStyle(.tertiary).rotationEffect(.degrees(showKinds ? 90 : 0))
                        Text("Different templates for some kinds").typo(.body)
                        Spacer()
                        if !used.isEmpty { Text("\(used.count)").typo(.count).foregroundStyle(.secondary) }
                    }
                    .frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showKinds {
                    ForEach(used, id: \.self) { raw in
                        HStack(spacing: Theme.Space.s) {
                            Label(DocKind(rawValue: raw)?.label ?? raw, systemImage: Theme.symbol(DocKind(rawValue: raw) ?? .document)).typo(.body).frame(width: 130, alignment: .leading)
                            TextField("{who} {what} {date}", text: Binding(get: { model.settings.kindTemplates[raw] ?? "" }, set: { model.settings.kindTemplates[raw] = $0 }))
                                .textFieldStyle(.roundedBorder).typo(.was)
                            IconButton(symbol: "minus.circle", help: "Use the main template") { withAnimation(Theme.Motion.glide) { model.settings.kindTemplates[raw] = nil } }
                        }
                    }
                    Menu("Add a kind…") {
                        ForEach(all.filter { !used.contains($0.rawValue) }, id: \.self) { k in
                            Button(k.label) { withAnimation(Theme.Motion.glide) { model.settings.kindTemplates[k.rawValue] = model.settings.template } }
                        }
                    }
                    .fixedSize()
                    Text("Tokens: {who} {what} {date} {amount} {place} {original}").typo(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
        }
    }

    private func capsule(_ part: String, removable: Bool, action: @escaping () -> Void) -> some View {
        let f = field(part)
        let color = f.map(Theme.color) ?? Color.secondary
        return Button(action: action) {
            HStack(spacing: 4) {
                Text(tokens.contains(part) ? part : "“\(part)”").typo(tokens.contains(part) ? .was : .name)
                if removable { Image(systemName: "xmark").glyph(.chevron).opacity(0.6) } else { Image(systemName: "plus").glyph(.chevron).opacity(0.6) }
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 9).frame(height: 26)
            .background(color.opacity(removable ? 0.18 : 0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(removable ? "Click to remove. Drag to reorder." : "Add to the template")
    }

    private var previews: [String] {
        var s = model.settings
        if valid { s.template = draft }
        let real = (model.scans.flatMap { $0.items.compactMap(\.proposal) }.filter(\.renames).prefix(4).map { ($0.analysis, $0.source) })
            + model.library.prefix(4).map { ($0.analysis, $0.url.deletingLastPathComponent().appendingPathComponent($0.originalName)) }
        var out: [String] = []
        for r in real { let n = Namer.name(for: r.0, original: r.1, settings: s); if !out.contains(n), out.count < 4 { out.append(n) } }
        if out.count < 4 {
            func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
            let demo: [(Analysis, String)] = [
                (Analysis(kind: .invoice, who: "Nimbus Cloud Services", amount: "$138.80", date: day(2026, 10, 2), confidence: 1), "invoice (3).pdf"),
                (Analysis(kind: .ticket, who: "Indus Airways", what: "Delhi to Tokyo", date: day(2026, 11, 16), confidence: 1), "IMG_0412.PNG"),
                (Analysis(kind: .receipt, who: "ZipRide", amount: "$15.20", date: day(2026, 11, 3), confidence: 1), "receipt (15).pdf"),
                (Analysis(kind: .photo, what: "Beach Sunset", date: day(2026, 1, 4), place: "Goa", confidence: 1), "IMG_4471.heic"),
            ]
            for d in demo { let n = Namer.name(for: d.0, original: URL(fileURLWithPath: "/tmp/" + d.1), settings: s); if !out.contains(n), out.count < 4 { out.append(n) } }
        }
        return out
    }
}

// MARK: Engine

private struct EngineTab: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var engine = LocalEngine.shared
    @State private var kevModel: String?
    @State private var kevChecked = false
    @State private var confirmRemove = false

    var body: some View {
        let choice = model.settings.engine
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            card(selected: choice == "builtIn", selectable: true, title: "Built in", status: "Always available",
                 detail: "Reads text and layout with Apple Vision. Instant.") { model.chooseEngine("builtIn") } extra: { EmptyView() }

            let ai = Engines.appleIntelligenceAvailable
            let aiStatus: String = { if #available(macOS 26, *) { return ai ? "Available" : "Turn on Apple Intelligence in System Settings" } else { return "Requires macOS 26" } }()
            card(selected: choice == "apple", selectable: ai, title: "Apple Intelligence", status: aiStatus,
                 detail: "Uses the model already on this Mac for harder documents.") { model.chooseEngine("apple") } extra: { EmptyView() }

            card(selected: choice == "local", selectable: engine.state == .installed || engine.state == .running || engine.state == .starting,
                 title: "Sift Model", status: modelStatus,
                 detail: "Smarter names for messy scans, letters and long documents. Runs entirely on this Mac.") { model.chooseEngine("local") } extra: { modelControls }

            Text("Double-check").labelStyle().padding(.top, Theme.Space.s)
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: "checkmark.seal").glyph(.control).foregroundStyle(model.settings.useKev && kevModel != nil ? Theme.accent : .secondary).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Second opinion").typo(.name)
                        Spacer()
                        Toggle("Second opinion", isOn: $model.settings.useKev).toggleStyle(.switch).controlSize(.small).labelsHidden()
                    }
                    Text("A second model on this Mac double-checks every folder choice. Files only move when both agree.")
                        .typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let kevModel {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                            Text("Running").help(kevModel)
                        } else if kevChecked {
                            Circle().fill(Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                            Text("Not running. It needs its helper started on this Mac.")
                            Link("How to set it up", destination: URL(string: "https://github.com/jaredpalmer/kev")!)
                        } else {
                            ProgressView().controlSize(.mini)
                            Text("Checking…")
                        }
                    }
                    .typo(.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
            .padding(Theme.Space.l)
            .surface(.card, radius: Theme.Radius.card).cardShadow()

            Text(L("Search")).labelStyle().padding(.top, Theme.Space.s)
            BetterSearchCard()

            Text(L("Whichever engine you choose, your files never leave this Mac. Sift goes online only for a download you start.")).typo(.caption).foregroundStyle(.secondary).padding(.top, Theme.Space.xs)
            let unsure = model.scans.reduce(0) { $0 + $1.toCheck }
            if unsure > 0, choice != "builtIn" || model.settings.useKev {
                Button("Re-read \(countText(unsure, "file")) Sift was unsure about") { for s in model.scans where s.toCheck > 0 { model.read(s) } }.buttonStyle(QuietButtonStyle())
            }
        }
        .task(id: model.settings.kevEndpoint) {
            while !Task.isCancelled {
                kevModel = await KevRefiner(endpoint: URL(string: model.settings.kevEndpoint) ?? URL(string: "http://127.0.0.1:8009")!).modelName()
                kevChecked = true
                try? await Task.sleep(for: .seconds(4))
            }
        }
        .confirmationDialog("Remove the Sift Model?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { if choice == "local" { model.chooseEngine("builtIn") }; engine.uninstall() }
        } message: { Text("This frees 1.1 GB. You can download it again at any time.") }
    }

    private var modelStatus: String {
        switch engine.state {
        case .notInstalled, .noSpace: "1.1 GB"
        case .downloading: "Downloading"
        case .paused: "Paused"
        case .verifying: "Checking"
        case .installed, .running: "Ready"
        case .starting: "Starting"
        case .failed: "Not ready"
        }
    }

    private func mb(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    private var etaText: String {
        guard let eta = engine.eta, eta.isFinite, eta > 0 else { return "" }
        if eta < 60 { return " · less than a minute" }
        let m = Int((eta / 60).rounded())
        return " · about \(m) \(m == 1 ? "minute" : "minutes")"
    }

    @ViewBuilder private var modelControls: some View {
        switch engine.state {
        case .notInstalled:
            HStack { Spacer(); Button("Download") { engine.install() }.buttonStyle(PrimaryButtonStyle()) }
        case .noSpace(let needed, let free):
            HStack {
                Text("Needs \(mb(needed)). This Mac has \(mb(free)) free.").typo(.caption).foregroundStyle(Theme.warn)
                Spacer()
                Button("Download") {}.buttonStyle(QuietButtonStyle()).disabled(true)
            }
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: p).tint(Theme.accent)
                HStack {
                    Text("\(mb(engine.bytesDone)) of \(mb(engine.bytesTotal))\(etaText)").typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    Button("Pause") { engine.pause() }.buttonStyle(QuietButtonStyle())
                }
            }
        case .paused:
            HStack {
                Text("Paused at \(mb(engine.bytesDone))").typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button("Cancel") { engine.cancel() }.buttonStyle(QuietButtonStyle())
                Button("Resume") { engine.resume() }.buttonStyle(PrimaryButtonStyle())
            }
        case .verifying:
            VStack(alignment: .leading, spacing: 6) {
                ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                Text("Checking the download…").typo(.caption).foregroundStyle(.secondary)
            }
        case .installed, .running, .starting:
            HStack(spacing: 6) {
                DrawnCheck()
                Text(engine.state == .running ? "Using about 1.4 GB of memory while reading." : engine.state == .starting ? "Starting the model…" : "Downloaded and ready.")
                    .typo(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Remove…") { confirmRemove = true }.buttonStyle(QuietButtonStyle())
            }
        case .failed(let why):
            HStack {
                Text(why.lowercased().contains("start") ? "The model did not start." : "The download did not finish.").typo(.caption).foregroundStyle(Theme.danger)
                Spacer()
                Button("Try Again") { if why.lowercased().contains("start") { Task { await engine.start() } } else { engine.resume() } }.buttonStyle(QuietButtonStyle())
            }
        }
    }

    private func card<E: View>(selected: Bool, selectable: Bool, title: String, status: String, detail: String, choose: @escaping () -> Void, @ViewBuilder extra: () -> E) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: selected ? "largecircle.fill.circle" : "circle").glyph(.control).foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(selectable ? 1 : 0.4))
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).typo(.name).foregroundStyle(selectable || selected ? .primary : .secondary)
                    Spacer()
                    Text(status).typo(.caption).foregroundStyle(.secondary)
                }
                Text(detail).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                extra().padding(.top, Theme.Space.xs)
            }
        }
        .padding(Theme.Space.l)
        .surface(.card, radius: Theme.Radius.card, stroke: !selected)
        .overlay { if selected { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5) } }
        .cardShadow()
        .contentShape(Rectangle())
        .onTapGesture { if selectable { withAnimation(Theme.Motion.snap) { choose() } } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Shortcuts

/// "Ready" checkmark that draws itself in when the download completes (`animate: false`: already drawn).
struct DrawnCheck: View {
    var animate = true
    @State private var t: CGFloat = 0
    var body: some View {
        ZStack {
            Circle().fill(Theme.accent)
            Path { p in p.move(to: CGPoint(x: 4, y: 7.5)); p.addLine(to: CGPoint(x: 6.3, y: 9.8)); p.addLine(to: CGPoint(x: 10.2, y: 4.8)) }
                .trim(from: 0, to: t).stroke(Theme.onAccent, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 14, height: 14)
        .onAppear { if animate { withAnimation(.easeOut(duration: 0.3)) { t = 1 } } else { t = 1 } }
        .onChange(of: animate) { _, a in if a { t = 0; withAnimation(.easeOut(duration: 0.3)) { t = 1 } } }
    }
}

private struct ShortcutsTab: View {
    @EnvironmentObject private var model: AppModel
    private let rows: [([String], String)] = [
        (["⌘", "K"], "Command bar: files, commands and questions"),
        (["⌘", "1–6"], "Inbox, first folder, All Files, Duplicates, History, Rules"),
        (["⌘", "7–9"], "Ask, Cleanup, Tidy"),
        (["⌘", "F"], "Search"),
        (["⌘", "R"], "Read the current folder again"),
        (["⌘", "↩"], "The pane's main action: sort, file, clean up, tidy, move copies"),
        (["↑", "↓"], "Move through files"),
        (["Space"], "Quick Look"),
        (["↩"], "Edit the name"),
        (["⌘", "I"], "Why this name"),
        (["X"], "Check or uncheck"),
        (["⌘", "⌫"], "Leave alone"),
        (["⌘", "Z"], "Undo the last sort"),
        (["⇧", "⌘", "Z"], "Redo"),
        (["⇧", "⌘", "R"], "Reveal in Finder"),
        (["⌘", "O"], "Open the file"),
        (["⌘", "."], "Stop reading"),
        (["↩"], "Duplicates and similar photos: keep this one"),
        (["→", "←"], "History: open or close a batch"),
        (["⌫"], "History: undo the batch, or put the file back"),
        (["⌘", "click"], "Select several files in search and All Files"),
        (["⌘", "]  ["], "Tidy: send the folder to the next or previous group"),
    ]
    var body: some View {
        SettingsCard {
            SettingRow(title: "Command bar from any app", caption: "Click, then press the keys you want.") { ShortcutRecorder() }
            rowLine
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack {
                    Text(r.1).typo(.body)
                    Spacer()
                    KeyCaps(keys: r.0)
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 36)
                if i < rows.count - 1 { rowLine }
            }
        }
    }
}

// MARK: Shortcut recorder

/// Shows the global search shortcut. Click it, press a new combination, and it is registered at once.
struct ShortcutRecorder: View {
    @EnvironmentObject private var model: AppModel
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button { recording ? stop() : start() } label: {
            Group {
                if recording { Text("Press keys…").typo(.caption).foregroundStyle(Theme.accent).padding(.horizontal, 8) } else { KeyCaps(keys: model.prefs.hotKeyLabel) }
            }
            .frame(minHeight: 28)
            .padding(.horizontal, 4)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous).strokeBorder(recording ? Theme.accent : Theme.hairline, lineWidth: recording ? 1.5 : 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change the shortcut")
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        HotKey.unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 { stop(); return nil }
            // A global shortcut needs at least ⌘, ⌥ or ⌃ so it cannot swallow ordinary typing.
            guard !flags.intersection([.command, .option, .control]).isEmpty, let chars = event.charactersIgnoringModifiers?.uppercased(), !chars.isEmpty else { NSSound.beep(); return nil }
            var label: [String] = [], mods: UInt32 = 0
            if flags.contains(.control) { label.append("⌃"); mods |= 0x1000 }
            if flags.contains(.option) { label.append("⌥"); mods |= 0x0800 }
            if flags.contains(.shift) { label.append("⇧"); mods |= 0x0200 }
            if flags.contains(.command) { label.append("⌘"); mods |= 0x0100 }
            label.append(event.keyCode == 49 ? "Space" : chars)
            model.prefs.hotKeyCode = UInt32(event.keyCode); model.prefs.hotKeyMods = mods; model.prefs.hotKeyLabel = label
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording || true { HotKey.register(code: model.prefs.hotKeyCode, mods: model.prefs.hotKeyMods) }
        recording = false
    }
}

// MARK: Agents

private struct AgentsTab: View {
    @EnvironmentObject private var model: AppModel
    @State private var installed = AgentsTab.linkTarget()
    @State private var message: String?
    @State private var copied: String?

    static let link = "/usr/local/bin/sift"
    static var bundled: String { Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/sift-cli").path }
    static func linkTarget() -> String? { try? FileManager.default.destinationOfSymbolicLink(atPath: link) }

    private let setups: [(name: String, hint: String, text: String)] = [
        ("Claude Code", "Run in Terminal", "claude mcp add sift -- sift mcp"),
        ("Codex", "~/.codex/config.toml", "[mcp_servers.sift]\ncommand = \"sift\"\nargs = [\"mcp\"]"),
        ("Cursor", ".cursor/mcp.json", "{\"mcpServers\": {\"sift\": {\"command\": \"sift\", \"args\": [\"mcp\"]}}}"),
        ("Claude Desktop", "claude_desktop_config.json", "{\"mcpServers\": {\"sift\": {\"command\": \"/usr/local/bin/sift\", \"args\": [\"mcp\"]}}}"),
    ]

    var body: some View {
        let hasBundled = FileManager.default.isExecutableFile(atPath: Self.bundled)
        let linked = installed == Self.bundled
        let other = FileManager.default.fileExists(atPath: Self.link) && !linked
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text("Agents propose. Every change they make is one batch in History, and you can undo it here.")
                .typo(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            SettingsCard {
                SettingRow(title: "Command-line tool",
                           caption: !hasBundled ? "This copy of Sift does not include the tool." : linked ? "Installed at \(Self.link)." : other ? "Another sift is at \(Self.link). Installing replaces it." : "Lets Terminal and agents run sift.") {
                    if linked {
                        Label("Installed", systemImage: "checkmark.circle.fill").typo(.caption).foregroundStyle(Theme.accent)
                    } else {
                        Button("Install Command-Line Tool…") { install() }.buttonStyle(PrimaryButtonStyle()).disabled(!hasBundled)
                    }
                }
                if let message {
                    rowLine
                    Text(message).typo(.caption).foregroundStyle(Theme.danger).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Text("Connect over MCP").labelStyle()
            SettingsCard {
                ForEach(Array(setups.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: Theme.Space.m) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) { Text(s.name).typo(.name); Text(s.hint).typo(.caption).foregroundStyle(.secondary) }
                            Text(s.text).typo(.was).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: Theme.Space.s)
                        Button(copied == s.name ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.text, forType: .string)
                            withAnimation(Theme.Motion.snap) { copied = s.name }
                        }
                        .buttonStyle(QuietButtonStyle())
                    }
                    .padding(.horizontal, Theme.Space.l).padding(.vertical, 10)
                    if i < setups.count - 1 { rowLine }
                }
            }
            Text("Links").labelStyle()
            SettingsCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Agents and scripts can open Sift at the right place.").typo(.body)
                    ForEach(["sift://scan?path=/Users/you/Downloads", "sift://why?path=/path/to/file.pdf", "sift://search?q=flight%20to%20Tokyo"], id: \.self) {
                        Text($0).typo(.was).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .padding(Theme.Space.l).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func install() {
        message = nil
        let fm = FileManager.default
        let dir = (Self.link as NSString).deletingLastPathComponent
        if fm.isWritableFile(atPath: dir) {
            try? fm.removeItem(atPath: Self.link)
            do { try fm.createSymbolicLink(atPath: Self.link, withDestinationPath: Self.bundled) } catch { message = "Sift could not create the link. \(error.localizedDescription)" }
        } else {
            // /usr/local/bin belongs to root on most Macs, so macOS asks for an administrator password.
            let quoted = Self.bundled.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let script = "do shell script \"mkdir -p /usr/local/bin && ln -sf \\\"\(quoted)\\\" /usr/local/bin/sift\" with administrator privileges"
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
            if let error, (error[NSAppleScript.errorNumber] as? Int) != -128 { message = "Sift could not install the tool. \(error[NSAppleScript.errorMessage] as? String ?? "")" }
        }
        installed = Self.linkTarget()
    }
}
