import Foundation

/// A month's or a year's receipts in one ZIP, with a `summary.csv` inside (date, sender, amount, currency, file).
/// Originals stay where they are; Undo trashes the ZIP.
public enum ReceiptBundler {
    public static let defaultKinds: Set<DocKind> = [.receipt, .invoice]

    public struct Row: Codable, Hashable, Sendable {
        public var date: String
        public var sender: String
        public var amount: Double?
        public var currency: String
        public var file: String
        public var path: String
    }

    public struct Result: Codable, Sendable {
        public var batch: AgentBatch?
        public var path: String
        public var period: String
        public var rows: [Row]
        /// Currency → total.
        public var totals: [String: Double]
    }

    /// "2026-10" (a month) or "2026" (a year) for a date.
    public static func matches(_ d: Date, period: String) -> Bool { Format.date(d, format: period.count == 4 ? "yyyy" : "yyyy-MM") == period }

    /// Rows for the files in a period, oldest first. `files` pairs a file with what Sift read from it.
    public static func rows(_ files: [(url: URL, analysis: Analysis)], period: String, kinds: Set<DocKind> = defaultKinds) -> [Row] {
        files.filter { kinds.contains($0.analysis.kind) && $0.analysis.date.map { matches($0, period: period) } == true }
            .sorted { ($0.analysis.date!, $0.url.lastPathComponent) < ($1.analysis.date!, $1.url.lastPathComponent) }
            .map { f in
                let m = f.analysis.amount.flatMap { Parse.amount(in: $0) }
                let currency = m.map { String($0.display.prefix { !$0.isNumber }).trimmingCharacters(in: .whitespaces) } ?? ""
                return Row(date: Format.date(f.analysis.date!), sender: f.analysis.who.map(Format.cleanName) ?? "", amount: m?.number,
                           currency: currency, file: f.url.lastPathComponent, path: f.url.path)
            }
    }

    public static func totals(_ rows: [Row]) -> [String: Double] {
        var t: [String: Double] = [:]
        for r in rows { if let a = r.amount { t[r.currency, default: 0] += a } }
        return t.mapValues { ($0 * 100).rounded() / 100 }
    }

    static func cell(_ s: String) -> String {
        s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    static func number(_ v: Double) -> String { v.rounded() == v ? String(Int(v)) : String(format: "%.2f", v) }

    /// The CSV: one row per file, then a Total row per currency.
    public static func csv(_ rows: [Row]) -> String {
        var lines = ["date,sender,amount,currency,file"]
        for r in rows { lines.append([r.date, cell(r.sender), r.amount.map(number) ?? "", cell(r.currency), cell(r.file)].joined(separator: ",")) }
        for (cur, total) in totals(rows).sorted(by: { $0.key < $1.key }) { lines.append(["Total", "", number(total), cell(cur), ""].joined(separator: ",")) }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Write `Receipts <period>.zip` into `folder` and remember it as one undoable batch.
    public static func bundle(_ files: [(url: URL, analysis: Analysis)], period: String, into folder: URL,
                              kinds: Set<DocKind> = defaultKinds, library: Library = .shared) async throws -> Result {
        guard period.range(of: #"^\d{4}(-\d{2})?$"#, options: .regularExpression) != nil else { throw AgentError("usage", "Period is a month (2026-10) or a year (2026).") }
        let rows = rows(files, period: period, kinds: kinds)
        guard !rows.isEmpty else { throw AgentError("nothing_to_do", "No receipts from \(period).") }
        var used = Set<String>()
        var entries: [Zip.Entry] = []
        for r in rows {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: r.path)) else { continue }
            var name = r.file, n = 2
            while !used.insert(name.lowercased()).inserted {
                let ext = (r.file as NSString).pathExtension, stem = (r.file as NSString).deletingPathExtension
                name = ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"; n += 1
            }
            entries.append(Zip.Entry(name: name, data: data))
        }
        entries.append(Zip.Entry(name: "summary.csv", data: Data(csv(rows).utf8)))
        let made = try await library.create(named: "Receipts \(period).zip", in: folder, category: "", origin: .bundle) { try Zip.write(entries, to: $0) }
        return Result(batch: AgentBatch(made.batch), path: made.url.path, period: period, rows: rows, totals: totals(rows))
    }
}
