import Foundation

/// Kev (github.com/jaredpalmer/kev, Apache-2.0): small open decision models with calibrated probabilities,
/// served locally (MLX on Apple silicon). Sift uses it as an independent second opinion on the folder:
/// when Kev agrees, the file is surer; when Kev confidently disagrees, the file waits for review.
public struct KevRefiner: NameRefiner {
    public var endpoint: URL
    /// Kev must be at least this sure before its disagreement holds a file back.
    public var disagreeAt = 0.8

    public init(endpoint: URL = URL(string: "http://127.0.0.1:8009")!) { self.endpoint = endpoint }

    static let criteria: [String: String] = [
        "Finance": "Bills, receipts, invoices, bank statements, payslips and tax documents",
        "Travel": "Tickets, boarding passes, hotel bookings, itineraries and trip plans",
        "Work": "Contracts, resumes, reports, spreadsheets and work documents",
        "Personal": "Letters, certificates, IDs and personal papers",
        "Screenshots": "Screen captures of apps, chats or web pages that are none of the above",
    ]

    struct Reply: Decodable {
        struct Choice: Decodable { let choice: String; let probabilities: [String: Double] }
        let answers: [String: Choice]
    }

    public func ask(_ text: String) async -> (choice: String, probability: Double, all: [String: Double])? {
        let body: [String: Any] = [
            "model": "kev-latest", "state": String(text.prefix(3000)),
            "questions": ["folder": ["type": "choice", "instructions": "Which folder best fits this file?", "criteria": Self.criteria]],
        ]
        var req = URLRequest(url: endpoint.appendingPathComponent("v1/systemone"), timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Kev reads criteria in wire order.
        req.httpBody = try? JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let c = try? JSONDecoder().decode(Reply.self, from: data).answers["folder"],
              let p = c.probabilities[c.choice], (0...1).contains(p) else { return nil }
        return (c.choice, p, c.probabilities)
    }

    public func refine(_ a: Analysis, extraction x: Extraction) async -> Analysis? {
        let decidable: Set<String> = Set(Self.criteria.keys)
        guard decidable.contains(a.kind.defaultCategory), x.hasText, let r = await ask(x.text) else { return nil }
        var out = a
        let pct = Int((r.probability * 100).rounded())
        out.fieldConfidence["category"] = r.choice == a.category ? r.probability : 1 - (r.all[a.category] ?? 0)
        if r.choice == a.kind.defaultCategory {
            out.confidence = min(1, a.confidence + 0.05 * r.probability)
            out.reasons.append("Kev, a second on-device model, also picked \(r.choice) (\(pct)%).")
        } else if r.probability >= disagreeAt {
            out.doubts.append("Kev thinks this is \(r.choice)")
            out.reasons.append("Kev, a second on-device model, picked \(r.choice) (\(pct)%), so Sift wants a look.")
        }
        if out.engine == "Built-in" { out.engine = "Built-in + Kev" } else { out.engine += " + Kev" }
        return out
    }

    /// The model the server runs ("jaredpalmer/kev-0.8b"), nil when unreachable.
    public func modelName() async -> String? {
        var req = URLRequest(url: endpoint.appendingPathComponent("v1/models"))
        req.timeoutInterval = 1.5
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (obj["models"] as? [[String: Any]])?.first else { return nil }
        return (first["run"] as? String)?.components(separatedBy: "@").first ?? first["name"] as? String
    }

    public func isReachable() async -> Bool {
        var req = URLRequest(url: endpoint.appendingPathComponent("v1/models"))
        req.timeoutInterval = 1.5
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return false }
        return (resp as? HTTPURLResponse)?.statusCode == 200
    }
}

/// Runs refiners in order, each building on the last.
public struct ChainRefiner: NameRefiner {
    public var steps: [NameRefiner]
    public init(steps: [NameRefiner]) { self.steps = steps }
    public func refine(_ a: Analysis, extraction: Extraction) async -> Analysis? {
        var cur = a, changed = false
        for s in steps { if let n = await s.refine(cur, extraction: extraction) { cur = n; changed = true } }
        return changed ? cur : nil
    }
}
