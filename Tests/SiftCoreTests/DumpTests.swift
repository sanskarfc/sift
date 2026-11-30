import XCTest
@testable import SiftCore
final class DumpTests: XCTestCase {
    func testDump() async throws {
        guard let p = ProcessInfo.processInfo.environment["SIFT_DUMP"] else { return }
        let x = await Extractor.extract(URL(fileURLWithPath: p))
        for l in x.lines { print(String(format: "%.3f %.3f %.3f | ", l.box.minY, l.box.height, l.box.minX), l.text) }
        print("labels", x.imageLabels, "cam", x.cameraMake as Any, "date", x.captureDate as Any)
    }
}
