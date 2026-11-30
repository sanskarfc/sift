import Foundation
import AppKit

/// Realistic messy files for the "Try it on sample files" path, the demo and tests.
public enum Samples {
    public static func make(in folder: URL) throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var out: [URL] = []

        out.append(try pdf(folder.appendingPathComponent("invoice.pdf"), [
            .init("Nimbus Cloud Services, Inc.", 20, bold: true, y: 60),
            .init("410 Townsend St, Suite 300, San Francisco, CA 94107", 10, y: 88),
            .init("INVOICE", 30, bold: true, x: 400, y: 56),
            .init("Invoice no. NIM-2026-8602", 10, x: 400, y: 100),
            .init("Issued 02 Oct 2026", 10, x: 400, y: 116),
            .init("Due 16 Oct 2026", 10, x: 400, y: 132),
            .init("BILL TO", 9, bold: true, y: 170),
            .init("Lumen Studio LLP", 12, bold: true, y: 186),
            .init("Description", 9, bold: true, y: 240), .init("Amount", 9, bold: true, x: 470, y: 240),
            .init("Support — Developer plan", 11, y: 262), .init("$29.00", 11, x: 470, y: 262),
            .init("Compute — 4 vCPU general instances", 11, y: 284), .init("$1.92", 11, x: 470, y: 284),
            .init("Managed PostgreSQL — db.m3", 11, y: 306), .init("$107.88", 11, x: 470, y: 306),
            .init("Subtotal", 11, x: 360, y: 350), .init("$138.80", 11, x: 470, y: 350),
            .init("Sales tax", 11, x: 360, y: 370), .init("$0.00", 11, x: 470, y: 370),
            .init("Total", 12, bold: true, x: 360, y: 394), .init("$138.80", 12, bold: true, x: 470, y: 394),
            .init("Questions about this invoice? billing@nimbus.example", 9, y: 470),
        ]))

        out.append(try pdf(folder.appendingPathComponent("document.pdf"), [
            .init("BRIGHTWAVE ENERGY LTD", 18, bold: true, y: 60),
            .init("Electricity Bill", 14, y: 90),
            .init("Consumer No: 4410 2291 08", 10, y: 120),
            .init("Billing period: 01 Oct 2026 – 31 Oct 2026", 10, y: 136),
            .init("Bill date: 04 Nov 2026", 10, y: 152),
            .init("Units consumed", 11, y: 200), .init("312 kWh", 11, x: 420, y: 200),
            .init("Energy charges", 11, y: 222), .init("₹2,184.00", 11, x: 420, y: 222),
            .init("Fixed charges", 11, y: 244), .init("₹120.00", 11, x: 420, y: 244),
            .init("Total amount payable", 12, bold: true, y: 280), .init("₹2,304.00", 12, bold: true, x: 420, y: 280),
            .init("Pay before 18 Nov 2026 to avoid late fee.", 10, y: 320),
        ]))

        out.append(try image(folder.appendingPathComponent("IMG_5019.PNG"), size: CGSize(width: 1179, height: 1800), background: .white, [
            .init("Indus Airways", 64, bold: true, y: 120),
            .init("BOARDING PASS", 40, y: 210),
            .init("BOM  →  DEL", 88, bold: true, y: 330),
            .init("Passenger   SHARMA/SANSKAR", 36, y: 520),
            .init("Flight   IA 442", 36, y: 590),
            .init("Date   16 Nov 2026", 36, y: 660),
            .init("Boarding time   06:10", 36, y: 730),
            .init("Gate   B7      Seat   14C", 36, y: 800),
            .init("PNR   K7XQ2M", 36, y: 870),
        ]))

        out.append(try image(folder.appendingPathComponent("IMG_4100.JPG"), size: CGSize(width: 900, height: 1400), background: NSColor(white: 0.97, alpha: 1), [
            .init("DAILY BASKET", 54, bold: true, x: 230, y: 80),
            .init("Fresh · Grocery · Home", 26, x: 270, y: 150),
            .init("Bill No: 2741   Date: 09/11/2026", 28, y: 240),
            .init("Amul Taaza Milk 1L      2     136.00", 28, y: 340),
            .init("Dishwash Liquid 750ml   1     189.00", 28, y: 390),
            .init("Basmati Rice 5kg        1   1,090.00", 28, y: 440),
            .init("Sub total                   1,415.00", 28, y: 540),
            .init("CGST 2.5%                      35.38", 28, y: 590),
            .init("SGST 2.5%                      35.38", 28, y: 640),
            .init("TOTAL                   ₹1,486.00", 40, bold: true, y: 740),
            .init("Thank you! Visit again", 28, x: 280, y: 860),
        ]))

        let shot = try image(folder.appendingPathComponent("Screenshot 2026-11-13 at 09.41.22.png"), size: CGSize(width: 1600, height: 1000), background: NSColor(white: 0.98, alpha: 1), [
            .init("Flight status", 56, bold: true, y: 80),
            .init("IA 442 · Mumbai to Delhi", 34, y: 170),
            .init("On time", 40, bold: true, y: 260),
            .init("Departure 06:40 · Terminal 2 · Gate B7", 30, y: 340),
            .init("Arrival 08:55 · Terminal 1", 30, y: 400),
        ])
        out.append(shot)

        out.append(try image(folder.appendingPathComponent("download (28).png"), size: CGSize(width: 1080, height: 1600), background: .white, [
            .init("ARIJIT LIVE", 80, bold: true, y: 140),
            .init("Mumbai · Jio World Garden", 36, y: 260),
            .init("Sat, 06 Dec 2026 · Gates open 5:00 PM", 32, y: 330),
            .init("E-TICKET", 44, bold: true, y: 460),
            .init("Admit 2 · Silver Block C", 34, y: 540),
            .init("Booking ID  BMS-88213904", 30, y: 610),
            .init("Ticket price  ₹4,998", 30, y: 680),
        ]))

        let notes = folder.appendingPathComponent("untitled.txt")
        try """
        Offer Letter

        Dear Sanskar,
        We are delighted to offer you the position of Product Designer at Lumen Studio LLP.
        Your start date will be 05 Jan 2027.
        Kind regards,
        Priya Nair, Head of People
        """.write(to: notes, atomically: true, encoding: .utf8)
        out.append(notes)

        let zip = folder.appendingPathComponent("brand-assets-final.zip")
        try Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18)).write(to: zip)
        out.append(zip)
        return out
    }

    public struct Line {
        var text: String; var size: CGFloat; var bold: Bool; var x: CGFloat; var y: CGFloat
        public init(_ text: String, _ size: CGFloat, bold: Bool = false, x: CGFloat = 48, y: CGFloat) {
            self.text = text; self.size = size; self.bold = bold; self.x = x; self.y = y
        }
    }

    static func attrs(_ l: Line) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: l.size, weight: l.bold ? .bold : .regular), .foregroundColor: NSColor(white: 0.1, alpha: 1)]
    }

    static func pdf(_ url: URL, _ lines: [Line]) throws -> URL {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        ctx.beginPDFPage(nil)
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ns
        for l in lines {
            NSAttributedString(string: l.text, attributes: attrs(l)).draw(at: CGPoint(x: l.x, y: box.height - l.y - l.size))
        }
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage(); ctx.closePDF()
        return url
    }

    static func image(_ url: URL, size: CGSize, background: NSColor, _ lines: [Line]) throws -> URL {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        background.setFill(); CGRect(origin: .zero, size: size).fill()
        for l in lines {
            NSAttributedString(string: l.text, attributes: attrs(l)).draw(at: CGPoint(x: l.x * 1.5, y: size.height - l.y - l.size))
        }
        NSGraphicsContext.restoreGraphicsState()
        let type: NSBitmapImageRep.FileType = url.pathExtension.lowercased() == "jpg" ? .jpeg : .png
        guard let data = rep.representation(using: type, properties: [.compressionFactor: 0.9]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
        return url
    }
}
