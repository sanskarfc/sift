import Foundation

/// Makes a meaning model's vectors for files already in the index, from the text the index holds (files are not
/// read again, so it works for a disconnected drive), most recently handled files first.
enum SemanticPreparer {
    static let batch = 32

    /// Fill every missing vector of `model`. `progress` gets the number made so far. Stops early when `shouldStop`
    /// says so (pause, cancel, a scan starting). Returns the number of files done.
    @discardableResult
    static func fill(index: SearchIndex, model: TextEmbedder, shouldStop: @Sendable () async -> Bool = { false },
                     progress: (Int) -> Void = { _ in }) async -> Int {
        var done = 0
        while !(await shouldStop()) {
            let todo = await index.missingVectors(model: model.id, chars: model.documentChars, limit: batch)
            if todo.isEmpty { break }
            let vectors = await Work.run(on: Work.meaning) { model.vectors(todo.map(\.doc), query: false) }
            let made = zip(todo, vectors).map { (id: $0.id, key: $0.key, vector: $1) }
            await index.storeVectors(model: model.id, made)
            let failed = made.filter { $0.vector == nil }.map { (id: $0.id, key: $0.key) }
            if !failed.isEmpty { await index.markUnembeddable(model: model.id, failed) }
            done += todo.count
            progress(done)
        }
        return done
    }
}
