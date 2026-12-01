import Foundation

/// Answers questions about the user's files: retrieval first, arithmetic by code, generation optional and checked.
/// Every answer cites file, page, quote and box; with nothing to cite it says it couldn't find it, never guesses.
public enum Ask {
    /// One engine call for the app, `sift ask`, MCP `sift_ask` and the Ask Sift shortcut.
    /// - Parameters:
    ///   - writer: a model for the Generated route (see `Writers.available`); nil keeps answers Computed or Quoted.
    ///   - now: reference time for "last month", "next flight".
    public static func answer(_ text: String, index: SearchIndex = .shared, writer: AnswerWriter? = nil, now: Date = Date()) async -> Answer {
        let q = QuestionParser.parse(text, senders: await index.senders(), now: now)
        var filters: [String: String] = [:]
        if !q.kinds.isEmpty { filters["kinds"] = q.kinds.map(\.rawValue).sorted().joined(separator: ",") }
        if let w = q.who { filters["who"] = w }
        if let p = q.period { filters["period"] = p }
        if !q.terms.isEmpty { filters["terms"] = q.terms.joined(separator: " ") }
        var answer = Answer(question: text, text: Answer.notFound, route: .none, routeLabel: "Not found", answered: false, citations: [],
                            rows: [], totals: [:], intent: q.intent.rawValue, filters: filters, notes: [])

        var candidates = await self.candidates(q, index: index)
        // No file has the words: with Better search on, files close enough in meaning (Hindi, other languages, other wording).
        var byMeaning = false
        if candidates.isEmpty, !q.terms.isEmpty {
            candidates = await meaningCandidates(q, text: text, index: index)
            byMeaning = !candidates.isEmpty
        }
        guard !candidates.isEmpty else { return answer }
        // A file that names every word beats one that only matches synonyms ("hotel" vs a flight's "booking reference").
        if !q.terms.isEmpty, let best = candidates.first?.score { candidates = candidates.filter { $0.score >= best - 0.15 } }

        // Found by meaning alone: describe the one closest file from its own evidence; never add up or count by meaning.
        if byMeaning {
            if let f = candidates.first { computeDescribe(q, f.file, field: q.intent == .when ? .date : .amount, into: &answer) }
            return answer
        }

        // "How much was the basmati rice": a priced line that names what the file's header doesn't is the answer itself.
        if q.intent == .total, let line = await lineItem(q, candidates, index: index) {
            answer.text = line.quote
            answer.route = .quoted
            answer.routeLabel = "Quoted"
            answer.citations = [line]
            answer.answered = true
            return answer
        }

        switch q.intent {
        case .total:
            let rows = candidates.filter { $0.file.analysis.amount.flatMap { Parse.amount(in: $0) } != nil }
            if !rows.isEmpty { computeTotal(q, rows.map(\.file), into: &answer) }
        case .count:
            computeList(q, candidates.map(\.file), count: true, into: &answer)
        case .list:
            computeList(q, candidates.map(\.file), count: false, into: &answer)
        case .when:
            if q.asksDue, let f = pickDue(candidates, now: now) { computeDue(q, f, into: &answer) }
            if !answer.answered, let f = pickDated(q, candidates, now: now) { computeDescribe(q, f, field: .date, into: &answer) }
        case .latest, .earliest:
            let dated = candidates.filter { $0.file.analysis.date != nil }.sorted { $0.file.analysis.date! < $1.file.analysis.date! }
            if let f = q.intent == .latest ? dated.last : dated.first { computeDescribe(q, f.file, field: .date, into: &answer) }
        case .find:
            break
        }
        if answer.answered { return answer }

        // Quoted (or Generated): the passages that answer it.
        if q.terms.isEmpty || byMeaning {
            // "my Nimbus invoice": the best file, described from its own evidence.
            if let f = candidates.first { computeDescribe(q, f.file, field: .amount, into: &answer) }
            return answer
        }
        let paths = Set(candidates.map(\.file.path))
        let words = q.terms + q.terms.flatMap { SearchIndex.synonyms[$0] ?? [] }
        let passages = await index.passages(matching: words, in: paths, limit: 12)
        let quotes = bestLines(passages, question: q)
        guard let top = quotes.first else { return answer }

        if let writer {
            let used = Array(passages.prefix(4))
            if let draft = await writer.answer(question: text, passages: used.map(\.text)), !draft.uppercased().contains("NOT FOUND") {
                let problems = Verifier.unsupported(draft, sources: used.map(\.text), question: text)
                if problems.isEmpty {
                    let cites = bestLines(used, question: q, perPassage: true).prefix(3).map(\.citation)
                    if !cites.isEmpty {
                        answer.text = draft
                        answer.route = .generated
                        answer.routeLabel = "Written by \(writer.label)"
                        answer.citations = Array(cites)
                        answer.answered = true
                        return answer
                    }
                } else {
                    answer.notes.append("Set aside a written answer: \(problems.joined(separator: ", ")) not found in the passages.")
                }
            }
        }
        answer.text = top.citation.quote
        answer.route = .quoted
        answer.routeLabel = "Quoted"
        answer.citations = [top.citation] + quotes.dropFirst().filter { $0.citation.path != top.citation.path && $0.score >= top.score }.prefix(2).map(\.citation)
        answer.answered = true
        return answer
    }

    struct Candidate { var file: IndexedFile; var score: Double }

    static func lineItem(_ q: Question, _ cs: [Candidate], index: SearchIndex) async -> Citation? {
        for c in cs.prefix(3) {
            let a = c.file.analysis
            let header = Chunker.header(a, url: c.file.url, originalName: c.file.originalName, labels: a.sceneLabels)
            let inside = q.terms.filter { weight($0, in: header) == 0 }
            guard !inside.isEmpty else { continue }
            for p in await index.passages(for: c.file.url) {
                for l in p.lines where inside.allSatisfy({ weight($0, in: l.text) > 0 }) && Parse.amount(in: l.text, defaultSymbol: "¤") != nil {
                    return Citation(path: p.path, page: p.page, quote: l.text, box: l.rect.map(box), field: Field.amount.rawValue)
                }
            }
        }
        return nil
    }

    /// Files that pass every filter in the question; every remaining word must be found in them.
    static func candidates(_ q: Question, index: SearchIndex) async -> [Candidate] {
        var files = await index.entries(kinds: q.kinds.isEmpty ? nil : q.kinds, from: q.from, to: q.to)
        if let who = q.who?.lowercased() { files = files.filter { $0.analysis.who?.lowercased() == who } }
        guard !q.terms.isEmpty else { return files.map { Candidate(file: $0, score: 1) }.sorted { ($0.file.analysis.date ?? .distantPast) > ($1.file.analysis.date ?? .distantPast) } }
        let weights = await index.termWeights(q.terms)
        return files.compactMap { f -> Candidate? in
            guard let w = weights[f.path], !w.contains(0) else { return nil }
            return Candidate(file: f, score: w.reduce(0, +))
        }.sorted { $0.score > $1.score }
    }

    /// Files that pass every filter in the question and are close to it in meaning, closest first.
    static func meaningCandidates(_ q: Question, text: String, index: SearchIndex) async -> [Candidate] {
        let from = q.from ?? .distantPast, to = q.to ?? .distantFuture
        return await index.meaningMatches(text).filter { m in
            let a = m.file.analysis
            if !q.kinds.isEmpty, !q.kinds.contains(a.kind) { return false }
            if let who = q.who?.lowercased(), a.who?.lowercased() != who { return false }
            if q.from != nil || q.to != nil { guard let d = a.date, d >= from, d <= to else { return false } }
            return true
        }.map { Candidate(file: $0.file, score: $0.cosine) }
    }

    static func pickDated(_ q: Question, _ cs: [Candidate], now: Date) -> IndexedFile? {
        let dated = cs.filter { $0.file.analysis.date != nil }
        guard let best = dated.map(\.score).max() else { return nil }
        let top = dated.filter { $0.score >= best - 0.01 }.map(\.file)
        let today = Calendar(identifier: .gregorian).startOfDay(for: now)
        let future = top.filter { $0.analysis.date! >= today }.sorted { $0.analysis.date! < $1.analysis.date! }
        if q.upcoming, let f = future.first { return f }
        return top.max { $0.analysis.date! < $1.analysis.date! }
    }

    /// The best-matching file with a due date: the next one still to pay, else the most recent.
    static func pickDue(_ cs: [Candidate], now: Date) -> IndexedFile? {
        let due = cs.filter { $0.file.analysis.due != nil }
        guard let best = due.map(\.score).max() else { return nil }
        let top = due.filter { $0.score >= best - 0.01 }.map(\.file)
        let today = Calendar(identifier: .gregorian).startOfDay(for: now)
        if let next = top.filter({ $0.analysis.due! >= today }).min(by: { $0.analysis.due! < $1.analysis.due! }) { return next }
        return top.max { $0.analysis.due! < $1.analysis.due! }
    }

    // MARK: Computed

    static func currency(_ display: String) -> String {
        String(display.prefix { !$0.isNumber && $0 != "-" }).trimmingCharacters(in: .whitespaces)
    }

    static func row(_ f: IndexedFile) -> AnswerRow {
        let a = f.analysis
        let money = a.amount.flatMap { Parse.amount(in: $0) }
        return AnswerRow(path: f.path, name: f.url.lastPathComponent, kind: a.kind.rawValue, who: a.who, date: a.date.map { Format.date($0) },
                         amount: a.amount, value: money?.number, currency: money.map { currency($0.display) })
    }

    static func noun(_ files: [IndexedFile], count: Int) -> String {
        let kinds = Set(files.map(\.analysis.kind))
        guard kinds.count == 1, let k = kinds.first, k != .other else { return count == 1 ? "file" : "files" }
        let l = k.label.lowercased()
        guard count != 1 else { return l }
        return l.hasSuffix("s") ? l + "es" : l + "s"
    }

    static func context(_ q: Question) -> String {
        (q.who.map { " from \($0)" } ?? "") + (q.period.map { " in \($0)" } ?? "")
    }

    static func computeTotal(_ q: Question, _ files: [IndexedFile], into answer: inout Answer) {
        var cited: [(IndexedFile, Citation)] = []
        for f in files { if let c = cite(f, field: .amount) { cited.append((f, c)) } }
        guard !cited.isEmpty else { return }
        var totals: [String: Double] = [:]
        var order: [String] = []
        for (f, _) in cited {
            guard let m = f.analysis.amount.flatMap({ Parse.amount(in: $0) }) else { continue }
            let c = currency(m.display)
            if totals[c] == nil { order.append(c) }
            totals[c, default: 0] += m.number
        }
        let sum = order.map { Format.money((totals[$0]! * 100).rounded() / 100, symbol: $0) }.joined(separator: " and ")
        let n = cited.count
        answer.text = "\(sum) across \(n) \(noun(cited.map(\.0), count: n))\(context(q))."
        answer.totals = totals
        finish(&answer, rows: cited.map { row($0.0) }, citations: cited.map(\.1))
    }

    static func computeList(_ q: Question, _ files: [IndexedFile], count: Bool, into answer: inout Answer) {
        let sorted = files.sorted { ($0.analysis.date ?? .distantPast) > ($1.analysis.date ?? .distantPast) }
        var cited: [(IndexedFile, Citation)] = []
        for f in sorted { if let c = cite(f, field: .who) { cited.append((f, c)) } }
        guard !cited.isEmpty else { return }
        let n = cited.count
        let head = "\(n) \(noun(cited.map(\.0), count: n))\(context(q))"
        if count {
            answer.text = head + "."
        } else {
            let names = cited.prefix(8).map { f, _ in [f.analysis.who, f.analysis.date.map { Format.date($0) }, f.analysis.amount].compactMap { $0 }.joined(separator: ", ") }
            answer.text = head + ": " + names.map { $0.isEmpty ? "untitled" : $0 }.joined(separator: "; ") + (n > 8 ? "; and \(n - 8) more." : ".")
        }
        finish(&answer, rows: cited.map { row($0.0) }, citations: cited.map(\.1))
    }

    static func computeDescribe(_ q: Question, _ f: IndexedFile, field: Field, into answer: inout Answer) {
        let a = f.analysis
        var cites: [Citation] = []
        for fl in [field, .amount, .date, .who] where !cites.contains(where: { $0.field == fl.rawValue }) {
            if let c = cite(f, field: fl, fallback: false), !cites.contains(c) { cites.append(c) }
        }
        if cites.isEmpty, let c = cite(f, field: field) { cites.append(c) }
        guard !cites.isEmpty else { return }
        let what = [a.who, a.kind == .other ? nil : a.kind.label.lowercased()].compactMap { $0 }.joined(separator: " ")
        let subject = what.isEmpty ? f.url.lastPathComponent : what
        let date = a.date.map { Format.date($0, format: "EEE, d MMM yyyy") }
        switch q.intent {
        case .when:
            guard let date, cites.contains(where: { $0.field == Field.date.rawValue }) else { return }
            answer.text = "\(date): \(subject)\(a.place.map { " (\($0))" } ?? "")."
        default:
            answer.text = ([subject.prefix(1).uppercased() + subject.dropFirst()] + [a.amount, date].compactMap { $0 }).joined(separator: ", ") + "."
        }
        finish(&answer, rows: [row(f)], citations: cites)
    }

    /// "Due Mon, 2 Nov 2026: Skyline Mobile bill ($45.20)." citing the line that says when it's due.
    static func computeDue(_ q: Question, _ f: IndexedFile, into answer: inout Answer) {
        let a = f.analysis
        guard let due = a.due, let c = citeDue(f, due) else { return }
        var cites = [c]
        if let amount = cite(f, field: .amount, fallback: false), !cites.contains(amount) { cites.append(amount) }
        let what = [a.who, a.kind == .other ? nil : a.kind.label.lowercased()].compactMap { $0 }.joined(separator: " ")
        answer.text = "Due \(Format.date(due, format: "EEE, d MMM yyyy")): \(what.isEmpty ? f.url.lastPathComponent : what)\(a.amount.map { " (\($0))" } ?? "")."
        finish(&answer, rows: [row(f)], citations: cites)
    }

    /// The line that gives the due date: a line Sift read with a due label and that date (or the label line just before it).
    static func citeDue(_ f: IndexedFile, _ due: Date) -> Citation? {
        let a = f.analysis
        let cal = Calendar(identifier: .gregorian)
        func hasDue(_ t: String) -> Bool { Parse.dates(in: t).contains { cal.isDate($0.0, inSameDayAs: due) } }
        func labelled(_ t: String) -> Bool { let l = t.lowercased(); return Analyzer.dueLabels.contains { l.contains($0) } }
        let lines = a.regions.isEmpty ? f.text.split(separator: "\n").map { Evidence(field: .date, text: String($0)) } : a.regions
        for (i, l) in lines.enumerated() where hasDue(l.text) && (labelled(l.text) || (i > 0 && labelled(lines[i - 1].text))) {
            return Citation(path: f.path, page: l.page, quote: l.text, box: l.box.map(box), field: "due")
        }
        return nil
    }

    static func finish(_ answer: inout Answer, rows: [AnswerRow], citations: [Citation]) {
        answer.rows = rows
        answer.citations = citations
        answer.route = .computed
        answer.routeLabel = "Computed"
        answer.answered = !citations.isEmpty
        if !answer.answered { answer.text = Answer.notFound; answer.route = .none; answer.routeLabel = "Not found" }
    }

    /// The line in the file that backs a field: its evidence, widened to the whole line Sift read there.
    static func cite(_ f: IndexedFile, field: Field, fallback: Bool = true) -> Citation? {
        let a = f.analysis
        if let e = a.evidence.first(where: { $0.field == field }) {
            var quote = e.text
            if let b = e.box, let line = a.regions.first(where: { r in
                r.page == e.page && r.text.localizedCaseInsensitiveContains(e.text) && (r.box.map { $0.intersects(b.insetBy(dx: -0.002, dy: -0.002)) } ?? true)
            }) { quote = line.text }
            else if let line = a.regions.first(where: { $0.page == e.page && $0.text.localizedCaseInsensitiveContains(e.text) }) { quote = line.text }
            else if let line = f.text.split(separator: "\n").first(where: { $0.localizedCaseInsensitiveContains(e.text) }) { quote = String(line) }
            return Citation(path: f.path, page: e.page, quote: quote, box: e.box.map(box), field: field.rawValue)
        }
        guard fallback else { return nil }
        // No positioned evidence: quote the first line of the file that mentions the value, else its first line.
        let value: String? = field == .amount ? a.amount : field == .who ? a.who : nil
        let lines = f.text.split(separator: "\n").map(String.init)
        let digits = value.map { $0.filter { $0.isNumber || $0 == "." } }
        func mentions(_ line: String) -> Bool {
            guard let v = value else { return false }
            if line.localizedCaseInsensitiveContains(v) { return true }
            guard let d = digits, !d.isEmpty else { return false }
            return line.filter { $0.isNumber || $0 == "." }.contains(d)
        }
        if let l = lines.first(where: mentions) {
            return Citation(path: f.path, page: 0, quote: l, box: nil, field: field.rawValue)
        }
        if field == .amount { return nil }
        guard let first = lines.first(where: { $0.count > 2 }) else { return nil }
        return Citation(path: f.path, page: 0, quote: first, box: nil, field: nil)
    }

    static func box(_ r: CGRect) -> [Double] {
        [r.minX, r.minY, r.width, r.height].map { (Double($0) * 1000).rounded() / 1000 }
    }

    // MARK: Quoted

    struct Quote { var citation: Citation; var score: Double }

    /// How strongly a line mentions a word (prefix match on its words; synonyms count less).
    static func weight(_ term: String, in line: String) -> Double {
        let words = line.lowercased().split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(term) }) { return 1 }
        for s in SearchIndex.synonyms[term] ?? [] {
            let sw = s.split(separator: " ")
            if sw.count == 1 ? words.contains(where: { $0.hasPrefix(s) }) : line.lowercased().contains(s) { return 0.8 }
        }
        return 0
    }

    /// The lines that best answer, best first. A short label line ("Total") takes the line after it too.
    static func bestLines(_ passages: [Passage], question q: Question, perPassage: Bool = false) -> [Quote] {
        var out: [Quote] = []
        // Words naming what is asked for count three times as much as words naming the document.
        let weights = q.terms.map { q.focus.contains($0) ? 3.0 : 1.0 }
        let total = max(weights.reduce(0, +), 1)
        for (pi, p) in passages.enumerated() {
            var best: Quote?
            for (i, l) in p.lines.enumerated() {
                let s = zip(q.terms, weights).reduce(0) { $0 + weight($1.0, in: l.text) * $1.1 } / total
                guard s > 0 else { continue }
                var text = l.text, rect = l.rect
                if text.count < 24, text.rangeOfCharacter(from: .decimalDigits) == nil, i + 1 < p.lines.count {
                    let next = p.lines[i + 1]
                    text += " " + next.text
                    if let r = rect, let n = next.rect { rect = r.union(n) }
                }
                // A line that carries a value ("Gate B7", "PNR K7XQ2M") beats a bare heading at the same coverage.
                let score = s + (text.rangeOfCharacter(from: .decimalDigits) != nil ? (q.wantsValue ? 0.3 : 0.1) : 0) - Double(pi) * 0.001
                if score > (best?.score ?? 0) {
                    best = Quote(citation: Citation(path: p.path, page: p.page, quote: text, box: rect.map(box)), score: score)
                }
            }
            if let best { out.append(best) }
        }
        return perPassage ? out : out.sorted { $0.score > $1.score }
    }
}
