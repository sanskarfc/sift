import CoreML
import Foundation

/// EmbeddingGemma 2's text encoder on Core ML (the Neural Engine on Apple silicon).
///
/// The model folder holds `EmbeddingGemma2Text.mlmodelc` (or `.mlpackage`): fixed-shape functions `embed_<S>` for one
/// text of up to S tokens and `pack_256` for up to eight short texts in one call, sharing one set of weights; the
/// 262k-row token table as raw bf16 (`embeddings.bf16`, memory-mapped, looked up here); and `tokenizer.json`.
/// The conversion keeps RMSNorm in range in fp16 (it divides by the row's max first); every output is still checked,
/// and a NaN, infinite or all-zero vector is reported as nil, never stored.
///
/// The packing scheme and input layout follow FluidUse's `EmbeddingGemma2Manager` (Apache 2.0, see
/// THIRD_PARTY_NOTICES.md). Functions load on first use, so a query-only process never loads the long ones.
final class GemmaCoreML: @unchecked Sendable {
    static let lengths = [32, 48, 64, 128, 256, 512]
    static let hidden = 512
    static let fullDimension = 768
    static let packLength = 256
    static let packSlots = 8
    static let queryPrefix = "task: search result | query: "
    static let documentPrefix = "title: none | text: "

    let tokenizer: GemmaTokenizer
    let maxTokens: Int
    private let modelURL: URL
    private let table: Data
    private let units: MLComputeUnits
    private let scale = Float(hidden).squareRoot()
    private let lock = NSLock()
    private var functions: [String: MLModel] = [:]
    /// Outputs rejected as NaN / infinite / zero (should stay 0; counted so a bad conversion shows up).
    private(set) var rejected = 0

    static let modelName = "EmbeddingGemma2Text"

    /// Files a model folder must hold.
    static func isComplete(_ dir: URL) -> Bool {
        let fm = FileManager.default
        let model = fm.fileExists(atPath: dir.appendingPathComponent(modelName + ".mlmodelc").path)
            || fm.fileExists(atPath: dir.appendingPathComponent(modelName + ".mlpackage").path)
        return model && fm.fileExists(atPath: dir.appendingPathComponent("embeddings.bf16").path)
            && fm.fileExists(atPath: dir.appendingPathComponent("tokenizer.json").path)
    }

    init(directory dir: URL, maxTokens: Int = 256, units: MLComputeUnits = .cpuAndNeuralEngine) throws {
        #if !arch(arm64)
        throw EmbedderError.unsupported("needs Apple silicon")
        #endif
        guard #available(macOS 15, *) else { throw EmbedderError.unsupported("needs macOS 15") }
        let fm = FileManager.default
        let compiled = dir.appendingPathComponent(Self.modelName + ".mlmodelc")
        let package = dir.appendingPathComponent(Self.modelName + ".mlpackage")
        if fm.fileExists(atPath: compiled.path) {
            modelURL = compiled
        } else if fm.fileExists(atPath: package.path) {
            // Compile once and keep the result beside the package.
            let tmp = try MLModel.compileModel(at: package)
            try? fm.removeItem(at: compiled)
            try fm.moveItem(at: tmp, to: compiled)
            modelURL = compiled
        } else {
            throw EmbedderError.badModel("no \(Self.modelName) in \(dir.path)")
        }
        guard let t = try? Data(contentsOf: dir.appendingPathComponent("embeddings.bf16"), options: .alwaysMapped),
              t.count == 262_144 * Self.hidden * 2 else { throw EmbedderError.badModel("embeddings.bf16 is missing or the wrong size") }
        table = t
        tokenizer = try GemmaTokenizer(data: Data(contentsOf: dir.appendingPathComponent("tokenizer.json")))
        self.maxTokens = min(max(maxTokens, 8), Self.lengths.last!)
        self.units = units
    }

    private func function(_ name: String) throws -> MLModel {
        lock.lock(); defer { lock.unlock() }
        if let m = functions[name] { return m }
        guard #available(macOS 15, *) else { throw EmbedderError.unsupported("needs macOS 15") }
        let c = MLModelConfiguration()
        c.computeUnits = units
        c.functionName = name
        let m = try MLModel(contentsOf: modelURL, configuration: c)
        functions[name] = m
        return m
    }

    /// Load the functions `texts` of this length need now (so the first query doesn't pay for it).
    func warm(queries: Bool = true) {
        _ = try? function(queries ? "embed_32" : "pack_256")
    }

    func tokens(_ text: String, query: Bool) -> [Int32] {
        tokenizer.encode((query ? Self.queryPrefix : Self.documentPrefix) + text, maxLength: query ? 64 : maxTokens)
    }

    /// Full 768-d unit vectors, in order; nil where the model gave an unusable vector.
    func embed(_ texts: [String], query: Bool) -> [[Float]?] {
        let ids = texts.map { tokens($0, query: query) }
        var out = [[Float]?](repeating: nil, count: texts.count)
        // Short texts go eight to a pack_256 call; the rest one by one.
        var bin: [Int] = [], used = 0
        func flush() {
            guard !bin.isEmpty else { return }
            if bin.count == 1 { out[bin[0]] = try? single(ids[bin[0]]) } else if let vs = try? packed(bin.map { ids[$0] }) {
                for (i, v) in zip(bin, vs) { out[i] = v }
            }
            bin = []; used = 0
        }
        for (i, t) in ids.enumerated() {
            if t.count > Self.packLength { out[i] = try? single(t); continue }
            if used + t.count > Self.packLength || bin.count == Self.packSlots { flush() }
            bin.append(i); used += t.count
        }
        flush()
        return out.map { $0.flatMap(Self.checked) }
    }

    /// Finite, non-zero, unit length; nil otherwise.
    static func checked(_ v: [Float]) -> [Float]? {
        var n: Float = 0
        for x in v { guard x.isFinite else { return nil }; n += x * x }
        guard n > 1e-12 else { return nil }
        let s = 1 / n.squareRoot()
        return v.map { $0 * s }
    }

#if arch(arm64)
    private func rows(_ ids: [Int32], into dst: UnsafeMutablePointer<Float16>) {
        let count = table.count / (Self.hidden * 2)
        table.withUnsafeBytes { raw in
            let bf = raw.bindMemory(to: UInt16.self)
            for (p, id) in ids.enumerated() {
                let row = min(max(Int(id), 0), count - 1) * Self.hidden
                let t = dst + p * Self.hidden
                for c in 0..<Self.hidden { t[c] = Float16(Float(bitPattern: UInt32(bf[row + c]) << 16) * scale) }
            }
        }
    }

    private func read(_ a: MLMultiArray, row: Int, stride: Int) -> [Float] {
        (0..<Self.fullDimension).map { c in
            a.dataType == .float16 ? Float(a.dataPointer.assumingMemoryBound(to: Float16.self)[row * stride + c])
                : a.dataPointer.assumingMemoryBound(to: Float.self)[row * stride + c]
        }
    }

    private func single(_ ids: [Int32]) throws -> [Float]? {
        let length = Self.lengths.first { $0 >= ids.count } ?? Self.lengths.last!
        let ids = Array(ids.prefix(length))
        let model = try function("embed_\(length)")
        let embeds = try MLMultiArray(shape: [1, NSNumber(value: length), NSNumber(value: Self.hidden)], dataType: .float16)
        let mask = try MLMultiArray(shape: [1, NSNumber(value: length)], dataType: .float16)
        rows(ids + [Int32](repeating: tokenizer.padId, count: length - ids.count), into: embeds.dataPointer.assumingMemoryBound(to: Float16.self))
        let m = mask.dataPointer.assumingMemoryBound(to: Float16.self)
        for p in 0..<length { m[p] = p < ids.count ? 1 : 0 }
        let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "inputs_embeds": MLFeatureValue(multiArray: embeds), "attention_mask": MLFeatureValue(multiArray: mask)]))
        guard let v = out.featureValue(for: "embedding")?.multiArrayValue, v.count == Self.fullDimension else { return nil }
        return note(read(v, row: 0, stride: 0))
    }

    private func packed(_ seqs: [[Int32]]) throws -> [[Float]?] {
        let model = try function("pack_256")
        let L = Self.packLength
        let embeds = try MLMultiArray(shape: [1, NSNumber(value: L), NSNumber(value: Self.hidden)], dataType: .float16)
        let bias = try MLMultiArray(shape: [1, 1, NSNumber(value: L), NSNumber(value: L)], dataType: .float16)
        let positions = try MLMultiArray(shape: [NSNumber(value: L), 1], dataType: .float16)
        let pool = try MLMultiArray(shape: [NSNumber(value: Self.packSlots), NSNumber(value: L)], dataType: .float16)
        let e = embeds.dataPointer.assumingMemoryBound(to: Float16.self)
        let b = bias.dataPointer.assumingMemoryBound(to: Float16.self)
        let pos = positions.dataPointer.assumingMemoryBound(to: Float16.self)
        let pl = pool.dataPointer.assumingMemoryBound(to: Float16.self)
        b.update(repeating: -10_000, count: L * L)
        pos.update(repeating: 0, count: L)
        pl.update(repeating: 0, count: Self.packSlots * L)
        var off = 0
        for (slot, ids) in seqs.enumerated() {
            rows(ids, into: e + off * Self.hidden)
            let w = Float16(1 / Float(ids.count))
            for r in off..<(off + ids.count) {
                for c in off..<(off + ids.count) { b[r * L + c] = 0 }
                pos[r] = Float16(r - off)
                pl[slot * L + r] = w
            }
            off += ids.count
        }
        // Padding rows attend to themselves so their softmax stays finite; the pool ignores them.
        rows([Int32](repeating: tokenizer.padId, count: L - off), into: e + off * Self.hidden)
        for r in off..<L { b[r * L + r] = 0 }
        let out = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "inputs_embeds": MLFeatureValue(multiArray: embeds), "attention_bias": MLFeatureValue(multiArray: bias),
            "positions": MLFeatureValue(multiArray: positions), "pool": MLFeatureValue(multiArray: pool)]))
        guard let m = out.featureValue(for: "embedding")?.multiArrayValue, m.count == Self.packSlots * Self.fullDimension else {
            return seqs.map { _ in nil }
        }
        let stride = m.strides[m.strides.count - 2].intValue
        return (0..<seqs.count).map { note(read(m, row: $0, stride: stride)) }
    }

#else
    // Float16 does not exist on Intel; Better search is Apple silicon only (the init throws there).
    private func single(_ ids: [Int32]) throws -> [Float]? { throw EmbedderError.unsupported("needs Apple silicon") }
    private func packed(_ seqs: [[Int32]]) throws -> [[Float]?] { throw EmbedderError.unsupported("needs Apple silicon") }
#endif

    private func note(_ v: [Float]) -> [Float]? {
        if let ok = Self.checked(v) { return ok }
        lock.lock(); rejected += 1; lock.unlock()
        return nil
    }
}
