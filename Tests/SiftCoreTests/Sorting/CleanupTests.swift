import XCTest
import AppKit
@testable import SiftCore

final class CleanupTests: XCTestCase {
    let now = Date()

    func options(_ sb: Sandbox, _ kinds: Set<CleanupKind>, lastUsed: [String: Date] = [:]) -> CleanupOptions {
        var o = CleanupOptions()
        o.kinds = kinds; o.now = now
        o.appFolders = [sb.root.appendingPathComponent("Apps")]
        o.lastUsed = { lastUsed[$0.lastPathComponent] }
        o.largestMinBytes = 0
        return o
    }

    func app(_ sb: Sandbox, _ name: String, version: String?) throws {
        let plist = version.map { "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>CFBundleShortVersionString</key><string>\($0)</string></dict></plist>" } ?? "<plist version=\"1.0\"><dict/></plist>"
        try sb.file("Apps/\(name).app/Contents/Info.plist", plist)
    }

    func paths(_ r: CleanupReport, _ k: CleanupKind) -> [String] {
        (r.sections.first { $0.kind == k }?.items ?? []).map(\.name)
    }

    func testInstallersAlreadyInstalled() throws {
        let sb = try Sandbox("clean-inst")
        try app(sb, "Docker", version: "4.30.0")
        try app(sb, "Firefox", version: nil)
        try app(sb, "Google Chrome", version: "120.1")
        try app(sb, "Safari", version: "18.3")
        let dl = try sb.folder("Downloads")
        for n in ["Docker 4.29.0.dmg", "Docker-4.31.0-arm64.dmg", "Slack-4.35.131-macOS.dmg", "Firefox.dmg", "googlechrome.dmg", "SafariNotebook-1.0.dmg", "notes.txt"] { try sb.file(n, "bytes", in: dl) }
        let r = Cleanup.report([dl], options: options(sb, [.installers]))
        XCTAssertEqual(Set(paths(r, .installers)), ["Docker 4.29.0.dmg", "Firefox.dmg", "googlechrome.dmg"])
        let docker = r.sections[0].items.first { $0.name.hasPrefix("Docker") }!
        XCTAssertTrue(docker.reason.contains("4.30.0") && docker.reason.contains("older"), docker.reason)
        XCTAssertEqual(Cleanup.installerKey("Slack-4.35.131-macOS-arm64").key, "slack")
        XCTAssertEqual(Cleanup.compareVersions("4.29.0", "4.30"), -1)
    }

    func testOldScreenshots() throws {
        let sb = try Sandbox("clean-shot")
        let d = try sb.folder("Desktop")
        let old = try sb.file("Screenshot 2026-09-01 at 10.00.00.png", "png", in: d)
        let fresh = try sb.file("Screenshot 2026-11-28 at 10.00.00.png", "png", in: d)
        let reopened = try sb.file("Screenshot 2026-09-02 at 10.00.00.png", "png", in: d)
        let photo = try sb.file("beach.png", "png", in: d)
        try sb.setDates(old, created: now - 60 * day); try sb.setDates(reopened, created: now - 60 * day)
        try sb.setDates(fresh, created: now - 2 * day); try sb.setDates(photo, created: now - 90 * day)
        let r = Cleanup.report([d], options: options(sb, [.oldScreenshots], lastUsed: [reopened.lastPathComponent: now - 3 * day]))
        XCTAssertEqual(paths(r, .oldScreenshots), [old.lastPathComponent])
        XCTAssertTrue(r.sections[0].items[0].reason.contains("not opened since"), r.sections[0].items[0].reason)
    }

    func testUnopenedInMonths() throws {
        let sb = try Sandbox("clean-unopened")
        let d = try sb.folder("Documents")
        let stale = try sb.file("old report.pdf", "%PDF", in: d)
        let edited = try sb.file("plan.txt", "x", in: d)
        let opened = try sb.file("tax.pdf", "x", in: d)
        try sb.setDates(stale, created: now - 300 * day)
        try sb.setDates(edited, created: now - 300 * day, modified: now - 10 * day)
        try sb.setDates(opened, created: now - 300 * day)
        let r = Cleanup.report([d], options: options(sb, [.unopened], lastUsed: ["old report.pdf": now - 250 * day, "tax.pdf": now - 5 * day]))
        XCTAssertEqual(paths(r, .unopened), ["old report.pdf"])
        XCTAssertEqual(r.sections[0].items[0].reason, "Last opened 8 months ago.")
    }

    func testLargestWithReclaimableTotal() throws {
        let sb = try Sandbox("clean-big")
        let d = try sb.folder("Downloads")
        try sb.file("big.mov", String(repeating: "a", count: 300_000), in: d)
        try sb.file("mid.zip", String(repeating: "a", count: 100_000), in: d)
        try sb.file("tiny.txt", "a", in: d)
        var o = options(sb, [.largest]); o.largestCount = 2
        let r = Cleanup.report([d], options: o)
        XCTAssertEqual(paths(r, .largest), ["big.mov", "mid.zip"])
        XCTAssertEqual(r.sections[0].reclaimableBytes, 400_000)
        XCTAssertFalse(r.sections[0].items.contains(where: \.include), "largest files are never preselected")
    }

    func testNearIdenticalPhotosKeepSharpest() throws {
        let sb = try Sandbox("clean-photo")
        let d = try sb.folder("Pictures")
        let sharp = d.appendingPathComponent("IMG_1001.jpg"), soft = d.appendingPathComponent("IMG_1002.jpg")
        try Self.photo(sharp, blur: false); try Self.photo(soft, blur: true)
        let r = Cleanup.report([d], options: options(sb, [.similarPhotos]))
        let items = r.sections[0].items
        XCTAssertEqual(items.map(\.name), ["IMG_1002.jpg"], "\(items)")
        XCTAssertEqual(items.first.map { URL(fileURLWithPath: $0.keep!).lastPathComponent }, "IMG_1001.jpg")
        XCTAssertTrue(items.first?.reason.contains("Sharpest") ?? false, items.first?.reason ?? "")
    }

    func testFindersNeverMoveAnythingAndApplyIsOneBatch() async throws {
        let sb = try Sandbox("clean-apply")
        try app(sb, "Docker", version: "4.30.0")
        let d = try sb.folder("Downloads")
        let dmg = try sb.file("Docker 4.30.0.dmg", "x", in: d)
        let shot = try sb.file("Screenshot 2026-01-01 at 10.00.00.png", "png", in: d)
        try sb.setDates(shot, created: now - 400 * day)
        let before = treeDigest(sb.root)
        let r = Cleanup.report([d], options: options(sb, Set(CleanupKind.allCases)))
        XCTAssertEqual(treeDigest(sb.root), before, "finders only read")
        XCTAssertFalse(r.sections.flatMap(\.items).isEmpty)

        let held = await Cleanup.apply([dmg, shot], action: .hold, library: sb.library)
        XCTAssertEqual(held.moved, 2)
        XCTAssertEqual(sb.names("Downloads/Cleanup"), ["Docker 4.30.0.dmg", "Screenshot 2026-01-01 at 10.00.00.png"])
        _ = await sb.library.undo(batch: UUID(uuidString: held.batch!.id)!)
        XCTAssertEqual(sb.names("Downloads"), ["Docker 4.30.0.dmg", "Screenshot 2026-01-01 at 10.00.00.png"])

        let trashed = await Cleanup.apply([dmg], action: .trash, library: sb.library)
        XCTAssertEqual(trashed.batch?.origin, "cleanup")
        XCTAssertFalse(FileManager.default.fileExists(atPath: dmg.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: sb.trash.appendingPathComponent("Docker 4.30.0.dmg").path))
    }

    func testReportStreamsEachSectionAsItsFinderFinishes() throws {
        let sb = try Sandbox("clean-stream")
        let d = sb.root.appendingPathComponent("Downloads")
        let shot = try sb.file("Downloads/Screenshot 2024-01-02 at 10.00.00.png", "x")
        try FileManager.default.setAttributes([.creationDate: now - 90 * 86_400, .modificationDate: now - 90 * 86_400], ofItemAtPath: shot.path)
        try sb.file("Downloads/notes.txt", String(repeating: "n", count: 4_000))
        let kinds: [CleanupKind] = [.installers, .oldScreenshots, .unopened, .largest, .similarPhotos]

        // Every finder reports once, in display order, empty or not, and what was reported is what is returned.
        var seen: [CleanupSection] = []
        let r = Cleanup.report([d], options: options(sb, Set(kinds))) { seen.append($0) }
        XCTAssertEqual(seen.map(\.kind), kinds)
        XCTAssertEqual(seen, r.sections)
        XCTAssertTrue(seen.contains { $0.kind == .installers && $0.items.isEmpty }, "an empty section is still reported")
        XCTAssertFalse(seen.first { $0.kind == .largest }?.items.isEmpty ?? true)

        // A finder that is switched off is never reported, and the callback is optional.
        var some: [CleanupKind] = []
        _ = Cleanup.report([d], options: options(sb, [.largest, .oldScreenshots])) { some.append($0.kind) }
        XCTAssertEqual(some, [.oldScreenshots, .largest])
        XCTAssertEqual(Cleanup.report([d], options: options(sb, Set(kinds))).sections, r.sections)
    }

    func testCloudOnlyFilesAreSkipped() throws {
        XCTAssertTrue(CloudFiles.isCloudOnly(flags: 0x4000_0000, ubiquitous: false, status: nil), "dataless fixture")
        XCTAssertTrue(CloudFiles.isCloudOnly(flags: 0, ubiquitous: true, status: .notDownloaded))
        XCTAssertFalse(CloudFiles.isCloudOnly(flags: 0, ubiquitous: true, status: .current))
        XCTAssertFalse(CloudFiles.isCloudOnly(flags: 0, ubiquitous: false, status: nil))
    }

    /// A busy synthetic scene (shapes and text); `blur` renders it at a quarter size and scales up.
    static func photo(_ url: URL, blur: Bool) throws {
        let W = 1200, H = 900, scale = blur ? 2 : 1
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W / scale, pixelsHigh: H / scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x: 1 / CGFloat(scale), y: 1 / CGFloat(scale))
        NSColor(calibratedRed: 0.3, green: 0.6, blue: 0.9, alpha: 1).setFill(); CGRect(x: 0, y: 0, width: W, height: H).fill()
        NSColor(calibratedRed: 0.9, green: 0.8, blue: 0.5, alpha: 1).setFill(); CGRect(x: 0, y: 0, width: W, height: 300).fill()
        NSColor.orange.setFill(); NSBezierPath(ovalIn: CGRect(x: 800, y: 550, width: 220, height: 220)).fill()
        for i in 0..<30 { NSColor(white: CGFloat(i % 2), alpha: 1).setFill(); CGRect(x: 40 + i * 24, y: 340, width: 12, height: 160).fill() }
        NSAttributedString(string: "Goa 2026", attributes: [.font: NSFont.boldSystemFont(ofSize: 90), .foregroundColor: NSColor.black]).draw(at: CGPoint(x: 80, y: 600))
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: W, height: H))
        img.addRepresentation(rep)
        let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
        NSGraphicsContext.current?.imageInterpolation = .high
        rep.draw(in: CGRect(x: 0, y: 0, width: W, height: H))
        NSGraphicsContext.restoreGraphicsState()
        try out.representation(using: .jpeg, properties: [.compressionFactor: 0.9])!.write(to: url)
    }
}
