import Foundation
import Vision
import ImageIO
import PDFKit

/// A set of files that are the same thing.
public struct DuplicateSet: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable { case identical, similar }
    public struct Member: Hashable, Sendable {
        public var url: URL
        public var size: Int
        public var pixelSize: CGSize?
        public var created: Date?
        public var sortedBySift: Bool
    }
    public var id: String { members.map(\.url.path).sorted().joined(separator: "|") }
    public var kind: Kind
    public var members: [Member]
    /// Index of the copy Sift suggests keeping.
    public var keep: Int
    /// Bytes recovered by trashing the others.
    public var recoverable: Int { members.enumerated().filter { $0.offset != keep }.reduce(0) { $0 + $1.element.size } }

    public static func == (a: DuplicateSet, b: DuplicateSet) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

extension Duplicates {
    /// Identical files (same bytes) and similar ones (same picture resized, same document re-exported).
    /// `sortedPaths` are files Sift already filed, preferred as the copy to keep.
    public static func sets(_ urls: [URL], sortedPaths: Set<String> = []) -> [DuplicateSet] {
        var out: [DuplicateSet] = []
        var used = Set<URL>()
        for g in groups(urls) {
            out.append(make(.identical, g, sortedPaths)); used.formUnion(g)
        }
        let rest = urls.filter { !used.contains($0) }
        // Similar images: Vision feature prints.
        let images = rest.filter { ["jpg", "jpeg", "png", "heic", "tiff", "webp"].contains($0.pathExtension.lowercased()) }
        // Feature prints in parallel (Vision saturates at a few requests), cached per file version.
        let prints = zip(images, parallelMap(images, featurePrint)).compactMap { u, p in p.map { (u, $0) } }
        var taken = Set<URL>()
        var shapes: [URL: CGSize?] = [:]
        func shape(_ u: URL) -> CGSize? {
            if let s = shapes[u] { return s }
            let s = pixelSize(u); shapes[u] = s; return s
        }
        func sameShape(_ a: URL, _ b: URL) -> Bool {
            guard let sa = shape(a), let sb = shape(b), sa.height > 0, sb.height > 0 else { return false }
            return abs(sa.width / sa.height - sb.width / sb.height) < 0.02
        }
        // Photos that may need their words compared (grey-zone pairs): read them in parallel up front.
        var greyZone = Set<URL>()
        for (i, (a, pa)) in prints.enumerated() {
            for (b, pb) in prints[(i + 1)...] {
                var d: Float = 0
                guard (try? pa.computeDistance(&d, to: pb)) != nil, d >= 0.35, d < 0.75, sameShape(a, b) else { continue }
                greyZone.insert(a); greyZone.insert(b)
            }
        }
        let read = Array(greyZone)
        let ocrCache = Dictionary(uniqueKeysWithValues: zip(read, parallelMap(read, imageWords)))
        func words(_ u: URL) -> Set<String> { ocrCache[u] ?? imageWords(u) }
        for (i, (a, pa)) in prints.enumerated() where !taken.contains(a) {
            var g = [a]
            for (b, pb) in prints[(i + 1)...] where !taken.contains(b) {
                var d: Float = 0
                guard (try? pa.computeDistance(&d, to: pb)) != nil else { continue }
                // Photos: the feature print decides. Pages of text look alike to it, so in the grey zone
                // also require the same shape and the same words.
                var same = d < 0.35
                if !same, d < 0.75, sameShape(a, b) {
                    let wa = words(a), wb = words(b)
                    if wa.count >= 5, wb.count >= 5 { same = Double(wa.intersection(wb).count) / Double(wa.union(wb).count) > 0.7 }
                }
                if same { g.append(b); taken.insert(b) }
            }
            if g.count > 1 { taken.insert(a); out.append(make(.similar, g, sortedPaths)) }
        }
        // Similar documents: same extracted text.
        let docs = rest.filter { $0.pathExtension.lowercased() == "pdf" }
        let shingles = zip(docs, parallelMap(docs, pdfShingles)).compactMap { u, s in s.map { (u, $0) } }.filter { $0.1.count > 8 }
        var takenDocs = Set<URL>()
        for (i, (a, sa)) in shingles.enumerated() where !takenDocs.contains(a) {
            var g = [a]
            for (b, sb) in shingles[(i + 1)...] where !takenDocs.contains(b) {
                let j = Double(sa.intersection(sb).count) / Double(sa.union(sb).count)
                if j > 0.9 { g.append(b); takenDocs.insert(b) }
            }
            if g.count > 1 { takenDocs.insert(a); out.append(make(.similar, g, sortedPaths)) }
        }
        return out.sorted { $0.recoverable > $1.recoverable }
    }

    static func make(_ kind: DuplicateSet.Kind, _ urls: [URL], _ sorted: Set<String>) -> DuplicateSet {
        let members = urls.map { u -> DuplicateSet.Member in
            let v = try? u.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
            return .init(url: u, size: v?.fileSize ?? 0, pixelSize: pixelSize(u), created: v?.creationDate, sortedBySift: sorted.contains(u.standardizedFileURL.path))
        }
        // Keep: already sorted by Sift, highest resolution or largest, has a real name, oldest.
        let keep = members.indices.max { a, b in rank(members[a]) < rank(members[b]) } ?? 0
        return DuplicateSet(kind: kind, members: members, keep: keep)
    }

    static func rank(_ m: DuplicateSet.Member) -> [Double] {
        let px = m.pixelSize.map { Double($0.width * $0.height) } ?? 0
        let named = Namer.looksChosenByPerson(m.url.deletingPathExtension().lastPathComponent) ? 1.0 : 0
        let age = -(m.created?.timeIntervalSince1970 ?? 0)
        return [m.sortedBySift ? 1 : 0, px, Double(m.size), named, age]
    }

    static func pixelSize(_ u: URL) -> CGSize? {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? Double, let h = p[kCGImagePropertyPixelHeight] as? Double else { return nil }
        return CGSize(width: w, height: h)
    }

    static func featurePrint(_ u: URL) -> VNFeaturePrintObservation? {
        let key = FileKey(u)
        if let key, let hit = prints.get(u.path, key) { return hit }
        let fp: VNFeaturePrintObservation? = autoreleasepool {
            let req = VNGenerateImageFeaturePrintRequest()
            try? VNImageRequestHandler(url: u, options: [:]).perform([req])
            return req.results?.first
        }
        if let key, let fp { prints.set(u.path, key, fp) }
        return fp
    }

    /// Feature prints, OCR words and pixel sizes by file version: Cleanup and Duplicates look at the same photos
    /// again and again in one app session; unchanged files are not decoded twice.
    static let prints = FileMemo<VNFeaturePrintObservation>()
    static let words = FileMemo<Set<String>>()

    /// `f` over `items` on up to `width` threads, results in order.
    static func parallelMap<T, R>(_ items: [T], width: Int = 4, _ f: (T) -> R) -> [R] {
        guard items.count > 1 else { return items.map(f) }
        var out = [R?](repeating: nil, count: items.count)
        let lock = NSLock()
        let chunks = min(width, items.count)
        DispatchQueue.concurrentPerform(iterations: chunks) { c in
            var i = c
            while i < items.count {
                let r = f(items[i])
                lock.lock(); out[i] = r; lock.unlock()
                i += chunks
            }
        }
        return out.map { $0! }
    }

    static func sameShape(_ a: URL, _ b: URL) -> Bool {
        guard let sa = pixelSize(a), let sb = pixelSize(b), sa.height > 0, sb.height > 0 else { return false }
        return abs(sa.width / sa.height - sb.width / sb.height) < 0.02
    }

    static func imageWords(_ u: URL) -> Set<String> {
        let key = FileKey(u)
        if let key, let hit = words.get(u.path, key) { return hit }
        let w = autoreleasepool { () -> Set<String> in
            guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1600, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return [] }
            // No text seen by the cheap detectors: accurate OCR would at most read a stray fragment (< 5 words).
            guard Extractor.mayHaveText(cg) else { return [] }
            let text = Extractor.ocr(cg, page: 0).map(\.text).joined(separator: " ").lowercased()
            return Set(text.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 })
        }
        if let key { words.set(u.path, key, w) }
        return w
    }

    static func pdfShingles(_ u: URL) -> Set<String>? {
        guard let d = PDFDocument(url: u), let s = d.string else { return nil }
        let words = s.lowercased().split { !$0.isLetter && !$0.isNumber }.prefix(800).map(String.init)
        guard words.count > 3 else { return nil }
        return Set((0..<(words.count - 3)).map { words[$0..<($0 + 3)].joined(separator: " ") })
    }
}

extension Duplicates {
    public static let folderName = "Duplicates"

    /// Extra copies of each set (everything except the one to keep).
    public static func extras(_ sets: [DuplicateSet]) -> [URL] {
        sets.flatMap { s in s.members.enumerated().filter { $0.offset != s.keep }.map(\.element.url) }
    }

    /// Move every extra copy into a `Duplicates/` folder beside the copy that is kept, as one undoable batch. Nothing is deleted.
    @discardableResult
    public static func collect(_ sets: [DuplicateSet], library: Library = .shared) async -> (batch: Batch?, failures: [(FileOp, String)]) {
        // Extras gather in a Duplicates folder beside the copy Sift keeps.
        let ops = sets.flatMap { s -> [FileOp] in
            guard s.members.indices.contains(s.keep) else { return [] }
            let folder = s.members[s.keep].url.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
            return s.members.enumerated().filter { $0.offset != s.keep && $0.element.url.deletingLastPathComponent().lastPathComponent != folderName }.map { m in
                FileOp(kind: .move, from: m.element.url, to: folder.appendingPathComponent(m.element.url.lastPathComponent), category: folderName)
            }
        }
        return await library.perform(ops, origin: .duplicates)
    }
}

extension Array where Element: Comparable {
    static func < (a: [Element], b: [Element]) -> Bool { a.lexicographicallyPrecedes(b) }
}

/// A small thread-safe memo keyed by path and `FileKey`, bounded so a long session can't grow it without limit.
final class FileMemo<V>: @unchecked Sendable {
    private var items: [String: (FileKey, V)] = [:]
    private let lock = NSLock()
    private let limit: Int
    init(limit: Int = 20_000) { self.limit = limit }

    func get(_ path: String, _ key: FileKey) -> V? {
        lock.lock(); defer { lock.unlock() }
        guard let (k, v) = items[path], k == key else { return nil }
        return v
    }

    func set(_ path: String, _ key: FileKey, _ v: V) {
        lock.lock(); defer { lock.unlock() }
        if items.count >= limit { items.removeAll(keepingCapacity: true) }
        items[path] = (key, v)
    }
}
