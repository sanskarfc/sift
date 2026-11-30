import XCTest
@testable import SiftCore

final class ParseTests: XCTestCase {
    func testAmounts() {
        XCTAssertEqual(Parse.amount(in: "Total   $138.80")?.display, "$138.80")
        XCTAssertEqual(Parse.amount(in: "TOTAL ₹1,486.00")?.display, "₹1,486")
        XCTAssertEqual(Parse.amount(in: "Amount 1,250.00 EUR")?.display, "€1,250")
        XCTAssertEqual(Parse.amount(in: "Rs. 2304")?.display, "₹2,304")
        XCTAssertNil(Parse.amount(in: "Seat 14C Gate B7"))
        XCTAssertEqual(Parse.amount(in: "Sub total 1,415.00", defaultSymbol: "₹")?.number, 1415)
        XCTAssertNil(Parse.amount(in: "CGST 2.5%", defaultSymbol: "₹"))
    }

    func testDates() {
        let f = { (s: String) in Parse.dates(in: s).first.map { Format.date($0.0) } }
        XCTAssertEqual(f("Issued 02 Oct 2026"), "2026-10-02")
        XCTAssertEqual(f("Screenshot 2026-11-13 at 09.41.22"), "2026-11-13")
        XCTAssertEqual(f("Sat, 06 Dec 2026 • Gates open"), "2026-12-06")
        XCTAssertNil(f("Boarding time 06:10"))
    }

    func testNames() {
        XCTAssertEqual(Format.cleanName("Nimbus Cloud Services, Inc."), "Nimbus Cloud Services")
        XCTAssertEqual(Format.cleanName("DAILY BASKET"), "Daily Basket")
        XCTAssertEqual(Format.cleanName("HDFC Bank Ltd"), "HDFC Bank")
        XCTAssertEqual(Format.cleanName("Lumen Studio LLP"), "Lumen Studio")
        XCTAssertEqual(Format.headline("flight status of iPhone"), "Flight Status of iPhone")
        XCTAssertEqual(Format.sanitize("a/b: c  d."), "a-b- c d")
    }

    func testPersonChosenNames() {
        XCTAssertTrue(Namer.looksChosenByPerson("Q3 roadmap draft"))
        XCTAssertTrue(Namer.looksChosenByPerson("Wedding guest list"))
        XCTAssertFalse(Namer.looksChosenByPerson("IMG_5019"))
        XCTAssertTrue(Namer.looksChosenByPerson("Budget_2026 (1)"))
        for keep in ["demo-dashboard", "biswajit-review", "settings-demo", "ElevenLabs_2026-10-19T07_08_09_Elara - Crisp Pro Narrator", "supahealth-logo", "nyc_washington", "elec bill"] {
            XCTAssertTrue(Namer.looksChosenByPerson(keep), keep)
        }
        for generic in ["00242", "c186eb7e-f2a8-4990-bf65-2077b53fefec", "ChatGPT Image Jan 20, 2026, 01_25_57 PM", "IMG_0186", "f1040", "tweet-2008772954369483153", "Screen Recording 2026-10-19 at 5.26.13 PM", "WhatsApp Video 2026-07-21 at 18.06.33", "scan0001"] {
            XCTAssertFalse(Namer.looksChosenByPerson(generic), generic)
        }
        XCTAssertFalse(Namer.looksChosenByPerson("download (28)"))
        XCTAssertFalse(Namer.looksChosenByPerson("166623"))
        XCTAssertFalse(Namer.looksChosenByPerson("Screenshot 2026-11-13 at 09.41.22"))
    }
}

final class NamerTests: XCTestCase {
    func analysis(_ kind: DocKind, who: String? = nil, what: String? = nil, amount: String? = nil, date: String? = nil) -> Analysis {
        var a = Analysis(kind: kind, who: who, what: what, amount: amount, date: date.flatMap { Parse.dates(in: $0).first?.0 }, category: kind.defaultCategory, confidence: 0.95)
        a.fieldConfidence = ["who": 1, "date": 1]
        return a
    }

    func testTemplateOrderAndTokens() {
        let a = analysis(.invoice, who: "Nimbus Cloud Services", amount: "$138.80", date: "2026-10-02")
        let url = URL(fileURLWithPath: "/tmp/invoice (3).pdf")
        XCTAssertEqual(Namer.name(for: a, original: url, settings: Settings()), "Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf")
        var s = Settings(); s.template = "{date} {who} {what} {amount}"
        XCTAssertEqual(Namer.name(for: a, original: url, settings: s), "2026-10-02 Nimbus Cloud Services Invoice $138.80.pdf")
        let tokens = Namer.tokens(for: a, original: url, settings: Settings())!
        XCTAssertEqual(tokens.map(\.field), [.who, .what, .date, .amount])
    }

    func testPhotoNamesPlaceOnce() {
        var a = analysis(.photo, what: "Beach Sunset", date: "2026-01-04")
        a.place = "Goa"; a.confidence = 0.9
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/IMG_1.HEIC"), settings: Settings()), "Beach Sunset Goa 2026-01-04.HEIC")
    }

    func testMediaKeepsMeaningfulNames() {
        var v = analysis(.video, date: "2026-03-11"); v.confidence = 0.95
        XCTAssertEqual(Namer.name(for: v, original: URL(fileURLWithPath: "/tmp/demo-dashboard.mp4"), settings: Settings()), "demo-dashboard.mp4")
        XCTAssertEqual(Namer.name(for: v, original: URL(fileURLWithPath: "/tmp/00242.mp4"), settings: Settings()), "Video 2026-03-11.mp4")
        var a = analysis(.audio, date: "2026-10-19"); a.confidence = 0.9
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/ElevenLabs_Elara narrator.mp3"), settings: Settings()), "ElevenLabs_Elara narrator.mp3")
    }

    func testScreenRecordingKeepsKindAndTime() {
        let x = Extraction(url: URL(fileURLWithPath: "/tmp/Screen Recording 2026-10-19 at 5.26.13 PM.mov"))
        let a = Analyzer.analyze(x)
        XCTAssertEqual(Namer.name(for: a, original: x.url, settings: Settings()), "Screen Recording 2026-10-19 17.26.mov")
    }

    func testDescriptiveDocumentNeedsRealGain() {
        let a = analysis(.invoice, who: "Brightwave Energy", amount: "₹2,304", date: "2026-11-04")
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/elec bill.pdf"), settings: Settings()), "Brightwave Energy Invoice 2026-11-04 ₹2,304.pdf")
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/brightwave nov.pdf"), settings: Settings()), "brightwave nov.pdf")
    }

    func testPeriodDates() {
        let a = analysis(.statement, who: "HDFC Bank", date: "2026-10-31")
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/stmt.pdf"), settings: Settings()), "HDFC Bank Statement 2026-10.pdf")
    }

    func testLeavesAloneWhenUnsureOrPersonNamed() {
        var a = analysis(.invoice, who: "Nimbus")
        a.confidence = 0.4
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/x.pdf"), settings: Settings()), "x.pdf")
        let b = analysis(.invoice, who: "Nimbus", date: "2026-10-02")
        XCTAssertEqual(Namer.name(for: b, original: URL(fileURLWithPath: "/tmp/Nimbus october invoice.pdf"), settings: Settings()), "Nimbus october invoice.pdf")
        XCTAssertEqual(Namer.name(for: analysis(.archive), original: URL(fileURLWithPath: "/tmp/a.zip"), settings: Settings()), "a.zip")
    }

    func testLengthCap() {
        let a = analysis(.document, who: "An Extraordinarily Long Organisation Name For Testing Purposes", what: "A very long title that goes on and on about many many things indeed", date: "2026-01-01")
        let n = Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/document.pdf"), settings: Settings())
        XCTAssertLessThanOrEqual((n as NSString).deletingPathExtension.count, 80, n)
        XCTAssertTrue(n.contains("2026-01-01"))
    }
}

final class PipelineTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-tests-\(UUID().uuidString)")
        _ = try Samples.make(in: dir)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func testSamplesAreNamedAndSorted() async throws {
        let ps = await Scanner.scan([dir], settings: Settings())
        let by = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0) })
        XCTAssertEqual(by["invoice.pdf"]?.newName, "Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf")
        XCTAssertEqual(by["invoice.pdf"]?.category, "Finance")
        XCTAssertEqual(by["document.pdf"]?.newName, "Brightwave Energy Bill 2026-11-04 ₹2,304.pdf")
        XCTAssertEqual(by["IMG_4100.JPG"]?.newName, "Daily Basket Receipt 2026-11-09 ₹1,486.JPG")
        XCTAssertEqual(by["IMG_5019.PNG"]?.newName, "Indus Airways Boarding Pass BOM-DEL 2026-11-16.PNG")
        XCTAssertEqual(by["IMG_5019.PNG"]?.category, "Travel")
        XCTAssertEqual(by["untitled.txt"]?.newName, "Lumen Studio Offer Letter 2027-01-05.txt")
        XCTAssertEqual(by["brand-assets-final.zip"]?.newName, "brand-assets-final.zip")
        XCTAssertTrue(by["Screenshot 2026-11-13 at 09.41.22.png"]?.newName.hasPrefix("Screenshot Flight Status 2026-11-13") ?? false)
        XCTAssertEqual(by["download (28).png"]?.newName, "Arijit Live Ticket 2026-12-06 ₹4,998.png", "the ₹ that OCR reads as 2 is recovered")
        // Evidence boxes exist for the invoice fields.
        let fields = Set(by["invoice.pdf"]!.analysis.evidence.filter { $0.box != nil }.map(\.field))
        XCTAssertTrue(fields.isSuperset(of: [.who, .amount, .date]))
        XCTAssertEqual(by["invoice.pdf"]?.analysis.band, .sure)
    }

    func testApplyAndUndoRoundTrip() async throws {
        let lib = Library(directory: dir.appendingPathComponent(".state"))
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".state"), withIntermediateDirectories: true)
        let before = Set(try FileManager.default.contentsOfDirectory(atPath: dir.path))
        var ps = await Scanner.scan([dir], settings: Settings())
        for i in ps.indices { ps[i].included = true }
        var s = Settings(); s.addFinderTags = false
        let (batch, failures) = await lib.apply(ps, settings: s, origin: .manual)
        XCTAssertTrue(failures.isEmpty)
        let moved = try XCTUnwrap(batch)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("Finance/Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf").path))
        let errors = await lib.undo(batch: moved.id)
        XCTAssertTrue(errors.isEmpty, "\(errors)")
        let after = Set(try FileManager.default.contentsOfDirectory(atPath: dir.path))
        XCTAssertEqual(before, after, "undo must restore every file under its old name and remove empty folders")
    }

    func testCollisionGetsNumber() throws {
        try "".write(to: dir.appendingPathComponent("x.txt"), atomically: true, encoding: .utf8)
        XCTAssertEqual(Namer.uniqueURL(for: "x.txt", in: dir).lastPathComponent, "x 2.txt")
        XCTAssertEqual(Namer.uniqueURL(for: "x.txt", in: dir, reserved: [dir.appendingPathComponent("x 2.txt").path.lowercased()]).lastPathComponent, "x 3.txt")
    }

    func testSearchByMeaning() async throws {
        let index = SearchIndex(directory: dir)
        for p in await Scanner.scan([dir], settings: Settings()) {
            await index.record(p.analysis, text: p.analysis.excerpt, at: p.source, originalName: p.originalName)
        }
        let flight = await index.search("flight to delhi")
        XCTAssertTrue(["IMG_5019.PNG", "Screenshot 2026-11-13 at 09.41.22.png"].contains(flight.first?.file.url.lastPathComponent ?? ""), "\(flight.map(\.file.url.lastPathComponent))")
        let groceries = await index.search("groceries")
        XCTAssertEqual(groceries.first?.file.url.lastPathComponent, "IMG_4100.JPG")
    }

    func testDuplicates() throws {
        let a = dir.appendingPathComponent("invoice.pdf"), b = dir.appendingPathComponent("invoice copy.pdf")
        try FileManager.default.copyItem(at: a, to: b)
        let groups = Duplicates.groups(Scanner.candidates(in: dir, settings: Settings()))
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0].map(\.lastPathComponent)), ["invoice.pdf", "invoice copy.pdf"])
    }
}

final class RulesAndHistoryTests: XCTestCase {
    var dir: URL!
    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-rules-\(UUID().uuidString)")
        _ = try Samples.make(in: dir)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".state"), withIntermediateDirectories: true)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func testAliasRouteAndIgnoreRules() async throws {
        var s = Settings()
        s.rules = [
            .alias("Nimbus Cloud Services", to: "Nimbus"),
            .route(.from, "Lumen Studio", to: "Work/Clients/Lumen"),
            .ignore(.nameContains, "brand-assets"),
        ]
        let ps = await Scanner.scan([dir], settings: s)
        let by = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0) })
        XCTAssertEqual(by["invoice.pdf"]?.newName, "Nimbus Invoice 2026-10-02 $138.80.pdf")
        XCTAssertEqual(by["untitled.txt"]?.category, "Work/Clients/Lumen")
        XCTAssertEqual(by["brand-assets-final.zip"]?.included, false)
        XCTAssertEqual(by["brand-assets-final.zip"]?.category, "")
    }

    func testRestoreConflictAndRedo() async throws {
        let lib = Library(directory: dir.appendingPathComponent(".state"))
        var s = Settings(); s.addFinderTags = false
        let ps = await Scanner.scan(files: [dir.appendingPathComponent("invoice.pdf")], settings: s)
        let applied = await lib.apply(ps, settings: s, origin: .manual)
        let batch = try XCTUnwrap(applied.batch)
        // Something new takes the old name before undo.
        try "x".write(to: dir.appendingPathComponent("invoice.pdf"), atomically: true, encoding: .utf8)
        _ = await lib.undo(batch: batch.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("invoice (restored).pdf").path))
        let hist = await lib.history()
        XCTAssertEqual(hist.first?.moves.first?.problem, "Restored as invoice (restored).pdf")
        let errs = await lib.redo(batch: batch.id)
        XCTAssertTrue(errs.isEmpty, "\(errs)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("Finance/Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf").path))
    }

    func testUndoFindsFileUserMoved() async throws {
        let lib = Library(directory: dir.appendingPathComponent(".state"))
        var s = Settings(); s.addFinderTags = false
        let ps = await Scanner.scan(files: [dir.appendingPathComponent("document.pdf")], settings: s)
        let applied = await lib.apply(ps, settings: s, origin: .manual)
        let batch = try XCTUnwrap(applied.batch)
        let moved = batch.moves[0].to
        let elsewhere = dir.appendingPathComponent("elsewhere.pdf")
        try FileManager.default.moveItem(at: moved, to: elsewhere)
        let errs = await lib.undo(batch: batch.id)
        XCTAssertTrue(errs.isEmpty, "\(errs)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("document.pdf").path))
    }

    func testLearningSuggestsAfterThree() async {
        let l = Learning(directory: dir.appendingPathComponent(".state"))
        for _ in 0..<2 { await l.corrected(.who, from: "HDFC Bank Limited", to: "HDFC") }
        let none = await l.suggestions()
        XCTAssertTrue(none.isEmpty)
        await l.corrected(.who, from: "HDFC Bank Limited", to: "HDFC")
        let s = await l.suggestions()
        XCTAssertEqual(s.first?.rule.action, .callAs("HDFC"))
        await l.dismiss(s[0])
        let after = await l.suggestions()
        XCTAssertTrue(after.isEmpty)
    }
}

final class NewAPITests: XCTestCase {
    func testTokensForTypedName() {
        let a = Analysis(kind: .invoice, who: "Nimbus Cloud Services", amount: "$138.80", date: Parse.dates(in: "2026-10-02").first?.0, category: "Finance", confidence: 0.95)
        let t = Namer.tokens(forName: "Nimbus Cloud Services Invoice Oct $138.80.pdf", analysis: a)
        XCTAssertEqual(t.map(\.field), [.who, .what, nil, .amount])
    }

    func testSeparatorAndKindTemplate() {
        var s = Settings(); s.separator = "_"
        let a = Analysis(kind: .invoice, who: "Nimbus", date: Parse.dates(in: "2026-10-02").first?.0, category: "Finance", confidence: 0.95)
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/x1.pdf"), settings: s), "Nimbus_Invoice_2026-10-02.pdf")
        s.separator = " "; s.kindTemplates = ["invoice": "{date} {who}"]
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/x1.pdf"), settings: s), "2026-10-02 Nimbus.pdf")
    }

    func testLeftAloneReasonsAndSimilarDuplicates() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-new-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        _ = try Samples.make(in: dir)
        try "my notes".write(to: dir.appendingPathComponent("Wedding guest list.txt"), atomically: true, encoding: .utf8)
        let ps = await Scanner.scan([dir], settings: Settings())
        let by = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0) })
        XCTAssertEqual(by["Wedding guest list.txt"]?.leftAloneReason, .alreadyNamed)
        XCTAssertEqual(by["brand-assets-final.zip"]?.leftAloneReason, .sortedByTypeOnly)
        XCTAssertNil(by["invoice.pdf"]?.leftAloneReason)
        // A resized copy of a picture is a near-duplicate.
        let src = dir.appendingPathComponent("IMG_5019.PNG")
        let small = dir.appendingPathComponent("boarding small.png")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/sips"); p.arguments = ["-Z", "600", src.path, "--out", small.path]
        p.standardOutput = FileHandle.nullDevice; try p.run(); p.waitUntilExit()
        // And a resized text-heavy receipt (feature prints alone miss these).
        let r = Process(); r.executableURL = URL(fileURLWithPath: "/usr/bin/sips"); r.arguments = ["-Z", "600", dir.appendingPathComponent("IMG_4100.JPG").path, "--out", dir.appendingPathComponent("receipt small.jpg").path]
        r.standardOutput = FileHandle.nullDevice; try r.run(); r.waitUntilExit()
        let sets = Duplicates.sets(Scanner.candidates(in: dir, settings: Settings()))
        XCTAssertTrue(sets.contains { Set($0.members.map(\.url.lastPathComponent)) == ["IMG_4100.JPG", "receipt small.jpg"] }, "\(sets.map { $0.members.map(\.url.lastPathComponent) })")
        let similar = sets.first { $0.kind == .similar }
        XCTAssertEqual(Set(similar?.members.map(\.url.lastPathComponent) ?? []), ["IMG_5019.PNG", "boarding small.png"])
        XCTAssertEqual(similar.map { $0.members[$0.keep].url.lastPathComponent }, "IMG_5019.PNG")
    }
}

final class SubfolderTests: XCTestCase {
    func testSubfoldersOnlyWhenEnabledAndNeverSortedFolders() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-sub-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let fm = FileManager.default
        try fm.createDirectory(at: dir.appendingPathComponent("Trip/Day1"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("Finance"), withIntermediateDirectories: true)
        try "a".write(to: dir.appendingPathComponent("top.txt"), atomically: true, encoding: .utf8)
        try "b".write(to: dir.appendingPathComponent("Trip/Day1/deep.txt"), atomically: true, encoding: .utf8)
        try "c".write(to: dir.appendingPathComponent("Finance/done.txt"), atomically: true, encoding: .utf8)
        var s = Settings()
        XCTAssertEqual(Scanner.candidates(in: dir, settings: s).map(\.lastPathComponent), ["top.txt"])
        s.includeSubfolders[dir.standardizedFileURL.path] = true
        XCTAssertEqual(Set(Scanner.candidates(in: dir, settings: s).map(\.lastPathComponent)), ["top.txt", "deep.txt"])
    }
}

final class WatcherTests: XCTestCase {
    func testReportsSettledArrivalOnce() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-watch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try "old".write(to: dir.appendingPathComponent("old.txt"), atomically: true, encoding: .utf8)
        let got = expectation(description: "arrival")
        let seen = Box()
        let w = FolderWatcher { urls in seen.add(urls.map(\.lastPathComponent)); got.fulfill() }
        w.settle = 0.5
        w.watch([dir])
        try await Task.sleep(for: .milliseconds(600))
        try "new".write(to: dir.appendingPathComponent("new.txt"), atomically: true, encoding: .utf8)
        await fulfillment(of: [got], timeout: 8)
        w.stop()
        XCTAssertEqual(seen.items, ["new.txt"])
    }
}

final class Box: @unchecked Sendable {
    private let lock = NSLock(); private var _items: [String] = []
    func add(_ x: [String]) { lock.lock(); _items += x; lock.unlock() }
    var items: [String] { lock.lock(); defer { lock.unlock() }; return _items }
}
