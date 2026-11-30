import AppKit
import SiftCore

// Synthetic documents, clutter and project folders for isolated runs (SIFT_DEBUG `fixdocs`, `fixclutter`,
// `fixprojects`). The engines that read them are the real ones.

// MARK: - Synthetic files for screenshots and walkthroughs

enum FixtureFiles {
    private static func pdf(_ url: URL, _ lines: [(String, CGFloat, Bool, CGFloat, CGFloat)]) {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
        ctx.beginPDFPage(nil)
        let g = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g
        for (text, size, bold, x, y) in lines {
            (text as NSString).draw(at: CGPoint(x: x, y: 792 - y - size), withAttributes: [.font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black])
        }
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage(); ctx.closePDF()
    }

    private static func age(_ url: URL, days: Int) {
        let d = Date().addingTimeInterval(-Double(days) * 86400)
        try? FileManager.default.setAttributes([.modificationDate: d, .creationDate: d], ofItemAtPath: url.path)
    }

    /// Bills, invoices and a ticket Ask can answer questions about.
    static func documents(in folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (i, bill) in [("02 Nov 2026", "1,284.00"), ("09 Nov 2026", "1,284.00"), ("23 Nov 2026", "1,244.00"), ("12 Oct 2026", "986.00")].enumerated() {
            pdf(folder.appendingPathComponent("scan_000\(i + 1).pdf"), [
                ("DAILY BASKET", 22, true, 60, 60), ("Fresh groceries · Indiranagar, Bengaluru", 10, false, 60, 90),
                ("TAX INVOICE / BILL", 12, true, 60, 130), ("Bill no. DB-\(4410 + i)", 10, false, 60, 150), ("Date: \(bill.0)", 10, false, 400, 150),
                ("Item", 9, true, 60, 200), ("Amount", 9, true, 470, 200),
                ("Vegetables and fruit", 11, false, 60, 222), ("₹612.00", 11, false, 470, 222),
                ("Dairy", 11, false, 60, 244), ("₹288.00", 11, false, 470, 244),
                ("Household", 11, false, 60, 266), ("₹\(i == 3 ? "86" : i == 2 ? "344" : "384").00", 11, false, 470, 266),
                ("Grand Total", 12, true, 360, 320), ("₹\(bill.1)", 12, true, 470, 320),
                ("Paid by UPI. Thank you for shopping at Daily Basket.", 9, false, 60, 380),
            ])
        }
        for (i, inv) in [("02 Oct 2026", "138.80"), ("02 Nov 2026", "142.10")].enumerated() {
            pdf(folder.appendingPathComponent("invoice (\(i + 3)).pdf"), [
                ("Nimbus Cloud Services, Inc.", 20, true, 60, 60), ("410 Townsend St, San Francisco, CA 94107", 10, false, 60, 88),
                ("INVOICE", 30, true, 400, 56), ("Invoice no. NIM-2026-86\(i)2", 10, false, 400, 100), ("Issued \(inv.0)", 10, false, 400, 116),
                ("BILL TO", 9, true, 60, 170), ("Lumen Studio LLP", 12, true, 60, 186),
                ("Managed PostgreSQL — db.m3", 11, false, 60, 262), ("$\(inv.1)", 11, false, 470, 262),
                ("Total", 12, true, 360, 320), ("$\(inv.1)", 12, true, 470, 320),
            ])
        }
        pdf(folder.appendingPathComponent("eticket-7781.pdf"), [
            ("Indus Airways", 22, true, 60, 60), ("E-TICKET", 14, true, 430, 66),
            ("Passenger: Rohan Mehta", 11, false, 60, 120), ("Booking reference: QX7L2P", 11, false, 60, 140),
            ("Flight IA 302", 12, true, 60, 190), ("Delhi (DEL) to Tokyo (NRT)", 12, false, 60, 210),
            ("Departure: 16 Nov 2026, 21:40", 11, false, 60, 232), ("Seat 23A · Economy", 11, false, 60, 252),
        ])
    }

    /// Installers, old screenshots, stale and large files, and bursts of shots for Cleanup.
    static func clutter(in folder: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        func blob(_ name: String, kb: Int, days: Int) {
            let u = folder.appendingPathComponent(name)
            fm.createFile(atPath: u.path, contents: Data(count: kb * 1024))
            age(u, days: days)
        }
        func picture(_ name: String, side: Int, hue: CGFloat, days: Int) {
            let img = NSImage(size: NSSize(width: side, height: side * 3 / 4))
            img.lockFocus()
            NSGradient(colors: [NSColor(hue: hue, saturation: 0.55, brightness: 0.95, alpha: 1), NSColor(hue: hue + 0.08, saturation: 0.7, brightness: 0.55, alpha: 1)])?.draw(in: NSRect(origin: .zero, size: img.size), angle: 80)
            NSColor(white: 1, alpha: 0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: Double(side) * 0.62, y: Double(side) * 0.42, width: Double(side) * 0.14, height: Double(side) * 0.14)).fill()
            img.unlockFocus()
            let u = folder.appendingPathComponent(name)
            if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let data = rep.representation(using: name.hasSuffix("png") ? .png : .jpeg, properties: [.compressionFactor: 0.9]) { try? data.write(to: u) }
            age(u, days: days)
        }
        blob("Figma-124.3.dmg", kb: 4200, days: 40); blob("Zoom-6.2.pkg", kb: 2600, days: 75); blob("Blender-4.2.dmg", kb: 6100, days: 12)
        for (i, d) in [120, 96, 64, 41].enumerated() { picture("Screenshot 2026-0\(6 + i)-1\(i) at 10.12.4\(i).png", side: 640, hue: 0.55 + CGFloat(i) * 0.05, days: d) }
        blob("conference-talk-raw.mov", kb: 9800, days: 20); blob("q2-design-review.key", kb: 3300, days: 230); blob("old-laptop-backup.zip", kb: 7400, days: 400)
        blob("lease-draft-v2.docx", kb: 180, days: 290)
        for (i, side) in [1600, 1280, 800].enumerated() { picture("IMG_447\(i + 1).jpg", side: side, hue: 0.07, days: 9) }
        for (i, side) in [1500, 1100].enumerated() { picture("IMG_512\(i + 1).jpg", side: side, hue: 0.33, days: 5) }
    }

    /// Sibling project folders for Tidy, two of them git repositories.
    static func projects(in folder: URL) {
        let fm = FileManager.default
        for name in ["paper-era-web", "paper-era-api", "paper-era-docs", "supahealth-ios", "supahealth-web", "invoices-lumen", "brand refresh lumen", "notes", "Archive", "Finance"] {
            let d = folder.appendingPathComponent(name, isDirectory: true)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            fm.createFile(atPath: d.appendingPathComponent("README.md").path, contents: Data("# \(name)\n".utf8))
            if name.hasSuffix("-web") || name.hasSuffix("-api") || name.hasSuffix("-ios") { try? fm.createDirectory(at: d.appendingPathComponent(".git"), withIntermediateDirectories: true) }
        }
    }
}
