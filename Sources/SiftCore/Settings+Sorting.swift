import Foundation

/// Sorting settings, owned by W2 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct SortingSettings: Codable, Hashable, Sendable {
    /// Cleanup: "not opened in months" threshold.
    public var unopenedMonths = 6
    /// Duplicates: "folder" moves extras to a Duplicates/ folder beside them (default); "trash" moves them to the Trash.
    public var duplicatesAction = "folder"
    /// Month a financial year starts (1 = January). Default from the Mac's region: IN/UK April, AU July, US January.
    public var financialYearStart = FinancialYear.defaultStart()
    /// Tax documents file under Finance/FY 2025-26/.
    public var financialYearFolders = true
    /// Every finance document (not just tax) files by financial year.
    public var financialYearAllFinance = false
    /// Travel documents for one trip file together: Travel/Tokyo 2026-11/.
    public var groupTrips = true
    /// Days with at least `photosByDayMinimum` photos get their own folder: Photos/2026-01-04 Goa/.
    public var photosByDay = true
    public var photosByDayMinimum = 6

    public init() {}

    enum CodingKeys: String, CodingKey {
        case unopenedMonths, duplicatesAction, financialYearStart, financialYearFolders, financialYearAllFinance, groupTrips, photosByDay, photosByDayMinimum
    }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        unopenedMonths = (try? c.decodeIfPresent(Int.self, forKey: .unopenedMonths)) ?? unopenedMonths
        duplicatesAction = (try? c.decodeIfPresent(String.self, forKey: .duplicatesAction)) ?? duplicatesAction
        financialYearStart = (try? c.decodeIfPresent(Int.self, forKey: .financialYearStart)) ?? financialYearStart
        financialYearFolders = (try? c.decodeIfPresent(Bool.self, forKey: .financialYearFolders)) ?? financialYearFolders
        financialYearAllFinance = (try? c.decodeIfPresent(Bool.self, forKey: .financialYearAllFinance)) ?? financialYearAllFinance
        groupTrips = (try? c.decodeIfPresent(Bool.self, forKey: .groupTrips)) ?? groupTrips
        photosByDay = (try? c.decodeIfPresent(Bool.self, forKey: .photosByDay)) ?? photosByDay
        photosByDayMinimum = (try? c.decodeIfPresent(Int.self, forKey: .photosByDayMinimum)) ?? photosByDayMinimum
    }
}
