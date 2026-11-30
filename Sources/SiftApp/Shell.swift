import SwiftUI
import AppKit
import SiftCore

struct MainView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Sidebar().frame(width: 220)
            Theme.hairline.frame(width: 0.5)
            VStack(spacing: 0) {
                Header()
                Theme.hairline.frame(height: 0.5)
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(WindowBackdrop())
            if model.inspectorOpen {
                Theme.hairline.frame(width: 0.5)
                inspector.frame(width: 320).transition(.move(edge: .trailing))
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 880, minHeight: 560)
        .tint(Theme.accent)
        .clipped()
        .sheet(item: $model.bulk) { BulkSheet(request: $0).environmentObject(model) }
        .sheet(isPresented: $model.bundling) { BundleSheet().environmentObject(model) }
    }

    @ViewBuilder private var content: some View {
        if model.searchActive || !model.query.isEmpty {
            SearchResults(query: $model.query, hits: model.hits, selected: $model.searchIndex).transition(.opacity)
        } else {
            switch model.pane {
            case .inbox: InboxView()
            case .folder(let u):
                if let scan = model.scan(for: u) { ReviewView(scan: scan).id(u) } else { EmptyState(symbol: "folder", title: "Choose a folder.", message: "Add one from the sidebar.") }
            case .allFiles: LibraryView(category: nil)
            case .category(let c): LibraryView(category: c).id(c)
            case .duplicates: DuplicatesView()
            case .history: HistoryView()
            case .rules: RulesView()
            case .ask: AskView()
            case .cleanup: CleanupView()
            case .tidy: TidyView()
            }
        }
    }

    private var inspector: some View {
        VStack(spacing: 0) {
            HStack {
                Text(model.citation != nil && model.citation?.url == model.selection ? L("Where this came from") : L("Why this name")).typo(.heading)
                Spacer()
                IconButton(symbol: "sidebar.trailing", help: "Hide (⌘I)") { withAnimation(Theme.Motion.glide) { model.inspectorOpen = false } }
            }
            .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.s).frame(height: 52)
            Theme.hairline.frame(height: 0.5)
            if let url = model.selection {
                InspectorView(url: url)
            } else {
                EmptyState(symbol: "sparkle.magnifyingglass", title: "Pick a file.", message: "Sift will show where each word in its name came from.")
            }
        }
        .background(SurfaceFill(kind: .panel))
    }
}

/// A material fill that goes solid under Reduce Transparency.
struct SurfaceFill: View {
    let kind: Surface
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body: some View {
        if solid { Color(nsColor: .windowBackgroundColor) } else {
            switch kind {
            case .card: Rectangle().fill(.regularMaterial)
            case .panel: Rectangle().fill(.thickMaterial)
            case .bar: Rectangle().fill(.ultraThinMaterial)
            }
        }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    SidebarRow(pane: .inbox, symbol: "tray", title: "Inbox", count: model.inbox.count, prominent: true)
                    if EngineHub.ask.isAvailable { SidebarRow(pane: .ask, symbol: "questionmark.bubble", title: L("Ask"), count: 0) }

                    header("Sort")
                    ForEach(model.scans) { scan in FolderSidebarRow(scan: scan) }
                    Button { model.chooseFolder() } label: {
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: "plus").font(.system(size: 12, weight: .medium)).frame(width: 20)
                            Text("Add Folder").typo(.body)
                            Spacer()
                        }
                        .foregroundStyle(.secondary).padding(.horizontal, Theme.Space.s).frame(height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if !model.library.isEmpty {
                        header("Library")
                        SidebarRow(pane: .allFiles, symbol: "square.stack", title: "All Files", count: model.library.count)
                        ForEach(model.libraryFolders, id: \.0) { name, n in
                            SidebarRow(pane: .category(name), symbol: Theme.category(name.components(separatedBy: "/").first ?? name).symbol, title: name, count: n)
                        }
                    }

                    Color.clear.frame(height: Theme.Space.l)
                    SidebarRow(pane: .duplicates, symbol: "square.on.square", title: "Duplicates", count: model.duplicates.count)
                    if EngineHub.cleanup.isAvailable { SidebarCount(pane: .cleanup, symbol: "archivebox", title: L("Cleanup")) }
                    if EngineHub.tidy.isAvailable { SidebarCount(pane: .tidy, symbol: "rectangle.3.group", title: L("Tidy")) }
                    SidebarRow(pane: .history, symbol: "clock.arrow.circlepath", title: "History", count: 0)
                    SidebarRow(pane: .rules, symbol: "slider.horizontal.3", title: "Rules", count: 0)
                }
                .padding(.horizontal, Theme.Space.s)
                .padding(.top, 52)
            }
            Theme.hairline.frame(height: 0.5)
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "bolt.fill").font(.system(size: 12)).foregroundStyle(model.settings.autoSort ? Theme.accent : .secondary).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Auto-sort").typo(.name)
                    Text(model.autoSortSubtitle).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .help(model.autoSortDetail)
                Spacer()
                Toggle("Auto-sort", isOn: $model.settings.autoSort).toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            .padding(.horizontal, Theme.Space.l).frame(height: 52)
        }
        .background(WindowBackdrop(material: .sidebar))
    }

    private func header(_ t: String) -> some View {
        Text(t).labelStyle().padding(.horizontal, Theme.Space.s).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xs)
    }
}

private struct FolderSidebarRow: View {
    @ObservedObject var scan: FolderScan
    @EnvironmentObject private var model: AppModel
    var body: some View {
        SidebarRow(pane: .folder(scan.folder), symbol: "folder", title: scan.name,
                   count: scan.phase == .idle ? (scan.fileCount ?? 0) : scan.actionable.count, busy: scan.phase == .scanning)
            .contextMenu {
                Button("Read Again") { model.read(scan) }
                Button("Show in Finder") { NSWorkspace.shared.open(scan.folder) }
                Divider()
                Button("Remove from Sift") { model.removeFolder(scan.folder) }
            }
            .onAppear { if scan.fileCount == nil { scan.refreshCount(settings: model.settings) } }
    }
}

/// Cleanup and Tidy show what Sift last found there.
private struct SidebarCount: View {
    let pane: Pane
    let symbol: String
    let title: String
    @ObservedObject private var cleanup = CleanupState.shared
    @ObservedObject private var tidy = TidyState.shared
    var body: some View {
        SidebarRow(pane: pane, symbol: symbol, title: title, count: pane == .cleanup ? cleanup.fileCount : tidy.groupCount, busy: pane == .cleanup ? cleanup.phase == .looking : tidy.phase == .looking)
    }
}

private struct SidebarRow: View {
    let pane: Pane
    let symbol: String
    let title: String
    let count: Int
    var prominent = false
    var busy = false
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    var body: some View {
        let selected = model.pane == pane && model.query.isEmpty && !model.searchActive
        Button {
            model.query = ""; model.searchActive = false
            model.libraryRule = nil
            model.pane = pane
            model.selection = nil; model.citation = nil; model.picked = []
        } label: {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(selected ? Theme.accent : .secondary).frame(width: 20)
                Text(title).typo(.body).lineLimit(1)
                Spacer()
                if busy {
                    ProgressView().controlSize(.mini)
                } else if count > 0 {
                    if prominent {
                        Text("\(count)").font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 6).frame(minWidth: 18, minHeight: 16).background(Theme.accent, in: Capsule())
                    } else {
                        Text(count.formatted()).typo(.count).foregroundStyle(.secondary).contentTransition(.numericText())
                    }
                }
            }
            .padding(.horizontal, Theme.Space.s).frame(height: 28)
            .background(Color.primary.opacity(selected ? 0.10 : hover ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel(count > 0 ? "\(title), \(count)" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Header

struct Header: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var searchFocus: Bool

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            HeaderTitle().lineLimit(1).layoutPriority(1)
            Spacer(minLength: Theme.Space.s)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                TextField("Search by what it is", text: $model.query)
                    .textFieldStyle(.plain).typo(.body)
                    .focused($searchFocus)
                    .simultaneousGesture(TapGesture().onEnded { withAnimation(Theme.Motion.fade) { model.searchActive = true } })
                    .onChange(of: model.query) { _, q in if !q.isEmpty { model.searchActive = true } }
                    .onKeyPress { press in searchKey(press, query: model.query, hits: model.hits, selected: &model.searchIndex, limit: 40) {} }
                    .onExitCommand { model.query = ""; searchFocus = false }
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain)
                } else {
                    Text("⌘F").typo(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, Theme.Space.s).frame(minWidth: 150, idealWidth: 240, maxWidth: 240).frame(height: 28)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(searchFocus ? Theme.accent : Theme.hairline, lineWidth: searchFocus ? 1.5 : 0.5))
            IconButton(symbol: "sparkle.magnifyingglass", help: "Why this name (⌘I)") { withAnimation(Theme.Motion.glide) { model.inspectorOpen.toggle() } }
        }
        .padding(.leading, Theme.Space.xl).padding(.trailing, Theme.Space.m)
        .frame(height: 52)
        // Focus arriving on its own (a pane change, Tab) must not swap the content for search; a click or ⌘F does.
        .onChange(of: searchFocus) { _, f in if !f, model.query.isEmpty { withAnimation(Theme.Motion.fade) { model.searchActive = false } } }
        .onChange(of: model.query) { _, q in if q.isEmpty && !searchFocus { model.searchActive = false } }
        .onChange(of: model.searchFocus) { _, _ in searchFocus = true; withAnimation(Theme.Motion.fade) { model.searchActive = true } }
    }
}

private struct HeaderTitle: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if model.searchActive || !model.query.isEmpty {
            Text("Search").typo(.heading)
        } else if model.pane == .cleanup {
            CleanupTitle()
        } else if model.pane == .tidy {
            TidyTitle()
        } else if case .folder(let u) = model.pane, let scan = model.scan(for: u) {
            FolderTitle(scan: scan)
        } else {
            let (title, caption) = plain
            Text(title).typo(.heading)
            if !caption.isEmpty { Text(caption).typo(.caption).foregroundStyle(.secondary) }
        }
    }

    private var plain: (String, String) {
        switch model.pane {
        case .inbox: return ("Inbox", model.inbox.isEmpty ? "" : "\(countText(model.inbox.count, "file")) Sift was unsure about")
        case .allFiles: return ("All Files", countText(model.library.count, "file"))
        case .category(let c): return (c, countText(model.library.filter { model.folderName(of: $0) == c }.count, "file"))
        case .duplicates:
            let extra = model.duplicates.reduce(0) { $0 + $1.members.count - 1 }
            let bytes = ByteCountFormatter.string(fromByteCount: Int64(model.duplicates.reduce(0) { $0 + $1.recoverable }), countStyle: .file)
            return ("Duplicates", model.duplicates.isEmpty ? "" : "\(countText(model.duplicates.count, "set")) · \(bytes) to recover")
        case .history: return ("History", "")
        case .rules: return ("Rules", "")
        case .folder(let u): return (u.lastPathComponent, "")
        case .ask: return (L("Ask"), "")
        case .cleanup: return (L("Cleanup"), "")
        case .tidy: return (L("Tidy"), "")
        }
    }
}

private struct FolderTitle: View {
    @ObservedObject var scan: FolderScan
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Text(scan.name).typo(.heading)
        switch scan.phase {
        case .scanning:
            HStack(spacing: Theme.Space.s) {
                ProgressView(value: Double(scan.done), total: Double(max(scan.total, 1))).progressViewStyle(.circular).controlSize(.small).tint(Theme.accent)
                Text("Reading \(scan.done) of \(scan.total)").typo(.caption).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
                Button("Stop") { model.stop(scan) }.buttonStyle(QuietButtonStyle())
            }
        case .ready where !scan.items.isEmpty:
            let n = scan.items.count, c = scan.toCheck
            Text("\(countText(n, "file")) · \(c == 0 ? "all clear" : "\(c) to check")").typo(.caption).foregroundStyle(.secondary)
            IconButton(symbol: "arrow.clockwise", help: "Read again (⌘R)") { model.read(scan) }
        default: EmptyView()
        }
    }
}

// MARK: - Inbox

struct InboxView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if model.inbox.isEmpty {
            EmptyState(symbol: "tray", title: "Nothing needs you.", message: "Files Sift is unsure about will wait here.")
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.inbox) { p in
                        ItemRow(item: ReviewItem(url: p.source, proposal: p, checked: true), mode: .inbox)
                    }
                }
                .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, 76)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: Theme.Space.s) {
                    Text("Sift was not sure about these. Check the name, then file it.").typo(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Leave All Alone") { model.dropFromInbox(model.inbox.map(\.source)) }.buttonStyle(QuietButtonStyle())
                    Button("File \(model.inbox.count)") { model.fileInbox(model.inbox.map(\.source)) }.buttonStyle(PrimaryButtonStyle(large: true))
                }
                .padding(.horizontal, Theme.Space.xl).frame(height: 64).frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
            }
        }
    }
}

// MARK: - Library (All Files and categories)

struct FileRow: View {
    let file: IndexedFile
    var snippet: AttributedString?
    var highlighted = false
    /// The list this row is in, so ⇧-click can extend a selection.
    var order: [URL] = []
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    var body: some View {
        let picked = model.picked.contains(file.url)
        let selected = model.selection == file.url || highlighted || picked
        HStack(spacing: Theme.Space.m) {
            if picked { Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(Theme.accent).transition(.scale.combined(with: .opacity)).accessibilityHidden(true) }
            Thumb(url: file.url, kind: file.analysis.kind)
            VStack(alignment: .leading, spacing: 3) {
                Text(file.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                if let snippet {
                    Text(snippet).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else if file.originalName != file.url.lastPathComponent {
                    Text("was \(file.originalName)").typo(.was).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: Theme.Space.s)
            if hover {
                HStack(spacing: 0) {
                    IconButton(symbol: "sparkle.magnifyingglass", help: "Why this name") { model.selection = file.url; withAnimation(Theme.Motion.glide) { model.inspectorOpen = true } }
                    IconButton(symbol: "folder", help: "Reveal in Finder") { model.reveal(file.url) }
                }
            }
            Text(shortLocation(file.url)).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, Theme.Space.m).frame(minHeight: 56)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(selected ? AnyShapeStyle(Theme.accentSoft) : hover ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear))
        }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Theme.Motion.snap) { hover = h } }
        .onTapGesture(count: 2) { model.open(file.url) }
        .onTapGesture { withAnimation(Theme.Motion.snap) { model.pick(file.url, in: order) }; model.citation = nil }
        .draggable(file.url)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .contextMenu {
            if model.picked.count > 1, picked {
                let urls = order.filter(model.picked.contains)
                Button(L("Rename %d Files…", urls.count)) { model.bulk = BulkRequest(kind: .rename, urls: urls) }
                Button(L("Move %d Files…", urls.count)) { model.bulk = BulkRequest(kind: .move, urls: urls) }
                Button(L("Move %d Files to Trash", urls.count)) { model.bulk = BulkRequest(kind: .trash, urls: urls) }
                Divider()
            }
            Button("Open") { model.open(file.url) }
            Button("Quick Look") { QuickLook.shared.toggle(file.url) }
            Button("Reveal in Finder") { model.reveal(file.url) }
            Button("Why This Name") { model.selection = file.url; withAnimation(Theme.Motion.glide) { model.inspectorOpen = true } }
        }
    }
}

struct LibraryView: View {
    let category: String?
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let rule = category == nil ? model.libraryRule : nil
        let files = model.library.filter { f in
            (category == nil || model.folderName(of: f) == category) && (rule.map { $0.matches(f.analysis, url: f.url, text: f.text) } ?? true)
        }
        VStack(spacing: 0) {
            if rule != nil {
                HStack(spacing: Theme.Space.s) {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(Theme.accent)
                    Text("\(countText(files.count, "file")) matched by a rule").typo(.body)
                    Spacer()
                    Button("Show All") { model.libraryRule = nil }.buttonStyle(QuietButtonStyle())
                }
                .padding(.horizontal, Theme.Space.xl).frame(height: 44)
                .background(Theme.accentSoft)
            }
            if files.isEmpty {
                EmptyState(symbol: "square.stack", title: "Nothing here yet.", message: "Files Sift has named and sorted will be listed here.")
            } else {
                let order = files.map(\.url)
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(files) { FileRow(file: $0, order: order) } }
                        .padding(Theme.Space.m).padding(.bottom, model.picked.count > 1 ? 56 : 0)
                }
                .focusable().focusEffectDisabled()
                .onKeyPress { press in
                    if press.characters == "a", press.modifiers.contains(.command) { model.picked = Set(order); return .handled }
                    if press.key == .escape, !model.picked.isEmpty { model.picked = []; return .handled }
                    return .ignored
                }
                .overlay(alignment: .bottom) { BulkBar(order: order) }
                .animation(Theme.Motion.glide, value: model.picked.count > 1)
            }
        }
    }
}
