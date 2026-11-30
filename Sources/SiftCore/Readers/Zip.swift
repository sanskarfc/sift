import Foundation
import Compression

/// A small ZIP reader and writer on the Compression framework (raw DEFLATE), no dependencies.
/// Enough for Office/iWork documents and Sift's receipt bundles; no ZIP64, no encryption.
public enum Zip {
    public struct Entry: Sendable { public var name: String; public var data: Data }

    // MARK: CRC-32

    static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in for b in p { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) } }
        return c ^ 0xFFFF_FFFF
    }

    // MARK: Deflate

    static func deflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        let cap = data.count + 1024
        var out = Data(count: cap)
        let n = out.withUnsafeMutableBytes { dst in
            data.withUnsafeBytes { src in
                compression_encode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, cap, src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n > 0 else { return nil }
        out.count = n
        return out
    }

    static func inflate(_ data: Data, size: Int) -> Data? {
        guard size > 0 else { return Data() }
        guard size < 512_000_000, !data.isEmpty else { return nil }
        var out = Data(count: size)
        let n = out.withUnsafeMutableBytes { dst in
            data.withUnsafeBytes { src in
                compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, size, src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n == size else { return nil }
        return out
    }

    // MARK: Write

    public static func write(_ entries: [Entry], to url: URL, date: Date = Date()) throws {
        var out = Data()
        var central = Data()
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let dosTime = UInt16((c.hour ?? 0) << 11 | (c.minute ?? 0) << 5 | (c.second ?? 0) / 2)
        let dosDate = UInt16(max(0, (c.year ?? 1980) - 1980) << 9 | (c.month ?? 1) << 5 | (c.day ?? 1))
        func u16(_ v: UInt16, _ d: inout Data) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        func u32(_ v: UInt32, _ d: inout Data) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        for e in entries {
            guard e.data.count < Int(UInt32.max), out.count < Int(UInt32.max) else { throw AgentError("too_large", "ZIP over 4 GB isn't supported.") }
            let name = Data(e.name.utf8)
            let crc = crc32(e.data)
            let packed = deflate(e.data).flatMap { $0.count < e.data.count ? $0 : nil }
            let method: UInt16 = packed == nil ? 0 : 8
            let body = packed ?? e.data
            let offset = UInt32(out.count)
            u32(0x0403_4B50, &out); u16(20, &out); u16(0x0800, &out); u16(method, &out); u16(dosTime, &out); u16(dosDate, &out)
            u32(crc, &out); u32(UInt32(body.count), &out); u32(UInt32(e.data.count), &out); u16(UInt16(name.count), &out); u16(0, &out)
            out.append(name); out.append(body)
            u32(0x0201_4B50, &central); u16(0x031E, &central); u16(20, &central); u16(0x0800, &central); u16(method, &central)
            u16(dosTime, &central); u16(dosDate, &central); u32(crc, &central); u32(UInt32(body.count), &central); u32(UInt32(e.data.count), &central)
            u16(UInt16(name.count), &central); u16(0, &central); u16(0, &central); u16(0, &central); u16(0, &central)
            u32(UInt32(0o100644) << 16, &central); u32(offset, &central); central.append(name)
        }
        let cdOffset = UInt32(out.count)
        out.append(central)
        u32(0x0605_4B50, &out); u16(0, &out); u16(0, &out); u16(UInt16(entries.count), &out); u16(UInt16(entries.count), &out)
        u32(UInt32(central.count), &out); u32(cdOffset, &out); u16(0, &out)
        try out.write(to: url, options: .atomic)
    }

    // MARK: Read

    /// Names of the entries in a ZIP file.
    public static func names(in url: URL) -> [String] { directory(url).map(\.name) }

    /// One entry's bytes, by exact name.
    public static func read(_ name: String, in url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let e = directory(data).first(where: { $0.name == name }) else { return nil }
        return extract(e, from: data)
    }

    /// Entries whose names match a predicate, in archive order.
    public static func entries(in url: URL, where keep: (String) -> Bool, limit: Int = 200) -> [Entry] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        return directory(data).filter { keep($0.name) }.prefix(limit).compactMap { e in extract(e, from: data).map { Entry(name: e.name, data: $0) } }
    }

    struct Record { let name: String; let method: Int; let compressed: Int; let size: Int; let offset: Int }

    static func directory(_ url: URL) -> [Record] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        return directory(data)
    }

    static func directory(_ d: Data) -> [Record] {
        let b = [UInt8](d)
        func u16(_ i: Int) -> Int { i + 1 < b.count ? Int(b[i]) | Int(b[i + 1]) << 8 : 0 }
        func u32(_ i: Int) -> Int { i + 3 < b.count ? u16(i) | u16(i + 2) << 16 : 0 }
        guard b.count >= 22 else { return [] }
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 65_557) { if u32(i) == 0x0605_4B50 { eocd = i; break }; i -= 1 }
        guard eocd >= 0 else { return [] }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [Record] = []
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x0201_4B50 else { break }
            let nameLen = u16(p + 28), extra = u16(p + 30), comment = u16(p + 32)
            guard p + 46 + nameLen <= b.count else { break }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            out.append(Record(name: name, method: u16(p + 10), compressed: u32(p + 20), size: u32(p + 24), offset: u32(p + 42)))
            p += 46 + nameLen + extra + comment
        }
        return out
    }

    static func extract(_ r: Record, from d: Data) -> Data? {
        let base = d.startIndex
        guard r.offset + 30 <= d.count else { return nil }
        let h = [UInt8](d[(base + r.offset)..<(base + r.offset + 30)])
        guard h[0] == 0x50, h[1] == 0x4B, h[2] == 3, h[3] == 4 else { return nil }
        let start = r.offset + 30 + (Int(h[26]) | Int(h[27]) << 8) + (Int(h[28]) | Int(h[29]) << 8)
        guard start + r.compressed <= d.count else { return nil }
        let body = d[(base + start)..<(base + start + r.compressed)]
        switch r.method {
        case 0: return Data(body)
        case 8: return inflate(Data(body), size: r.size)
        default: return nil
        }
    }
}
