import XCTest
import Vision
@testable import SiftCore
final class DumpTests: XCTestCase {
    func testDump() async throws {
        guard let p = ProcessInfo.processInfo.environment["SIFT_DUMP"] else { return }
        let x = await Extractor.extract(URL(fileURLWithPath: p))
        for l in x.lines { print(String(format: "%.3f %.3f %.3f | ", l.box.minY, l.box.height, l.box.minX), l.text) }
        print("labels", x.imageLabels, "cam", x.cameraMake as Any, "date", x.captureDate as Any)
    }
    func testPrintDistance() throws {
        guard let a = ProcessInfo.processInfo.environment["SIFT_A"], let b = ProcessInfo.processInfo.environment["SIFT_B"] else { return }
        let pa = Duplicates.featurePrint(URL(fileURLWithPath: a))!, pb = Duplicates.featurePrint(URL(fileURLWithPath: b))!
        var d: Float = 0; try pa.computeDistance(&d, to: pb); print("DIST", d, pa.elementCount)
    }
}

final class CropOCR: XCTestCase {
    func testCrop() async throws {
        guard let p = ProcessInfo.processInfo.environment["SIFT_CROP"] else { return }
        let url = URL(fileURLWithPath: p)
        let x = await Extractor.extract(url)
        let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
        let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
        for l in x.lines where l.text.lowercased().contains("price") || l.text.lowercased().contains("total") {
            let W = CGFloat(img.width), H = CGFloat(img.height)
            let r = CGRect(x: l.box.minX * W - 10, y: l.box.minY * H - 10, width: l.box.width * W + 20, height: l.box.height * H + 20).integral
            let crop = img.cropping(to: r)!
            for langs in [["en-US"], ["en-US", "hi-IN"], ["hi-IN"]] {
                let req = VNRecognizeTextRequest(); req.recognitionLevel = .accurate; req.recognitionLanguages = langs; req.usesLanguageCorrection = false
                try? VNImageRequestHandler(cgImage: crop, options: [:]).perform([req])
                print("CROP", langs, l.text, "→", (req.results ?? []).map { $0.topCandidates(3).map(\.string) })
            }
        }
        let r2 = VNRecognizeTextRequest(); print("SUPPORTED", try r2.supportedRecognitionLanguages())
    }
}
