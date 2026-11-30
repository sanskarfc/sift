import Foundation

/// One piece of a generated name, linked to the field it came from (nil for literal text).
public struct NameToken: Hashable, Sendable, Identifiable {
    public var id: Int
    public var field: Field?
    public var text: String
    public init(id: Int, field: Field?, text: String) { self.id = id; self.field = field; self.text = text }
}

public enum Namer {
    public static let presets: [(name: String, template: String)] = [
        ("Readable", "{who} {what} {date} {amount}"),
        ("Date first", "{date} {who} {what} {amount}"),
        ("Compact", "{who} {what} {date}"),
    ]

    static let maxLength = 80

    /// The new name as linked tokens, or nil when Sift should keep the original name.
    public static func tokens(for a: Analysis, original: URL, settings: Settings) -> [NameToken]? {
        guard settings.renameEnabled else { return nil }
        let stem = original.deletingPathExtension().lastPathComponent
        switch a.kind {
        case .installer, .archive, .code, .other: return nil
        case .audio where a.who != nil && a.what != nil: return nil
        default: break
        }
        if a.band == .leftAlone { return nil }
        if looksChosenByPerson(stem) { return nil }

        var who = a.who.map(Format.cleanName)
        var what = whatPart(a)
        // Photos already carry the place inside {what} ("Beach Sunset Goa").
        var place = a.kind == .photo ? nil : a.place
        let dateText = dateString(a, settings: settings)
        let amount = a.amount

        if let w = who, let t = what, t.lowercased().hasPrefix(w.lowercased()) {
            what = String(t.dropFirst(w.count)).trimmingCharacters(in: .whitespaces)
            if what?.isEmpty == true { what = nil }
        }
        // "Tax Return 2025" + date "2025" → don't say the year twice.
        if let d = dateText, let w = what, w.hasSuffix(" " + d) { what = String(w.dropLast(d.count + 1)) }
        let template = settings.kindTemplates[a.kind.rawValue] ?? settings.template
        if !template.contains("{place}"), let p = place, let w = what {
            what = "\(w) \(p)"; place = nil
        }
        guard who != nil || what != nil else { return nil }

        // Length: trim what, then drop place, then shorten who. Date and amount stay.
        func total() -> Int {
            [who, what, dateText, amount, place].compactMap { $0 }.reduce(0) { $0 + $1.count + 1 }
        }
        if total() > maxLength, let w = what { what = trimWords(w, to: 40) }
        if total() > maxLength { place = nil }
        if total() > maxLength, let w = who { who = w.split(separator: " ").prefix(3).joined(separator: " ") }

        let values: [String: (Field?, String?)] = [
            "{who}": (.who, who), "{what}": (.what, what), "{date}": (.date, dateText),
            "{amount}": (.amount, amount), "{place}": (.place, place), "{original}": (nil, stem),
        ]
        var out: [NameToken] = []
        var rest = Substring(template)
        while !rest.isEmpty {
            if let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
                let literal = String(rest[..<open]).trimmingCharacters(in: .whitespaces)
                if !literal.isEmpty { out.append(NameToken(id: out.count, field: nil, text: literal)) }
                let key = String(rest[open...close])
                if let (field, value) = values[key], let v = value.map(Format.sanitize), !v.isEmpty {
                    out.append(NameToken(id: out.count, field: field, text: v))
                }
                rest = rest[rest.index(after: close)...]
            } else {
                let literal = String(rest).trimmingCharacters(in: .whitespaces)
                if !literal.isEmpty { out.append(NameToken(id: out.count, field: nil, text: literal)) }
                break
            }
        }
        return out.isEmpty ? nil : out
    }

    /// Build a file name from an analysis. Returns the original name when Sift should leave it alone,
    /// so a file never ends up with a worse name than it had.
    public static func name(for a: Analysis, original: URL, settings: Settings) -> String {
        guard let tokens = tokens(for: a, original: original, settings: settings) else { return original.lastPathComponent }
        let s = Format.sanitize(tokens.map(\.text).joined(separator: settings.separator))
        guard s.count >= 3 else { return original.lastPathComponent }
        let ext = original.pathExtension
        return ext.isEmpty ? s : "\(s).\(ext)"
    }

    static func whatPart(_ a: Analysis) -> String? {
        let word = a.kind.nameWord
        let title = a.what.map { Format.headline(Format.fixCaps(Format.titleTrim($0, maxWords: 6))) }
        switch a.kind {
        case .screenshot:
            return ["Screenshot", title].compactMap { $0 }.joined(separator: " ")
        case .photo:
            return [title, a.place].compactMap { $0 }.joined(separator: " ").nilIfEmpty
        case .audio:
            return ["Voice Memo", title].compactMap { $0 }.joined(separator: " ")
        case .video:
            return ["Video", title].compactMap { $0 }.joined(separator: " ")
        case .letter:
            if let t = title, t.lowercased().contains("letter") { return t }
            return ["Letter", title].compactMap { $0 }.joined(separator: " ")
        case .resume:
            return "Resume"
        case .tax:
            if let t = title, t.range(of: #"\d"#, options: .regularExpression) != nil || t.lowercased().contains("form") { return t }
            return [title, "Tax Document"].compactMap { $0 }.first
        case .contract, .itinerary:
            if let t = title, t.lowercased().contains(word.lowercased()) || a.kind == .contract && t.lowercased().contains("agreement") { return t }
            return [title, word].compactMap { $0 }.joined(separator: " ")
        case .document, .scan, .report, .spreadsheet, .presentation:
            return title ?? (a.kind == .scan ? "Scan" : nil)
        default:
            return word.isEmpty ? title : word
        }
    }

    static func dateString(_ a: Analysis, settings: Settings) -> String? {
        guard let d = a.date else { return nil }
        switch a.kind {
        case .statement, .payslip: return Format.date(d, format: "yyyy-MM")
        case .tax, .resume: return Format.date(d, format: "yyyy")
        case .screenshot:
            let t = a.time ?? d
            return Format.date(t, format: settings.dateFormat) + " " + Format.date(t, format: "HH.mm")
        default: return Format.date(d, format: settings.dateFormat)
        }
    }

    static func trimWords(_ s: String, to n: Int) -> String {
        var out = ""
        for w in s.split(separator: " ") {
            if out.count + w.count + 1 > n { break }
            out += (out.isEmpty ? "" : " ") + w
        }
        return out.isEmpty ? String(s.prefix(n)) : out
    }

    static let generic = #"(?i)^(img|dsc|dscn|dcim|pxl|photo|image|scan|scanned|screenshot|screen shot|cleanshot|document|doc|untitled|download|file|new recording|recording|audio|video|mov|vid|invoice|receipt|bill|statement|ticket|export|attachment|output|print|unnamed|copy of)\b"#

    /// True when a person clearly named the file ("Q3 roadmap draft"); Sift leaves those alone.
    public static func looksChosenByPerson(_ stem: String) -> Bool {
        let s = stem.trimmingCharacters(in: .whitespaces)
        if s.range(of: generic, options: .regularExpression) != nil { return false }
        if s.range(of: #"\(\d+\)$"#, options: .regularExpression) != nil { return false }
        if s.range(of: #"^[0-9a-fA-F-]{16,}$"#, options: .regularExpression) != nil { return false }
        if s.range(of: #"^[\d_ .-]+$"#, options: .regularExpression) != nil { return false }
        // Exports and downloads use _ or - and version tags; people type spaces.
        if !s.contains(" ") { return false }
        if s.range(of: #"(?i)(_|\b)(v\d+|final|copy|draft\d*|export|\d{6,})\b"#, options: .regularExpression) != nil && s.contains("_") { return false }
        let words = s.split { !$0.isLetter }.filter { $0.count >= 3 }
        let lettersOnly = s.filter(\.isLetter).count
        return words.count >= 2 && lettersOnly >= s.count / 2
    }

    /// Link a name the user typed back to fields: any run of words equal to a field's value becomes that token.
    public static func tokens(forName name: String, analysis a: Analysis, settings: Settings = Settings()) -> [NameToken] {
        let stem = (name as NSString).deletingPathExtension
        var values: [(Field, String)] = []
        if let w = a.who { values.append((.who, Format.cleanName(w))); values.append((.who, w)) }
        if let w = whatPart(a) { values.append((.what, w)) }
        if let d = dateString(a, settings: settings) { values.append((.date, d)) }
        if let m = a.amount { values.append((.amount, m)) }
        if let p = a.place { values.append((.place, p)) }
        values.sort { $0.1.count > $1.1.count }
        var out: [NameToken] = []
        var rest = Substring(stem)
        var literal = ""
        func flush() { let t = literal.trimmingCharacters(in: .whitespaces); if !t.isEmpty { out.append(NameToken(id: out.count, field: nil, text: t)) }; literal = "" }
        while !rest.isEmpty {
            if let (f, v) = values.first(where: { !$0.1.isEmpty && rest.lowercased().hasPrefix($0.1.lowercased()) }) {
                flush()
                out.append(NameToken(id: out.count, field: f, text: String(rest.prefix(v.count))))
                rest = rest.dropFirst(v.count)
            } else {
                literal.append(rest.removeFirst())
            }
        }
        flush()
        return out
    }

    /// A free path for `name` in `folder`, adding " 2", " 3"… on collision.
    public static func uniqueURL(for name: String, in folder: URL, excluding: URL? = nil, reserved: Set<String> = []) -> URL {
        let fm = FileManager.default
        let ext = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        var candidate = folder.appendingPathComponent(name)
        var n = 2
        while (fm.fileExists(atPath: candidate.path) && candidate.standardizedFileURL != excluding?.standardizedFileURL) || reserved.contains(candidate.path.lowercased()) {
            let next = ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"
            candidate = folder.appendingPathComponent(next)
            n += 1
        }
        return candidate
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
