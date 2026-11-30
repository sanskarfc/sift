import Foundation
import AppKit
@testable import SiftCore

/// Minimal, valid Office Open XML and iWork files built in tests (synthetic content only).
enum OfficeFixtures {
    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
    static let types = #"<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"></Types>"#

    static func docx(_ url: URL, paragraphs: [String]) throws {
        let body = paragraphs.map { "<w:p><w:r><w:t>\(esc($0))</w:t></w:r></w:p>" }.joined()
        let doc = #"<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>"# + body + "</w:body></w:document>"
        try Zip.write([.init(name: "[Content_Types].xml", data: Data(types.utf8)), .init(name: "word/document.xml", data: Data(doc.utf8))], to: url)
    }

    /// Rows of cells; strings go through sharedStrings, numbers stay numeric.
    static func xlsx(_ url: URL, rows: [[String]]) throws {
        var shared: [String] = []
        var xmlRows = ""
        for (r, row) in rows.enumerated() {
            var cells = ""
            for (c, v) in row.enumerated() {
                let ref = String(UnicodeScalar(65 + c)!) + String(r + 1)
                if Double(v) != nil { cells += "<c r=\"\(ref)\"><v>\(v)</v></c>" }
                else { shared.append(v); cells += "<c r=\"\(ref)\" t=\"s\"><v>\(shared.count - 1)</v></c>" }
            }
            xmlRows += "<row r=\"\(r + 1)\">\(cells)</row>"
        }
        let sheet = #"<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>"# + xmlRows + "</sheetData></worksheet>"
        let sst = #"<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">"# + shared.map { "<si><t>\(esc($0))</t></si>" }.joined() + "</sst>"
        try Zip.write([.init(name: "[Content_Types].xml", data: Data(types.utf8)), .init(name: "xl/sharedStrings.xml", data: Data(sst.utf8)),
                       .init(name: "xl/worksheets/sheet1.xml", data: Data(sheet.utf8))], to: url)
    }

    static func pptx(_ url: URL, slides: [[String]]) throws {
        var entries: [Zip.Entry] = [.init(name: "[Content_Types].xml", data: Data(types.utf8))]
        for (i, paras) in slides.enumerated() {
            let body = paras.map { "<a:p><a:r><a:t>\(esc($0))</a:t></a:r></a:p>" }.joined()
            let xml = #"<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:spTree><p:sp><p:txBody>"# + body + "</p:txBody></p:sp></p:spTree></p:cSld></p:sld>"
            entries.append(.init(name: "ppt/slides/slide\(i + 1).xml", data: Data(xml.utf8)))
        }
        try Zip.write(entries, to: url)
    }

    /// A Pages/Numbers/Keynote package whose only readable part is its preview image.
    static func iwork(_ url: URL, preview lines: [Samples.Line]) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data([0]).write(to: url.appendingPathComponent("Index.zip"))
        _ = try Samples.image(url.appendingPathComponent("preview.jpg"), size: CGSize(width: 1240, height: 1754), background: .white, lines)
    }
}
