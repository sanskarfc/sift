import Foundation

/// Where blocking engine work runs (Vision, PDFKit, ImageIO, NaturalLanguage).
///
/// These calls block their thread for tens to hundreds of milliseconds. Run on Swift's cooperative pool they
/// starve every other task, the main actor's continuations included, and Vision deadlocks outright once every
/// cooperative thread waits inside it (seen at 14 concurrent OCR requests on a 14-core Mac). So they run on
/// their own bounded GCD-backed queues, each call in an autorelease pool so image buffers are freed per file.
public enum Work {
    /// Reading files: OCR, image decode, PDF text. Vision saturates at about four concurrent requests.
    static let read = queue("app.sift.read", width: ProcessInfo.processInfo.environment["SIFT_READ_WIDTH"].flatMap(Int.init)
                            ?? max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)))
    /// CPU-only preparation (embeddings, encoding) for the index.
    static let prepare = queue("app.sift.prepare", width: max(2, min(8, ProcessInfo.processInfo.activeProcessorCount / 2)))

    /// Better-search vectors for files already indexed: one at a time, at the caller's (utility) priority.
    static let meaning = queue("app.sift.meaning", width: 1)

    static func queue(_ name: String, width: Int) -> OperationQueue {
        let q = OperationQueue()
        q.name = name
        q.maxConcurrentOperationCount = width
        return q
    }

    /// Run blocking work on `queue` and wait for it without holding a cooperative thread.
    static func run<T>(on queue: OperationQueue = read, _ body: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { (c: CheckedContinuation<T, Never>) in
            let times = Perf.file
            let op = BlockOperation { c.resume(returning: autoreleasepool { Perf.$file.withValue(times) { body() } }) }
            // Keep the caller's priority: the background crawl must not compete with a scan the user started.
            let p = Task.currentPriority
            op.qualityOfService = p <= .background ? .background : p <= .utility ? .utility : p >= .high ? .userInitiated : .default
            queue.addOperation(op)
        }
    }
}
