import SwiftUI
import AppKit
import SiftCore

/// A bulk action waiting for its preview: rename, move or Trash for the picked files.
struct BulkRequest: Identifiable, Equatable {
    enum Kind { case rename, move, trash }
    let id = UUID()
    let kind: Kind
    let urls: [URL]
    /// Find and replace filled in ahead of time.
    var find = ""
    var with = ""
}

extension AppModel {
    /// ⌘-click toggles, ⇧-click extends from the last pick, a plain click starts over.
    func pick(_ url: URL, in order: [URL]) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if picked.isEmpty, let s = selection, s != url, order.contains(s) { picked.insert(s) }
            if picked.contains(url) { picked.remove(url) } else { picked.insert(url) }
        } else if flags.contains(.shift), let anchor = selection, let a = order.firstIndex(of: anchor), let b = order.firstIndex(of: url) {
            picked.formUnion(order[min(a, b)...max(a, b)])
            return
        } else { picked = [] }
        selection = url
    }
}

/// Rises from the bottom of search results and All Files when two or more files are picked.
struct BulkBar: View {
    let order: [URL]
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let urls = order.filter(model.picked.contains)
        if urls.count >= 2 {
            HStack(spacing: Theme.Space.s) {
                Text(L("%d selected", urls.count)).typo(.name).monospacedDigit()
                Button(L("Select All")) { model.picked = Set(order) }.buttonStyle(.plain).typo(.caption).foregroundStyle(Theme.accent)
                Spacer()
                Button(L("Rename…")) { model.bulk = BulkRequest(kind: .rename, urls: urls) }.buttonStyle(QuietButtonStyle())
                Button(L("Move…")) { model.bulk = BulkRequest(kind: .move, urls: urls) }.buttonStyle(QuietButtonStyle())
                Button(L("Move to Trash")) { model.bulk = BulkRequest(kind: .trash, urls: urls) }.buttonStyle(QuietButtonStyle())
                Button(L("Deselect")) { withAnimation(Theme.Motion.glide) { model.picked = [] } }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, Theme.Space.xl).frame(height: 56).frame(maxWidth: .infinity)
            .barBackground(edge: .top)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain).accessibilityLabel(L("Bulk actions"))
        }
    }
}

struct BulkSheet: View {
    let request: BulkRequest
    @EnvironmentObject private var model: AppModel
    enum Mode: String, CaseIterable { case sift, replace, add }
    @State private var mode: Mode = .sift
    @State private var find = ""
    @State private var with = ""
    @State private var text = ""
    @State private var before = false
    @State private var folder = ""
    @State private var changes: [BulkChange] = []
    @State private var working = false

    private var action: BulkAction {
        switch request.kind {
        case .trash: .trash
        case .move: .move(folder: folder)
        case .rename: mode == .sift ? .siftNames : mode == .replace ? .replace(find: find, with: with) : .add(text: text, before: before)
        }
    }

    var body: some View {
        let going = changes.filter { $0.skip == nil }
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(request.kind == .rename ? L("Rename %@", countText(request.urls.count, "file")) : request.kind == .move ? L("Move %@", countText(request.urls.count, "file")) : L("Move %@ to Trash", countText(request.urls.count, "file"))).typo(.heading)
                switch request.kind {
                case .rename:
                    Picker("", selection: $mode) {
                        Text(L("Sift's names")).tag(Mode.sift); Text(L("Find and replace")).tag(Mode.replace); Text(L("Add text")).tag(Mode.add)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    if mode == .replace {
                        HStack { TextField(L("Find"), text: $find).textFieldStyle(.roundedBorder); TextField(L("Replace with"), text: $with).textFieldStyle(.roundedBorder) }
                    } else if mode == .add {
                        HStack {
                            TextField(L("Text to add"), text: $text).textFieldStyle(.roundedBorder)
                            Picker("", selection: $before) { Text(L("After the name")).tag(false); Text(L("Before the name")).tag(true) }.labelsHidden().fixedSize()
                        }
                    } else { Text(L("Names them again with the template in Settings › Naming.")).typo(.caption).foregroundStyle(.secondary) }
                case .move:
                    HStack {
                        Text(L("Into")).typo(.body)
                        Picker("", selection: $folder) { ForEach(model.knownFolders, id: \.self) { Text($0).tag($0) } }.labelsHidden().fixedSize()
                        Button(L("New Folder…")) { if let n = Prompt.text(title: L("New folder"), message: L("It is created beside the files."), placeholder: "Work/Clients") { folder = n } }.buttonStyle(QuietButtonStyle())
                        if !model.knownFolders.contains(folder), !folder.isEmpty { CategoryChip(name: folder) }
                    }
                case .trash:
                    Text(L("%@ in all. They stay in the Trash until you empty it.", byteText(request.urls.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }))).typo(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(Theme.Space.xl)
            Theme.hairline.frame(height: 0.5)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(changes) { c in
                        HStack(spacing: Theme.Space.m) {
                            Thumb(url: c.url, width: 26, height: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                if request.kind == .rename, c.skip == nil {
                                    Text(c.newName).typo(.name).lineLimit(1).truncationMode(.middle)
                                    Text("was \(c.url.lastPathComponent)").typo(.was).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                } else {
                                    Text(c.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                                    Text(c.skip == nil ? "\(shortLocation(c.url)) → \(c.newLocation)" : shortLocation(c.url)).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer(minLength: Theme.Space.s)
                            if let skip = c.skip { Text(skip).typo(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        .padding(.horizontal, Theme.Space.xl).frame(minHeight: 46)
                        .opacity(c.skip == nil ? 1 : 0.5)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, Theme.Space.s)
            }
            Theme.hairline.frame(height: 0.5)
            HStack {
                Text(going.count < changes.count ? L("%@ will be left as they are. Nothing has moved yet.", countText(changes.count - going.count, "file")) : L("Nothing has moved yet.")).typo(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L("Cancel")) { model.bulk = nil }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(going.isEmpty ? (request.kind == .rename ? L("Rename") : request.kind == .move ? L("Move") : L("Move to Trash"))
                       : request.kind == .rename ? L("Rename %@", countText(going.count, "File")) : request.kind == .move ? L("Move %@", countText(going.count, "File")) : L("Move %@ to Trash", countText(going.count, "File"))) { apply(going) }
                    .buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction).disabled(going.isEmpty || working)
            }
            .padding(.horizontal, Theme.Space.xl).frame(height: 56)
        }
        .frame(width: 560, height: 480)
        .tint(Theme.accent)
        .onAppear { folder = model.knownFolders.first ?? ""; if !request.find.isEmpty { mode = .replace; find = request.find; with = request.with } }
        .task(id: action) {
            try? await Task.sleep(for: .milliseconds(120))
            if Task.isCancelled { return }
            let c = await EngineHub.bulk.preview(action, urls: request.urls, settings: model.settings)
            if !Task.isCancelled { withAnimation(Theme.Motion.fade) { changes = c } }
        }
    }

    private func apply(_ going: [BulkChange]) {
        working = true
        let action = action, kind = request.kind
        Task {
            let r = await EngineHub.bulk.apply(going, action: action, settings: model.settings)
            model.bulk = nil; model.picked = []; model.selection = nil
            await model.refreshHistory(); await model.refreshLibrary()
            if !model.query.isEmpty { let q = model.query; model.query = ""; model.query = q }
            guard let b = r.batch else {
                if let f = r.failures.first { SystemHooks.notify(.init(line1: L("Nothing was changed"), line2: f)) }
                return
            }
            let n = b.moves.count, id = b.id
            SystemHooks.notify(.init(url: kind == .trash ? nil : b.moves.first?.to,
                                     line1: kind == .rename ? L("%@ renamed", countText(n, "file")) : kind == .move ? L("%@ moved", countText(n, "file")) : L("%@ moved to Trash", countText(n, "file")),
                                     line2: r.failures.isEmpty ? (b.moves.first?.to.lastPathComponent ?? "") : L("%@ could not be changed", countText(r.failures.count, "file")),
                                     button: L("Undo")) { AppModel.shared.undo(batch: id, announce: true) }, sound: .filed)
        }
    }
}

// MARK: - Receipt bundles

/// Lets a SIFT_DEBUG run press Create ZIP.
@MainActor final class BundleDraft: ObservableObject {
    static let shared = BundleDraft()
    @Published var create = 0
}

struct BundleSheet: View {
    @EnvironmentObject private var model: AppModel
    @State private var yearly = false
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var month = Calendar.current.component(.month, from: Date())
    @State private var folder: URL?
    @State private var plan: BundlePlan?
    @State private var problem: String?
    @State private var working = false

    private var period: BundlePeriod { yearly ? .year(year) : .month(year: year, month: month) }
    private var periodName: String { yearly ? "\(year)" : "\(Calendar.current.monthSymbols[month - 1]) \(year)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(L("Bundle receipts")).typo(.heading)
                HStack(spacing: Theme.Space.s) {
                    Picker("", selection: $yearly) { Text(L("Month")).tag(false); Text(L("Year")).tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    if !yearly {
                        Picker(L("Month"), selection: $month) { ForEach(1...12, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) } }.labelsHidden().fixedSize()
                    }
                    Picker(L("Year"), selection: $year) { ForEach((year - 5...max(year, Calendar.current.component(.year, from: Date()))).reversed(), id: \.self) { Text(String($0)).tag($0) } }.labelsHidden().fixedSize()
                    Spacer()
                    if model.folders.count > 1 {
                        Picker(L("Folder"), selection: $folder) { ForEach(model.folders, id: \.self) { Text($0.lastPathComponent).tag(Optional($0)) } }.labelsHidden().fixedSize()
                    }
                }
            }
            .padding(Theme.Space.xl)
            Theme.hairline.frame(height: 0.5)
            if let plan, !plan.files.isEmpty {
                HStack(spacing: Theme.Space.m) {
                    GlyphChip(symbol: "doc.zipper", color: .gray, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name).typo(.name)
                        Text(([countText(plan.files.count, "receipt")] + (plan.totals.isEmpty ? [] : [plan.totals.joined(separator: " + ")])).joined(separator: " · ")).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Spacer()
                    Text(shortLocation(plan.folder.appendingPathComponent(plan.name))).typo(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.Space.xl).padding(.vertical, Theme.Space.m)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(plan.files, id: \.self) { u in
                            HStack(spacing: Theme.Space.m) {
                                Thumb(url: u, width: 22, height: 28)
                                Text(u.lastPathComponent).typo(.body).lineLimit(1).truncationMode(.middle)
                                Spacer()
                            }
                            .padding(.horizontal, Theme.Space.xl).frame(minHeight: 36)
                        }
                    }
                }
                Text(L("A summary.csv goes inside: date, sender, amount, currency, file. The originals stay where they are.")).typo(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, Theme.Space.xl).padding(.vertical, Theme.Space.s).fixedSize(horizontal: false, vertical: true)
            } else {
                EmptyState(symbol: "doc.zipper", title: problem == nil ? L("No receipts dated %@.", periodName) : L("Sift could not bundle receipts."), message: problem ?? L("Receipts, bills and invoices Sift has filed are bundled by the date printed on them."))
            }
            Theme.hairline.frame(height: 0.5)
            HStack {
                Text(L("Undo moves the ZIP to the Trash.")).typo(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L("Cancel")) { model.bundling = false }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(L("Create ZIP")) { create() }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction).disabled(plan?.files.isEmpty != false || working)
            }
            .padding(.horizontal, Theme.Space.xl).frame(height: 56)
        }
        .frame(width: 520, height: 460)
        .tint(Theme.accent)
        .onReceive(BundleDraft.shared.$create.dropFirst()) { _ in if plan?.files.isEmpty == false, !working { create() } }
        .onAppear {
            folder = model.folders.first
            // Start on the most recent month that has receipts.
            if let d = model.library.filter({ [.receipt, .bill, .invoice].contains($0.analysis.kind) }).compactMap(\.analysis.date).max() {
                year = Calendar.current.component(.year, from: d); month = Calendar.current.component(.month, from: d)
            }
        }
        .task(id: "\(period)\(folder?.path ?? "")") {
            guard let folder else { return }
            do { let p = try await EngineHub.bundles.plan(period, in: folder); problem = nil; withAnimation(Theme.Motion.fade) { plan = p } }
            catch { plan = nil; problem = error.localizedDescription }
        }
    }

    private func create() {
        guard let plan else { return }
        working = true
        Task {
            do {
                let r = try await EngineHub.bundles.create(plan)
                model.bundling = false
                await model.refreshHistory()
                let id = r.batch
                SystemHooks.notify(.init(url: r.zip, line1: plan.name, line2: L("%@ bundled with a summary", countText(plan.files.count, "receipt")), button: id == nil ? nil : L("Undo")) {
                    if let id { AppModel.shared.undo(batch: id, announce: true) }
                }, sound: .filed)
            } catch { working = false; problem = error.localizedDescription; self.plan = nil }
        }
    }
}

// MARK: - Plain-English rule field

/// What is typed in the plain-English rule field.
@MainActor final class RuleDraft: ObservableObject {
    static let shared = RuleDraft()
    @Published var text = ""
    @Published var submit = 0
    /// SIFT_DEBUG: press Return on an understood rule (adds it).
    @Published var confirm = 0
}

struct PlainRuleField<ByHand: View>: View {
    /// Menu items that start an empty rule of each kind, for when it is quicker to fill in than to describe.
    @ViewBuilder var byHand: ByHand
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var draft = RuleDraft.shared
    private var text: String { get { draft.text } nonmutating set { draft.text = newValue } }
    @State private var outcome: RuleParse?
    @State private var asked = ""
    @State private var parsing = false
    @FocusState private var focus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "plus").typo(.body).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
                TextField(L("Describe a rule, like “anything from Lumen over $500 goes in Work/Big invoices”"), text: $draft.text)
                    .textFieldStyle(.plain).typo(.body).focused($focus)
                    .onSubmit { if case .understood(let p) = outcome, asked == text { add(p) } else { parse() } }
                    .onExitCommand { text = ""; outcome = nil }
                    .accessibilityLabel(L("Describe a rule in plain English"))
                if parsing { ProgressView().controlSize(.small) } else if !text.isEmpty { Text("↩").typo(.caption).foregroundStyle(.tertiary).accessibilityHidden(true) }
                Menu { byHand } label: {
                    Image(systemName: "slider.horizontal.3").typo(.body).foregroundStyle(.secondary).frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .help(L("Build a rule by hand")).accessibilityLabel(L("Build a rule by hand"))
            }
            .padding(.horizontal, Theme.Space.m).frame(minHeight: 44)
            if let outcome {
                Theme.hairline.frame(height: 0.5)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    switch outcome {
                    case .understood(let p):
                        Text(L("Sift understood")).labelStyle()
                        sentence(p)
                        footer(p, primary: L("Add Rule"))
                    case .closest(let p):
                        Text(L("Sift could not turn that into a rule.")).typo(.body)
                        Text(L("Closest")).labelStyle().padding(.top, Theme.Space.xs)
                        sentence(p)
                        footer(p, primary: L("Use This"))
                    case .failed:
                        Text(L("Sift could not turn that into a rule.")).typo(.body)
                        Text(L("Say who it is from, what kind of file it is, or how much it is for, and where it should go.")).typo(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(Theme.Space.l).frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
            }
        }
        .surface(.card, radius: Theme.Radius.card, stroke: !focus)
        .overlay { if focus { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5) } }
        .cardShadow()
        .onChange(of: draft.text) { _, t in if t != asked { withAnimation(Theme.Motion.fade) { outcome = nil } } }
        .onChange(of: draft.submit) { _, _ in parse() }
        .onChange(of: draft.confirm) { _, _ in if case .understood(let p) = outcome { add(p) } }
    }

    private func parse() {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        parsing = true
        Task {
            let r = await EngineHub.rules.parse(s, settings: model.settings)
            parsing = false; asked = text
            withAnimation(Theme.Motion.glide) { outcome = r }
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: { if case .understood(let p) = r { return L("Sift understood: %@", spoken(p)) }; return L("Sift could not turn that into a rule.") }(), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    private func add(_ p: ParsedRule) {
        withAnimation(Theme.Motion.glide) { model.settings.rules.append(EngineHub.rules.rule(from: p)); text = ""; outcome = nil }
    }

    private func pill(_ s: String, value: Bool = false) -> some View {
        Text(s).typo(.name).padding(.horizontal, 8).frame(height: 24)
            .background(value ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(Color.primary.opacity(0.07)), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).fixedSize()
    }
    private func word(_ s: String) -> some View { Text(s).typo(.body).foregroundStyle(.secondary).fixedSize().frame(height: 24) }

    private func subject(_ s: Rule.Subject, ignore: Bool) -> String {
        switch s {
        case .from: ignore ? "from" : "sender is"
        case .kind: ignore ? "of kind" : "kind is"
        case .category: "category is"
        case .inFolder: "in"
        case .olderThanDays: "older than (days)"
        default: s.label.lowercased()
        }
    }

    private func spoken(_ p: ParsedRule) -> String {
        let r = p.rule
        switch r.section {
        case .names: return "Call \(r.value) \({ if case .callAs(let s) = r.action { return s }; return "" }())"
        case .ignore: return "Never \(r.action == .neverRename ? "rename" : "touch") files \(subject(r.subject, ignore: true)) \(r.value)"
        case .routes:
            let conditions = ([RuleCondition(subject: r.subject, value: r.value)] + p.also).map { "\(subject($0.subject, ignore: false)) \($0.value)" }.joined(separator: " and ")
            return "When \(conditions) \(r.action == .moveToTrash ? "move to Trash" : "file under \(r.folder)")"
        }
    }

    @ViewBuilder private func sentence(_ p: ParsedRule) -> some View {
        let r = p.rule
        FlowLayout(spacing: 6, lineSpacing: 6) {
            switch r.section {
            case .names:
                word("Call"); pill(r.value, value: true)
                Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(height: 24)
                if case .callAs(let s) = r.action { pill(s, value: true) }
            case .ignore:
                word("Never"); pill(r.action == .neverRename ? "rename" : "touch"); word("files"); pill(subject(r.subject, ignore: true)); pill(r.value, value: true)
            case .routes:
                word("When"); pill(subject(r.subject, ignore: false)); pill(r.value, value: true)
                ForEach(p.also, id: \.self) { c in word("and"); pill(subject(c.subject, ignore: false)); pill(c.value, value: true) }
                if r.action == .moveToTrash { pill("move to Trash") } else { pill("file under"); pill(r.folder, value: true) }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken(p))
    }

    private func footer(_ p: ParsedRule, primary: String) -> some View {
        let n = EngineHub.rules.matchCount(p, in: model.library)
        return HStack(spacing: Theme.Space.s) {
            Text(L("Matches %@ Sift has read.", countText(n, "file"))).typo(.caption).foregroundStyle(.tertiary)
            if p.modelAssisted { Text(L("Read with the Sift Model.")).typo(.caption).foregroundStyle(.tertiary) }
            Spacer()
            Button(L("Edit")) { withAnimation(Theme.Motion.glide) { model.settings.rules.append({ var r = EngineHub.rules.rule(from: p); r.enabled = false; return r }()); text = ""; outcome = nil } }
                .buttonStyle(QuietButtonStyle()).help(L("Adds it switched off, so you can change it first."))
            Button(primary) { add(p) }.buttonStyle(PrimaryButtonStyle())
        }
        .padding(.top, Theme.Space.xs)
    }
}
