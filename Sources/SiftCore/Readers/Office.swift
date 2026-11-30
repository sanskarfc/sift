import Foundation
import CoreGraphics

/// Text from Office Open XML files (docx, xlsx, pptx): unzip with `Zip`, read the XML with `XMLParser`. No dependencies.
public enum OfficeReader {
    /// Paragraphs (docx), rows (xlsx, cells joined by three spaces like OCR rows) or slide text (pptx), with page = slide/sheet.
    public static func read(_ url: URL) -> (lines: [TextLine], pages: Int)? {
        switch url.pathExtension.lowercased() {
        case "docx", "docm", "dotx": return docx(url)
        case "xlsx", "xlsm": return xlsx(url)
        case "pptx", "pptm": return pptx(url)
        default: return nil
        }
    }

    /// Collects text runs into paragraphs: `paragraph` closes one, `text` holds characters, `tab` adds a gap.
    final class Paragraphs: NSObject, XMLParserDelegate {
        let paragraph: Set<String>, text: Set<String>, tab: Set<String>
        var out: [String] = []
        var current = ""
        var inText = false
        init(paragraph: Set<String>, text: Set<String>, tab: Set<String> = []) { self.paragraph = paragraph; self.text = text; self.tab = tab }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes: [String: String] = [:]) {
            if text.contains(e) { inText = true }
            if tab.contains(e) { current += "   " }
        }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
            if text.contains(e) { inText = false }
            if paragraph.contains(e) {
                let t = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(t) }
                current = ""
            }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if inText { current += s } }
        static func run(_ data: Data, paragraph: Set<String>, text: Set<String>, tab: Set<String> = []) -> [String] {
            let d = Paragraphs(paragraph: paragraph, text: text, tab: tab)
            let p = XMLParser(data: data)
            p.delegate = d
            p.parse()
            return d.out
        }
    }

    static func lines(_ paras: [String], page: Int = 0, titleFirst: Bool = false) -> [TextLine] {
        let n = Double(max(paras.count, 1))
        return paras.prefix(300).enumerated().map { i, t in
            let h = titleFirst && i == 0 ? 2.5 / n : 1 / n
            return TextLine(text: t, box: CGRect(x: 0, y: Double(i) / n, width: 1, height: min(h, 0.2)), page: page)
        }
    }

    static func numbered(_ names: [String], prefix: String) -> [String] {
        names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".xml") }
            .sorted { (Int($0.dropFirst(prefix.count).dropLast(4)) ?? 0) < (Int($1.dropFirst(prefix.count).dropLast(4)) ?? 0) }
    }

    static func docx(_ url: URL) -> (lines: [TextLine], pages: Int)? {
        let names = Zip.names(in: url)
        guard names.contains("word/document.xml") else { return nil }
        var paras: [String] = []
        for part in names.filter({ $0.hasPrefix("word/header") && $0.hasSuffix(".xml") }).sorted() + ["word/document.xml"] {
            guard let d = Zip.read(part, in: url) else { continue }
            paras += Paragraphs.run(d, paragraph: ["w:p"], text: ["w:t"], tab: ["w:tab"])
        }
        return (lines(paras, titleFirst: true), 1)
    }

    static func pptx(_ url: URL) -> (lines: [TextLine], pages: Int)? {
        let slides = numbered(Zip.names(in: url), prefix: "ppt/slides/slide")
        guard !slides.isEmpty else { return nil }
        var out: [TextLine] = []
        for (i, s) in slides.prefix(60).enumerated() {
            guard let d = Zip.read(s, in: url) else { continue }
            out += lines(Paragraphs.run(d, paragraph: ["a:p"], text: ["a:t"]), page: i, titleFirst: true)
        }
        return (out, slides.count)
    }

    /// Cells of each row, shared strings resolved.
    final class Sheet: NSObject, XMLParserDelegate {
        let shared: [String]
        var rows: [String] = []
        var cells: [String] = []
        var type = ""
        var value = ""
        var reading = false
        init(shared: [String]) { self.shared = shared }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
            switch e {
            case "c": type = a["t"] ?? ""; value = ""
            case "v", "t": reading = true
            default: break
            }
        }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
            switch e {
            case "v", "t": reading = false
            case "c":
                var v = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if type == "s", let i = Int(v), i < shared.count { v = shared[i] }
                if type == "b" { v = v == "1" ? "TRUE" : "FALSE" }
                if !v.isEmpty { cells.append(v) }
            case "row":
                if !cells.isEmpty { rows.append(cells.joined(separator: "   ")) }
                cells = []
            default: break
            }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if reading { value += s } }
    }

    static func xlsx(_ url: URL) -> (lines: [TextLine], pages: Int)? {
        let names = Zip.names(in: url)
        let sheets = numbered(names, prefix: "xl/worksheets/sheet")
        guard !sheets.isEmpty else { return nil }
        let shared = Zip.read("xl/sharedStrings.xml", in: url).map { Paragraphs.run($0, paragraph: ["si"], text: ["t"]) } ?? []
        var out: [TextLine] = []
        for (i, s) in sheets.prefix(3).enumerated() {
            guard let d = Zip.read(s, in: url) else { continue }
            let sheet = Sheet(shared: shared)
            let p = XMLParser(data: d); p.delegate = sheet; p.parse()
            out += lines(Array(sheet.rows.prefix(200)), page: i, titleFirst: true)
        }
        return (out, sheets.count)
    }
}
