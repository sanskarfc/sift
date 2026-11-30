import Foundation

/// Groups across files in one scan: trips (Travel/Tokyo 2026-11/) and busy photo days (Photos/2026-01-04 Goa/).
/// Only files still headed for their default folder are regrouped; rules and edits win.
public enum Grouping {
    public static func apply(_ ps: inout [Proposal], settings: Settings) {
        if settings.sorting.groupTrips { groupTrips(&ps, settings: settings) }
        if settings.sorting.photosByDay { groupPhotoDays(&ps, settings: settings) }
    }

    static func base(_ category: String, settings: Settings) -> String { settings.folderNames[category] ?? category }

    // MARK: Trips

    static let travelKinds: Set<DocKind> = [.ticket, .boardingPass, .booking, .itinerary]
    /// Travel documents this many days apart or closer belong to one trip.
    static let tripGapDays = 7.0

    /// Airport code → city, for routes like "DEL-NRT".
    static let airports: [String: String] = [
        "DEL": "Delhi", "BOM": "Mumbai", "BLR": "Bengaluru", "MAA": "Chennai", "CCU": "Kolkata", "HYD": "Hyderabad", "GOI": "Goa", "GOX": "Goa",
        "PNQ": "Pune", "AMD": "Ahmedabad", "COK": "Kochi", "JAI": "Jaipur", "NRT": "Tokyo", "HND": "Tokyo", "KIX": "Osaka", "ITM": "Osaka",
        "SIN": "Singapore", "DXB": "Dubai", "AUH": "Abu Dhabi", "DOH": "Doha", "LHR": "London", "LGW": "London", "STN": "London",
        "CDG": "Paris", "ORY": "Paris", "FRA": "Frankfurt", "MUC": "Munich", "BER": "Berlin", "AMS": "Amsterdam", "MAD": "Madrid",
        "BCN": "Barcelona", "FCO": "Rome", "MXP": "Milan", "ZRH": "Zurich", "VIE": "Vienna", "IST": "Istanbul", "JFK": "New York",
        "EWR": "New York", "LGA": "New York", "SFO": "San Francisco", "LAX": "Los Angeles", "SEA": "Seattle", "ORD": "Chicago",
        "BOS": "Boston", "IAD": "Washington", "DCA": "Washington", "ATL": "Atlanta", "MIA": "Miami", "YYZ": "Toronto", "YVR": "Vancouver",
        "SYD": "Sydney", "MEL": "Melbourne", "BKK": "Bangkok", "HKG": "Hong Kong", "ICN": "Seoul", "KUL": "Kuala Lumpur", "DPS": "Bali",
        "CMB": "Colombo", "KTM": "Kathmandu", "MLE": "Malé", "PEK": "Beijing", "PVG": "Shanghai", "TPE": "Taipei", "LIS": "Lisbon",
        "DUB": "Dublin", "CPH": "Copenhagen", "ARN": "Stockholm", "OSL": "Oslo", "HEL": "Helsinki", "PRG": "Prague", "ATH": "Athens",
    ]

    /// Cities named on travel documents ("Hotel Kanra Kyoto"), from the offline places list and airports.
    static let cityNames: [String] = {
        var names = Set(airports.values)
        for c in Places.cities where c.pop >= 250_000 && c.name.count >= 4 && c.name.allSatisfy({ $0.isLetter || $0 == " " }) { names.insert(c.name) }
        return names.sorted { $0.count > $1.count }
    }()

    /// Where a travel document takes you: the arrival of its route, else a city it names.
    static func destination(_ a: Analysis) -> String? {
        if let p = a.place {
            let codes = p.split(separator: "-").map(String.init)
            if codes.count == 2, codes.allSatisfy({ $0.count == 3 && $0 == $0.uppercased() }) { return airports[codes[1]] ?? codes[1] }
            if let r = p.range(of: " to ") { return String(p[r.upperBound...]).trimmingCharacters(in: .whitespaces) }
        }
        let text = [a.who, a.what].compactMap { $0 }.joined(separator: " ")
        for c in cityNames where text.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: c) + #"\b"#, options: .regularExpression) != nil { return c }
        return nil
    }

    static func groupTrips(_ ps: inout [Proposal], settings: Settings) {
        let travel = base("Travel", settings: settings)
        let idx = ps.indices.filter { ps[$0].included || ps[$0].analysis.band != .leftAlone }
            .filter { travelKinds.contains(ps[$0].analysis.kind) && ps[$0].category == travel && ps[$0].analysis.date != nil }
            .sorted { ps[$0].analysis.date! < ps[$1].analysis.date! }
        var clusters: [[Int]] = []
        for i in idx {
            if let last = clusters.last?.last, ps[i].analysis.date!.timeIntervalSince(ps[last].analysis.date!) <= tripGapDays * 86_400 { clusters[clusters.count - 1].append(i) }
            else { clusters.append([i]) }
        }
        for c in clusters where c.count >= 2 {
            // The trip is named for where the first leg goes (the way home lands where you live).
            let snapshot = ps
            guard let dest = c.compactMap({ destination(snapshot[$0].analysis) }).first, let first = ps[c[0]].analysis.date, let last = ps[c.last!].analysis.date else { continue }
            let folder = "\(travel)/\(Format.sanitize(dest)) \(Format.date(first, format: "yyyy-MM"))"
            let span = Format.date(first, format: "d MMM") + (Calendar.current.isDate(first, inSameDayAs: last) ? "" : "–" + Format.date(last, format: "d MMM yyyy"))
            for i in c {
                ps[i].category = folder; ps[i].analysis.category = folder
                ps[i].analysis.reasons.append("Part of a trip to \(dest): \(c.count) travel documents, \(span).")
            }
        }
    }

    // MARK: Photos by day

    static func groupPhotoDays(_ ps: inout [Proposal], settings: Settings) {
        let photos = base("Photos", settings: settings)
        let idx = ps.indices.filter { ps[$0].analysis.kind == .photo && ps[$0].category == photos && ps[$0].analysis.date != nil }
        let byDay = Dictionary(grouping: idx) { Format.date(ps[$0].analysis.date!) }
        for (day, members) in byDay where members.count >= max(2, settings.sorting.photosByDayMinimum) {
            let places = members.compactMap { ps[$0].analysis.place }
            let place = Dictionary(grouping: places, by: { $0 }).max { $0.value.count < $1.value.count }?.key
            let folder = "\(photos)/\(day)" + (place.map { " " + Format.sanitize($0) } ?? "")
            for i in members {
                ps[i].category = folder; ps[i].analysis.category = folder
                ps[i].analysis.reasons.append("\(members.count) photos were taken that day, so they get their own folder.")
            }
        }
    }
}
