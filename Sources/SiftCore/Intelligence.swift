import Foundation
import Speech

/// Something that can improve a built-in analysis (a local LLM, Apple Intelligence…).
public protocol NameRefiner: Sendable {
    func refine(_ a: Analysis, extraction: Extraction) async -> Analysis?
}

// MARK: - Local LLM over an OpenAI-compatible endpoint (llama.cpp server, Ollama, LM Studio)

public struct LocalModelRefiner: NameRefiner {
    public var endpoint: URL
    public var model: String

    public init(endpoint: URL, model: String = "local") { self.endpoint = endpoint; self.model = model }

    struct Reply: Decodable {
        init() {}
        var kind: String?; var who: String?; var what: String?; var amount: String?; var date: String?; var category: String?
    }

    public func refine(_ a: Analysis, extraction x: Extraction) async -> Analysis? {
        let text = String((x.transcript ?? x.text).prefix(2800))
        guard text.count > 20 else { return nil }
        let kinds = DocKind.allCases.map(\.rawValue).joined(separator: ", ")
        let system = """
        You name files on a Mac from their contents. Reply with one JSON object only:
        {"kind": one of [\(kinds)], "who": issuer/merchant/sender/organisation or null, "what": 2-6 word subject (no kind word, no date, no amount) or null, "amount": final total paid/due with currency symbol or null, "date": the document's own date as YYYY-MM-DD or null, "category": short folder name like Finance, Travel, Work, Health, Home, Screenshots, Documents}
        Use only facts written in the text. Keep names short and natural, in Title Case only for proper nouns.
        """
        let user = "File: \(x.url.lastPathComponent)\nFirst guess: kind=\(a.kind.rawValue) who=\(a.who ?? "-") amount=\(a.amount ?? "-")\n---\n\(text)"
        let body: [String: Any] = [
            "model": model, "temperature": 0, "max_tokens": 200,
            "response_format": ["type": "json_object"],
            "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
        ]
        var req = URLRequest(url: endpoint.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = ((obj["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String,
              let json = content.range(of: #"\{[\s\S]*\}"#, options: .regularExpression).map({ String(content[$0]) }),
              let r = try? JSONDecoder().decode(Reply.self, from: Data(json.utf8)) else { return nil }
        return merge(a, r, x)
    }

    func merge(_ base: Analysis, _ r: Reply, _ x: Extraction) -> Analysis {
        var a = base
        func clean(_ s: String?) -> String? {
            guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty, s.lowercased() != "null", s.count < 70 else { return nil }
            return s
        }
        // Only accept values the page actually supports, so the model can't invent a vendor.
        func grounded(_ s: String) -> Bool {
            let hay = x.text.lowercased() + " " + (x.transcript ?? "").lowercased()
            let words = s.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 2 }
            return words.isEmpty || Double(words.filter { hay.contains($0) }.count) / Double(words.count) >= 0.5
        }
        if let k = r.kind.flatMap(DocKind.init(rawValue:)), k != .other { a.kind = k }
        if let w = clean(r.who), grounded(w) { a.who = w; locate(w, .who, x, &a) }
        if let w = clean(r.what) { a.what = Format.titleTrim(w, maxWords: 6) }
        if let m = clean(r.amount), let money = Parse.amount(in: m) { a.amount = money.display }
        if let d = clean(r.date), let parsed = Parse.dates(in: d).first?.0 { a.date = parsed }
        if let c = clean(r.category), base.category == base.kind.defaultCategory { a.category = c.capitalizedFirst }
        a.engine = "Local model"
        a.confidence = min(1, a.confidence + 0.15)
        return a
    }

    func locate(_ s: String, _ field: Field, _ x: Extraction, _ a: inout Analysis) {
        a.evidence.removeAll { $0.field == field }
        if let l = x.lines.first(where: { $0.text.localizedCaseInsensitiveContains(s) }) {
            a.evidence.append(Evidence(field: field, text: s, page: l.page, box: l.box))
        }
    }

    /// True when something answers at the endpoint.
    public func isReachable() async -> Bool {
        var req = URLRequest(url: endpoint.appendingPathComponent("models"))
        req.timeoutInterval = 1.5
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }
}

// MARK: - Voice memos

public enum Transcriber {
    /// On-device transcription of short recordings. Returns nil without permission or support.
    public static func transcribe(_ url: URL, maxSeconds: Double = 600) async -> String? {
        guard Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil else { return nil }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { return nil }
        guard let rec = SFSpeechRecognizer(), rec.isAvailable, rec.supportsOnDeviceRecognition else { return nil }
        let req = SFSpeechURLRecognitionRequest(url: url)
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = false
        return await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let once = Once()
            rec.recognitionTask(with: req) { result, error in
                if let result, result.isFinal { once.run { c.resume(returning: result.bestTranscription.formattedString) } }
                else if error != nil { once.run { c.resume(returning: nil) } }
            }
        }
    }

    public static func requestPermission() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }
}

final class Once: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()
    func run(_ f: () -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard !done else { return }
        done = true; f()
    }
}

// MARK: - Offline places

public enum Places {
    struct City { let name: String; let country: String; let lat: Double; let lon: Double; let pop: Int }

    static let cities: [City] = {
        guard let url = Bundle.module.url(forResource: "cities", withExtension: "tsv"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return s.split(separator: "\n").compactMap { line in
            let p = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard p.count == 5, let lat = Double(p[2]), let lon = Double(p[3]) else { return nil }
            return City(name: String(p[0]), country: String(p[1]), lat: lat, lon: lon, pop: Int(p[4]) ?? 0)
        }
    }()

    /// Nearest sizeable town to a coordinate, entirely offline (GeoNames, CC BY 4.0).
    public static func nearest(lat: Double, lon: Double) -> String? {
        var best: (City, Double)?
        let cosLat = cos(lat * .pi / 180)
        for c in cities {
            let dx = (c.lon - lon) * cosLat, dy = c.lat - lat
            // Bias slightly toward bigger places so photos say "Goa" rather than a suburb.
            let d = (dx * dx + dy * dy) / (1 + log10(Double(max(c.pop, 10))) * 0.05)
            if d < (best?.1 ?? .infinity) { best = (c, d) }
        }
        guard let b = best, b.1 < 0.6 else { return nil }
        return b.0.name
    }
}
