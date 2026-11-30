import Foundation
import SQLite3

/// A minimal wrapper over the system SQLite (FTS5 included). One connection, used from one actor.
final class SQLiteDB: @unchecked Sendable {
    enum Value { case int(Int64), double(Double), text(String), blob(Data), null }

    struct Failure: Error, CustomStringConvertible {
        let code: Int32
        let message: String
        var description: String { "SQLite \(code): \(message)" }
    }

    private(set) var handle: OpaquePointer?
    private var statements: [String: OpaquePointer] = [:]
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        var h: OpaquePointer?
        let rc = sqlite3_open_v2(path, &h, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil)
        guard rc == SQLITE_OK, let h else {
            let msg = h.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
            sqlite3_close(h)
            throw Failure(code: rc, message: msg)
        }
        handle = h
        sqlite3_busy_timeout(h, 5000)
    }

    deinit { close() }

    func close() {
        for (_, s) in statements { sqlite3_finalize(s) }
        statements.removeAll()
        if let h = handle { sqlite3_close_v2(h) }
        handle = nil
    }

    private func error(_ rc: Int32) -> Failure { Failure(code: rc, message: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "closed") }

    func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &err)
        if rc != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? ""
            sqlite3_free(err)
            throw Failure(code: rc, message: msg)
        }
    }

    private func statement(_ sql: String) throws -> OpaquePointer {
        if let s = statements[sql] { sqlite3_reset(s); sqlite3_clear_bindings(s); return s }
        var s: OpaquePointer?
        let rc = sqlite3_prepare_v2(handle, sql, -1, &s, nil)
        guard rc == SQLITE_OK, let s else { throw error(rc) }
        statements[sql] = s
        return s
    }

    private func bind(_ s: OpaquePointer, _ args: [Value]) {
        for (i, v) in args.enumerated() {
            let idx = Int32(i + 1)
            switch v {
            case .int(let n): sqlite3_bind_int64(s, idx, n)
            case .double(let d): sqlite3_bind_double(s, idx, d)
            case .text(let t): sqlite3_bind_text(s, idx, t, -1, Self.transient)
            case .blob(let d): d.withUnsafeBytes { p in _ = sqlite3_bind_blob(s, idx, p.baseAddress, Int32(d.count), Self.transient) }
            case .null: sqlite3_bind_null(s, idx)
            }
        }
    }

    /// Run a statement that returns no rows.
    func run(_ sql: String, _ args: [Value] = []) throws {
        let s = try statement(sql)
        bind(s, args)
        let rc = sqlite3_step(s)
        sqlite3_reset(s)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else { throw error(rc) }
    }

    /// Call `row` for every result row.
    func each(_ sql: String, _ args: [Value] = [], _ row: (Row) throws -> Void) throws {
        let s = try statement(sql)
        bind(s, args)
        defer { sqlite3_reset(s) }
        while true {
            let rc = sqlite3_step(s)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw error(rc) }
            try row(Row(stmt: s))
        }
    }

    func rows<T>(_ sql: String, _ args: [Value] = [], _ map: (Row) throws -> T) throws -> [T] {
        var out: [T] = []
        try each(sql, args) { out.append(try map($0)) }
        return out
    }

    func scalar(_ sql: String, _ args: [Value] = []) throws -> Int64 {
        var v: Int64 = 0
        try each(sql, args) { v = $0.int(0) }
        return v
    }

    var lastInsertRowID: Int64 { sqlite3_last_insert_rowid(handle) }

    /// Run `body` in one write transaction; rolls back if it throws.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE")
        do {
            let r = try body()
            try exec("COMMIT")
            return r
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    struct Row {
        let stmt: OpaquePointer
        func isNull(_ i: Int32) -> Bool { sqlite3_column_type(stmt, i) == SQLITE_NULL }
        func int(_ i: Int32) -> Int64 { sqlite3_column_int64(stmt, i) }
        func double(_ i: Int32) -> Double { sqlite3_column_double(stmt, i) }
        func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
        func optionalText(_ i: Int32) -> String? { isNull(i) ? nil : text(i) }
        func blob(_ i: Int32) -> Data? {
            guard !isNull(i), let p = sqlite3_column_blob(stmt, i) else { return nil }
            return Data(bytes: p, count: Int(sqlite3_column_bytes(stmt, i)))
        }
    }
}

extension SQLiteDB.Value {
    static func string(_ s: String?) -> Self { s.map { .text($0) } ?? .null }
    static func real(_ d: Double?) -> Self { d.map { .double($0) } ?? .null }
    static func data(_ d: Data?) -> Self { d.map { .blob($0) } ?? .null }
}

enum VectorCodec {
    static func encode(_ v: [Float]?) -> Data? {
        guard let v else { return nil }
        return v.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    static func decode(_ d: Data?) -> [Float]? {
        guard let d, d.count % MemoryLayout<Float>.size == 0, !d.isEmpty else { return nil }
        return d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}
