import SwiftUI
import AppKit
import SiftCore

enum SettingsTab: String, CaseIterable {
    case general, folders, naming, engine, shortcuts
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .folders: "folder"
        case .naming: "textformat"
        case .engine: "cpu"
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
                ForEach(SettingsTab.allCases, id: \.self) { t in
                    Button { withAnimation(Theme.Motion.snap) { state.tab = t } } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.symbol).font(.system(size: 18, weight: .regular)).frame(height: 24)
                            Text(t.title).font(Theme.Typo.caption)
                        }
                        .foregroundStyle(state.tab == t ? Theme.accent : .secondary)
                        .frame(width: 74, height: 50)
                        .background(Color.primary.opacity(state.tab == t ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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

private struct SettingRow<T: View>: View {
    let title: String
    var caption: String? = nil
    @ViewBuilder var control: T
    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.Typo.body)
                if let caption { Text(caption).font(Theme.Typo.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: Theme.Space.m)
            control
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, 10)
        .frame(minHeight: 44)
    }
}

private struct SettingsCard<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        VStack(spacing: 0) { content }.surface(.card, radius: Theme.Radius.card).cardShadow()
    }
}

private var rowLine: some View { Theme.hairline.frame(height: 0.5).padding(.leading, Theme.Space.l) }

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
                SettingRow(title: "Show notifications at the top of the screen") { Toggle("", isOn: $model.settings.showNotchToast).toggleStyle(.switch).labelsHidden() }
                rowLine
                SettingRow(title: "Play a sound when files are sorted") { Toggle("", isOn: $model.settings.playSound).toggleStyle(.switch).labelsHidden() }
                rowLine
                SettingRow(title: "Add a Finder tag for the folder", caption: "Sorted files are tagged Finance, Travel and so on.") { Toggle("", isOn: $model.settings.addFinderTags).toggleStyle(.switch).labelsHidden() }
            }
            SettingsCard {
                SettingRow(title: "Search from any app") { KeyCaps(keys: ["⌃", "⌥", "S"]) }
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
                Text(k).font(.system(size: 12, weight: .medium, design: .rounded)).frame(minWidth: 22, minHeight: 22).padding(.horizontal, k.count > 1 ? 5 : 0)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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
                    Text("No folders yet.").font(Theme.Typo.body).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Theme.Space.xl)
                }
                ForEach(model.folders, id: \.self) { f in
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.lastPathComponent).font(Theme.Typo.name)
                            Text(tildePath(f)).font(Theme.Typo.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text("Sort new files").font(Theme.Typo.caption).foregroundStyle(.secondary)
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
                    Toggle("Sort new files automatically", isOn: $model.settings.autoSort).toggleStyle(.switch).controlSize(.small).font(Theme.Typo.caption)
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 48)
            }
            SettingsCard {
                SettingRow(title: "Where sorted files go", caption: "Into folders beside the originals, like Downloads/Finance.") {
                    Button("Edit folder names…") { editingNames = true }.buttonStyle(QuietButtonStyle())
                }
            }
        }
        .sheet(isPresented: $editingNames) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Folder names").font(Theme.Typo.heading)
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
                            Text("Preset: \(Namer.presets.first { $0.template == draft }?.name ?? "Custom")").font(Theme.Typo.caption)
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
                    if !valid { Text("A name needs at least one token.").font(Theme.Typo.caption).foregroundStyle(Theme.danger) }
                    Theme.hairline.frame(height: 0.5)
                    HStack(spacing: 6) {
                        Text("Add").labelStyle()
                        ForEach(tokens.filter { !list.contains($0) }, id: \.self) { t in
                            capsule(t, removable: false) { withAnimation(Theme.Motion.glide) { commit((list + [t]).joined(separator: " ")) } }
                        }
                        Spacer()
                    }
                    TextField("Template", text: Binding(get: { draft }, set: { commit($0) }))
                        .textFieldStyle(.roundedBorder).font(Theme.Typo.was)
                        .help("Type literal text between tokens.")
                }
                .padding(Theme.Space.l)
            }
            SettingsCard {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Preview").labelStyle()
                    ForEach(previews, id: \.self) { Text($0).font(Theme.Typo.name).lineLimit(1).truncationMode(.middle).contentTransition(.interpolate) }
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
                SettingRow(title: "Rename files", caption: "Off: Sift only sorts files into folders.") { Toggle("", isOn: $model.settings.renameEnabled).toggleStyle(.switch).labelsHidden() }
                rowLine
                SettingRow(title: "Sort into folders", caption: "Off: Sift only renames files where they are.") { Toggle("", isOn: $model.settings.sortEnabled).toggleStyle(.switch).labelsHidden() }
            }
        }
        .onAppear { draft = model.settings.template }
    }

    private func capsule(_ part: String, removable: Bool, action: @escaping () -> Void) -> some View {
        let f = field(part)
        let color = f.map(Theme.color) ?? Color.secondary
        return Button(action: action) {
            HStack(spacing: 4) {
                Text(tokens.contains(part) ? part : "“\(part)”").font(.system(size: 12, weight: .medium, design: tokens.contains(part) ? .monospaced : .default))
                if removable { Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).opacity(0.6) } else { Image(systemName: "plus").font(.system(size: 7, weight: .bold)).opacity(0.6) }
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
        if out.isEmpty {
            func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
            let demo: [(Analysis, String)] = [
                (Analysis(kind: .invoice, who: "Nimbus Cloud Services", amount: "$138.80", date: day(2026, 10, 2), confidence: 1), "invoice (3).pdf"),
                (Analysis(kind: .ticket, who: "Indus Airways", what: "Delhi to Tokyo", date: day(2026, 11, 16), confidence: 1), "IMG_0412.PNG"),
                (Analysis(kind: .receipt, who: "ZipRide", amount: "$15.20", date: day(2026, 11, 3), confidence: 1), "receipt (15).pdf"),
                (Analysis(kind: .photo, what: "Beach Sunset", date: day(2026, 1, 4), place: "Goa", confidence: 1), "IMG_4471.heic"),
            ]
            out = demo.map { Namer.name(for: $0.0, original: URL(fileURLWithPath: "/tmp/" + $0.1), settings: s) }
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

    private var freeSpace: Int64 {
        (try? Settings.directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
    }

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

            Text("Second opinion").labelStyle().padding(.top, Theme.Space.s)
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: "checkmark.seal").font(.system(size: 16)).foregroundStyle(model.settings.useKev && kevModel != nil ? Theme.accent : .secondary).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Kev second opinion").font(Theme.Typo.name)
                        Spacer()
                        Toggle("Kev second opinion", isOn: $model.settings.useKev).toggleStyle(.switch).controlSize(.small).labelsHidden()
                    }
                    Text("An open decision model double-checks every folder choice. Files only move when both agree.")
                        .font(Theme.Typo.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if let kevModel {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                            Text("Running · \(kevModel)").lineLimit(1).truncationMode(.middle)
                        } else if kevChecked {
                            Circle().fill(Color.secondary.opacity(0.5)).frame(width: 6, height: 6)
                            Text("Not running. Start a Kev server on port 8009.")
                            Link("github.com/jaredpalmer/kev", destination: URL(string: "https://github.com/jaredpalmer/kev")!)
                        } else {
                            ProgressView().controlSize(.mini)
                            Text("Checking…")
                        }
                    }
                    .font(Theme.Typo.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
            .padding(Theme.Space.l)
            .surface(.card, radius: Theme.Radius.card).cardShadow()

            Text("Whichever engine you choose, your files never leave this Mac.").font(Theme.Typo.caption).foregroundStyle(.secondary).padding(.top, Theme.Space.xs)
            let unsure = model.scans.reduce(0) { $0 + $1.toCheck }
            if unsure > 0, choice != "builtIn" || model.settings.useKev {
                Button("Re-read \(countText(unsure, "file")) Sift was unsure about") { for s in model.scans where s.toCheck > 0 { model.read(s) } }.buttonStyle(QuietButtonStyle())
            }
        }
        .task(id: model.settings.kevEndpoint) {
            while !Task.isCancelled {
                kevModel = await Self.kevModelName(model.settings.kevEndpoint)
                kevChecked = true
                try? await Task.sleep(for: .seconds(4))
            }
        }
        .confirmationDialog("Remove the Sift Model?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { if choice == "local" { model.chooseEngine("builtIn") }; engine.uninstall() }
        } message: { Text("This frees 1.1 GB. You can download it again at any time.") }
    }

    static func kevModelName(_ endpoint: String) async -> String? {
        guard let u = URL(string: endpoint)?.appendingPathComponent("v1/models") else { return nil }
        var req = URLRequest(url: u); req.timeoutInterval = 1.5
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        struct Models: Decodable { struct M: Decodable { let id: String }; let data: [M] }
        return (try? JSONDecoder().decode(Models.self, from: data))?.data.first?.id ?? "Kev"
    }

    private var modelStatus: String {
        switch engine.state {
        case .notInstalled: "1.1 GB"
        case .downloading: "Downloading"
        case .installed, .running: "Ready"
        case .starting: "Starting"
        case .failed: "Not ready"
        }
    }

    @ViewBuilder private var modelControls: some View {
        let need = LocalEngine.downloadSize
        switch engine.state {
        case .notInstalled:
            if freeSpace < need {
                Text("Needs 1.1 GB. This Mac has \(ByteCountFormatter.string(fromByteCount: freeSpace, countStyle: .file)) free.").font(Theme.Typo.caption).foregroundStyle(Theme.warn)
                Button("Download") {}.buttonStyle(QuietButtonStyle()).disabled(true)
            } else {
                HStack { Spacer(); Button("Download") { Task { await engine.install() } }.buttonStyle(PrimaryButtonStyle()) }
            }
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: p).tint(Theme.accent)
                Text(p > 0.995 ? "Checking the download…" : "\(ByteCountFormatter.string(fromByteCount: Int64(Double(need) * p), countStyle: .file)) of 1.1 GB")
                    .font(Theme.Typo.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        case .installed, .running, .starting:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                Text(engine.state == .running ? "Using about 1.4 GB of memory while reading." : engine.state == .starting ? "Starting the model…" : "Downloaded and ready.")
                    .font(Theme.Typo.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Remove…") { confirmRemove = true }.buttonStyle(QuietButtonStyle())
            }
        case .failed(let why):
            HStack {
                Text(why.lowercased().contains("start") ? "The model did not start." : "The download did not finish.").font(Theme.Typo.caption).foregroundStyle(Theme.danger)
                Spacer()
                Button("Try Again") { Task { if engine.state == .failed(why), why.lowercased().contains("start") { await engine.start() } else { await engine.install() } } }.buttonStyle(QuietButtonStyle())
            }
        }
    }

    private func card<E: View>(selected: Bool, selectable: Bool, title: String, status: String, detail: String, choose: @escaping () -> Void, @ViewBuilder extra: () -> E) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: selected ? "largecircle.fill.circle" : "circle").font(.system(size: 16)).foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(selectable ? 1 : 0.4))
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(Theme.Typo.name).foregroundStyle(selectable || selected ? .primary : .secondary)
                    Spacer()
                    Text(status).font(Theme.Typo.caption).foregroundStyle(.secondary)
                }
                Text(detail).font(Theme.Typo.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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

private struct ShortcutsTab: View {
    private let rows: [([String], String)] = [
        (["⌃", "⌥", "S"], "Search from any app"),
        (["⌘", "1–6"], "Inbox, first folder, All Files, Duplicates, History, Rules"),
        (["⌘", "F"], "Search"),
        (["⌘", "R"], "Read the current folder again"),
        (["⌘", "↩"], "Sort, or file everything in the Inbox"),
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
    ]
    var body: some View {
        SettingsCard {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                HStack {
                    Text(r.1).font(Theme.Typo.body)
                    Spacer()
                    KeyCaps(keys: r.0)
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 36)
                if i < rows.count - 1 { rowLine }
            }
        }
    }
}
