import Foundation

/// `sift bench <dir> --search`: retrieval quality of the shipped search (keywords + meaning) with each meaning model.
/// 200 labelled queries (80 English, 60 Hindi, 30 romanised or code-mixed, 30 other Indian languages; some
/// cross-language) over 100 labelled documents hidden among ~1,400 generated distractors, plus 30 questions Ask must
/// answer Not found. Needs SIFT_DATA_DIR. The corpus is plain text files, read through the normal pipeline.
public enum SearchEval {
    public struct Options: Sendable {
        public var dir: URL
        public var distractors = 1400
        /// Meaning models to compare: "none" (keywords only), "apple", "eg2[-dim]" (Core ML model folder in
        /// `gemma2Dir`), "http:<id>:<url>" (an OpenAI-style /v1/embeddings server, e.g. llama-server with EmbeddingGemma 1).
        public var models = ["apple"]
        public var gemma2Dir: URL?
        public init(dir: URL) { self.dir = dir }
    }

    struct Metrics { var r5 = 0.0, mrr = 0.0, ndcg = 0.0, n = 0 }

    public static func run(_ o: Options, log: @escaping (String) -> Void) async throws -> String {
        guard let data = ProcessInfo.processInfo.environment["SIFT_DATA_DIR"], !data.isEmpty else {
            throw AgentError("unsafe", "sift bench needs SIFT_DATA_DIR set to a scratch folder")
        }
        let corpus = o.dir.appendingPathComponent("search-eval-v1-\(o.distractors)", isDirectory: true)
        let labels = try makeCorpus(in: corpus, distractors: o.distractors, log: log)
        let index = SearchIndex(directory: URL(fileURLWithPath: data).appendingPathComponent("search-eval", isDirectory: true))
        let settings = Settings()
        let files = Scanner.candidates(in: corpus, settings: settings).filter { $0.pathExtension == "txt" }
        var todo: [URL] = []
        for u in files where await index.needsIndexing(u) { todo.append(u) }
        if !todo.isEmpty {
            log("Indexing \(todo.count) of \(files.count) files…")
            let t = await Bench.ms {
                await withTaskGroup(of: Void.self) { g in
                    var it = todo.makeIterator()
                    func add() { if let u = it.next() { g.addTask { let x = await Extractor.extract(u); await index.observe(x, Analyzer.analyze(x, settings: settings), at: u) } } }
                    for _ in 0..<8 { add() }
                    while await g.next() != nil { add() }
                }
            }
            log(String(format: "  %.1f s", t / 1000))
        }
        let idOf = Dictionary(uniqueKeysWithValues: labels.map { (SearchIndex.storedPath(corpus.appendingPathComponent($0.value)), $0.key) })

        var out = "## Search eval: \(SearchEvalSet.queries.count) queries, \(files.count) documents (\(SearchEvalSet.docs.count) labelled)\n\n"
        out += "Recall@5 · MRR@10 · nDCG@10 on the shipped ranking (keywords + meaning). `cross`: Hindi/Indic query → English document or English query → Indian-language document.\n\n"
        out += "| model | group | n | R@5 | MRR | nDCG@10 | vector-only R@5 |\n|---|---|---:|---:|---:|---:|---:|\n"
        var summary = "\n| model | prepare (files/s) | query p50 ms | query p95 ms | Ask unanswerable → Not found | Ask cites a right file |\n|---|---:|---:|---:|---:|---:|\n"
        var calib = "\n| model | unrelated p50 | p99 | p99.9 | related p10 | related p50 | unrelated max |\n|---|---:|---:|---:|---:|---:|---:|\n"
        let docLang = Dictionary(uniqueKeysWithValues: SearchEvalSet.docs.map { ($0.id, $0.lang) })

        for name in o.models {
            guard let model = try makeModel(name, o) else { log("skip \(name)"); continue }
            log("Model \(name) (\(model.id))…")
            var rate = 0.0
            if model.id != AppleEmbedder.modelID, model.id != "none" {
                let (have, total) = await index.coverage(model: model.id)
                let t = await Bench.ms { await SemanticPreparer.fill(index: index, model: model) { done in if done % 256 == 0 { log("  \(done) / \(total - have)") } } }
                if total > have { rate = Double(total - have) / (t / 1000); log(String(format: "  prepared %d files in %.1f s", total - have, t / 1000)) }
            }
            await index.useSemanticModel(model)
            var groups: [String: Metrics] = [:], vgroups: [String: Metrics] = [:]
            var times: [Double] = []
            var misses: [String] = []
            for q in SearchEvalSet.queries {
                var hits: [SearchHit] = []
                times.append(await Bench.ms { hits = await index.search(q.text, limit: 10) })
                let ranked = hits.map { idOf[$0.file.path] ?? "-" }
                let vranked = model.id == "none" ? [] : await vectorOnly(index, model: model, query: q.text).map { idOf[$0] ?? "-" }
                let m = score(ranked, q.relevant), vm = score(vranked, q.relevant)
                let cross = q.relevant.allSatisfy { docLang[$0] == "en" } ? (q.group == "hi" || q.group == "indic") : q.group == "en"
                var keys = [q.group, "all"]
                if q.group != "en" { keys.append("hindi+indic+mixed") }
                if cross { keys.append("cross") } else if q.group == "en" { keys.append("en→en") }
                for k in keys { groups[k, default: Metrics()].add(m); vgroups[k, default: Metrics()].add(vm) }
                if m.r5 == 0 { misses.append("\(q.group): \(q.text) → \(ranked.prefix(5).joined(separator: ","))") }
            }
            for k in ["en", "en→en", "hi", "mixed", "indic", "hindi+indic+mixed", "cross", "all"] {
                guard let g = groups[k]?.mean, let v = vgroups[k]?.mean else { continue }
                out += String(format: "| %@ | %@ | %d | %.3f | %.3f | %.3f | %.3f |\n", name, k, g.n, g.r5, g.mrr, g.ndcg, v.r5)
            }
            if model.id != "none" {
                // Calibration: where related and unrelated files sit on this model's cosine scale.
                var unrelated: [Double] = [], related: [Double] = []
                for q in SearchEvalSet.queries {
                    let rel = Set(q.relevant)
                    for (p, c) in await index.similarities(q.text) {
                        if let id = idOf[p], rel.contains(id) { related.append(Double(c)) } else { unrelated.append(Double(c)) }
                    }
                }
                calib += String(format: "| %@ | %.3f | %.3f | %.3f | %.3f | %.3f | %.3f |\n", name, Bench.pct(unrelated, 0.5), Bench.pct(unrelated, 0.99),
                                Bench.pct(unrelated, 0.999), Bench.pct(related, 0.1), Bench.pct(related, 0.5), unrelated.max() ?? 0)
            }
            var notFound = 0, askRight = 0, wrongAnswers: [String] = []
            for q in SearchEvalSet.queries {
                let ans = await Ask.answer(q.text, index: index)
                if ans.citations.contains(where: { idOf[SearchIndex.storedPath(URL(fileURLWithPath: $0.path))].map(q.relevant.contains) ?? false }) { askRight += 1 }
            }
            for q in SearchEvalSet.unanswerable {
                let ans = await Ask.answer(q, index: index)
                if ans.answered { wrongAnswers.append("\(q) → \(ans.text)") } else { notFound += 1 }
            }
            summary += String(format: "| %@ | %@ | %.1f | %.1f | %d / %d | %d / %d |\n", name, rate > 0 ? String(format: "%.0f", rate) : "–",
                              Bench.pct(times, 0.5), Bench.pct(times, 0.95), notFound, SearchEvalSet.unanswerable.count, askRight, SearchEvalSet.queries.count)
            if !wrongAnswers.isEmpty { log("Answered although unanswerable (\(name)):\n  " + wrongAnswers.joined(separator: "\n  ")) }
            if ProcessInfo.processInfo.environment["SIFT_EVAL_MISSES"] != nil { log("Misses for \(name):\n  " + misses.joined(separator: "\n  ")) }
        }
        await index.useSemanticModel(nil)
        return out + summary + calib
    }

    static func makeModel(_ name: String, _ o: Options) throws -> TextEmbedder? {
        switch name {
        case "none": return NullEmbedder()
        case "apple": return AppleEmbedder.shared
        case let n where n.hasPrefix("eg2"):
            guard let dir = o.gemma2Dir ?? (ModelStore.isInstalled(.gemma2) ? ModelStore.directory(.gemma2) : nil) else { return nil }
            let dim = Int(n.split(separator: "-").last ?? "") ?? 768
            let runner = try GemmaCoreML(directory: dir)
            // SIFT_EVAL_CAL=floor,weight overrides the calibration (sensitivity checks).
            if let c = ProcessInfo.processInfo.environment["SIFT_EVAL_CAL"]?.split(separator: ",").compactMap({ Double($0) }), c.count >= 2 {
                return Gemma2Embedder(runner: runner, dimension: dim, calibration: SemanticCalibration(floor: c[0], weight: c[1], askFloor: c.count > 2 ? c[2] : nil))
            }
            return Gemma2Embedder(runner: runner, dimension: dim)
        case let n where n.hasPrefix("http:"):
            let parts = n.split(separator: ":", maxSplits: 2).map(String.init)
            guard parts.count == 3, let url = URL(string: parts[2]) else { return nil }
            if let c = ProcessInfo.processInfo.environment["SIFT_EVAL_CAL"]?.split(separator: ",").compactMap({ Double($0) }), c.count == 2 {
                return HTTPEmbedder(id: parts[1], url: url, calibration: SemanticCalibration(floor: c[0], weight: c[1]))
            }
            return HTTPEmbedder(id: parts[1], url: url)
        default: return nil
        }
    }

    /// Ranking by meaning alone (diagnostic): stored paths, closest first.
    static func vectorOnly(_ index: SearchIndex, model: TextEmbedder, query: String) async -> [String] {
        await index.nearest(query, model: model, limit: 10)
    }

    static func score(_ ranked: [String], _ relevant: [String]) -> Metrics {
        let rel = Set(relevant)
        var m = Metrics(n: 1)
        m.r5 = Double(ranked.prefix(5).filter(rel.contains).count) / Double(min(rel.count, 5))
        if let i = ranked.prefix(10).firstIndex(where: rel.contains) { m.mrr = 1 / Double(i + 1) }
        var dcg = 0.0
        for (i, d) in ranked.prefix(10).enumerated() where rel.contains(d) { dcg += 1 / log2(Double(i + 2)) }
        let idcg = (0..<min(rel.count, 10)).reduce(0.0) { $0 + 1 / log2(Double($1 + 2)) }
        m.ndcg = dcg / idcg
        return m
    }

    // MARK: Corpus

    /// Labelled documents and distractors as .txt files with neutral names; returns doc id → file name.
    static func makeCorpus(in folder: URL, distractors: Int, log: (String) -> Void) throws -> [String: String] {
        let fm = FileManager.default
        let manifest = folder.appendingPathComponent("labels.json")
        if let d = try? Data(contentsOf: manifest), let l = try? JSONDecoder().decode([String: String].self, from: d) { return l }
        log("Making the search eval corpus in \(folder.path)…")
        let tmp = folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + "-tmp")
        try? fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        var rng = BenchCorpus.RNG(s: 0x5EA2C4)
        var texts: [(id: String?, text: String)] = SearchEvalSet.docs.map { ($0.id, $0.text) }
        texts += Self.distractors(distractors, rng: &rng).map { (nil, $0) }
        // Shuffle so labelled files are not the first names.
        for i in stride(from: texts.count - 1, to: 0, by: -1) { texts.swapAt(i, rng.int(0...i)) }
        let stems = ["document", "scan", "untitled", "download", "file", "notes", "doc", "export", "page", "attachment"]
        var labels: [String: String] = [:]
        for (i, t) in texts.enumerated() {
            let name = "\(stems[i % stems.count]) \(1000 + i).txt"
            try t.text.write(to: tmp.appendingPathComponent(name), atomically: true, encoding: .utf8)
            if let id = t.id { labels[id] = name }
        }
        try JSONEncoder().encode(labels).write(to: tmp.appendingPathComponent("labels.json"))
        try? fm.removeItem(at: folder)
        try fm.moveItem(at: tmp, to: folder)
        return labels
    }

    /// Generated documents of the same kinds as the labelled ones (bills, receipts, statements, letters, tickets,
    /// notes) from made-up senders in other cities: hard negatives that share words but not the details asked for.
    static func distractors(_ n: Int, rng: inout BenchCorpus.RNG) -> [String] {
        var out: [String] = []
        let en = Int(Double(n) * 0.68), hi = Int(Double(n) * 0.2)
        let indicLangs = Array(Distractors.indic.keys).sorted()
        for i in 0..<n {
            if i < en { out.append(Distractors.english(&rng)) }
            else if i < en + hi { out.append(Distractors.hindi(&rng)) }
            else { out.append(Distractors.indicDoc(indicLangs[i % indicLangs.count], &rng)) }
        }
        return out
    }
}

extension SearchEval.Metrics {
    mutating func add(_ m: SearchEval.Metrics) { r5 += m.r5; mrr += m.mrr; ndcg += m.ndcg; n += m.n }
    var mean: SearchEval.Metrics { n == 0 ? self : .init(r5: r5 / Double(n), mrr: mrr / Double(n), ndcg: ndcg / Double(n), n: n) }
}

/// Keywords only: no meaning channel (a diagnostic baseline).
final class NullEmbedder: TextEmbedder {
    let id = "none"
    let documentChars = 0
    let calibration = SemanticCalibration(floor: 1, weight: 0)
    func vectors(_ texts: [String], query: Bool) -> [[Float]?] { texts.map { _ in nil } }
}

/// An OpenAI-style embeddings server (llama-server --embedding), used by the eval to compare models Sift does not
/// ship (EmbeddingGemma 1). Gemma prompts.
final class HTTPEmbedder: TextEmbedder, @unchecked Sendable {
    let id: String
    let url: URL
    let documentChars = 1500
    let calibration: SemanticCalibration
    init(id: String, url: URL, calibration: SemanticCalibration = Gemma2Embedder.defaultCalibration) {
        self.id = id; self.url = url; self.calibration = calibration
    }

    func vectors(_ texts: [String], query: Bool) -> [[Float]?] {
        let input = texts.map { (query ? GemmaCoreML.queryPrefix : GemmaCoreML.documentPrefix) + $0 }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["input": input])
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var result: [[Float]?] = texts.map { _ in nil }
        URLSession.shared.dataTask(with: req) { d, _, _ in
            defer { sem.signal() }
            guard let d, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let rows = j["data"] as? [[String: Any]] else { return }
            for r in rows {
                if let i = r["index"] as? Int, i < result.count, let e = r["embedding"] as? [Double] { result[i] = GemmaCoreML.checked(e.map(Float.init)) }
            }
        }.resume()
        sem.wait()
        return result
    }
}
