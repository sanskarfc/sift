import Foundation
import Vision
import ImageIO
import CoreImage

/// `sift bench`: a repeatable benchmark on the synthetic corpus. Needs SIFT_DATA_DIR (never the real index).
public enum Bench {
    public struct Options: Sendable {
        public var dir: URL
        public var files = 500
        public var label = "run"
        public init(dir: URL) { self.dir = dir }
    }

    /// Metric name → value (ms unless the name says otherwise), in insertion order.
    public struct Report: Sendable {
        public var label: String
        public var metrics: [(String, Double)] = []
        public var stages: [(stage: String, p50: Double, p95: Double, total: Double, files: Int)] = []
        mutating func add(_ k: String, _ v: Double) { metrics.append((k, v)) }

        public var json: [String: Any] {
            ["label": label, "metrics": Dictionary(metrics, uniquingKeysWith: { a, _ in a }),
             "stages": stages.map { ["stage": $0.stage, "p50_ms": $0.p50, "p95_ms": $0.p95, "total_ms": $0.total, "files": $0.files] }]
        }

        public var markdown: String {
            var s = "| metric | value |\n|---|---:|\n"
            for (k, v) in metrics { s += "| \(k) | \(fmt(v)) |\n" }
            s += "\n| stage (cold scan, per file) | p50 ms | p95 ms | sum ms | files |\n|---|---:|---:|---:|---:|\n"
            for st in stages { s += "| \(st.stage) | \(fmt(st.p50)) | \(fmt(st.p95)) | \(fmt(st.total)) | \(st.files) |\n" }
            return s
        }
        func fmt(_ v: Double) -> String { v >= 100 ? String(format: "%.0f", v) : String(format: "%.2f", v) }
    }

    final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var files: [(URL, [String: Double])] = []
        func add(_ u: URL, _ t: [String: Double]) { lock.lock(); files.append((u, t)); lock.unlock() }
        func reset() { lock.lock(); files = []; lock.unlock() }
    }

    static func pct(_ xs: [Double], _ p: Double) -> Double {
        guard !xs.isEmpty else { return 0 }
        let s = xs.sorted()
        return s[min(s.count - 1, Int((Double(s.count - 1) * p).rounded()))]
    }

    static func ms(_ body: () throws -> Void) rethrows -> Double {
        let t = DispatchTime.now().uptimeNanoseconds
        try body()
        return Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
    }

    static func ms(_ body: () async throws -> Void) async rethrows -> Double {
        let t = DispatchTime.now().uptimeNanoseconds
        try await body()
        return Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6
    }

    public static func peakMemoryMB() -> Double {
        var u = rusage()
        getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_maxrss) / 1_048_576   // bytes on macOS
    }

    /// Physical footprint now (what Activity Monitor shows as Memory), MB.
    public static func residentMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    public static let queries = ["invoice nimbus", "electricity bill", "boarding pass delhi", "beach photo", "salary payslip",
                                 "receipt total", "tokyo hotel booking", "agreement governing law", "screenshot payment", "contoso bank statement"]
    public static let questions = ["How much did I spend at Daily Basket?", "When is my Brightwave bill due?", "How many invoices did I get in 2026?",
                                   "What was my latest Skyline Mobile bill?", "Show my receipts from March 2025"]

    /// Extraction alone at a given concurrency (tuning experiments): wall ms.
    public static func extractOnly(_ urls: [URL], width: Int) async -> Double {
        await ms {
            await withTaskGroup(of: Void.self) { g in
                var next = 0
                for _ in 0..<min(width, urls.count) { let u = urls[next]; next += 1; g.addTask { _ = await Extractor.extract(u) } }
                while await g.next() != nil {
                    if next < urls.count { let u = urls[next]; next += 1; g.addTask { _ = await Extractor.extract(u) } }
                }
            }
        }
    }

    /// OCR cost probe (tuning): accurate vs fast recognition vs text-rectangle detection per image, one at a time.
    public static func ocrProbe(_ urls: [URL]) -> String {
        var out = "file\taccurate_ms\taccurate_n\tfast_ms\tfast_n\trects_ms\trects_n\n"
        for u in urls {
            autoreleasepool {
                guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return }
                var acc = 0, fast = 0, rects = 0
                let ta = ms { acc = Extractor.ocr(cg, page: 0).count }
                let tf = ms {
                    let r = VNRecognizeTextRequest(); r.recognitionLevel = .fast
                    try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r]); fast = r.results?.count ?? 0
                }
                let tr = ms {
                    let r = VNDetectTextRectanglesRequest()
                    try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([r]); rects = r.results?.count ?? 0
                }
                out += "\(u.lastPathComponent)\t\(Int(ta))\t\(acc)\t\(Int(tf))\t\(fast)\t\(Int(tr))\t\(rects)\n"
            }
        }
        return out
    }

    /// Gate probe (tuning): for each picture, what each candidate check sees and costs.
    public static func gateProbe(_ urls: [URL]) -> String {
        var out = "file\tacc2400_ms\tacc2400_text\tacc1600_ms\tacc1600_text\tacc1200_ms\tacc1200_text\trects_fast_ms\tgate\trectsBoost_ms\trectsBoost\n"
        for u in urls {
            autoreleasepool {
                guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
                      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return }
                func text(_ ls: [TextLine]) -> String { ls.map(\.text).joined(separator: " ").replacingOccurrences(of: "\t", with: " ") }
                var a = "", b = "", c = "", gate = false, boost = 0
                let ta = ms { a = text(Extractor.ocr(cg, page: 0)) }
                let tb = ms { b = text(Extractor.ocr(Extractor.scaled(cg, max: 1600), page: 0)) }
                let tc = ms { c = text(Extractor.ocr(Extractor.scaled(cg, max: 1200), page: 0)) }
                let tg = ms { gate = Extractor.mayHaveText(cg) }
                let tr = ms {
                    let ci = CIImage(cgImage: cg).applyingFilter("CIColorControls", parameters: ["inputContrast": 2.5])
                    if let img = AccuracySet.ci.createCGImage(ci, from: ci.extent) {
                        let r = VNDetectTextRectanglesRequest()
                        try? VNImageRequestHandler(cgImage: img, options: [:]).perform([r]); boost = r.results?.count ?? 0
                    }
                }
                out += "\(u.lastPathComponent)\t\(Int(ta))\t\(a.prefix(40))\t\(Int(tb))\t\(b.prefix(40))\t\(Int(tc))\t\(c.prefix(40))\t\(Int(tg))\t\(gate)\t\(Int(tr))\t\(boost)\n"
            }
        }
        return out
    }

    public static func run(_ o: Options, log: @escaping (String) -> Void) async throws -> Report {
        guard let data = ProcessInfo.processInfo.environment["SIFT_DATA_DIR"], !data.isEmpty else {
            throw AgentError("unsafe", "sift bench needs SIFT_DATA_DIR set to a scratch folder")
        }
        let fm = FileManager.default
        var r = Report(label: o.label)
        let corpus = o.dir.appendingPathComponent("corpus-\(o.files)", isDirectory: true)
        if !fm.fileExists(atPath: corpus.path) {
            log("Making \(o.files) files in \(corpus.path)…")
            let tmp = o.dir.appendingPathComponent("corpus-tmp", isDirectory: true)
            try? fm.removeItem(at: tmp)
            let t = try ms { try BenchCorpus.make(in: tmp, count: o.files) }
            try fm.moveItem(at: tmp, to: corpus)
            log(String(format: "  made in %.1fs", t / 1000))
        }
        let settings = Settings()
        // Everything runs on a fresh copy, so apply can move files and the corpus stays as made.
        let work = o.dir.appendingPathComponent("work", isDirectory: true)
        try? fm.removeItem(at: work)
        try fm.copyItem(at: corpus, to: work)
        let urls = Scanner.candidates(in: work, settings: settings)
        r.add("files", Double(urls.count))

        // Cold scan: empty index and caches.
        await SearchIndex.shared.erase()
        Perf.enabled = true
        let collector = Collector()
        Perf.onFile = { collector.add($0, $1) }
        log("Cold scan of \(urls.count) files…")
        var proposals: [Proposal] = []
        let cold = await ms { proposals = await Scanner.scan(files: urls, settings: settings) }
        r.add("scan.cold.wall_ms", cold)
        r.add("scan.cold.files_per_sec", Double(urls.count) / (cold / 1000))
        let totals = collector.files.map { $0.1["total"] ?? 0 }
        r.add("propose.cold.p50_ms", pct(totals, 0.5))
        r.add("propose.cold.p95_ms", pct(totals, 0.95))
        var stageNames = Set<String>()
        collector.files.forEach { stageNames.formUnion($0.1.keys) }
        for st in stageNames.sorted() {
            let xs = collector.files.compactMap { $0.1[st] }
            r.stages.append((st, pct(xs, 0.5), pct(xs, 0.95), xs.reduce(0, +), xs.count))
        }
        r.stages.sort { $0.total > $1.total }
        // Per-type wall: where the time goes by kind of file.
        var byExt: [String: [Double]] = [:]
        for (u, t) in collector.files { byExt[u.pathExtension.lowercased(), default: []].append(t["total"] ?? 0) }
        for (ext, xs) in byExt.sorted(by: { $0.value.reduce(0, +) > $1.value.reduce(0, +) }) {
            r.add("propose.cold.\(ext).p50_ms (n=\(xs.count))", pct(xs, 0.5))
        }
        r.add("memory.after_cold_scan_mb", peakMemoryMB())
        // Names and folders, to check a speedup changed no name (diff bench-names-<label>.tsv between runs).
        let names = proposals.map { "\($0.originalName)\t\($0.newName)\t\($0.category)\t\($0.analysis.band)\t\($0.included)" }.joined(separator: "\n")
        try names.write(to: o.dir.appendingPathComponent("bench-names-\(o.label).tsv"), atomically: true, encoding: .utf8)

        // Warm rescan: nothing changed on disk.
        collector.reset()
        log("Warm rescan…")
        let warm = await ms { _ = await Scanner.scan(files: urls, settings: settings) }
        r.add("scan.warm.wall_ms", warm)
        r.add("scan.warm.files_per_sec", Double(urls.count) / (warm / 1000))
        let warmTotals = collector.files.map { $0.1["total"] ?? 0 }
        r.add("propose.warm.p50_ms", pct(warmTotals, 0.5))
        r.add("propose.warm.p95_ms", pct(warmTotals, 0.95))
        Perf.enabled = false
        Perf.onFile = nil

        // Search as you type: every prefix of each query from 2 characters.
        log("Search…")
        var keystrokes: [Double] = []
        var first = 0.0
        Perf.enabled = true
        let searchTimes = Perf.FileTimes()
        for (qi, q) in queries.enumerated() {
            for n in 2...q.count {
                let prefix = String(q.prefix(n))
                let t = await Perf.$file.withValue(searchTimes) { await ms { _ = await SearchIndex.shared.search(prefix) } }
                if qi == 0 && n == 2 { first = t } else { keystrokes.append(t) }
            }
        }
        Perf.enabled = false
        for (k, v) in searchTimes.snapshot.sorted(by: { $0.key < $1.key }) { r.add("\(k).sum_ms", v) }
        r.add("search.first_ms", first)
        r.add("search.keystroke.p50_ms", pct(keystrokes, 0.5))
        r.add("search.keystroke.p95_ms", pct(keystrokes, 0.95))
        r.add("search.keystroke.max_ms", keystrokes.max() ?? 0)

        log("Ask…")
        var asks: [Double] = []
        for q in questions { asks.append(await ms { _ = await Ask.answer(q) }) }
        r.add("ask.p50_ms", pct(asks, 0.5))
        r.add("ask.max_ms", asks.max() ?? 0)

        log("Cleanup, Tidy, Duplicates…")
        var cleanupOptions = CleanupOptions()
        cleanupOptions.appFolders = []
        r.add("cleanup.enumerate_ms", ms { _ = Cleanup.enumerate([work], options: cleanupOptions) })
        r.add("cleanup.report_ms", ms { _ = Cleanup.report([work], options: cleanupOptions) })
        r.add("cleanup.report_again_ms", ms { _ = Cleanup.report([work], options: cleanupOptions) })
        let tidyRoot = try tidyFixture(in: o.dir)
        r.add("tidy.plan_ms", ms { _ = FolderTidy.plan(tidyRoot, settings: settings) })
        var sets: [DuplicateSet] = []
        r.add("duplicates.sets_ms", ms { sets = Duplicates.sets(urls) })
        var report = CleanupReport(folders: [], sections: [], reclaimableBytes: 0)
        report = Cleanup.report([work], options: cleanupOptions)
        // Results, to check a speedup changed no set or suggestion.
        let found = sets.map { "\($0.kind.rawValue)\t\($0.members.map(\.url.lastPathComponent).joined(separator: " | "))\tkeep \($0.keep)" }.sorted()
            + report.sections.flatMap { sec in sec.items.map { "cleanup \(sec.kind)\t\(($0.path as NSString).lastPathComponent)\t\($0.reason)" } }.sorted()
        try found.joined(separator: "\n").write(to: o.dir.appendingPathComponent("bench-sets-\(o.label).tsv"), atomically: true, encoding: .utf8)

        // Apply: file the sure proposals from a copy of the corpus, then index them as the app does.
        log("Apply…")
        let lib = Library(directory: URL(fileURLWithPath: data).appendingPathComponent("bench-library", isDirectory: true),
                          trashDirectory: work.appendingPathComponent(".trash", isDirectory: true))
        var s = settings
        s.addFinderTags = false
        let chosen = proposals.filter(\.included)
        r.add("apply.files", Double(chosen.count))
        var batch: Batch?
        r.add("apply.move_ms", await ms { batch = await lib.apply(chosen, settings: s, origin: .manual).batch })
        r.add("apply.index_ms", await ms {
            await SearchIndex.shared.record(moves: batch?.moves ?? [])
        })
        r.add("library.recent5000_ms", await ms { _ = await SearchIndex.shared.recent(limit: 5000) })
        try? fm.removeItem(at: work)
        r.add("memory.peak_mb", peakMemoryMB())
        return r
    }

    /// 60 folders with names Tidy groups (trips, years, projects), 3 small files each.
    static func tidyFixture(in dir: URL) throws -> URL {
        let root = dir.appendingPathComponent("tidy", isDirectory: true)
        let fm = FileManager.default
        if fm.fileExists(atPath: root.path) { return root }
        let names = ["Tokyo trip", "Japan 2025", "Paris trip", "Goa 2024", "Invoices 2024", "Invoices 2025", "Taxes 2023", "Taxes 2024",
                     "Project Alpha", "Project Beta", "alpha-design", "beta-notes", "Wedding photos", "Wedding guests", "Resume old", "Resume 2025",
                     "Screenshots old", "Screenshots 2024", "Receipts Jan", "Receipts Feb", "Receipts Mar", "Client Acme", "Client Globex",
                     "Course notes", "Course videos", "Lisbon 2023", "Lisbon photos", "Bills", "Bills 2025", "Contracts"]
        for (i, n) in (names + names.map { $0 + " copy" }).enumerated() {
            let f = root.appendingPathComponent(n, isDirectory: true)
            try fm.createDirectory(at: f, withIntermediateDirectories: true)
            for j in 0..<3 { try Data("file \(i) \(j)".utf8).write(to: f.appendingPathComponent("item\(j).txt")) }
        }
        return root
    }
}
