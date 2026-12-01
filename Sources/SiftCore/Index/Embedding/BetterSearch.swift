import Foundation

/// Better search: the optional multilingual meaning model (EmbeddingGemma 2 on Core ML). One engine object for the
/// app's card, `sift search-model` and MCP `sift_search_model` (status only).
///
/// Download → check → unpack → prepare (make a vector for every indexed file from the text already in the index,
/// most recently handled first, at utility priority, only while nothing is being read and not in Low Power Mode or
/// under thermal pressure) → switch. Until the switch, Search and Ask use Apple's vectors; the switch is one row in
/// the index. Removing it switches back at once. Apple's vectors are always kept.
public actor BetterSearch {
    public static var shared: BetterSearch {
        let index = SearchIndex.shared   // outside PerDirectory's lock
        return PerDirectory.instance(of: BetterSearch.self) { _ in BetterSearch(index: index) }
    }

    public enum Phase: String, Codable, Sendable {
        case off, unsupported, noSpace = "no_space", downloading, paused, offline, verifying, failed, mismatch
        case preparing, preparingPaused = "preparing_paused", waiting, ready
    }

    public struct Status: Codable, Sendable, Equatable {
        public var phase: Phase
        public var model = "EmbeddingGemma 2"
        public var modelID: String
        /// Size of the download (the pinned asset).
        public var downloadBytes: Int64
        public var downloadedBytes: Int64
        /// Space the download needs from here, and free space now.
        public var neededBytes: Int64
        public var freeBytes: Int64
        /// Files with a Better-search vector, out of all indexed files.
        public var prepared: Int
        public var total: Int
        /// Seconds left for the current download or preparation, when known.
        public var eta: Double?
        /// Model on disk plus its vectors in the index (what Remove frees).
        public var diskBytes: Int64
        /// A newer pinned model came with this version of Sift (never fetched without asking).
        public var updateAvailable: Bool
        public var source: String
        public var sha256: String
        public var path: String
        public var error: String?

        enum CodingKeys: String, CodingKey {
            case phase, model, error, prepared, total, eta, source, sha256, path
            case modelID = "model_id", downloadBytes = "download_bytes", downloadedBytes = "downloaded_bytes", neededBytes = "needed_bytes"
            case freeBytes = "free_bytes", diskBytes = "disk_bytes", updateAvailable = "update_available"
        }
    }

    let index: SearchIndex
    let model = ModelStore.Model.gemma2
    private var phase: Phase = .off
    private var task: Task<Void, Never>?
    private var userPaused = false
    private var error: String?
    private var downloaded: Int64 = 0
    private var rate = RateMeter()
    private var observers: [UUID: @Sendable (Status) -> Void] = [:]
    private var started = false

    init(index: SearchIndex) {
        self.index = index
        phase = Self.supported ? (ModelStore.isInstalled(.gemma2) ? .preparing : (ModelStore.partialBytes(.gemma2) > 0 ? .paused : .off)) : .unsupported
        downloaded = ModelStore.partialBytes(.gemma2)
    }

    /// Apple silicon and macOS 15 (multifunction Core ML models). Intel Macs keep the built-in search.
    public static var supported: Bool {
        #if arch(arm64)
        if #available(macOS 15, *) { return true }
        #endif
        return false
    }

    public var modelID: String { "\(Gemma2Embedder.family)-768" }

    // MARK: Status

    public func status() async -> Status {
        let a = ModelStore.asset(model)
        let cov = await index.coverage(model: modelID)
        var p = phase
        if p == .preparing || p == .ready {
            if !ModelStore.isInstalled(model) { p = .off }
            else if await index.activeModelID() == modelID && task == nil { p = .ready }
        }
        let vectors = await index.vectorBytes(model: modelID)
        let installed = ModelStore.isInstalled(model)
        return Status(phase: p, modelID: modelID, downloadBytes: a.bytes, downloadedBytes: installed ? a.bytes : max(downloaded, ModelStore.partialBytes(model)),
                      neededBytes: ModelStore.neededBytes(model), freeBytes: ModelStore.freeBytes, prepared: cov.have, total: cov.total,
                      eta: rate.eta, diskBytes: ModelStore.installedBytes(model) + vectors, updateAvailable: ModelStore.hasUpdate(model),
                      source: a.url.absoluteString, sha256: a.sha256, path: ModelStore.directory(model).path, error: error)
    }

    public func observe(_ f: @escaping @Sendable (Status) -> Void) -> UUID {
        let id = UUID()
        observers[id] = f
        return id
    }

    public func stopObserving(_ id: UUID) { observers[id] = nil }

    private func publish() async {
        let s = await status()
        observers.values.forEach { $0(s) }
    }

    // MARK: Actions

    /// Start (or resume) the download; preparing follows on its own. Never called without the user asking.
    public func download() async {
        guard Self.supported, task == nil else { return }
        if ModelStore.isInstalled(model) && !ModelStore.hasUpdate(model) { startPreparing(); return }
        let need = ModelStore.neededBytes(model), free = ModelStore.freeBytes
        guard free >= need else { phase = .noSpace; await publish(); return }
        userPaused = false
        error = nil
        phase = .downloading
        rate = RateMeter()
        await publish()
        task = Task(priority: .utility) { [weak self] in await self?.runDownload() }
    }

    private func runDownload() async {
        do {
            if ModelStore.hasUpdate(model) { _ = await index.removeVectors(model: modelID); ModelStore.remove(model); SemanticModels.reset() }
            try await ModelStore.install(model, progress: { done, total in Task { await self.progress(done, total) } },
                                         verifying: { Task { await self.set(.verifying) } })
            SemanticModels.reset()
            task = nil
            startPreparing()
        } catch let f as ModelStore.Failure {
            task = nil
            downloaded = ModelStore.partialBytes(model)
            switch f {
            case .cancelled: phase = userPaused ? .paused : (ModelStore.partialBytes(model) > 0 ? .paused : .off)
            case .offline: phase = .offline; waitForNetwork()
            case .mismatch: phase = .mismatch; error = "The download did not match what Sift expected, so it was discarded."
            case .noSpace: phase = .noSpace
            case .incomplete(let why): phase = .failed; error = why
            }
            await publish()
        } catch {
            task = nil
            phase = .failed
            self.error = "\(error)"
            await publish()
        }
    }

    private func progress(_ done: Int64, _ total: Int64) async {
        downloaded = done
        rate.add(Double(done), of: Double(total))
        if phase == .downloading { await publish() }
    }

    private func set(_ p: Phase) async { phase = p; rate = RateMeter(); await publish() }

    /// Pause the download (bytes are kept) or the preparing.
    public func pause() async {
        userPaused = true
        task?.cancel()
        _ = await task?.value
        task = nil
        if ModelStore.isInstalled(model) { phase = .preparingPaused } else { phase = ModelStore.partialBytes(model) > 0 ? .paused : .off }
        await publish()
    }

    public func resume() async {
        userPaused = false
        if ModelStore.isInstalled(model) && !ModelStore.hasUpdate(model) { startPreparing() } else { await download() }
    }

    /// Stop the download and delete what it fetched.
    public func cancel() async {
        task?.cancel()
        _ = await task?.value
        task = nil
        if !ModelStore.isInstalled(model) { ModelStore.remove(model) }
        downloaded = 0
        phase = ModelStore.isInstalled(model) ? .ready : .off
        await publish()
    }

    /// Remove the model and its vectors; Search and Ask go back to Apple's set at once. Bytes freed.
    @discardableResult
    public func remove() async -> Int64 {
        task?.cancel()
        _ = await task?.value
        task = nil
        let vectors = await index.removeVectors(model: modelID)
        SemanticModels.reset()
        let freed = ModelStore.remove(model) + vectors
        downloaded = 0
        phase = Self.supported ? .off : .unsupported
        error = nil
        await publish()
        return freed
    }

    /// At app launch: resume preparing if it was not finished, and keep new files' vectors coming while the app is open.
    public func startIfNeeded() {
        guard Self.supported, !started else { return }
        started = true
        if ModelStore.isInstalled(model) { startPreparing() }
        Task(priority: .utility) { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                await self?.catchUp()
            }
        }
    }

    /// After the switch, new or changed files get their vectors a few seconds after they are indexed.
    private func catchUp() async {
        guard task == nil, !userPaused, ModelStore.isInstalled(model), !Reading.isBusy else { return }
        let c = await index.coverage(model: modelID)
        if c.have < c.total { startPreparing() }
    }

    /// Wait for the current download and preparing to finish (CLI).
    public func wait() async {
        while let t = task { _ = await t.value; if task == t { break } }
    }

    // MARK: Preparing

    private func startPreparing() {
        guard task == nil, ModelStore.isInstalled(model) else { return }
        userPaused = false
        phase = .preparing
        rate = RateMeter()
        task = Task(priority: .utility) { [weak self] in await self?.runPrepare() }
    }

    private func runPrepare() async {
        guard let embedder = SemanticModels.embedder(modelID) else {
            task = nil
            phase = .failed
            error = "The model could not be loaded."
            await publish()
            return
        }
        await publish()
        // Compile the query function for the Neural Engine now, so the first search after the switch is not the one that waits.
        if let g = embedder as? Gemma2Embedder { await Work.run(on: Work.meaning) { g.runner.warm(queries: true) } }
        while !Task.isCancelled {
            if Self.mustWait {
                if phase != .waiting { phase = .waiting; await publish() }
                try? await Task.sleep(for: .seconds(30))
                continue
            }
            if Reading.isBusy { try? await Task.sleep(for: .seconds(5)); continue }
            if phase != .preparing { phase = .preparing; await publish() }
            let start = await index.coverage(model: modelID)
            await SemanticPreparer.fill(index: index, model: embedder, shouldStop: { Task.isCancelled || Reading.isBusy || BetterSearch.mustWait }) { n in
                Task { await self.prepared(start.have + n, of: start.total) }
            }
            let now = await index.coverage(model: modelID)
            if now.have >= now.total { break }
        }
        task = nil
        guard !Task.isCancelled, !userPaused else { return }
        // Every file has a vector: the one switch.
        await index.activate(model: modelID)
        phase = .ready
        rate = RateMeter()
        await publish()
    }

    private func prepared(_ done: Int, of total: Int) async {
        rate.add(Double(done), of: Double(total))
        await publish()
    }

    /// Low Power Mode or thermal pressure: preparing waits.
    nonisolated static var mustWait: Bool {
        if ProcessInfo.processInfo.environment["SIFT_PREPARE_IGNORE_POWER"] != nil { return false }
        let p = ProcessInfo.processInfo
        return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical
    }

    private func waitForNetwork() {
        // Retry every 20 seconds while offline; resumes by itself when the connection returns.
        task = Task(priority: .utility) { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                guard let self, await self.phase == .offline else { return }
                await self.clearTask()
                await self.download()
                return
            }
        }
    }

    private func clearTask() { task = nil }
}

/// Smoothed rate for "about 2 minutes".
struct RateMeter: Sendable {
    private var start: (t: Date, v: Double)?
    private var last: (t: Date, v: Double, of: Double)?
    mutating func add(_ v: Double, of total: Double) {
        let now = Date()
        if start == nil { start = (now, v) }
        last = (now, v, total)
    }
    var eta: Double? {
        guard let s = start, let l = last, l.t.timeIntervalSince(s.t) > 2, l.v > s.v else { return nil }
        let perSecond = (l.v - s.v) / l.t.timeIntervalSince(s.t)
        return max(0, (l.of - l.v) / perSecond)
    }
}
