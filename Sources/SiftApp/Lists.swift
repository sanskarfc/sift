import SwiftUI
import AppKit
import SiftCore

// MARK: - Search

struct SearchChip: Hashable, Identifiable {
    enum Kind: Hashable { case sender(String), kind(DocKind), month(Int, Int?), year(Int), category(String) }
    var id: String { word }
    let label: String
    let word: String
    let kind: Kind

    func matches(_ f: IndexedFile) -> Bool {
        let a = f.analysis
        let cal = Calendar.current
        switch kind {
        case .sender(let s): return (a.who ?? "").localizedCaseInsensitiveContains(s)
        case .kind(let k): return a.kind == k
        case .category(let c): return MainActor.assumeIsolated { AppModel.shared.folderName(of: f) } == c
        case .year(let y): return a.date.map { cal.component(.year, from: $0) == y } ?? false
        case .month(let m, let y): return a.date.map { cal.component(.month, from: $0) == m && (y == nil || cal.component(.year, from: $0) == y) } ?? false
        }
    }

    /// Turns recognised words in a query into filters.
    static func parse(_ query: String, library: [IndexedFile]) -> [SearchChip] {
        var out: [SearchChip] = []
        let words = query.lowercased().split(separator: " ").map(String.init)
        let months = Calendar.current.monthSymbols.map { $0.lowercased() }
        let year = words.compactMap { w -> Int? in w.count == 4 ? Int(w).flatMap { (1990...2100).contains($0) ? $0 : nil } : nil }.first
        let (senders, categories) = MainActor.assumeIsolated { () -> (Set<String>, Set<String>) in
            let m = AppModel.shared
            return (library.count == m.library.count ? m.librarySenders : Set(library.compactMap(\.analysis.who)), Set(m.libraryFolders.map(\.0)))
        }
        var usedYear = false
        for w in words where w.count >= 3 {
            if let m = months.firstIndex(where: { $0 == w || $0.prefix(3) == w }) {
                usedYear = year != nil
                out.append(SearchChip(label: Calendar.current.shortMonthSymbols[m] + (year.map { " \($0)" } ?? ""), word: w, kind: .month(m + 1, year)))
            } else if let k = DocKind.allCases.first(where: { let l = $0.label.lowercased(); return l == w || l + "s" == w || $0.rawValue.lowercased() == w }), k != .other {
                out.append(SearchChip(label: k.label, word: w, kind: .kind(k)))
            } else if let c = categories.first(where: { $0.lowercased() == w }) {
                out.append(SearchChip(label: c, word: w, kind: .category(c)))
            } else if let s = senders.first(where: { $0.lowercased().split(separator: " ").contains(Substring(w)) }) {
                if !out.contains(where: { $0.kind == .sender(s) }) { out.append(SearchChip(label: "From: \(s)", word: w, kind: .sender(s))) }
            }
        }
        if let year, !usedYear { out.append(SearchChip(label: "\(year)", word: "\(year)", kind: .year(year))) }
        return out
    }
}

/// Keyword matches first, then meaning-only matches, after the query's own filters are applied.
@MainActor func searchOrder(_ query: String, _ hits: [SearchHit], limit: Int) -> (best: [SearchHit], related: [SearchHit]) {
    let hard = SearchChip.parse(query, library: AppModel.shared.library).filter { if case .sender = $0.kind { return false }; return true }
    var list = hits
    let narrowed = list.filter { h in hard.allSatisfy { $0.matches(h.file) } }
    if !narrowed.isEmpty { list = narrowed }
    list = Array(list.prefix(limit))
    return (list.filter { !$0.isRelated }, list.filter(\.isRelated))
}

struct SearchResults: View {
    @Binding var query: String
    let hits: [SearchHit]
    @Binding var selected: Int
    var compact = false
    var limit = 40
    @EnvironmentObject private var model: AppModel

    @ObservedObject private var betterSearch = BetterSearchUI.shared

    private var chips: [SearchChip] { SearchChip.parse(query, library: model.library) }

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        VStack(spacing: 0) {
            if let reading = model.scans.first(where: { $0.phase == .scanning }) {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: Double(reading.done), total: Double(max(reading.total, 1))).progressViewStyle(.linear).tint(Theme.accent).scaleEffect(y: 0.5)
                    Text("Still reading \(countText(max(reading.total - reading.done, 0), "file")). Results may be incomplete.").typo(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s)
            }
            if q.isEmpty { suggestions } else {
                let r = searchOrder(query, hits, limit: limit)
                if let caption = betterSearch.preparingCaption(query: q) {
                    Text(caption).typo(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Theme.Space.xl).padding(.top, Theme.Space.s)
                }
                askRow
                if r.best.isEmpty && r.related.isEmpty {
                    VStack(spacing: Theme.Space.s) {
                        Text("Nothing matches “\(q)”.").font(compact ? Theme.Typo.heading : Theme.Typo.title)
                        if let unread = model.scans.first(where: { $0.phase == .idle && ($0.fileCount ?? 0) > 0 }), !compact {
                            Text("Sift has not read \(unread.name) yet.").typo(.body).foregroundStyle(.secondary)
                            Button("Read \(unread.name)") { model.query = ""; model.searchActive = false; model.pane = .folder(unread.folder); model.read(unread) }
                                .buttonStyle(QuietButtonStyle()).padding(.top, Theme.Space.xs)
                        } else {
                            Text("Search covers every file Sift has named.").typo(.body).foregroundStyle(.secondary)
                        }
                        BetterSearchNudge(query: q, servedNothing: true).frame(maxWidth: 460)
                    }
                    .padding(Theme.Space.xl).frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
                } else {
                    list(r.best, r.related)
                }
            }
        }
        .animation(Theme.Motion.fade, value: hits.map(\.id))
        .onChange(of: query) { _, _ in selected = 0 }
    }

    /// A query that reads as a question is offered to Ask first.
    @ViewBuilder private var askRow: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        if EngineHub.ask.isAvailable, looksLikeQuestion(q) {
            Button { CommandBar.shared.hide(); model.ask(q) } label: {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "questionmark.bubble").glyph(.body).foregroundStyle(Theme.accent).frame(width: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Ask “%@”", q)).typo(.name).lineLimit(1)
                        Text(L("Sift answers from your files and shows where the answer came from.")).typo(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, Theme.Space.m).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(HoverRowStyle()).padding(.horizontal, compact ? Theme.Space.s : Theme.Space.m).padding(.top, Theme.Space.s)
        }
    }

    private func list(_ best: [SearchHit], _ related: [SearchHit]) -> some View {
        let terms = query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 1 }
        let order = (best + related).map(\.file.url)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(chips) { chip in
                            Button { remove(chip) } label: {
                                HStack(spacing: 5) {
                                    Text(chip.label).typo(.caption)
                                    Image(systemName: "xmark").glyph(.chevron).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 9).frame(height: 24)
                                .background(Theme.accentSoft, in: Capsule())
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help("Remove this filter")
                        }
                        filterMenu
                    }
                    .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.s)
                    Text(summary(best.isEmpty ? related : best)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                        .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                    ForEach(Array(best.enumerated()), id: \.element.id) { i, h in
                        FileRow(file: h.file, snippet: highlight(h.snippet, terms), highlighted: i == selected, order: order).id(i)
                    }
                    if related.isEmpty { BetterSearchNudge(query: query, servedNothing: true) }
                    if !related.isEmpty {
                        HStack(spacing: Theme.Space.s) {
                            Text("Related").labelStyle()
                            Theme.hairline.frame(height: 0.5)
                        }
                        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xs)
                        ForEach(Array(related.enumerated()), id: \.element.id) { i, h in
                            FileRow(file: h.file, snippet: highlight(h.snippet, terms), highlighted: best.count + i == selected, order: order).id(best.count + i).opacity(0.85)
                        }
                    }
                }
                .padding(compact ? Theme.Space.s : Theme.Space.m).padding(.bottom, model.picked.count > 1 ? 56 : 0)
            }
            .onChange(of: selected) { _, i in proxy.scrollTo(i) }
            .overlay(alignment: .bottom) { BulkBar(order: order) }
            .animation(Theme.Motion.glide, value: model.picked.count > 1)
        }
    }

    private var filterMenu: some View {
        Menu {
            Menu("Kind") {
                ForEach([DocKind.invoice, .receipt, .bill, .statement, .payslip, .ticket, .boardingPass, .booking, .contract, .letter, .screenshot, .photo], id: \.self) { k in
                    Button(k.label) { add(k.label.lowercased().split(separator: " ").first.map(String.init) ?? k.rawValue) }
                }
            }
            Menu("Folder") {
                ForEach(model.libraryFolders.map(\.0), id: \.self) { c in Button(c) { add(c.lowercased()) } }
            }
            Menu("From") {
                ForEach(Array(Set(model.library.compactMap(\.analysis.who))).sorted().prefix(20), id: \.self) { w in
                    Button(w) { add(w.lowercased().split(separator: " ").first.map(String.init) ?? w) }
                }
            }
            Menu("When") {
                let now = Date()
                Button("This month") { add(Format.date(now, format: "MMMM").lowercased()) }
                Button("Last month") { add(Format.date(Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now, format: "MMMM").lowercased()) }
                Button("This year") { add(Format.date(now, format: "yyyy")) }
                Button("Last year") { add(String((Int(Format.date(now, format: "yyyy")) ?? 2026) - 1)) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus").glyph(.chevron)
                Text("Filter").typo(.caption)
            }
            .foregroundStyle(.secondary).padding(.horizontal, 9).frame(height: 24)
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }

    private func add(_ word: String) {
        guard !query.lowercased().split(separator: " ").contains(Substring(word)) else { return }
        query = (query.trimmingCharacters(in: .whitespaces) + " " + word).trimmingCharacters(in: .whitespaces)
    }

    private var suggestions: some View {
        let recent = Array(model.library.prefix(compact ? 5 : 8))
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if recent.isEmpty {
                    Text("Search finds files by what they are, once Sift has named them.").typo(.body).foregroundStyle(.secondary)
                        .padding(Theme.Space.xl).frame(maxWidth: .infinity)
                } else {
                    let tries = examples
                    if !tries.isEmpty {
                        Text("Try").labelStyle().padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.s)
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(tries, id: \.self) { t in
                                Button(t) { query = t }.buttonStyle(QuietButtonStyle())
                            }
                        }
                        .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.l)
                    }
                    Text("Recent").labelStyle().padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                    ForEach(Array(recent.enumerated()), id: \.element.id) { i, f in FileRow(file: f, highlighted: i == selected) }
                }
            }
            .padding(compact ? Theme.Space.s : Theme.Space.m).padding(.top, Theme.Space.s)
        }
    }

    private var examples: [String] {
        var out: [String] = []
        let lib = model.library
        if let f = lib.first(where: { $0.analysis.who != nil && $0.analysis.kind.nameWord != "" }), let who = f.analysis.who {
            out.append("\(who.split(separator: " ").first.map(String.init) ?? who) \(f.analysis.kind.label.lowercased())".lowercased())
        }
        if let f = lib.first(where: { $0.analysis.place != nil }), let p = f.analysis.place { out.append("trip to \(p)") }
        if let f = lib.first(where: { $0.analysis.date != nil && $0.analysis.category == "Finance" }), let d = f.analysis.date {
            out.append("finance \(Format.date(d, format: "MMMM").lowercased())")
        }
        if lib.contains(where: { $0.analysis.kind == .screenshot }) { out.append("screenshots") }
        return Array(out.prefix(3))
    }

    private func remove(_ chip: SearchChip) {
        query = query.split(separator: " ").filter { $0.lowercased() != chip.word }.joined(separator: " ")
    }

    private func summary(_ hits: [SearchHit]) -> String {
        var totals: [String: Double] = [:]
        var all = !hits.isEmpty
        for h in hits {
            guard let s = h.file.analysis.amount, let m = Parse.amount(in: s) else { all = false; break }
            let symbol = String(m.display.prefix { !$0.isNumber })
            totals[symbol, default: 0] += m.number
        }
        var s = countText(hits.count, "file")
        if all, !totals.isEmpty {
            s += " · " + totals.sorted { $0.value > $1.value }.map { Format.money($0.value, symbol: $0.key.trimmingCharacters(in: .whitespaces)) }.joined(separator: " + ") + " total"
        }
        return s
    }

    private func highlight(_ snippet: String, _ terms: [String]) -> AttributedString {
        var a = AttributedString(snippet)
        for t in terms {
            var from = a.startIndex
            while from < a.endIndex, let r = a[from...].range(of: t, options: .caseInsensitive) {
                a[r].foregroundColor = Theme.accent
                a[r].font = Theme.Typo.caption.weight(.semibold)
                from = r.upperBound
            }
        }
        return a
    }
}

/// Arrow keys, Return and ⌘Return for a search field, shared by the toolbar field and the global panel.
@MainActor func searchKey(_ press: KeyPress, query: String, hits: [SearchHit], selected: inout Int, limit: Int, close: () -> Void) -> KeyPress.Result {
    let model = AppModel.shared
    let r = searchOrder(query, hits, limit: limit)
    let urls: [URL] = query.trimmingCharacters(in: .whitespaces).isEmpty ? model.library.prefix(8).map(\.url) : (r.best + r.related).map(\.file.url)
    switch press.key {
    case .downArrow: selected = min(selected + 1, max(urls.count - 1, 0)); return .handled
    case .upArrow: selected = max(selected - 1, 0); return .handled
    case .return:
        guard urls.indices.contains(selected) else { return .ignored }
        if press.modifiers.contains(.command) { model.reveal(urls[selected]) } else { model.open(urls[selected]) }
        close()
        return .handled
    default: return .ignored
    }
}

// MARK: - History

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var open: Set<UUID> = []
    /// Keyboard position: "b:<batch>" or "m:<move>".
    @State private var cursor: String?
    @FocusState private var listFocus: Bool

    /// Every row a key can land on, top to bottom.
    private var order: [(id: String, batch: Batch, move: Move?)] {
        model.history.flatMap { b in [("b:\(b.id)", b, nil as Move?)] + (open.contains(b.id) ? b.moves.map { ("m:\($0.id)", b, $0 as Move?) } : []) }
    }

    private func keys(_ press: KeyPress) -> KeyPress.Result {
        let all = order
        guard !all.isEmpty else { return .ignored }
        let i = all.firstIndex { $0.id == cursor }
        // The Delete key arrives as U+007F, which is not always matched as `.delete`.
        if press.characters == "\u{7F}" || press.characters == "\u{08}" {
            guard let i else { return .ignored }
            if let m = all[i].move { if !m.undone { model.putBack(m) } }
            else if all[i].batch.isUndone { model.redo(batch: all[i].batch.id) } else { model.undo(batch: all[i].batch.id) }
            return .handled
        }
        switch press.key {
        case .downArrow: cursor = all[i.map { min($0 + 1, all.count - 1) } ?? 0].id; return .handled
        case .upArrow: cursor = all[i.map { max($0 - 1, 0) } ?? 0].id; return .handled
        case .rightArrow: if let i, all[i].move == nil { withAnimation(Theme.Motion.glide) { _ = open.insert(all[i].batch.id) } }; return .handled
        case .leftArrow:
            if let i { withAnimation(Theme.Motion.glide) { _ = open.remove(all[i].batch.id) }; cursor = "b:\(all[i].batch.id)" }
            return .handled
        case .return:
            if let i, all[i].move == nil { withAnimation(Theme.Motion.glide) { if open.contains(all[i].batch.id) { open.remove(all[i].batch.id) } else { open.insert(all[i].batch.id) } } }
            return .handled
        case .space:
            if let i, let m = all[i].move { QuickLook.shared.toggle(m.undone ? m.from : m.to) }
            return .handled
        case .delete:
            guard let i else { return .ignored }
            if let m = all[i].move { if !m.undone { model.putBack(m) } }
            else if all[i].batch.isUndone { model.redo(batch: all[i].batch.id) } else { model.undo(batch: all[i].batch.id) }
            return .handled
        default: return .ignored
        }
    }

    var body: some View {
        if model.history.isEmpty {
            EmptyState(symbol: "clock.arrow.circlepath", title: "No changes yet.", message: "Everything Sift does is listed here, and can be undone.")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Space.s) {
                    ForEach(days, id: \.0) { day, batches in
                        Text(day).labelStyle().padding(.top, Theme.Space.m).padding(.leading, Theme.Space.xs)
                        ForEach(batches) { b in card(b) }
                    }
                }
                .padding(Theme.Space.xl)
                .readingColumn(alignment: .center)
            }
            .focusable().focusEffectDisabled().focused($listFocus)
            .onKeyPress { keys($0) }
            .onAppear { listFocus = true; if open.isEmpty, let first = model.history.first, first.moves.count <= 12 { open.insert(first.id) } }
        }
    }

    private var days: [(String, [Batch])] {
        let cal = Calendar.current
        var out: [(String, [Batch])] = []
        for b in model.history {
            let label = cal.isDateInToday(b.date) ? "Today" : cal.isDateInYesterday(b.date) ? "Yesterday" : b.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
            if out.last?.0 == label { out[out.count - 1].1.append(b) } else { out.append((label, [b])) }
        }
        return out
    }

    /// "Finance 3 · Travel 2", in the words the rest of the app uses for each move: a ZIP Sift made is Created, not Renamed.
    private func summary(_ b: Batch) -> String {
        var order: [String] = [], counts: [String: Int] = [:]
        for m in b.moves { let l = m.toTrash ? "Trash" : m.label; if counts[l] == nil { order.append(l) }; counts[l, default: 0] += 1 }
        return order.map { "\($0) \(counts[$0] ?? 0)" }.joined(separator: " · ")
    }

    private func title(_ b: Batch) -> String {
        let n = countText(b.moves.count, "file")
        switch b.origin {
        case .manual: return "Sorted \(n) from \(b.sourceName)"
        case .auto: return "Auto-sorted \(n)"
        case .finder: return "Sorted \(n) from Finder"
        case .cli: return "An agent sorted \(n) from \(b.sourceName)"
        case .duplicates: return "Duplicates cleaned · \(n) to Trash"
        case .agent: return "An agent sorted \(n) from \(b.sourceName)"
        case .shortcut: return "A shortcut sorted \(n)"
        case .tidy: return "Tidied \(n)"
        case .cleanup: return "Cleaned up \(n)"
        case .bundle: return "Bundled \(n)"
        case .cardImport: return "Imported \(n) from a card"
        }
    }

    private func card(_ b: Batch) -> some View {
        let expanded = open.contains(b.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Text(b.date.formatted(date: .omitted, time: .shortened)).typo(.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 62, alignment: .leading).padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if b.origin == .auto { Image(systemName: "bolt.fill").glyph(.mark).foregroundStyle(Theme.accent) }
                        if b.origin == .cli { Image(systemName: "terminal").glyph(.mark).foregroundStyle(Theme.accent).help("Done through the sift command or an MCP agent") }
                        Text(title(b)).typo(.name).strikethrough(b.isUndone, color: .secondary).foregroundStyle(b.isUndone ? .secondary : .primary)
                    }
                    if b.origin != .duplicates {
                        Text(summary(b)).typo(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if b.isUndone {
                    Text("Undone").typo(.caption).foregroundStyle(.secondary)
                    Button("Redo") { model.redo(batch: b.id) }.buttonStyle(QuietButtonStyle())
                } else {
                    Button("Undo") { model.undo(batch: b.id) }.buttonStyle(QuietButtonStyle())
                }
                Image(systemName: "chevron.right").glyph(.mark).foregroundStyle(.tertiary).rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 16, height: 28).accessibilityHidden(true)
            }
            .padding(Theme.Space.m)
            .background { if cursor == "b:\(b.id)" { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(Theme.accentSoft).padding(Theme.Space.xs) } }
            .contentShape(Rectangle())
            .onTapGesture { cursor = "b:\(b.id)"; listFocus = true; withAnimation(Theme.Motion.glide) { if expanded { open.remove(b.id) } else { open.insert(b.id) } } }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(title(b)), \(b.date.formatted(date: .omitted, time: .shortened))\(b.isUndone ? ", undone" : "")")
            if expanded {
                Theme.hairline.frame(height: 0.5)
                VStack(spacing: 0) {
                    ForEach(b.moves) { m in
                        HistoryMoveRow(move: m, selected: cursor == "m:\(m.id)") { cursor = "m:\(m.id)"; listFocus = true }
                    }
                }
                .padding(.vertical, Theme.Space.xs)
                .transition(.opacity)
            }
        }
        .surface(.card, radius: Theme.Radius.card)
        .cardShadow()
    }
}

/// One file in a batch. Its Put Back appears when the row is pointed at or selected, so a long batch reads as a list of files, not a column of buttons.
private struct HistoryMoveRow: View {
    let move: Move
    let selected: Bool
    let select: () -> Void
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    var body: some View {
        let m = move
        let here = m.undone ? m.from : m.to
        let name = m.toTrash ? m.from.lastPathComponent : m.to.lastPathComponent
        let trail = m.toTrash ? "\(shortLocation(m.from).split(separator: "/").last.map(String.init) ?? "") → Trash"
            : "was \(m.from.lastPathComponent) · \(m.from.deletingLastPathComponent().lastPathComponent) → \(shortLocation(m.to))"
        HStack(spacing: Theme.Space.m) {
            Thumb(url: here, kind: m.analysis.kind, width: 26, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).typo(.body).lineLimit(1).truncationMode(.middle).foregroundStyle(m.undone ? .secondary : .primary)
                Text(trail).typo(.was).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if let p = m.problem { Text(p).typo(.caption).foregroundStyle(Theme.warn).lineLimit(1) }
            if m.undone {
                Text("Put back").typo(.caption).foregroundStyle(.tertiary)
            } else if hover || selected {
                Button("Put Back") { model.putBack(m) }.buttonStyle(QuietButtonStyle()).transition(.opacity)
            }
        }
        .padding(.horizontal, Theme.Space.m).frame(minHeight: 46)
        .background { if selected || hover { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(selected ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(Color.primary.opacity(0.05))).padding(.horizontal, Theme.Space.xs) } }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(Theme.Motion.fade) { hover = h } }
        .onTapGesture(perform: select)
        .contextMenu {
            if !m.undone { Button("Put Back") { model.putBack(m) } }
            Button("Quick Look") { QuickLook.shared.toggle(here) }
            Button("Reveal in Finder") { model.reveal(here) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name). \(trail.replacingOccurrences(of: "→", with: "to"))\(m.undone ? ". Put back" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Put Back") { if !m.undone { model.putBack(m) } }
        .accessibilityAction(named: "Reveal in Finder") { model.reveal(here) }
    }
}

// MARK: - Duplicates

struct DuplicatesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var focused: String?
    @State private var cursor: URL?
    @FocusState private var listFocus: Bool
    /// Where the extras go this time; starts from Settings › Folders.
    @State private var toTrash = AppModel.shared.settings.sorting.duplicatesAction == "trash"

    var body: some View {
        Group {
            if let id = model.lastTrash, model.duplicates.isEmpty, let b = model.history.first(where: { $0.id == id }), !b.isUndone {
                VStack(spacing: Theme.Space.l) {
                    Text("\(b.moves.count)").typo(.bigNumber)
                    let trashed = b.moves.first?.toTrash == true
                    Text("\("copy".plural(b.moves.count).replacingOccurrences(of: "copys", with: "copies")) moved to \(trashed ? "Trash" : "Duplicates")").typo(.heading)
                    Text(trashed ? "They stay in the Trash until you empty it." : "They are in a Duplicates folder beside the ones Sift kept.").typo(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Undo") { model.undo(batch: id) }.buttonStyle(QuietButtonStyle())
                        Button("Done") { model.lastTrash = nil }.buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(Theme.Space.xxl).frame(width: 420).surface(.card, radius: Theme.Radius.sheet).cardShadow()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !model.duplicatesScanned {
                EmptyState(symbol: "square.on.square", title: "Looking for copies.", message: "Sift compares files byte for byte, then looks for the same picture or document saved twice.") { ProgressView().controlSize(.small) }
            } else if model.duplicates.isEmpty {
                EmptyState(symbol: "square.on.square", title: "No duplicates.", message: "Sift checks as it reads.")
            } else {
                list
            }
        }
        .onAppear { model.findDuplicates() }
    }

    private var list: some View {
        let extra = model.duplicates.reduce(0) { $0 + $1.members.count - 1 }
        return ScrollView {
            LazyVStack(spacing: Theme.Space.m) {
                ForEach(model.duplicates) { set in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: Theme.Space.s) {
                            Text(set.kind == .identical ? "Identical · \(set.members.count) copies" : "Same content · \(set.members.count) versions").typo(.name)
                            if set.kind == .similar {
                                Text("Not byte for byte. Compare before you choose.").typo(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Compare") { compare(set) }.buttonStyle(QuietButtonStyle()).help("Look at them side by side (Space)")
                            Button("Keep Both") {
                                model.prefs.keptBoth.append(set.id)
                                withAnimation(Theme.Motion.glide) { model.duplicates.removeAll { $0.id == set.id } }
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                        ForEach(Array(set.members.enumerated()), id: \.element.url) { i, m in
                            let keep = i == set.keep
                            HStack(spacing: Theme.Space.m) {
                                Image(systemName: keep ? "largecircle.fill.circle" : "circle").glyph(.control).foregroundStyle(keep ? Theme.accent : .secondary).frame(width: 28, height: 28)
                                Thumb(url: m.url, width: 26, height: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.url.lastPathComponent).font(keep ? Theme.Typo.name : Theme.Typo.body).lineLimit(1).truncationMode(.middle)
                                    Text(meta(m)).typo(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let px = m.pixelSize { Text("\(Int(px.width)) × \(Int(px.height))").typo(.caption).foregroundStyle(.secondary).monospacedDigit() }
                                Text(keep ? "Keep" : toTrash ? "To Trash" : "To Duplicates").typo(.caption).foregroundStyle(keep ? Theme.accent : .secondary).frame(width: 84, alignment: .trailing)
                            }
                            .padding(.horizontal, Theme.Space.s).frame(minHeight: 48)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                focused = set.id; cursor = m.url
                                if let k = model.duplicates.firstIndex(where: { $0.id == set.id }) { withAnimation(Theme.Motion.snap) { model.duplicates[k].keep = i } }
                            }
                            .contextMenu {
                                Button("Quick Look") { QuickLook.shared.show([m.url]) }
                                Button("Reveal in Finder") { model.reveal(m.url) }
                            }
                            .background { if cursor == m.url { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(Theme.accentSoft).padding(.horizontal, Theme.Space.xs) } }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(m.url.lastPathComponent), \(meta(m)), \(keep ? "kept" : toTrash ? "goes to Trash" : "goes to Duplicates")")
                            .accessibilityAddTraits(keep ? [.isSelected, .isButton] : .isButton)
                            .accessibilityAction(named: "Keep This One") { if let k = model.duplicates.firstIndex(where: { $0.id == set.id }) { model.duplicates[k].keep = i } }
                        }
                        Color.clear.frame(height: Theme.Space.xs)
                    }
                    .surface(.card, radius: Theme.Radius.card).cardShadow()
                    .overlay { if focused == set.id { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1) } }
                }
            }
            .padding(Theme.Space.xl).padding(.bottom, 64)
            .readingColumn(alignment: .center)
        }
        .focusable().focusEffectDisabled().focused($listFocus)
        .onAppear { listFocus = true }
        .onKeyPress { press in
            // ↑ ↓ walk every copy; Return keeps the one under the cursor; Space compares its set.
            let all = model.duplicates.flatMap { set in set.members.indices.map { (set: set.id, index: $0, url: set.members[$0].url) } }
            guard !all.isEmpty else { return .ignored }
            let i = all.firstIndex { $0.url == cursor }
            func go(_ n: Int) { cursor = all[n].url; focused = all[n].set }
            switch press.key {
            case .downArrow: go(i.map { min($0 + 1, all.count - 1) } ?? 0); return .handled
            case .upArrow: go(i.map { max($0 - 1, 0) } ?? 0); return .handled
            case .return:
                guard press.modifiers.isEmpty, let i, let k = model.duplicates.firstIndex(where: { $0.id == all[i].set }) else { return .ignored }
                withAnimation(Theme.Motion.snap) { model.duplicates[k].keep = all[i].index }
                return .handled
            case .space:
                if let set = model.duplicates.first(where: { $0.id == focused }) ?? model.duplicates.first { compare(set) }
                return .handled
            default: return .ignored
            }
        }
        .overlay(alignment: .bottom) {
            ActionBar(column: Theme.Layout.column) {
                BarStatus(title: "\(countText(extra, "copy").replacingOccurrences(of: "copys", with: "copies")) in \(countText(model.duplicates.count, "set"))",
                          detail: toTrash ? "To the Trash. Nothing is deleted." : "To a Duplicates folder beside the kept file.")
            } trailing: {
                Picker("Where the copies go", selection: $toTrash) {
                    Text("Duplicates").tag(false)
                    Text("Trash").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().help("Choose where the copies go")
                Button("Keep All") { withAnimation(Theme.Motion.glide) { model.prefs.keptBoth += model.duplicates.map(\.id); model.duplicates = [] } }.buttonStyle(QuietButtonStyle())
                Button("Move \(extra) \(extra == 1 ? "Copy" : "Copies")") { model.moveDuplicates(toTrash: toTrash) }
                    .buttonStyle(PrimaryButtonStyle(large: true)).keyboardShortcut(.return, modifiers: .command).disabled(extra == 0)
            }
        }
    }

    private func compare(_ set: DuplicateSet) {
        focused = set.id
        CompareWindow.shared.show(set)
    }

    private func meta(_ m: DuplicateSet.Member) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(m.size), countStyle: .file)
        let date = m.created.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? ""
        return [shortLocation(m.url), size, date, m.sortedBySift ? "sorted by Sift" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Side-by-side look at the members of a duplicate set.
@MainActor
final class CompareWindow {
    static let shared = CompareWindow()
    private var window: NSWindow?

    func show(_ set: DuplicateSet) {
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: min(CGFloat(set.members.count) * 340 + 40, 1060), height: 520),
                        styleMask: [.titled, .closable, .fullSizeContentView, .utilityWindow], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true; w.title = "Compare"
        w.isReleasedWhenClosed = false
        w.contentView = hosting(CompareView(set: set).modifier(SurfaceModifier(kind: .panel, shape: Rectangle(), stroke: false)).tint(Theme.accent))
        w.center()
        window?.close(); window = w
        w.makeKeyAndOrderFront(nil)
    }

    var windowNumber: Int? { window?.isVisible == true ? window?.windowNumber : nil }
}

private struct CompareView: View {
    let set: DuplicateSet
    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.l) {
            ForEach(Array(set.members.enumerated()), id: \.element.url) { i, m in
                VStack(spacing: Theme.Space.s) {
                    EvidencePage(url: m.url, evidence: [], maxPixel: 1000).frame(maxHeight: .infinity)
                    Text(m.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                    Text([shortLocation(m.url), ByteCountFormatter.string(fromByteCount: Int64(m.size), countStyle: .file),
                          m.pixelSize.map { "\(Int($0.width)) × \(Int($0.height))" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .typo(.caption).foregroundStyle(.secondary)
                    Text(i == set.keep ? "Sift would keep this one" : " ").typo(.caption).foregroundStyle(Theme.accent)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(Theme.Space.xl).padding(.top, Theme.Space.l)
    }
}

// MARK: - Rules

struct RulesView: View {
    @EnvironmentObject private var model: AppModel

    @ViewBuilder private var byHand: some View {
        Button("Name: Call a Sender Something Else") { add(.alias("", to: "")) }
        Button("Route: File Matching Files Under a Folder") { add(.route(.from, "", to: "")) }
        Button("Ignore: Never Touch Some Files") { add(.ignore(.inFolder, "")) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if !(model.settings.rules.isEmpty && model.suggestions.isEmpty) {
                    Text("Rules run before Sift's own choices. The first match wins.").typo(.body).foregroundStyle(.secondary).padding(.bottom, Theme.Space.s)
                }
                // One place to add a rule: say it, or pick its shape from the same field's menu.
                if EngineHub.rules.isAvailable {
                    PlainRuleField { byHand }.padding(.bottom, Theme.Space.s)
                } else {
                    Menu { byHand } label: { Label("New Rule", systemImage: "plus") }
                        .menuStyle(.button).buttonStyle(QuietButtonStyle()).menuIndicator(.hidden).fixedSize().padding(.bottom, Theme.Space.s)
                }

                if !model.suggestions.isEmpty {
                    Text("Suggested").labelStyle().padding(.top, Theme.Space.s)
                    ForEach(model.suggestions) { s in
                        HStack(spacing: Theme.Space.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.sentence).typo(.body)
                                Text(s.field == .who ? "Always call it \(s.to)?" : "Always file \(s.from.lowercased()) files under \(s.to)?").typo(.name)
                            }
                            Spacer()
                            Button("Not Now") { Task { await Learning.shared.dismiss(s); await model.refreshSuggestions() } }.buttonStyle(QuietButtonStyle())
                            Button("Always") {
                                model.settings.rules.append(s.rule)
                                Task { await Learning.shared.dismiss(s); await model.refreshSuggestions() }
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }
                        .padding(Theme.Space.l).surface(.card, radius: Theme.Radius.card).cardShadow()
                    }
                }

                if model.settings.rules.isEmpty && model.suggestions.isEmpty {
                    EmptyState(symbol: "slider.horizontal.3", title: "No rules yet.", message: "Sift works without any. Add one when you want something handled your way.")
                        .frame(height: 320)
                }
                section("Names", .names)
                section("Routes", .routes)
                section("Ignore", .ignore)
            }
            .padding(Theme.Space.xl)
            .readingColumn(alignment: .center)
        }
    }

    private func add(_ r: Rule) { withAnimation(Theme.Motion.glide) { model.settings.rules.append(r) } }

    /// Drag a rule onto another in the same section to place it there. First match wins.
    private func move(_ dragged: String?, before target: UUID, in section: Rule.Section) -> Bool {
        var rules = model.settings.rules
        guard let dragged, let id = UUID(uuidString: dragged), id != target,
              let from = rules.firstIndex(where: { $0.id == id }), rules[from].section == section else { return false }
        let r = rules.remove(at: from)
        guard let to = rules.firstIndex(where: { $0.id == target }) else { return false }
        rules.insert(r, at: from <= to ? to + 1 : to)
        withAnimation(Theme.Motion.glide) { model.settings.rules = rules }
        return true
    }

    @ViewBuilder private func section(_ title: String, _ s: Rule.Section) -> some View {
        let ids = model.settings.rules.filter { $0.section == s }.map(\.id)
        if !ids.isEmpty {
            Text(title).labelStyle().padding(.top, Theme.Space.l)
            VStack(spacing: 0) {
                ForEach(ids, id: \.self) { id in
                    if let i = model.settings.rules.firstIndex(where: { $0.id == id }) {
                        RuleRow(rule: $model.settings.rules[i]) { withAnimation(Theme.Motion.glide) { model.settings.rules.removeAll { $0.id == id } } }
                            .draggable(id.uuidString) {
                                Label("Move rule", systemImage: "line.3.horizontal").padding(8).background(.regularMaterial, in: Capsule())
                            }
                            .dropDestination(for: String.self) { dropped, _ in move(dropped.first, before: id, in: s) }
                        if id != ids.last { Theme.hairline.frame(height: 0.5).padding(.leading, Theme.Space.l) }
                    }
                }
            }
            .surface(.card, radius: Theme.Radius.card).cardShadow()
        }
    }
}

private struct RuleRow: View {
    @Binding var rule: Rule
    let delete: () -> Void
    @EnvironmentObject private var model: AppModel
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                sentence
                Spacer(minLength: Theme.Space.s)
                if hover {
                    Image(systemName: "line.3.horizontal").glyph(.small).foregroundStyle(.tertiary).help("Drag to reorder. The first matching rule wins.").accessibilityHidden(true)
                    IconButton(symbol: "trash", help: "Delete rule", action: delete)
                }
                Toggle("Enabled", isOn: $rule.enabled).toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
            let n = RuleEngine.matchCount(rule, in: model.library)
            if !rule.value.isEmpty {
                HStack(spacing: 6) {
                    Text("Matches \(countText(n, "file")) Sift has read.").typo(.caption).foregroundStyle(.tertiary)
                    if n > 0 {
                        Button("Show") { model.libraryRule = rule; model.pane = .allFiles }.buttonStyle(.plain).typo(.caption).foregroundStyle(Theme.accent)
                    }
                }
            }
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.m)
        .opacity(rule.enabled ? 1 : 0.55)
        .onHover { hover = $0 }
        .contextMenu { Button("Delete Rule", role: .destructive, action: delete) }
    }

    @ViewBuilder private var sentence: some View {
        switch rule.section {
        case .names:
            word("Call")
            InlineField(text: $rule.value, placeholder: "name on the page", label: "Name on the page")
            Image(systemName: "arrow.right").glyph(.mark).foregroundStyle(.secondary).accessibilityHidden(true)
            InlineField(text: actionText, placeholder: "short name", label: "Call it")
        case .routes:
            word("When")
            subjectMenu([.from, .kind, .category, .nameContains, .textContains, .amountOver, .amountUnder, .olderThanDays])
            InlineField(text: $rule.value, placeholder: placeholder, label: label(rule.subject).capitalizedFirst)
            Menu {
                Button("file under") { rule.action = .fileUnder(rule.folder) }
                Button("name with") { rule.action = .nameWith("{who} {what} {date}") }
                Button("move to Trash") { rule.action = .moveToTrash }
            } label: { pill(actionLabel) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityElement(children: .combine).accessibilityLabel("What to do: \(actionLabel)")
            if case .moveToTrash = rule.action {} else { InlineField(text: actionText, placeholder: "Work/Clients", label: actionLabel.capitalizedFirst) }
        case .ignore:
            word("Never")
            Menu {
                Button("touch") { rule.action = .leaveAlone }
                Button("rename") { rule.action = .neverRename }
            } label: { pill(rule.action == .neverRename ? "rename" : "touch") }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityElement(children: .combine).accessibilityLabel("Never \(rule.action == .neverRename ? "rename" : "touch")")
            word("files")
            subjectMenu([.inFolder, .from, .kind, .nameContains])
            InlineField(text: $rule.value, placeholder: placeholder, label: "Files \(label(rule.subject))")
        }
    }

    private var placeholder: String {
        switch rule.subject {
        case .from: "sender"
        case .kind: "Screenshot"
        case .category: "Finance"
        case .inFolder: "~/Downloads/Torrents"
        case .amountOver, .amountUnder: "100"
        case .olderThanDays: "30"
        default: "words"
        }
    }

    private var actionLabel: String {
        switch rule.action {
        case .nameWith: "name with"
        case .moveToTrash: "move to Trash"
        default: "file under"
        }
    }

    private var actionText: Binding<String> {
        Binding(get: {
            switch rule.action {
            case .callAs(let s), .fileUnder(let s), .nameWith(let s): s
            default: ""
            }
        }, set: { v in
            switch rule.action {
            case .callAs: rule.action = .callAs(v)
            case .nameWith: rule.action = .nameWith(v)
            default: rule.action = .fileUnder(v)
            }
        })
    }

    private func word(_ s: String) -> some View { Text(s).typo(.body).foregroundStyle(.secondary).fixedSize() }

    private func pill(_ s: String) -> some View {
        HStack(spacing: 4) {
            Text(s).typo(.name)
            Image(systemName: "chevron.down").glyph(.chevron).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8).frame(height: 24)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
        .contentShape(Rectangle())
    }

    private func subjectMenu(_ options: [Rule.Subject]) -> some View {
        Menu {
            ForEach(options, id: \.self) { s in Button(label(s)) { rule.subject = s } }
        } label: { pill(label(rule.subject)) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .accessibilityElement(children: .combine).accessibilityLabel("Condition: \(label(rule.subject))")
    }

    private func label(_ s: Rule.Subject) -> String {
        let l = s.label.lowercased()
        switch s {
        case .from: return rule.section == .ignore ? "from" : "sender is"
        case .kind: return rule.section == .ignore ? "of kind" : "kind is"
        case .category: return "category is"
        case .inFolder: return "in"
        case .olderThanDays: return "older than (days)"
        case .nameContains: return rule.section == .ignore ? "with a name containing" : l
        default: return l
        }
    }
}

struct InlineField: View {
    @Binding var text: String
    let placeholder: String
    /// What the field is, for VoiceOver: a value alone ("Nimbus") does not say which part of the rule it is.
    var label: String? = nil
    @FocusState private var focus: Bool
    var body: some View {
        TextField(placeholder, text: $text)
            .accessibilityLabel(label ?? placeholder)
            .textFieldStyle(.plain).typo(.name)
            .padding(.horizontal, 8).frame(height: 24)
            .frame(minWidth: 60, maxWidth: 220)
            .fixedSize(horizontal: true, vertical: false)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous).strokeBorder(focus ? Theme.accent : .clear, lineWidth: 1.5))
            .focused($focus)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
