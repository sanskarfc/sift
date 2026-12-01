import XCTest
@testable import SiftCore

/// A deterministic stand-in for a meaning model: a bag of character trigrams hashed into 64 dimensions.
final class FakeEmbedder: TextEmbedder, @unchecked Sendable {
    let id: String
    let documentChars = 500
    let calibration = SemanticCalibration(floor: 0.2, weight: 0.9, askFloor: 0.5)
    private let lock = NSLock()
    private(set) var queries: [String] = []
    private(set) var documents = 0
    init(id: String = "fake-1") { self.id = id }

    func vectors(_ texts: [String], query: Bool) -> [[Float]?] {
        lock.lock()
        if query { queries += texts } else { documents += texts.count }
        lock.unlock()
        return texts.map { t in
            var v = [Float](repeating: 0, count: 64)
            let s = Array(t.lowercased().unicodeScalars)
            guard s.count >= 3 else { return nil }
            for i in 0..<(s.count - 2) {
                var h: UInt32 = 2166136261
                for c in s[i...i + 2] { h = (h ^ c.value) &* 16777619 }
                v[Int(h % 64)] += 1
            }
            return Embedder.normalized(v)
        }
    }
}

final class BetterSearchTests: IntelligenceTestCase {
    func testVectorsOfAnotherModelAreAPerFileSetThatSearchUsesOnlyWhenAsked() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("a.txt", "Brightwave Energy electricity bill for October")
        let b = try write("b.txt", "Recipe for banana bread with walnuts")
        await observe(a, into: index); await observe(b, into: index)
        let fake = FakeEmbedder()
        var c = await index.coverage(model: fake.id)
        XCTAssertEqual(c.have, 0); XCTAssertEqual(c.total, 2)
        await SemanticPreparer.fill(index: index, model: fake)
        c = await index.coverage(model: fake.id)
        XCTAssertEqual(c.have, 2)
        XCTAssertEqual(fake.documents, 2)
        // Apple's set is untouched and still used by default: the fake model is never asked to embed a query.
        _ = await index.search("electricity")
        XCTAssertTrue(fake.queries.isEmpty)
        await index.useSemanticModel(fake)
        _ = await index.search("electricity")
        XCTAssertEqual(fake.queries, ["electricity"])
        let near = await index.nearest("banana bread walnuts", model: fake, limit: 1)
        XCTAssertEqual(near.first, SearchIndex.storedPath(b))
    }

    func testChangedTextDropsTheOtherModelsVectorButKeepsItOnUnchangedRewrite() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("a.txt", "Brightwave Energy electricity bill for October")
        await observe(a, into: index)
        let fake = FakeEmbedder()
        await SemanticPreparer.fill(index: index, model: fake)
        await observe(a, into: index)   // same text again
        var c = await index.coverage(model: fake.id)
        XCTAssertEqual(c.have, 1)
        try "Brightwave Energy electricity bill for November, amount due $80".write(to: a, atomically: true, encoding: .utf8)
        await observe(a, into: index)
        c = await index.coverage(model: fake.id)
        XCTAssertEqual(c.have, 0, "a vector made from old text must not survive")
    }

    func testSwitchIsOneRowAndAMissingModelFallsBackToApple() async throws {
        let index = SearchIndex(directory: data)
        _ = try write("a.txt", "Electricity bill")
        var m = await index.semanticModel()
        XCTAssertEqual(m.id, AppleEmbedder.modelID)
        // Switched to a model that is not installed here: Apple's set, no error, no rebuild.
        await index.activate(model: "embeddinggemma2-v1-768")
        let active = await index.activeModelID()
        XCTAssertEqual(active, "embeddinggemma2-v1-768")
        m = await index.semanticModel()
        XCTAssertEqual(m.id, AppleEmbedder.modelID)
        let hits = await index.search("electricity")
        XCTAssertNotNil(hits)
        await index.activate(model: nil)
        let none = await index.activeModelID()
        XCTAssertNil(none)
    }

    func testRemoveForgetAndEraseDropVectors() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("a.txt", "Electricity bill from Brightwave")
        let b = try write("b.txt", "Water bill from Riverbend")
        await observe(a, into: index); await observe(b, into: index)
        let fake = FakeEmbedder()
        await SemanticPreparer.fill(index: index, model: fake)
        await index.activate(model: fake.id)
        await index.forget(a)
        var n = await index.rowCount("vectors")
        XCTAssertEqual(n, 1)
        let freed = await index.removeVectors(model: fake.id)
        XCTAssertGreaterThan(freed, 0)
        n = await index.rowCount("vectors")
        XCTAssertEqual(n, 0)
        let active = await index.activeModelID()
        XCTAssertNil(active, "removing the model in use switches back to Apple's set")
        await SemanticPreparer.fill(index: index, model: fake)
        await index.erase()
        n = await index.rowCount("vectors")
        XCTAssertEqual(n, 0)
    }

    func testPreparingWorksFromIndexedTextWhenTheFileIsGone() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("a.txt", "Electricity bill from Brightwave")
        await observe(a, into: index)
        try FileManager.default.removeItem(at: a)   // e.g. a disconnected drive
        let fake = FakeEmbedder()
        let done = await SemanticPreparer.fill(index: index, model: fake)
        XCTAssertEqual(done, 1)
        let c = await index.coverage(model: fake.id)
        XCTAssertEqual(c.have, 1)
    }

    func testAskUsesMeaningOnlyWithABetterModelAndAboveItsFloor() async throws {
        let index = SearchIndex(directory: data)
        let a = try write("bill.txt", "Brightwave Energy\nElectricity bill\nAmount due $84.20\nDue 12 Oct 2026")
        await observe(a, into: index)
        // No file has these words, so keyword Ask finds nothing.
        let q = "Brightwave Energie rechnung"
        var ans = await Ask.answer(q, index: index)
        XCTAssertFalse(ans.answered)
        let fake = FakeEmbedder()
        await SemanticPreparer.fill(index: index, model: fake)
        await index.useSemanticModel(fake)
        let matches = await index.meaningMatches(q)
        ans = await Ask.answer(q, index: index)
        if matches.isEmpty { XCTAssertFalse(ans.answered) } else {
            XCTAssertTrue(ans.answered)
            XCTAssertEqual(ans.citations.first.map { SearchIndex.storedPath(URL(fileURLWithPath: $0.path)) }, SearchIndex.storedPath(a))
            XCTAssertTrue(ans.totals.isEmpty, "never adds up by meaning")
        }
        // Unrelated question: under the floor, still Not found.
        ans = await Ask.answer("zzqx plmk vvbn", index: index)
        XCTAssertFalse(ans.answered)
    }

    func testCheckedRejectsNaNInfiniteAndZeroVectors() {
        XCTAssertNil(GemmaCoreML.checked([0, 0, 0]))
        XCTAssertNil(GemmaCoreML.checked([1, .nan, 0]))
        XCTAssertNil(GemmaCoreML.checked([1, .infinity, 0]))
        let v = GemmaCoreML.checked([3, 4])!
        XCTAssertEqual(v[0], 0.6, accuracy: 1e-6)
        XCTAssertEqual(v[1], 0.8, accuracy: 1e-6)
    }

    func testMatryoshkaTruncationRenormalises() {
        let v: [Float] = [0.6, 0.8, 0, 0]
        let t = Embedder.normalized(Array(v.prefix(1)))!
        XCTAssertEqual(t, [1])
    }

    // MARK: Model store

    /// A fake model folder packed the way scripts/make-model-asset packs the real one.
    func fakeAsset() throws -> (URL, ModelStore.Asset) {
        let src = dir.appendingPathComponent("asset-src/embeddinggemma2-v1/EmbeddingGemma2Text.mlmodelc", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try Data(repeating: 7, count: 1000).write(to: src.appendingPathComponent("model.mil"))
        let top = src.deletingLastPathComponent()
        try Data(repeating: 1, count: 4096).write(to: top.appendingPathComponent("embeddings.bf16"))
        try Data("{}".utf8).write(to: top.appendingPathComponent("tokenizer.json"))
        let aar = dir.appendingPathComponent("fake.aar")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/aa")
        p.arguments = ["archive", "-d", dir.appendingPathComponent("asset-src").path, "-o", aar.path]
        try p.run(); p.waitUntilExit()
        let bytes = (try FileManager.default.attributesOfItem(atPath: aar.path)[.size] as! NSNumber).int64Value
        return (aar, ModelStore.Asset(url: aar, bytes: bytes, sha256: try ModelStore.sha256(of: aar), unpackedBytes: 10_000))
    }

    func testInstallVerifiesUnpacksAndRemoves() async throws {
        let (_, asset) = try fakeAsset()
        XCTAssertFalse(ModelStore.isInstalled(.gemma2))
        try await ModelStore.install(.gemma2, asset: asset)
        XCTAssertTrue(ModelStore.isInstalled(.gemma2))
        XCTAssertEqual(ModelStore.installedSHA(.gemma2), asset.sha256)
        XCTAssertTrue(ModelStore.directory(.gemma2).path.hasPrefix(data.path), "models live in the data directory")
        XCTAssertFalse(FileManager.default.fileExists(atPath: ModelStore.partial(.gemma2).path))
        let freed = ModelStore.remove(.gemma2)
        XCTAssertGreaterThan(freed, 0)
        XCTAssertFalse(ModelStore.isInstalled(.gemma2))
    }

    func testFingerprintMismatchDiscardsTheDownload() async throws {
        var (_, asset) = try fakeAsset()
        asset.sha256 = String(repeating: "0", count: 64)
        do {
            try await ModelStore.install(.gemma2, asset: asset)
            XCTFail("must not install")
        } catch let f as ModelStore.Failure {
            XCTAssertEqual(f, .mismatch)
        }
        XCTAssertFalse(ModelStore.isInstalled(.gemma2))
        XCTAssertFalse(FileManager.default.fileExists(atPath: ModelStore.partial(.gemma2).path))
    }

    func testAPartialDownloadIsKeptAndCompleted() async throws {
        let (aar, asset) = try fakeAsset()
        try FileManager.default.createDirectory(at: ModelStore.root, withIntermediateDirectories: true)
        try Data(try Data(contentsOf: aar).prefix(100)).write(to: ModelStore.partial(.gemma2))
        XCTAssertEqual(ModelStore.partialBytes(.gemma2), 100)
        try await ModelStore.install(.gemma2, asset: asset)
        XCTAssertTrue(ModelStore.isInstalled(.gemma2))
    }

    func testPinnedAssetIsOurGitHubReleaseWithAFingerprint() {
        let a = ModelStore.pinned[.gemma2]!
        XCTAssertEqual(a.url.host, "github.com")
        XCTAssertTrue(a.url.path.contains("/releases/download/model-embeddinggemma2-v1/"))
        XCTAssertEqual(a.sha256.count, 64)
        XCTAssertGreaterThan(a.bytes, 100_000_000)
    }

    // MARK: Commands

    func testSearchModelCommandNeedsYesAndIsStatusOnlyOverMCP() async throws {
        let c = AgentCommands.named("search-model")!
        XCTAssertNotNil(c.mcpReadOnlySchema)
        let status = try await c.run(["args": ["status"]])
        XCTAssertTrue(status is BetterSearch.Status)
        for action in ["download", "remove"] {
            do { _ = try await c.run(["args": [action]]); XCTFail("\(action) without yes") } catch let e as AgentError { XCTAssertEqual(e.code, "needs_yes") }
            do { _ = try await c.run(["action": action, "yes": true, "_mcp": true]); XCTFail("\(action) over MCP") } catch let e as AgentError { XCTAssertEqual(e.code, "not_allowed") }
        }
    }

    // MARK: The real model (only when SIFT_TEST_GEMMA2_DIR points at an unpacked copy)

    func testRealModelTokenizesLikeTheReferenceAndGivesFiniteVectors() throws {
        guard let path = ProcessInfo.processInfo.environment["SIFT_TEST_GEMMA2_DIR"] else { throw XCTSkip("SIFT_TEST_GEMMA2_DIR not set") }
        let runner = try GemmaCoreML(directory: URL(fileURLWithPath: path))
        // From FluidUse's reference cases (sentence-transformers' tokenizer).
        XCTAssertEqual(runner.tokenizer.encode("title: none | text: Café crème, naïve résumé", maxLength: 512),
                       [2, 3250, 236787, 7293, 1109, 1816, 236787, 62367, 100479, 236764, 120362, 118515, 1])
        XCTAssertEqual(runner.tokenizer.encode("", maxLength: 512), [2, 1])
        let e = Gemma2Embedder(runner: runner)
        let vs = e.vectors(["बिजली का बिल", "Electricity bill", "ரயில் டிக்கெட்", String(repeating: "long text ", count: 400)], query: false)
        for v in vs {
            let v = try XCTUnwrap(v)
            XCTAssertEqual(v.count, 768)
            XCTAssertTrue(v.allSatisfy(\.isFinite))
        }
        XCTAssertEqual(runner.rejected, 0)
        XCTAssertGreaterThan(Embedder.cosine(e.vectors(["बिजली का बिल"], query: true)[0]!, vs[1]!), 0.6)
    }
}
