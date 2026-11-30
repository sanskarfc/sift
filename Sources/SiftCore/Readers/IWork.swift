import Foundation
import PDFKit
import ImageIO
import QuickLookThumbnailing

/// Pages, Numbers and Keynote: read the preview the app saves inside the document (PDF or JPEG),
/// else ask Quick Look for a thumbnail, then OCR it.
public enum IWorkReader {
    static let previews = ["QuickLook/Preview.pdf", "preview.jpg", "QuickLook/Thumbnail.jpg", "preview-web.jpg", "QuickLook/Thumbnail.png"]

    public static func isIWork(_ url: URL) -> Bool { ["pages", "numbers", "key"].contains(url.pathExtension.lowercased()) }

    /// The embedded preview's bytes and name: from a package folder, or from the single-file (zipped) format.
    static func preview(_ url: URL) -> (name: String, data: Data)? {
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) else { return nil }
        for name in previews {
            if dir.boolValue {
                if let d = try? Data(contentsOf: url.appendingPathComponent(name)) { return (name, d) }
            } else if let d = Zip.read(name, in: url) { return (name, d) }
        }
        return nil
    }

    public static func read(_ url: URL, into x: inout Extraction) async {
        let start = x
        x = await Work.run {
            var x = start
            if let (name, data) = preview(url) {
                if name.hasSuffix(".pdf"), let doc = PDFDocument(data: data) {
                    Extractor.readPDF(doc, into: &x)
                } else if let src = CGImageSourceCreateWithData(data as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                    x.pageCount = 1
                    x.lines = Extractor.recheckAmounts(Extractor.ocr(cg, page: 0), in: cg)
                }
            }
            return x
        }
        if x.hasText { return }
        if let cg = await quickLook(url) {
            let lines = await Work.run { Extractor.ocr(cg, page: 0) }
            x.pageCount = max(x.pageCount, 1)
            x.lines = lines
        }
    }

    static func quickLook(_ url: URL) async -> CGImage? {
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 1600, height: 2000), scale: 1, representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req).cgImage
    }
}
