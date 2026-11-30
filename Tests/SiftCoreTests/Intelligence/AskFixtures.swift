import Foundation
@testable import SiftCore

/// Made-up documents (no real people or companies) beside `Samples`, so Ask has months, trips and repeats to reason over.
enum AskFixtures {
    static func make(in dir: URL) throws {
        _ = try Samples.make(in: dir)
        typealias L = Samples.Line
        _ = try Samples.pdf(dir.appendingPathComponent("eticket-8841.pdf"), [
            L("SAKURA AIR", 22, bold: true, y: 60),
            L("E-TICKET ITINERARY RECEIPT", 14, y: 92),
            L("Passenger: MEHTA/AARAV", 11, y: 130),
            L("Flight SA 208  Delhi (DEL) to Tokyo Narita (NRT)", 11, y: 150),
            L("Departure 14 Dec 2026 21:35", 11, y: 170),
            L("Booking reference QX4L9P", 11, y: 190),
            L("Seat 32A   Baggage 2 x 23 kg", 11, y: 210),
            L("Fare total ₹62,400.00", 12, bold: true, y: 250),
        ])
        _ = try Samples.pdf(dir.appendingPathComponent("scan0042.pdf"), [
            L("DAILY BASKET", 22, bold: true, y: 60),
            L("Fresh · Grocery · Home", 11, y: 90),
            L("Bill No: 2533   Date: 18 Oct 2026", 11, y: 120),
            L("Toor Dal 1kg        1     182.00", 11, y: 160),
            L("Green Tea 100 bags  1     660.00", 11, y: 180),
            L("TOTAL               ₹842.00", 13, bold: true, y: 220),
        ])
        _ = try Samples.pdf(dir.appendingPathComponent("scan0043.pdf"), [
            L("DAILY BASKET", 22, bold: true, y: 60),
            L("Fresh · Grocery · Home", 11, y: 90),
            L("Bill No: 2810   Date: 21 Nov 2026", 11, y: 120),
            L("Olive Oil 1L        1     899.00", 11, y: 160),
            L("Oats 1kg            1     311.50", 11, y: 180),
            L("TOTAL               ₹1,210.50", 13, bold: true, y: 220),
        ])
        _ = try Samples.pdf(dir.appendingPathComponent("confirmation.pdf"), [
            L("HARBOURVIEW HOTEL TOKYO", 20, bold: true, y: 60),
            L("Booking confirmation", 14, y: 92),
            L("Guest: Aarav Mehta", 11, y: 130),
            L("Check-in 15 Dec 2026   Check-out 19 Dec 2026", 11, y: 150),
            L("Room: Deluxe King, harbour view, breakfast included", 11, y: 170),
            L("Confirmation number HV-55102", 11, y: 190),
            L("Total ¥88,000", 12, bold: true, y: 230),
        ])
        _ = try Samples.pdf(dir.appendingPathComponent("statement_oct.pdf"), [
            L("SKYLINE MOBILE", 20, bold: true, y: 60),
            L("Mobile phone bill", 14, y: 92),
            L("Account 7781-2290", 11, y: 130),
            L("Bill date 12 Oct 2026", 11, y: 150),
            L("Plan: Unlimited 5G", 11, y: 170),
            L("Amount due $45.20", 12, bold: true, y: 200),
            L("Please pay by 02 Nov 2026", 11, y: 220),
        ])
        try """
        Meeting notes, product sync

        The team agreed to move the launch of the Otter app to 12 January 2027.
        Priya will own the onboarding redesign and share mockups next week.
        The beta testers asked for offline mode, which is now the top priority.
        Budget for the launch campaign stays at $12,000.
        """.write(to: dir.appendingPathComponent("notes-sync.txt"), atomically: true, encoding: .utf8)
    }
}
