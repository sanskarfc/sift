import Foundation

/// `sift bench <dir> --embed-probe <model folder>`: load time, per-text latency, memory and sanity of a model.
public enum EmbedProbe {
    public static func run(model dir: URL, log: (String) -> Void) -> String {
        var out = ""
        func say(_ s: String) { out += s + "\n"; log(s) }
        let rss0 = Bench.residentMB()
        var runner: GemmaCoreML?
        let tLoad = Bench.ms { runner = try? GemmaCoreML(directory: dir) }
        guard let runner else { return "could not load \(dir.path)" }
        say(String(format: "open (tokenizer + table): %.0f ms, resident %.0f → %.0f MB", tLoad, rss0, Bench.residentMB()))
        let e = Gemma2Embedder(runner: runner)
        let tWarmQ = Bench.ms { _ = e.vectors(["warm"], query: true) }
        say(String(format: "first query (loads embed_32): %.0f ms, resident %.0f MB", tWarmQ, Bench.residentMB()))
        let tWarmD = Bench.ms { _ = e.vectors(["warm document", "another"], query: false) }
        say(String(format: "first pack (loads pack_256): %.0f ms, resident %.0f MB", tWarmD, Bench.residentMB()))

        let queries = ["electricity bill october", "बिजली का बिल", "bijli ka bill october", "doctor's prescription for fever", "मेरी फ्लाइट की टिकट"]
        var qt: [Double] = []
        for _ in 0..<5 { for q in queries { qt.append(Bench.ms { _ = e.vectors([q], query: true) }) } }
        say(String(format: "query latency p50 %.1f ms, p95 %.1f ms", Bench.pct(qt, 0.5), Bench.pct(qt, 0.95)))

        let para = "Brightwave Energy. Electricity bill for October 2026. Account 4471-22. Units consumed 312 kWh. Amount due ₹2,140.00 by 15 Nov 2026. "
        let docs = (0..<64).map { "Document \($0). " + String(repeating: para, count: 1 + $0 % 6) }
        let tDocs = Bench.ms { _ = e.vectors(docs, query: false) }
        say(String(format: "64 documents (packed where short, ≤256 tokens): %.0f ms = %.1f ms per document", tDocs, tDocs / 64))
        let long = (0..<16).map { "Report \($0). " + String(repeating: para, count: 12) }
        let tLong = Bench.ms { _ = e.vectors(long, query: false) }
        say(String(format: "16 long documents (256 tokens each): %.1f ms per document", tLong / 16))
        say(String(format: "resident after use: %.0f MB, peak %.0f MB", Bench.residentMB(), Bench.peakMemoryMB()))

        // Sanity: NaN / zero rejected so far, and a few similarities that must order the right way.
        let pairs: [(String, String, String)] = [
            ("बिजली का बिल", "Electricity bill for October, amount due ₹2,140", "School trip permission slip for class 5"),
            ("electricity bill", "बिजली बिल अक्टूबर 2026, देय राशि ₹2,140", "कक्षा 5 की स्कूल यात्रा के लिए अनुमति पत्र"),
            ("bijli ka bill october", "बिजली बिल अक्टूबर 2026, देय राशि ₹2,140", "Flight ticket Mumbai to Delhi"),
            ("ரயில் டிக்கெட்", "Train ticket Chennai to Madurai, coach S4 berth 32", "Electricity bill for October"),
        ]
        for (q, good, bad) in pairs {
            let qv = e.vectors([q], query: true)[0], dv = e.vectors([good, bad], query: false)
            if let qv, let g = dv[0], let b = dv[1] {
                say(String(format: "%@ → right %.3f, wrong %.3f %@", q, Embedder.cosine(qv, g), Embedder.cosine(qv, b), Embedder.cosine(qv, g) > Embedder.cosine(qv, b) ? "ok" : "WRONG"))
            } else { say("\(q): nil vector") }
        }
        say("rejected (NaN/inf/zero): \(runner.rejected)")
        return out
    }
}
