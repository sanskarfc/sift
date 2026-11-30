import XCTest
@testable import SiftCore

/// A temp folder with a private data directory; never touches the user's data.
class IntelligenceTestCase: XCTestCase {
    var dir: URL!
    var data: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-w1-\(UUID().uuidString)").resolvingSymlinksInPath()
        data = dir.appendingPathComponent(".data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        setenv("SIFT_DATA_DIR", data.path, 1)
    }

    override func tearDown() async throws {
        unsetenv("SIFT_DATA_DIR")
        try? FileManager.default.removeItem(at: dir)
    }

    func write(_ name: String, _ text: String, in folder: URL? = nil) throws -> URL {
        let f = folder ?? dir!
        try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        let u = f.appendingPathComponent(name)
        try text.write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    /// Read a file the way a scan does and hand it to the index.
    func observe(_ u: URL, into index: SearchIndex) async {
        let x = await Extractor.extract(u)
        var a = Analyzer.analyze(x)
        a.sceneLabels = x.imageLabels
        await index.observe(x, a, at: u)
    }
}

final class IndexTests: IntelligenceTestCase {
    func testMigratesIndexJSON() async throws {
        let f = try write("Nimbus Invoice.txt", "Nimbus Cloud Services\nInvoice total $138.80")
        let old = IndexedFile(path: f.path, originalName: "invoice.txt",
                              analysis: Analysis(kind: .invoice, who: "Nimbus Cloud Services", amount: "$138.80", category: "Finance"),
                              text: "Nimbus Cloud Services\nInvoice total $138.80", vector: nil)
        try JSONEncoder().encode([f.path: old]).write(to: data.appendingPathComponent("index.json"))
        let index = SearchIndex(directory: data)
        let count = await index.count
        XCTAssertEqual(count, 1)
        let hits = await index.search("nimbus")
        XCTAssertEqual(hits.first?.file.path, f.path)
        XCTAssertEqual(hits.first?.file.isSorted, true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: data.appendingPathComponent("index.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: data.appendingPathComponent("index.json.migrated").path))
        // Opening again doesn't import twice.
        let again = await SearchIndex(directory: data).count
        XCTAssertEqual(again, 1)
    }

    func testScannedButNotAppliedFileIsFoundBySearch() async throws {
        _ = try Samples.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        _ = try await AgentAPI.scan([dir.path], settings: s)
        let hits = await AgentAPI.search("electricity")
        XCTAssertEqual(hits.first?.name, "document.pdf", "\(hits.map(\.name))")
        let shop = await AgentAPI.search("daily basket")
        XCTAssertEqual(shop.first?.name, "IMG_4100.JPG")
        let entry = await SearchIndex.shared.entry(for: dir.appendingPathComponent("document.pdf"))
        XCTAssertEqual(entry?.isSorted, false, "scanned only, so not sorted")
        XCTAssertEqual(hits.first?.sorted, false, "agent JSON says it was only read")
    }

    func testRecordAfterApplyKeepsFullTextAndMarksSorted() async throws {
        let index = SearchIndex(directory: data)
        let long = (1...400).map { "Line \($0) of the quarterly report about otters" }.joined(separator: "\n") + "\nThe secret word is pumpernickel."
        let f = try write("notes.txt", long)
        await observe(f, into: index)
        let moved = dir.appendingPathComponent("Work").appendingPathComponent("Otter Report.txt")
        try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: f, to: moved)
        await index.record(Analysis(kind: .report, what: "Otter Report", category: "Work"), text: "short excerpt", at: moved, originalName: "notes.txt")
        let hits = await index.search("pumpernickel")
        XCTAssertEqual(hits.first?.file.path, moved.path)
        XCTAssertEqual(hits.first?.file.isSorted, true)
        let n = await index.count
        XCTAssertEqual(n, 1)
    }

    func testFiftyThousandFilesSearchFast() async throws {
        let index = SearchIndex(directory: data)
        let vocab = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel", "india", "juliet", "kilo", "lima",
                     "mike", "november", "oscar", "papa", "quebec", "romeo", "sierra", "tango", "uniform", "victor", "whiskey", "xray"]
        var rng = SystemRandomNumberGenerator()
        let dim = Embedder.vector("probe")?.count ?? 512
        var items: [(SearchIndex.Row, [Passage], String)] = []
        let real = dir.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let templates = (0..<64).map { _ in (0..<dim).map { _ in Float.random(in: -1...1, using: &rng) } }
        for i in 0..<50_000 {
            let planted = i % 2500 == 0
            var path = dir.appendingPathComponent("synthetic/\(i).txt").path
            var text = (0..<30).map { _ in vocab.randomElement(using: &rng)! }.joined(separator: " ")
            if planted {
                text += " zanzibar ledger"
                path = try write("\(i).txt", text, in: real).path
            }
            let v = templates[i % templates.count]
            let row = SearchIndex.Row(path: path, originalName: "\(i).txt", analysis: Analysis(kind: .document, category: "Work"), state: .seen,
                                      text: text, labels: [], vector: v, feature: nil, size: 1, mtime: 0)
            items.append((row, [Passage(path: path, page: 0, text: text, lines: [])], "\(i) Document Work"))
        }
        await index.storeBatch(items)
        let count = await index.count
        XCTAssertEqual(count, 50_000)
        _ = await index.search("zanzibar ledger") // warm the vector cache
        let t = Date()
        let hits = await index.search("zanzibar ledger")
        let ms = Date().timeIntervalSince(t) * 1000
        XCTAssertEqual(hits.count, 20)
        print("50k search: \(Int(ms)) ms")
        XCTAssertLessThan(ms, 150, "search took \(Int(ms)) ms")
    }

    func testFolderStatsAndMovedFolder() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("a.txt", "Brightwave electricity bill for October", in: dir.appendingPathComponent("paper-era-web"))
        let b = try write("b.txt", "Brightwave electricity bill for November", in: dir.appendingPathComponent("paper-era-web/src"))
        let c = try write("c.txt", "Lumen Studio invoice")
        for u in [a, b, c] { await observe(u, into: index) }
        let web = dir.appendingPathComponent("paper-era-web")
        let st = await index.stats(under: web)
        XCTAssertEqual(st.files, 2)
        XCTAssertGreaterThan(st.bytes, 0)
        let to = dir.appendingPathComponent("paper-era/paper-era-web")
        try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: web, to: to)
        await index.moved(folder: web, to: to)
        let moved = await index.stats(under: to), left = await index.stats(under: web)
        XCTAssertEqual(moved.files, 2)
        XCTAssertEqual(left.files, 0)
        let e = await index.entry(for: to.appendingPathComponent("src/b.txt"))
        XCTAssertNotNil(e)
    }

    func testForgetFolderRemovesRowsAndVectors() async throws {
        let index = SearchIndex(directory: data)
        let keep = try write("keep.txt", "Brightwave electricity bill for October")
        let gone = try write("gone.txt", "Brightwave electricity bill for November", in: dir.appendingPathComponent("Private"))
        await observe(keep, into: index)
        await observe(gone, into: index)
        let before = await index.rowCount("chunks")
        await index.forget(folder: dir.appendingPathComponent("Private"))
        let files = await index.rowCount("files"), chunks = await index.rowCount("chunks"), fts = await index.rowCount("chunks_fts")
        XCTAssertEqual(files, 1)
        XCTAssertLessThan(chunks, before)
        XCTAssertEqual(chunks, fts, "full-text rows go with their passages")
        let hits = await index.search("electricity bill")
        XCTAssertEqual(hits.map(\.file.path), [keep.path])
        await index.erase()
        let after = await index.count, ftsAfter = await index.rowCount("chunks_fts")
        XCTAssertEqual(after, 0)
        XCTAssertEqual(ftsAfter, 0)
    }

    func testIndexFileIsPrivate() async throws {
        let index = SearchIndex(directory: data)
        await observe(try write("a.txt", "hello index"), into: index)
        for name in ["index.sqlite", "index.sqlite-wal"] {
            let p = data.appendingPathComponent(name).path
            guard FileManager.default.fileExists(atPath: p) else { continue }
            let mode = (try FileManager.default.attributesOfItem(atPath: p)[.posixPermissions] as? NSNumber)?.intValue
            XCTAssertEqual(mode, 0o600, name)
        }
    }

    func testExcludedFolderNeverAppears() async throws {
        let index = SearchIndex(directory: data)
        let secret = dir.appendingPathComponent("Medical")
        let a = try write("scan.txt", "Blood test results from Lakeside Clinic", in: secret)
        _ = try write("other.txt", "Lakeside Clinic parking receipt")
        await index.exclude(folder: secret)
        await observe(a, into: index)
        let crawler = IndexCrawler()
        await crawler.start(folders: [dir], settings: Settings(), index: index)
        await crawler.wait()
        let hits = await index.search("lakeside clinic")
        XCTAssertFalse(hits.contains { $0.file.path.hasPrefix(secret.path) })
        XCTAssertEqual(hits.count, 1)
        let status = await index.status()
        XCTAssertEqual(status.excluded, [secret.path])
    }

    func testCrawlPausesResumesAndReportsProgress() async throws {
        let index = SearchIndex(directory: data)
        for i in 0..<6 { _ = try write("note \(i).txt", "Crawl note number \(i) about kayaks") }
        let repo = dir.appendingPathComponent("project")
        _ = try write("README.md", "kayaks inside a repo", in: repo)
        try FileManager.default.createDirectory(at: repo.appendingPathComponent(".git"), withIntermediateDirectories: true)
        _ = try write(".hidden.txt", "hidden kayaks")
        let crawler = IndexCrawler()
        await crawler.setAfterFile { n in if n == 2 { await crawler.pause() } }
        await crawler.start(folders: [dir], settings: Settings(), index: index)
        for _ in 0..<200 { if await crawler.progress.state == .paused { break }; try await Task.sleep(for: .milliseconds(10)) }
        var p = await crawler.progress
        XCTAssertEqual(p.state, .paused)
        XCTAssertEqual(p.done, 2)
        XCTAssertEqual(p.total, 6, "repo and hidden files are out of scope")
        try await Task.sleep(for: .milliseconds(100))
        let stillTwo = await crawler.progress.done
        XCTAssertEqual(stillTwo, 2, "nothing is read while paused")
        await crawler.setAfterFile(nil)
        await crawler.resume()
        await crawler.wait()
        p = await crawler.progress
        XCTAssertEqual(p.state, .finished)
        XCTAssertEqual(p.indexed, 6)
        let count = await index.count
        XCTAssertEqual(count, 6)
        // A second crawl skips unchanged files.
        await crawler.start(folders: [dir], settings: Settings(), index: index)
        await crawler.wait()
        let again = await crawler.progress
        XCTAssertEqual(again.unchanged, 6)
        XCTAssertEqual(again.indexed, 0)
    }

    func testFullTextBeyondNamingLimit() async throws {
        let index = SearchIndex(directory: data)
        let body = (1...3000).map { "Paragraph \($0) is filler text for a long manual." }.joined(separator: "\n") + "\nAppendix: the torque setting is 42 Nm."
        let f = try write("manual.txt", body)
        await observe(f, into: index)
        let hits = await index.search("torque setting")
        XCTAssertEqual(hits.first?.file.path, f.path)
        XCTAssertTrue(hits.first?.passage?.text.contains("42 Nm") ?? false)
    }
}

final class UndoSearchTests: IntelligenceTestCase {
    /// Sort the sample files, undo, then search: the invoice must be found where it is again (regression:
    /// after undo, "nimbus" returned photos and no invoice).
    func testSearchFindsFilesPutBackByUndo() async throws {
        _ = try Samples.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        let index = SearchIndex.shared
        let proposals = await Scanner.scan([dir], settings: s)
        let lib = Library(directory: data, trashDirectory: dir.appendingPathComponent(".trash"))
        let (batch, _) = await lib.apply(proposals.filter(\.included), settings: s, origin: .manual)
        let b = try XCTUnwrap(batch)
        // As the app does after a sort.
        for m in b.moves where !m.toTrash { await index.record(m.analysis, text: m.analysis.excerpt, at: m.to, originalName: m.from.lastPathComponent) }
        let sorted = await index.search("nimbus")
        XCTAssertTrue(sorted.first?.file.path.contains("Nimbus") == true, "\(sorted.map(\.file.path))")
        _ = await lib.undo(batch: b.id)
        // As the app does after an undo.
        for m in b.moves where !m.toTrash && m.effectiveKind == .move && FileManager.default.fileExists(atPath: m.from.path) {
            await index.moved(from: m.to, to: m.from)
        }
        let back = await index.search("nimbus")
        XCTAssertEqual(back.first?.file.originalName, "invoice.pdf", "\(back.map(\.file.path))")
        XCTAssertTrue(back.first.map { FileManager.default.fileExists(atPath: $0.file.path) } == true)
        XCTAssertEqual(back.first?.file.path, SearchIndex.storedPath(dir.appendingPathComponent("invoice.pdf")))
    }
}

final class ExtractionCacheTests: IntelligenceTestCase {
    /// A rescan of unchanged files reads them from the cache and proposes exactly the same; a changed file is read again.
    func testRescanUsesCacheAndMatchesAndChangedFileIsReadAgain() async throws {
        _ = try Samples.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        let first = await Scanner.scan([dir], settings: s)
        let index = SearchIndex.shared
        for p in first { let hit = await index.extract(p.source); XCTAssertTrue(hit.cached, p.originalName) }
        let again = await Scanner.scan([dir], settings: s)
        XCTAssertEqual(first.map(\.newName), again.map(\.newName))
        XCTAssertEqual(first.map(\.analysis), again.map(\.analysis))
        let notes = dir.appendingPathComponent("untitled.txt")
        try "Electricity bill from Brightwave Energy, total ₹999.00".write(to: notes, atomically: true, encoding: .utf8)
        let changed = await index.extract(notes)
        XCTAssertFalse(changed.cached)
        XCTAssertTrue(changed.x.text.contains("Brightwave"))
        await index.erase()
        let erased = await index.extract(dir.appendingPathComponent("invoice.pdf"))
        XCTAssertFalse(erased.cached, "Erase forgets cached text too")
    }
}

final class FaintTextTests: XCTestCase {
    /// A photo of a sign with faint lettering: the text must be read (a "no text detected" shortcut once skipped it).
    func testFaintSignInPhotoIsRead() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-faint-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var read = 0
        for i in 0..<3 {
            var rng = BenchCorpus.RNG(s: UInt64(0xFA17 + i))
            let u = dir.appendingPathComponent("IMG_\(i).JPG")
            try AccuracySet.writeJPEG(AccuracySet.faintSignPhoto("PLATFORM 4", contrast: 0.15, size: 110, rng: &rng), to: u, quality: 0.85, camera: true)
            let x = await Extractor.extract(u)
            if x.text.uppercased().contains("PLATFORM") { read += 1 }
        }
        XCTAssertGreaterThanOrEqual(read, 2, "faint sign text should be read")
    }
}
