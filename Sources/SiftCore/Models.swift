import Foundation
import CoreGraphics

/// What a file *is*, decided from its contents.
public enum DocKind: String, Codable, CaseIterable, Sendable {
    case invoice, receipt, bill, statement, payslip, tax
    case ticket, boardingPass, booking, itinerary
    case contract, resume, letter, report
    case screenshot, photo, scan, image
    case audio, video, archive, installer, code, ebook, spreadsheet, presentation
    case document, other

    public var label: String {
        switch self {
        case .invoice: "Invoice"
        case .receipt: "Receipt"
        case .bill: "Bill"
        case .statement: "Statement"
        case .payslip: "Payslip"
        case .tax: "Tax document"
        case .ticket: "Ticket"
        case .boardingPass: "Boarding pass"
        case .booking: "Booking"
        case .itinerary: "Itinerary"
        case .contract: "Contract"
        case .resume: "Résumé"
        case .letter: "Letter"
        case .report: "Report"
        case .screenshot: "Screenshot"
        case .photo: "Photo"
        case .scan: "Scan"
        case .image: "Image"
        case .audio: "Audio"
        case .video: "Video"
        case .archive: "Archive"
        case .installer: "Installer"
        case .code: "Code"
        case .ebook: "Book"
        case .spreadsheet: "Spreadsheet"
        case .presentation: "Presentation"
        case .document: "Document"
        case .other: "File"
        }
    }

    /// Word used inside a generated file name ("Invoice", "ticket").
    public var nameWord: String {
        switch self {
        case .invoice: "Invoice"
        case .receipt: "Receipt"
        case .bill: "Bill"
        case .statement: "Statement"
        case .payslip: "Payslip"
        case .tax: "Tax Document"
        case .ticket: "Ticket"
        case .boardingPass: "Boarding Pass"
        case .booking: "Booking"
        case .itinerary: "Itinerary"
        case .contract: "Contract"
        case .resume: "Resume"
        case .letter: "Letter"
        case .report: "Report"
        default: ""
        }
    }

    public var defaultCategory: String {
        switch self {
        case .invoice, .receipt, .bill, .statement, .payslip, .tax: "Finance"
        case .ticket, .boardingPass, .booking, .itinerary: "Travel"
        case .contract, .resume, .report, .spreadsheet, .presentation, .document: "Work"
        case .letter, .scan: "Personal"
        case .screenshot: "Screenshots"
        case .photo: "Photos"
        case .audio: "Audio"
        case .video: "Video"
        case .installer: "Installers"
        case .archive: "Archives"
        case .image: "Images"
        case .ebook: "Books"
        case .code, .other: ""
        }
    }
}

/// Which part of a name a piece of evidence supports.
public enum Field: String, Codable, Sendable, CaseIterable {
    case who, what, amount, date, place, kind
}

/// A fragment of text Sift read, and where on the page it was.
public struct Evidence: Codable, Hashable, Sendable {
    public var field: Field
    public var text: String
    public var page: Int
    /// Normalized (0–1) rect, origin top-left. Nil when the source has no geometry.
    public var box: CGRect?

    public init(field: Field, text: String, page: Int = 0, box: CGRect? = nil) {
        self.field = field; self.text = text; self.page = page; self.box = box
    }
}

/// Everything Sift concluded about one file.
public struct Analysis: Codable, Hashable, Sendable {
    public var kind: DocKind
    public var who: String?
    public var what: String?
    public var amount: String?
    public var date: Date?
    public var place: String?
    public var category: String
    public var confidence: Double
    public var evidence: [Evidence]
    public var reasons: [String]
    public var excerpt: String
    /// Engine that produced the final name ("Built-in", "Local model", "Apple Intelligence").
    public var engine: String
    /// Other values Sift read for a field, best first (for the token editor and "also seen").
    public var alternatives: [Evidence] = []
    /// Field.rawValue → 0…1.
    public var fieldConfidence: [String: Double] = [:]
    /// Specific reasons Sift is unsure ("Two totals found"). Non-empty means the Check band.
    public var doubts: [String] = []
    /// Every line Sift read with its position, so the user can click any region to reassign a field.
    public var regions: [Evidence] = []
    public var pageCount: Int = 0
    /// Capture time for screenshots/photos (adds HH.mm to screenshot names).
    public var time: Date?
    /// On-device scene labels for photos ("beach", "sunset").
    public var sceneLabels: [String] = []
    public var latitude: Double?
    public var longitude: Double?
    /// When a bill or invoice must be paid ("Due 16 Oct 2026"), for Upcoming.
    public var due: Date?
    /// Financial year the document belongs to ("FY 2025-26", "FY 2025"), for finance documents.
    public var financialYear: String?

    public init(kind: DocKind = .other, who: String? = nil, what: String? = nil, amount: String? = nil,
                date: Date? = nil, place: String? = nil, category: String = "Other", confidence: Double = 0,
                evidence: [Evidence] = [], reasons: [String] = [], excerpt: String = "", engine: String = "Built-in") {
        self.kind = kind; self.who = who; self.what = what; self.amount = amount; self.date = date
        self.place = place; self.category = category; self.confidence = confidence; self.evidence = evidence
        self.reasons = reasons; self.excerpt = excerpt; self.engine = engine
    }

    /// True when Sift learned enough to give the file a better name than it has.
    public var isNameable: Bool {
        who != nil || (what != nil && kind != .other) || amount != nil
    }

    public enum Band: String, Codable, Sendable { case sure, check, leftAlone }
    public var band: Band { confidence >= 0.85 && doubts.isEmpty ? .sure : confidence >= 0.6 ? .check : .leftAlone }

    public func confidence(for f: Field) -> Double { fieldConfidence[f.rawValue] ?? 0 }
}

extension Analysis {
    enum CodingKeys: String, CodingKey {
        case kind, who, what, amount, date, place, category, confidence, evidence, reasons, excerpt, engine
        case alternatives, fieldConfidence, doubts, regions, pageCount, time, sceneLabels, latitude, longitude, due, financialYear
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        kind = try c.decodeIfPresent(DocKind.self, forKey: .kind) ?? .other
        who = try c.decodeIfPresent(String.self, forKey: .who)
        what = try c.decodeIfPresent(String.self, forKey: .what)
        amount = try c.decodeIfPresent(String.self, forKey: .amount)
        date = try c.decodeIfPresent(Date.self, forKey: .date)
        place = try c.decodeIfPresent(String.self, forKey: .place)
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Other"
        confidence = try c.decodeIfPresent(Double.self, forKey: .confidence) ?? 0
        evidence = try c.decodeIfPresent([Evidence].self, forKey: .evidence) ?? []
        reasons = try c.decodeIfPresent([String].self, forKey: .reasons) ?? []
        excerpt = try c.decodeIfPresent(String.self, forKey: .excerpt) ?? ""
        engine = try c.decodeIfPresent(String.self, forKey: .engine) ?? "Built-in"
        alternatives = try c.decodeIfPresent([Evidence].self, forKey: .alternatives) ?? []
        fieldConfidence = try c.decodeIfPresent([String: Double].self, forKey: .fieldConfidence) ?? [:]
        doubts = try c.decodeIfPresent([String].self, forKey: .doubts) ?? []
        regions = try c.decodeIfPresent([Evidence].self, forKey: .regions) ?? []
        pageCount = try c.decodeIfPresent(Int.self, forKey: .pageCount) ?? 0
        time = try c.decodeIfPresent(Date.self, forKey: .time)
        sceneLabels = try c.decodeIfPresent([String].self, forKey: .sceneLabels) ?? []
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        due = try c.decodeIfPresent(Date.self, forKey: .due)
        financialYear = try c.decodeIfPresent(String.self, forKey: .financialYear)
    }
}

/// Why Sift isn't renaming a file.
public enum LeftAloneReason: String, Codable, Hashable, Sendable {
    /// Already has a name a person chose.
    case alreadyNamed
    /// Not sure enough to name it.
    case unsure
    /// An Ignore rule matched.
    case ignoredByRule
    /// Couldn't read anything from it.
    case unreadable
    /// Archives, installers, tagged audio: sorted by type, never renamed.
    case sortedByTypeOnly
    /// Code, git repositories and bundles are never touched.
    case project

    public var sentence: String {
        switch self {
        case .alreadyNamed: "Already has a clear name."
        case .unsure: "Sift isn't sure enough to rename it."
        case .ignoredByRule: "A rule says to leave it alone."
        case .unreadable: "Sift couldn't read it."
        case .sortedByTypeOnly: "Sorted by type, name kept."
        case .project: "Code is never moved or renamed."
        }
    }
}

/// A proposed rename + move for one file.
public struct Proposal: Identifiable, Hashable, Sendable, Codable {
    public var id: URL { source }
    public var source: URL
    public var newName: String
    /// Folder name inside the destination root (e.g. "Finance").
    public var category: String
    public var analysis: Analysis
    public var included: Bool = true
    /// Why Sift keeps this file's name (and maybe its place). Nil when it renames.
    public var leftAloneReason: LeftAloneReason?

    public init(source: URL, newName: String, category: String, analysis: Analysis, included: Bool = true) {
        self.source = source; self.newName = newName; self.category = category
        self.analysis = analysis; self.included = included
    }

    public var originalName: String { source.lastPathComponent }
    /// Category value meaning "move to Trash" (set by a rule).
    public static let trash = "\u{1F5D1}Trash"
    public var goesToTrash: Bool { category == Proposal.trash }
    public var renames: Bool { newName != originalName }
}
