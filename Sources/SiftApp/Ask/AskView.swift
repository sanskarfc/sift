import SwiftUI
import AppKit
import SiftCore

// MARK: - State

@MainActor final class AskState: ObservableObject {
    static let shared = AskState()
    enum Phase: Equatable { case empty, asking(String), answer(AskAnswer), failed(String, String) }

    @Published var draft = ""
    @Published var phase: Phase = .empty
    /// Words of the answer shown so far, while it arrives.
    @Published var revealed = 0
    @Published var complete = false
    @Published var focusToken = 0
    @Published var source: Int?
    @Published var searched = 0
    private var task: Task<Void, Never>?

    func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        task?.cancel()
        draft = ""
        source = nil; complete = false; revealed = 0
        AppModel.shared.citation = nil
        withAnimation(Theme.Motion.fade) { phase = .asking(q) }
        task = Task {
            searched = await EngineHub.ask.indexedCount()
            do {
                let a = try await EngineHub.ask.answer(q)
                if Task.isCancelled { return }
                remember(a)
                withAnimation(Theme.Motion.fade) { phase = .answer(a) }
                await arrive(a)
            } catch {
                if Task.isCancelled { return }
                withAnimation(Theme.Motion.fade) { phase = .failed(q, error.localizedDescription) }
            }
        }
    }

    /// An earlier answer, shown again without asking.
    func show(_ a: AskAnswer) {
        task?.cancel()
        source = nil; AppModel.shared.citation = nil
        revealed = .max; complete = true
        withAnimation(Theme.Motion.fade) { phase = .answer(a) }
    }

    func clear() { task?.cancel(); phase = .empty; source = nil; focusToken += 1 }

    private func remember(_ a: AskAnswer) {
        guard a.route != .notFound else { return }
        var h = AppModel.shared.prefs.askHistory
        h.removeAll { $0.question.caseInsensitiveCompare(a.question) == .orderedSame }
        h.insert(a, at: 0)
        AppModel.shared.prefs.askHistory = Array(h.prefix(20))
    }

    /// Words arrive one after another, 30 ms apart, never more than 1.2 s in all.
    private func arrive(_ a: AskAnswer) async {
        let words = a.text.split(separator: " ").count
        if Theme.Motion.reduced || a.route == .notFound || words == 0 { revealed = .max } else {
            let step = max(1, Int((Double(words) * 0.03 / 1.2).rounded(.up)))
            var shown = 0
            while shown < words {
                shown += step
                withAnimation(Theme.Motion.fade) { revealed = shown }
                try? await Task.sleep(for: .milliseconds(30))
                if Task.isCancelled { return }
            }
            revealed = .max
        }
        withAnimation(Theme.Motion.glide) { complete = true }
        let spoken = a.route == .notFound ? L("Sift could not find that in your files.") : [a.headline, a.text, AskRoute.spoken(a)].compactMap { $0 }.joined(separator: ". ")
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: spoken, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}

enum AskRoute {
    static func label(_ r: AskAnswer.Route) -> (symbol: String, text: String, caption: String) {
        switch r {
        case .computed: ("sum", L("Computed"), L("Added up by Sift from the rows below."))
        case .quoted: ("quote.opening", L("Quoted"), L("Word for word from your files."))
        case .generated(let by): ("text.alignleft", L("Written by %@", by), L("Written from the passages below, then checked against them."))
        case .notFound: ("magnifyingglass", L("Not found"), "")
        }
    }
    static func spoken(_ a: AskAnswer) -> String {
        let l = label(a.route)
        return a.route == .computed ? L("%@. Added up by Sift from %d rows.", l.text, a.rows.count) : "\(l.text). \(l.caption)"
    }
}

// MARK: - Pane

struct AskView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = AskState.shared
    enum Focus { case field, sources }
    @FocusState private var focus: Focus?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                field
                if let reading = model.scans.first(where: { $0.phase == .scanning }) {
                    Text(L("Still reading %@. Answers may be incomplete.", countText(max(reading.total - reading.done, 0), "file"))).typo(.caption).foregroundStyle(.secondary)
                }
                switch state.phase {
                case .empty: empty
                case .asking(let q): asking(q)
                case .answer(let a): AnswerView(answer: a, focus: $focus)
                case .failed(let q, let why):
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(q).typo(.heading)
                        Text(L("Sift could not answer just now.")).typo(.body)
                        Text(why).typo(.caption).foregroundStyle(.secondary)
                        Button(L("Try Again")) { state.ask(q) }.buttonStyle(QuietButtonStyle())
                    }
                }
                if state.phase != .empty { earlier }
            }
            .padding(Theme.Space.xl)
            .readingColumn()
        }
        // Deferred a beat: focus set in the same pass the pane appears in does not take, and ⌘7 must land in the field.
        .onAppear { DispatchQueue.main.async { focus = .field } }
        .onChange(of: state.focusToken) { _, _ in focus = .field }
    }

    private var field: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: "questionmark.bubble").font(.system(size: 15)).foregroundStyle(.secondary)
            TextField(L("Ask about your files"), text: $state.draft)
                .textFieldStyle(.plain).font(Theme.font(.heading, scale: TextSize.shared.scale).weight(.regular))
                .focused($focus, equals: .field)
                .onSubmit { state.ask(state.draft); focus = .field }
                .onKeyPress(.downArrow) {
                    guard case .answer(let a) = state.phase, !a.citations.isEmpty else { return .ignored }
                    state.source = state.source ?? a.citations[0].id; focus = .sources
                    return .handled
                }
                .onExitCommand { state.draft = "" }
            Text("↩").typo(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.Space.m).frame(minHeight: 44)
        .surface(.card, radius: Theme.Radius.control, stroke: focus != .field)
        .overlay { if focus == .field { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5) } }
        .cardShadow()
    }

    private var examples: [String] {
        var out: [String] = []
        let files = model.library.map(\.analysis) + model.scans.flatMap { $0.items.compactMap(\.proposal?.analysis) }
        let cal = Calendar.current
        let spenders = Dictionary(grouping: files.filter { $0.amount != nil && $0.who != nil && $0.date != nil }) { $0.who! }.filter { $0.value.count > 1 }.sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }
        if let (who, list) = spenders.first, let d = list.compactMap(\.date).max() { out.append(L("How much did I spend at %@ in %@?", who, cal.monthSymbols[cal.component(.month, from: d) - 1])) }
        if let t = files.first(where: { [.ticket, .boardingPass].contains($0.kind) }) {
            let place = t.what?.components(separatedBy: " to ").last
            out.append(place.map { L("When is my flight to %@?", $0) } ?? L("When is my flight?"))
        }
        if let k = files.first(where: { $0.kind == .invoice }) { out.append(L("Which %@ do I have from %@?", "invoices", k.who ?? "anyone")) }
        return Array(out.prefix(3))
    }

    private var empty: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: "questionmark.bubble").font(.system(size: 40, weight: .light)).foregroundStyle(.tertiary)
            Text(L("Answers, with the page they came from.")).typo(.title).multilineTextAlignment(.center)
            Text(L("Sift answers only from files it has read, and says so when it cannot find something.")).typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            let tries = examples
            if !tries.isEmpty {
                Text(L("Try")).labelStyle().padding(.top, Theme.Space.m)
                VStack(spacing: Theme.Space.s) { ForEach(tries, id: \.self) { t in Button(t) { state.ask(t) }.buttonStyle(QuietButtonStyle()) } }
            }
            if !model.prefs.askHistory.isEmpty { earlier.padding(.top, Theme.Space.xl) }
        }
        .frame(maxWidth: .infinity).padding(.top, Theme.Space.xxxl)
    }

    private func asking(_ q: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            // The question sits exactly where it will sit above the answer, so nothing jumps when the answer lands.
            Text(q).typo(.caption).foregroundStyle(.secondary)
            RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.10)).frame(width: 260, height: 14).modifier(Shimmer())
            RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.10)).frame(width: 180, height: 14).modifier(Shimmer())
            Text(L("Looking through %@", countText(state.searched, "file"))).typo(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var earlier: some View {
        let current: UUID? = { if case .answer(let a) = state.phase { return a.id }; return nil }()
        let list = model.prefs.askHistory.filter { $0.id != current }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(L("Earlier")).labelStyle()
                    Spacer()
                    Button(L("Clear")) { withAnimation(Theme.Motion.glide) { model.prefs.askHistory = [] } }.buttonStyle(.plain).typo(.caption).foregroundStyle(Theme.accent)
                }
                .padding(.bottom, Theme.Space.xs)
                ForEach(list) { a in
                    Button { state.show(a) } label: {
                        HStack(spacing: Theme.Space.m) {
                            Text(a.question).typo(.body).lineLimit(1)
                            Spacer(minLength: Theme.Space.m)
                            Text([a.headline ?? String(a.text.prefix(40)), AskRoute.label(a.route).text].joined(separator: " · ")).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .padding(.horizontal, Theme.Space.s).frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(HoverRowStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RouteChip: View {
    let route: AskAnswer.Route
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let l = AskRoute.label(route)
        HStack(spacing: 5) {
            Image(systemName: l.symbol).font(.system(size: 10, weight: .semibold))
            Text(l.text).typo(.caption)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8).frame(height: 22)
        .background(Color.primary.opacity(0.07), in: Capsule())
        .overlay { if contrast == .increased { Capsule().strokeBorder(Color.secondary, lineWidth: 1) } }
        .fixedSize()
        .help(l.caption)
        .accessibilityLabel(l.text)
    }
}

private struct AnswerView: View {
    let answer: AskAnswer
    var focus: FocusState<AskView.Focus?>.Binding
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = AskState.shared
    enum Column { case date, who, what, amount }
    @State private var sort: Column = .date
    @State private var ascending = true
    @State private var copied = false

    var body: some View {
        if answer.route == .notFound {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(answer.question).typo(.heading)
                VStack(spacing: Theme.Space.m) {
                    Image(systemName: "magnifyingglass").font(.system(size: 40, weight: .light)).foregroundStyle(.tertiary)
                    Text(L("Sift could not find that in your files.")).typo(.title).multilineTextAlignment(.center)
                    Text(L("Sift only answers from files it has read. Try other words, or read more folders.")).typo(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
                }
                .frame(maxWidth: .infinity).padding(.vertical, Theme.Space.xxl)
            }
        } else {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(answer.question).typo(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline) {
                        if let h = answer.headline { Text(h).typo(.bigNumber).contentTransition(.numericText()).textSelection(.enabled) }
                        Spacer(minLength: Theme.Space.m)
                        RouteChip(route: answer.route)
                    }
                    sentence
                    if answer.fellBack { Text(L("Sift could not confirm a written answer, so here are the passages.")).typo(.caption).foregroundStyle(.secondary) }
                    Text(AskRoute.label(answer.route).caption).typo(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                if state.complete {
                    if answer.route == .computed, !answer.rows.isEmpty { rows.transition(.opacity) }
                    if !answer.citations.isEmpty { sources.transition(.opacity) }
                }
            }
        }
    }

    private var sentence: some View {
        let words = answer.text.split(separator: " ")
        let shown = words.prefix(max(0, min(words.count, state.revealed))).joined(separator: " ")
        var marks = Text("")
        if state.complete { for c in answer.citations { marks = marks + Text(" \(c.id)").font(Theme.Typo.label).foregroundColor(Theme.accent).baselineOffset(5) } }
        return (Text(shown) + marks)
            .font(.system(size: 15 * TextSize.shared.scale)).lineSpacing(3).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(answer.text)
    }

    private var sorted: [AskRow] {
        let r = answer.rows.sorted { a, b in
            switch sort {
            case .date: return (a.date ?? .distantPast) < (b.date ?? .distantPast)
            case .who: return a.who.localizedCaseInsensitiveCompare(b.who) == .orderedAscending
            case .what: return a.what.localizedCaseInsensitiveCompare(b.what) == .orderedAscending
            case .amount: return a.value < b.value
            }
        }
        return ascending ? r : r.reversed()
    }

    private func head(_ title: String, _ c: Column) -> some View {
        Button {
            if sort == c { ascending.toggle() } else { sort = c; ascending = true }
        } label: {
            HStack(spacing: 3) {
                Text(title).labelStyle()
                if sort == c { Image(systemName: ascending ? "chevron.up" : "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.secondary) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Sort by %@", title))
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text(L("Rows")).labelStyle()
                Spacer()
                Button(copied ? L("Copied") : L("Copy as CSV")) {
                    let lines = ["date,from,what,amount"] + sorted.map { r in [r.date.map { Format.date($0) } ?? "", r.who, r.what, r.amount].map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ",") }
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
                    withAnimation(Theme.Motion.snap) { copied = true }
                }
                .buttonStyle(.plain).typo(.caption).foregroundStyle(Theme.accent)
            }
            Grid(alignment: .leading, horizontalSpacing: Theme.Space.xl, verticalSpacing: 0) {
                GridRow {
                    head(L("Date"), .date); head(L("From"), .who); head(L("What"), .what)
                    head(L("Amount"), .amount).gridColumnAlignment(.trailing)
                    Color.clear.frame(width: 28, height: 1)
                }
                .padding(.horizontal, Theme.Space.m).frame(height: 28)
                ForEach(sorted) { r in
                    Theme.hairline.frame(height: 0.5).gridCellColumns(5)
                    GridRow {
                        Text(r.date.map { Format.date($0) } ?? "—").typo(.body).monospacedDigit().lineLimit(1).fixedSize()
                        Text(r.who.isEmpty ? "—" : r.who).typo(.body).lineLimit(1)
                        Text(r.what).typo(.body).lineLimit(1)
                        Text(r.amount.isEmpty ? "—" : r.amount).typo(.body).monospacedDigit().lineLimit(1).fixedSize()
                        if let n = r.citation, let c = answer.citations.first(where: { $0.id == n }) {
                            Button { open(c) } label: { mark(n) }.buttonStyle(.plain).help(L("Show where this came from"))
                        } else { Color.clear.frame(width: 28, height: 1) }
                    }
                    .padding(.horizontal, Theme.Space.m).frame(minHeight: 32)
                    .accessibilityElement(children: .combine)
                }
                ForEach(answer.totals, id: \.self) { t in
                    Theme.hairline.frame(height: 0.5).gridCellColumns(5)
                    GridRow {
                        Text(L("Total")).typo(.name)
                        Color.clear.frame(height: 1); Color.clear.frame(height: 1)
                        Text(t).typo(.count)
                        Color.clear.frame(width: 28, height: 1)
                    }
                    .padding(.horizontal, Theme.Space.m).frame(minHeight: 32)
                    .accessibilityElement(children: .combine)
                }
            }
            .surface(.card, radius: Theme.Radius.card).cardShadow()
        }
    }

    private func mark(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.accent)
            .frame(width: 18, height: 18).background(Theme.accentSoft, in: Circle()).frame(width: 28, height: 28).contentShape(Rectangle())
    }

    private func open(_ c: AskCitation) {
        state.source = c.id
        focus.wrappedValue = .sources
        model.show(c)
    }

    private func quote(_ c: AskCitation) -> AttributedString {
        var a = AttributedString("“\(c.quote)”")
        for t in answer.question.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) where t.count > 3 {
            var from = a.startIndex
            while from < a.endIndex, let r = a[from...].range(of: t, options: .caseInsensitive) { a[r].font = Theme.Typo.caption.weight(.semibold); a[r].foregroundColor = .primary; from = r.upperBound }
        }
        return a
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(L("Sources")).labelStyle()
            VStack(spacing: 0) {
                ForEach(answer.citations) { c in
                    let selected = state.source == c.id
                    HStack(spacing: Theme.Space.m) {
                        mark(c.id)
                        Thumb(url: c.url, kind: model.analysis(for: c.url)?.analysis.kind ?? .document)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                            Text(quote(c)).typo(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: Theme.Space.s)
                        Text(L("Page %d", c.page + 1)).typo(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .padding(.horizontal, Theme.Space.s).frame(minHeight: 56)
                    .background { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(selected ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(.clear)) }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.open(c.url) }
                    .onTapGesture { open(c) }
                    .draggable(c.url)
                    .contextMenu {
                        Button(L("Show Where This Came From")) { open(c) }
                        Button(L("Open")) { model.open(c.url) }
                        Button(L("Quick Look")) { QuickLook.shared.toggle(c.url) }
                        Button(L("Reveal in Finder")) { model.reveal(c.url) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("Source %d: %@, page %d, quote: %@", c.id, (c.url.lastPathComponent as NSString).deletingPathExtension, c.page + 1, c.quote))
                    .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
                    .accessibilityAction { open(c) }
                    .accessibilityAction(named: L("Open")) { model.open(c.url) }
                }
            }
            .focusable().focusEffectDisabled()
            .focused(focus, equals: .sources)
            .onKeyPress { press in keys(press) }
        }
    }

    private func keys(_ press: KeyPress) -> KeyPress.Result {
        let list = answer.citations
        guard !list.isEmpty else { return .ignored }
        let i = list.firstIndex { $0.id == state.source } ?? 0
        switch press.key {
        case .downArrow: state.source = list[min(i + 1, list.count - 1)].id; if model.inspectorOpen { model.show(list[min(i + 1, list.count - 1)]) }; return .handled
        case .upArrow:
            if i == 0 { focus.wrappedValue = .field } else { state.source = list[i - 1].id; if model.inspectorOpen { model.show(list[i - 1]) } }
            return .handled
        case .return: model.show(list[i]); return .handled
        case .space: QuickLook.shared.toggle(list[i].url); return .handled
        case .escape: focus.wrappedValue = .field; return .handled
        default: return .ignored
        }
    }
}
