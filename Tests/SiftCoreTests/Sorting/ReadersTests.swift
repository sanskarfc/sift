import XCTest
@testable import SiftCore

final class ReadersTests: XCTestCase {
    func testZipRoundTripStoredAndDeflated() throws {
        let sb = try Sandbox("zip")
        let big = Data(String(repeating: "receipt line\n", count: 500).utf8)
        let u = sb.root.appendingPathComponent("t.zip")
        try Zip.write([.init(name: "a.txt", data: big), .init(name: "dir/b.bin", data: Data([1, 2, 3])), .init(name: "empty", data: Data())], to: u)
        XCTAssertEqual(Zip.names(in: u), ["a.txt", "dir/b.bin", "empty"])
        XCTAssertEqual(Zip.read("a.txt", in: u), big)
        XCTAssertEqual(Zip.read("dir/b.bin", in: u), Data([1, 2, 3]))
        XCTAssertEqual(Zip.read("empty", in: u), Data())
        XCTAssertLessThan(try Data(contentsOf: u).count, big.count, "text is deflated")
        XCTAssertEqual(Zip.crc32(Data("123456789".utf8)), 0xCBF4_3926)
    }

    func testXlsxRowsReadLikeOCRRows() throws {
        let sb = try Sandbox("xlsx")
        let u = sb.root.appendingPathComponent("b.xlsx")
        try OfficeFixtures.xlsx(u, rows: [["Item", "Qty", "Price"], ["Tea", "2", "4.5"], ["Total", "9"]])
        let r = try XCTUnwrap(OfficeReader.read(u))
        XCTAssertEqual(r.lines.map(\.text), ["Item   Qty   Price", "Tea   2   4.5", "Total   9"])
        XCTAssertNil(OfficeReader.read(sb.root.appendingPathComponent("missing.xlsx")))
    }

    func testSingleFileIWorkPreview() async throws {
        let sb = try Sandbox("iwork")
        let pkg = sb.root.appendingPathComponent("pkg.key")
        try OfficeFixtures.iwork(pkg, preview: [Samples.Line("Quarterly Planning", 60, bold: true, y: 100)])
        let zipped = sb.root.appendingPathComponent("Deck.key")
        try Zip.write([.init(name: "Index/Document.iwa", data: Data([0])), .init(name: "preview.jpg", data: try Data(contentsOf: pkg.appendingPathComponent("preview.jpg")))], to: zipped)
        let x = await Extractor.extract(zipped)
        XCTAssertTrue(x.text.contains("Quarterly Planning"), x.text)
    }
}

final class IndicTests: XCTestCase {
    func line(_ s: String) -> TextLine { TextLine(text: s, box: .zero, page: 0) }

    func testVisualOrderIsRepairedAndLogicalOrderKept() {
        XCTAssertEqual(Indic.fixVisualOrder([line("गुप्ता िकराना"), line("शमार् इलेिक्ट्रकल्स")]).map(\.text), ["गुप्ता किराना", "शर्मा इलेक्ट्रिकल्स"])
        XCTAssertEqual(Indic.fixVisualOrder([line("दिक्षण िबजली")]).map(\.text), ["दक्षिण बिजली"])
        let correct = ["किराना स्टोर", "शर्मा इलेक्ट्रिकल्स", "दक्षिण बिजली वितरण", "निर्धारण वर्ष"]
        XCTAssertEqual(Indic.fixVisualOrder(correct.map(line)).map(\.text), correct, "logical order is never touched")
        XCTAssertEqual(Indic.fixVisualOrder([line("31 अक्ट ू बर 2026")]).map(\.text), ["31 अक्टूबर 2026"])
    }
}
