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
        case .category(let c): return a.category == c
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
        let senders = Set(library.compactMap(\.analysis.who))
        let categories = Set(library.map(\.analysis.category))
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

struct SearchResults: View {
    var compact = false
    var limit = 40
    @EnvironmentObject private var model: AppModel

    private var chips: [SearchChip] { SearchChip.parse(model.query, library: model.library) }

    private var results: (best: [SearchHit], related: [SearchHit]) {
        let chips = chips
        let hard = chips.filter { if case .sender = $0.kind { return false }; return true }
        var hits = model.hits
        let narrowed = hits.filter { h in hard.allSatisfy { $0.matches(h.file) } }
        if !narrowed.isEmpty { hits = narrowed }
        hits = Array(hits.prefix(limit))
        let top = hits.first?.score ?? 0
        let best = hits.filter { $0.score >= max(0.45, top * 0.6) }
        return (best, hits.filter { h in !best.contains { $0.id == h.id } })
    }

    var body: some View {
        let q = model.query.trimmingCharacters(in: .whitespaces)
        Group {
            if q.isEmpty { suggestions } else {
                let r = results
                if r.best.isEmpty && r.related.isEmpty {
                    VStack(spacing: Theme.Space.s) {
                        Text("Nothing matches “\(q)”.").font(compact ? Theme.Typo.heading : Theme.Typo.title)
                        if let unread = model.scans.first(where: { $0.phase == .idle && ($0.fileCount ?? 0) > 0 }), !compact {
                            Text("Sift has not read \(unread.name) yet.").font(Theme.Typo.body).foregroundStyle(.secondary)
                            Button("Read \(unread.name)") { model.query = ""; model.searchActive = false; model.pane = .folder(unread.folder); model.read(unread) }
                                .buttonStyle(QuietButtonStyle()).padding(.top, Theme.Space.xs)
                        } else {
                            Text("Search covers every file Sift has named.").font(Theme.Typo.body).foregroundStyle(.secondary)
                        }
                    }
                    .padding(Theme.Space.xl).frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
                } else {
                    list(r.best, r.related)
                }
            }
        }
        .animation(Theme.Motion.fade, value: model.hits.map(\.id))
    }

    private func list(_ best: [SearchHit], _ related: [SearchHit]) -> some View {
        let terms = model.query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 1 }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !chips.isEmpty {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(chips) { chip in
                            Button { remove(chip) } label: {
                                HStack(spacing: 5) {
                                    Text(chip.label).font(Theme.Typo.caption)
                                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 9).frame(height: 24)
                                .background(Theme.accentSoft, in: Capsule())
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help("Remove this filter")
                        }
                    }
                    .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.s)
                }
                Text(summary(best)).font(Theme.Typo.caption).foregroundStyle(.secondary).monospacedDigit()
                    .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                ForEach(best) { h in FileRow(file: h.file, snippet: highlight(h.snippet, terms)) }
                if !related.isEmpty {
                    HStack(spacing: Theme.Space.s) {
                        Text("Related").labelStyle()
                        Theme.hairline.frame(height: 0.5)
                    }
                    .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xs)
                    ForEach(related) { h in FileRow(file: h.file, snippet: highlight(h.snippet, terms)).opacity(0.85) }
                }
            }
            .padding(compact ? Theme.Space.s : Theme.Space.m)
        }
    }

    private var suggestions: some View {
        let recent = Array(model.library.prefix(compact ? 5 : 8))
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if recent.isEmpty {
                    Text("Search finds files by what they are, once Sift has named them.").font(Theme.Typo.body).foregroundStyle(.secondary)
                        .padding(Theme.Space.xl).frame(maxWidth: .infinity)
                } else {
                    let tries = examples
                    if !tries.isEmpty {
                        Text("Try").labelStyle().padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.s)
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(tries, id: \.self) { t in
                                Button(t) { model.query = t }.buttonStyle(QuietButtonStyle())
                            }
                        }
                        .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.l)
                    }
                    Text("Recent").labelStyle().padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                    ForEach(recent) { FileRow(file: $0) }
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
        model.query = model.query.split(separator: " ").filter { $0.lowercased() != chip.word }.joined(separator: " ")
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

// MARK: - History

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var open: Set<UUID> = []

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
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .onAppear { if open.isEmpty, let first = model.history.first, first.moves.count <= 12 { open.insert(first.id) } }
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

    private func title(_ b: Batch) -> String {
        let n = countText(b.moves.count, "file")
        switch b.origin {
        case .manual: return "Sorted \(n) from \(b.sourceName)"
        case .auto: return "Auto-sorted \(n)"
        case .finder: return "Sorted \(n) from Finder"
        case .cli: return "Sorted \(n) from the command line"
        case .duplicates: return "Duplicates cleaned · \(n) to Trash"
        }
    }

    private func card(_ b: Batch) -> some View {
        let expanded = open.contains(b.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Text(b.date.formatted(date: .omitted, time: .shortened)).font(Theme.Typo.caption).foregroundStyle(.secondary).monospacedDigit().frame(width: 62, alignment: .leading).padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if b.origin == .auto { Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(Theme.accent) }
                        Text(title(b)).font(Theme.Typo.name).strikethrough(b.isUndone, color: .secondary).foregroundStyle(b.isUndone ? .secondary : .primary)
                    }
                    if b.origin != .duplicates {
                        Text(b.categoryCounts.map { "\($0.0.isEmpty ? "Renamed" : $0.0) \($0.1)" }.joined(separator: " · ")).font(Theme.Typo.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if b.isUndone {
                    Text("Undone").font(Theme.Typo.caption).foregroundStyle(.secondary)
                    Button("Redo") { model.redo(batch: b.id) }.buttonStyle(QuietButtonStyle())
                } else {
                    Button("Undo") { model.undo(batch: b.id) }.buttonStyle(QuietButtonStyle())
                }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary).rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 16, height: 28)
            }
            .padding(Theme.Space.m)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(Theme.Motion.glide) { if expanded { open.remove(b.id) } else { open.insert(b.id) } } }
            if expanded {
                Theme.hairline.frame(height: 0.5)
                VStack(spacing: 0) {
                    ForEach(b.moves) { m in moveRow(m) }
                }
                .padding(.vertical, Theme.Space.xs)
                .transition(.opacity)
            }
        }
        .surface(.card, radius: Theme.Radius.card)
        .cardShadow()
    }

    private func moveRow(_ m: Move) -> some View {
        let here = m.undone ? m.from : m.to
        return HStack(spacing: Theme.Space.m) {
            Thumb(url: here, kind: m.analysis.kind, width: 26, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.toTrash ? m.from.lastPathComponent : m.to.lastPathComponent).font(Theme.Typo.body).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(m.undone ? .secondary : .primary)
                Text(m.toTrash ? "\(shortLocation(m.from).split(separator: "/").last.map(String.init) ?? "") → Trash"
                     : "was \(m.from.lastPathComponent) · \(m.from.deletingLastPathComponent().lastPathComponent) → \(shortLocation(m.to))")
                    .font(Theme.Typo.was).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if let p = m.problem { Text(p).font(Theme.Typo.caption).foregroundStyle(Theme.warn).lineLimit(1) }
            if m.undone {
                Text("Put back").font(Theme.Typo.caption).foregroundStyle(.tertiary)
            } else {
                Button("Put Back") { model.putBack(m) }.buttonStyle(QuietButtonStyle())
            }
        }
        .padding(.horizontal, Theme.Space.m).frame(height: 46)
        .contextMenu { Button("Reveal in Finder") { model.reveal(here) } }
    }
}

// MARK: - Duplicates

struct DuplicatesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if let id = model.lastTrash, model.duplicates.isEmpty, let b = model.history.first(where: { $0.id == id }), !b.isUndone {
                VStack(spacing: Theme.Space.l) {
                    Text("\(b.moves.count)").font(Theme.Typo.bigNumber)
                    Text("\("copy".plural(b.moves.count).replacingOccurrences(of: "copys", with: "copies")) moved to Trash").font(Theme.Typo.heading)
                    Text("They stay in the Trash until you empty it.").font(Theme.Typo.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Undo") { model.undo(batch: id) }.buttonStyle(QuietButtonStyle())
                        Button("Done") { model.lastTrash = nil }.buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(Theme.Space.xxl).frame(width: 420).surface(.card, radius: Theme.Radius.sheet).cardShadow()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !model.duplicatesScanned {
                EmptyState(symbol: "square.on.square", title: "Looking for copies.", message: "Sift compares files byte for byte.") { ProgressView().controlSize(.small) }
            } else if model.duplicates.isEmpty {
                EmptyState(symbol: "square.on.square", title: "No duplicates.", message: "Sift checks as it reads.")
            } else {
                list
            }
        }
        .onAppear { model.findDuplicates() }
    }

    private var list: some View {
        let extra = model.duplicates.reduce(0) { $0 + $1.files.count - 1 }
        return ScrollView {
            LazyVStack(spacing: Theme.Space.m) {
                ForEach(model.duplicates) { set in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("Identical · \(set.files.count) copies").font(Theme.Typo.name)
                            Spacer()
                            Button("Keep Both") {
                                model.prefs.keptBoth.append(set.id)
                                withAnimation(Theme.Motion.glide) { model.duplicates.removeAll { $0.id == set.id } }
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                        .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                        ForEach(set.files, id: \.self) { f in
                            let keep = f == set.keep
                            HStack(spacing: Theme.Space.m) {
                                Image(systemName: keep ? "largecircle.fill.circle" : "circle").font(.system(size: 15)).foregroundStyle(keep ? Theme.accent : .secondary).frame(width: 28, height: 28)
                                Thumb(url: f, width: 26, height: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.lastPathComponent).font(keep ? Theme.Typo.name : Theme.Typo.body).lineLimit(1).truncationMode(.middle)
                                    Text(meta(f)).font(Theme.Typo.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(keep ? "Keep" : "To Trash").font(Theme.Typo.caption).foregroundStyle(keep ? Theme.accent : .secondary)
                            }
                            .padding(.horizontal, Theme.Space.s).frame(height: 48)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let i = model.duplicates.firstIndex(where: { $0.id == set.id }) { withAnimation(Theme.Motion.snap) { model.duplicates[i].keep = f } }
                            }
                            .contextMenu {
                                Button("Quick Look") { QuickLook.shared.toggle(f) }
                                Button("Reveal in Finder") { model.reveal(f) }
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(keep ? .isSelected : [])
                        }
                        Color.clear.frame(height: Theme.Space.xs)
                    }
                    .surface(.card, radius: Theme.Radius.card).cardShadow()
                }
            }
            .padding(Theme.Space.xl).padding(.bottom, 64)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .overlay(alignment: .bottom) {
            HStack(spacing: Theme.Space.s) {
                Text("Copies go to the Trash. Nothing is deleted.").font(Theme.Typo.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Keep All") { withAnimation(Theme.Motion.glide) { model.prefs.keptBoth += model.duplicates.map(\.id); model.duplicates = [] } }.buttonStyle(QuietButtonStyle())
                Button("Move \(extra) \(extra == 1 ? "Copy" : "Copies") to Trash") { model.trashDuplicates() }.buttonStyle(PrimaryButtonStyle(large: true))
            }
            .padding(.horizontal, Theme.Space.xl).frame(height: 64).frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) { Theme.hairline.frame(height: 0.5) }
        }
    }

    private func meta(_ u: URL) -> String {
        let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let size = ByteCountFormatter.string(fromByteCount: Int64(v?.fileSize ?? 0), countStyle: .file)
        let date = v?.contentModificationDate.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? ""
        return [shortLocation(u), size, date].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Rules

struct RulesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    Text("Sift works without any rules. Add one when you want something handled your way.").font(Theme.Typo.body).foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        Button("Name: call a sender something else") { add(.alias("", to: "")) }
                        Button("Route: file matching files under a folder") { add(.route(.from, "", to: "")) }
                        Button("Ignore: never touch some files") { add(.ignore(.inFolder, "")) }
                    } label: {
                        Label("New Rule", systemImage: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 14).frame(height: 28).background(Theme.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                }
                .padding(.bottom, Theme.Space.s)

                if !model.suggestions.isEmpty {
                    Text("Suggested").labelStyle().padding(.top, Theme.Space.s)
                    ForEach(model.suggestions) { s in
                        HStack(spacing: Theme.Space.m) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.sentence).font(Theme.Typo.body)
                                Text(s.field == .who ? "Always call it \(s.to)?" : "Always file \(s.from.lowercased()) files under \(s.to)?").font(Theme.Typo.name)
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
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
    }

    private func add(_ r: Rule) { withAnimation(Theme.Motion.glide) { model.settings.rules.append(r) } }

    @ViewBuilder private func section(_ title: String, _ s: Rule.Section) -> some View {
        let ids = model.settings.rules.filter { $0.section == s }.map(\.id)
        if !ids.isEmpty {
            Text(title).labelStyle().padding(.top, Theme.Space.l)
            VStack(spacing: 0) {
                ForEach(ids, id: \.self) { id in
                    if let i = model.settings.rules.firstIndex(where: { $0.id == id }) {
                        RuleRow(rule: $model.settings.rules[i]) { withAnimation(Theme.Motion.glide) { model.settings.rules.removeAll { $0.id == id } } }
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
                if hover { IconButton(symbol: "trash", help: "Delete rule", action: delete) }
                Toggle("Enabled", isOn: $rule.enabled).toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
            let n = RuleEngine.matchCount(rule, in: model.library)
            if !rule.value.isEmpty {
                Text("Matches \(countText(n, "file")) Sift has read.").font(Theme.Typo.caption).foregroundStyle(.tertiary)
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
            InlineField(text: $rule.value, placeholder: "name on the page")
            Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            InlineField(text: actionText, placeholder: "short name")
        case .routes:
            word("When")
            subjectMenu([.from, .kind, .category, .nameContains, .textContains, .amountOver, .amountUnder, .olderThanDays])
            InlineField(text: $rule.value, placeholder: placeholder)
            Menu {
                Button("file under") { rule.action = .fileUnder(rule.folder) }
                Button("name with") { rule.action = .nameWith("{who} {what} {date}") }
                Button("move to Trash") { rule.action = .moveToTrash }
            } label: { pill(actionLabel) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            if case .moveToTrash = rule.action {} else { InlineField(text: actionText, placeholder: "Work/Clients") }
        case .ignore:
            word("Never")
            Menu {
                Button("touch") { rule.action = .leaveAlone }
                Button("rename") { rule.action = .neverRename }
            } label: { pill(rule.action == .neverRename ? "rename" : "touch") }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            word("files")
            subjectMenu([.inFolder, .from, .kind, .nameContains])
            InlineField(text: $rule.value, placeholder: placeholder)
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

    private func word(_ s: String) -> some View { Text(s).font(Theme.Typo.body).foregroundStyle(.secondary).fixedSize() }

    private func pill(_ s: String) -> some View {
        HStack(spacing: 4) {
            Text(s).font(Theme.Typo.name)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8).frame(height: 24)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
    }

    private func subjectMenu(_ options: [Rule.Subject]) -> some View {
        Menu {
            ForEach(options, id: \.self) { s in Button(label(s)) { rule.subject = s } }
        } label: { pill(label(rule.subject)) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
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
    @FocusState private var focus: Bool
    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain).font(Theme.Typo.name)
            .padding(.horizontal, 8).frame(height: 24)
            .frame(minWidth: 60, maxWidth: 220)
            .fixedSize(horizontal: true, vertical: false)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(focus ? Theme.accent : .clear, lineWidth: 1.5))
            .focused($focus)
    }
}
