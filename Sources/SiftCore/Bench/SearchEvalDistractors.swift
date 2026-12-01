import Foundation

/// Distractor documents for the search eval. Made-up senders and other cities than the labelled documents use, so a
/// query's details pick out its file while the kind of document (bill, receipt, statement, letter) is shared.
/// No distractor is about a topic the unanswerable Ask questions ask about (cars, fuel, loans against gold, …).
enum Distractors {
    typealias R = BenchCorpus.RNG

    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let enCities = ["Singapore", "London", "Zurich", "Toronto", "Sydney", "Lisbon", "Nairobi", "Oslo"]
    static let people = ["Alex Morgan", "Sam Lee", "Jordan Blake", "Taylor Reed", "Chris Novak", "Pat Quinn", "Robin Hale", "Casey Ford"]

    static func money(_ r: inout R, _ lo: Int = 5, _ hi: Int = 9_000) -> String { String(format: "%d.%02d", r.int(lo...hi), r.int(0...99)) }
    static func date(_ r: inout R) -> String { "\(r.int(1...28)) \(r.pick(months)) \(r.pick([2025, 2026]))" }

    static func english(_ r: inout R) -> String {
        let cur = r.pick(["$", "€", "£", "S$"])
        switch r.int(0...13) {
        case 0:
            let v = r.pick(["Nimbus Cloud Services", "Lumen Studio", "Northwind Traders", "Proseware Inc", "Tailspin Toys", "Litware Analytics"])
            let items = (0..<r.int(2...6)).map { _ in "\(r.pick(["Consulting hours", "Cloud hosting", "Design retainer", "Support plan", "Licence seats", "Storage"]))  \(cur)\(money(&r))" }
            return "\(v)\nINVOICE INV-\(r.int(1000...9999))\nDate \(date(&r))\nBill to \(r.pick(people))\n" + items.joined(separator: "\n") + "\nTotal due \(cur)\(money(&r)) within 30 days."
        case 1:
            return "Brightwave Energy\nElectricity statement, \(r.pick(months)) \(r.pick([2025, 2026])), \(r.pick(enCities))\nAccount \(r.int(100000...999999)). Usage \(r.int(120...900)) kWh.\nStanding charge \(cur)\(money(&r, 5, 40)). Amount due \(cur)\(money(&r, 40, 400)) by \(date(&r))."
        case 2:
            return "Riverbend Water\nWater and sewerage bill, \(r.pick(enCities)). Period ending \(date(&r)).\nMeter \(r.int(10000...99999)), \(r.int(4...40)) cubic metres. Amount \(cur)\(money(&r, 20, 200))."
        case 3:
            return "\(r.pick(["Orchid Telecom", "Skyline Mobile"])) — monthly bill\nNumber ending \(r.int(1000...9999)). Plan Unlimited \(r.int(10...100)) GB.\nCalls \(r.int(50...900)) min, data \(r.int(1...60)) GB. Total \(cur)\(money(&r, 10, 120)), due \(date(&r))."
        case 4:
            let lines = (0..<r.int(3...7)).map { _ in "\(date(&r))  \(r.pick(["Card payment", "Transfer", "Direct debit", "Salary", "Cash withdrawal", "Interest"]))  \(cur)\(money(&r))" }
            return "Contoso Bank\nCurrent account statement, \(r.pick(people)), account ending \(r.int(1000...9999))\n" + lines.joined(separator: "\n") + "\nClosing balance \(cur)\(money(&r, 100, 90_000))"
        case 5:
            return "Woodgrove Credit\nCard statement, card ending \(r.int(1000...9999)). Statement date \(date(&r)).\nPurchases: \(r.pick(["Bookshop", "Coffee house", "Airline", "Pharmacy", "Department store"])) \(cur)\(money(&r)); \(r.pick(["Supermarket", "Cinema", "Online store"])) \(cur)\(money(&r)).\nNew balance \(cur)\(money(&r, 100, 9_000)). Minimum payment \(cur)\(money(&r, 10, 90))."
        case 6:
            return "Proseware Inc — Payslip \(r.pick(months)) \(r.pick([2025, 2026]))\nEmployee \(r.pick(people)), ID \(r.int(1000...99999)). Gross pay \(cur)\(money(&r, 2000, 12_000)). Tax \(cur)\(money(&r, 200, 3_000)). Pension \(cur)\(money(&r, 50, 600)).\nNet pay \(cur)\(money(&r, 1500, 9_000))."
        case 7:
            let city = r.pick(enCities)
            return "Harbourview Hotel \(city)\nBooking confirmation \(r.int(100000...999999)). Guest \(r.pick(people)).\nArrival \(date(&r)), \(r.int(1...7)) nights, \(r.pick(["Standard king", "Twin room", "Harbour suite"])). Total \(cur)\(money(&r, 100, 2_000))."
        case 8:
            let (a, b) = (r.pick(["NRT", "SIN", "LHR", "ZRH", "YYZ", "SYD"]), r.pick(["HND", "KUL", "CDG", "FRA", "JFK", "AKL"]))
            return "\(r.pick(["Sakura Air", "Blue Yonder Airlines", "Kite Airways"])) e-ticket\nBooking ref \(String(r.int(100000...999999), radix: 36).uppercased()). Passenger \(r.pick(people)).\nFlight \(r.int(100...999)) \(a) → \(b), \(date(&r)). Seat \(r.int(1...40))\(r.pick(["A", "C", "D", "F"])). Fare \(cur)\(money(&r, 80, 1_500))."
        case 9:
            return "Alpine Rail\nTicket \(r.pick(["Zurich", "Geneva", "Bern", "Lucerne"])) → \(r.pick(["Interlaken", "Zermatt", "Lugano", "Basel"])), \(date(&r)), \(r.pick(["first", "second"])) class, coach \(r.int(1...12)) seat \(r.int(10...99)). \(cur)\(money(&r, 20, 200))"
        case 10:
            let items = (0..<r.int(3...8)).map { _ in "\(r.pick(["Bread", "Eggs", "Milk", "Apples", "Coffee", "Pasta", "Cheese", "Tomatoes", "Yoghurt", "Detergent"]))  \(cur)\(money(&r, 1, 20))" }
            return "\(r.pick(["Daily Basket", "Juniper Market", "Maple Bakery"]))\nReceipt \(r.int(1000...9999)), \(date(&r))\n" + items.joined(separator: "\n") + "\nTOTAL \(cur)\(money(&r, 5, 120)) — card"
        case 11:
            return "Lumen Studio\nOffer of employment\nDear \(r.pick(people)), we are pleased to offer you the role of \(r.pick(["Designer", "Account Manager", "Data Engineer", "Copywriter"])) in \(r.pick(enCities)).\nStarting salary \(cur)\(r.int(30...120)),000 per year. Start date \(date(&r))."
        case 12:
            return "Meeting notes — \(r.pick(["Project Alpha", "Project Beta", "Website refresh", "Vendor review", "Hiring sync"])) \(date(&r))\nAttendees: \(r.pick(people)), \(r.pick(people)).\n" +
                "\(r.pick(["Agreed the timeline", "Reviewed open bugs", "Discussed the vendor shortlist", "Walked through the roadmap"])); next steps: \(r.pick(["draft the spec", "book the venue", "send the contract", "update the dashboard"])) by \(r.pick(["Monday", "Wednesday", "Friday"]))."
        default:
            return "\(r.pick(["Reading list", "Packing list", "To do", "Ideas", "Weekend plan"]))\n" +
                (0..<r.int(3...6)).map { _ in "- " + r.pick(["call the bank", "return library books", "renew the domain", "water the plants", "pack chargers", "buy batteries", "finish the report", "back up photos", "book a haircut", "clean the desk"]) }.joined(separator: "\n")
        }
    }

    static let hiCities = ["इंदौर", "भोपाल", "रायपुर", "देहरादून", "अजमेर"]
    static let hiPeople = ["राजेश कुमार", "पूजा सिंह", "मनोज तिवारी", "कविता जोशी", "संजय चौहान", "रीना दास"]

    static func hindi(_ r: inout R) -> String {
        let city = r.pick(hiCities), who = r.pick(hiPeople)
        let d = String(format: "%02d/%02d/%d", r.int(1...28), r.int(1...12), r.pick([2025, 2026]))
        switch r.int(0...7) {
        case 0: return "सूर्या विद्युत वितरण निगम, \(city)\nउपभोक्ता: \(who), खाता \(r.int(100000...999999))\nबिल दिनांक \(d)। खपत \(r.int(80...600)) यूनिट। देय राशि ₹\(r.int(400...5000))।"
        case 1:
            let items = (0..<r.int(3...7)).map { _ in "\(r.pick(["आटा", "चावल", "दाल", "चीनी", "तेल", "नमक", "चायपत्ती", "साबुन", "बिस्कुट"])) ₹\(r.int(20...600))" }
            return "गुप्ता किराना स्टोर, \(city)\nबिल संख्या \(r.int(100...9999)), दिनांक \(d)\n" + items.joined(separator: "\n") + "\nकुल ₹\(r.int(200...3000))"
        case 2: return "जनता सहकारी बैंक, \(city)\nखाताधारक: \(who)। खाता विवरण \(d) तक।\nजमा ₹\(r.int(1000...90000)), निकासी ₹\(r.int(500...40000)), शेष ₹\(r.int(1000...200000))।"
        case 3: return "गंगा टेक्सटाइल्स प्रा. लि. — वेतन पर्ची\nकर्मचारी: \(who), पद: \(r.pick(["सुपरवाइज़र", "ऑपरेटर", "लेखाकार", "चालक"]))\nमूल वेतन ₹\(r.int(9000...40000)), भत्ते ₹\(r.int(1000...9000)), कटौती ₹\(r.int(200...3000))।"
        case 4: return "सूचना — शांति विहार आवासीय सोसाइटी, \(city)\nसभी निवासियों को सूचित किया जाता है कि \(d) को \(r.pick(["लिफ्ट की मरम्मत", "पेंटिंग का काम", "पार्किंग की लाइनिंग", "बगीचे की सफ़ाई"])) के कारण \(r.pick(["सुबह", "दोपहर"])) में असुविधा हो सकती है।"
        case 5: return "कार्यालय ज्ञापन\n\(r.pick(["वित्त", "प्रशासन", "लेखा", "भंडार"])) विभाग की बैठक \(d) को \(r.int(10...16)) बजे होगी। विषय: \(r.pick(["वार्षिक बजट", "उपस्थिति", "नई खरीद", "प्रशिक्षण"]))। सभी अधिकारी उपस्थित रहें।"
        case 6: return "आरोग्य मेडिकल स्टोर, \(city)\nबिल \(r.int(100...9999)), \(d)\n" + (0..<r.int(2...5)).map { _ in "\(r.pick(["विटामिन डी कैप्सूल", "बैंडेज", "एंटीसेप्टिक लोशन", "कैल्शियम टैबलेट", "ओआरएस"])) ₹\(r.int(20...400))" }.joined(separator: "\n")
        default: return "राज्य परिवहन — बस टिकट\n\(city) से \(r.pick(hiCities.filter { $0 != city })), दिनांक \(d), सीट \(r.int(1...45))। किराया ₹\(r.int(150...900))।"
        }
    }

    /// Per language: an electricity bill (another utility, another city), a shop receipt and a notice.
    static let indic: [String: (bill: String, shop: String, notice: String, cities: [String], items: [String])] = [
        "bn": ("উত্তরবঙ্গ বিদ্যুৎ বণ্টন — বিদ্যুৎ বিল, %CITY%। ব্যবহার %N% ইউনিট। প্রদেয় ₹%A%। তারিখ %D%।",
               "দত্ত স্টোর্স, %CITY%। রসিদ %D%। %ITEMS% মোট ₹%A%।", "বিজ্ঞপ্তি: %D% তারিখে পাড়ার ক্লাবে সাধারণ সভা হবে। সকলকে উপস্থিত থাকতে অনুরোধ।",
               ["শিলিগুড়ি", "আসানসোল", "দুর্গাপুর"], ["চাল", "ডাল", "তেল", "চিনি", "আলু"]),
        "ta": ("தென் மின் விநியோகம் — மின் கட்டணம், %CITY%. பயன்பாடு %N% யூனிட். தொகை ₹%A%. தேதி %D%.",
               "முருகன் ஸ்டோர்ஸ், %CITY%. ரசீது %D%. %ITEMS% மொத்தம் ₹%A%.", "அறிவிப்பு: %D% அன்று குடியிருப்போர் சங்கக் கூட்டம் நடைபெறும்.",
               ["கோயம்புத்தூர்", "திருச்சி", "சேலம்"], ["அரிசி", "பருப்பு", "எண்ணெய்", "சர்க்கரை", "பால்"]),
        "te": ("ఆంధ్ర విద్యుత్ పంపిణీ — విద్యుత్ బిల్లు, %CITY%. వినియోగం %N% యూనిట్లు. మొత్తం ₹%A%. తేదీ %D%.",
               "లక్ష్మి స్టోర్స్, %CITY%. రసీదు %D%. %ITEMS% మొత్తం ₹%A%.", "ప్రకటన: %D% న కాలనీ సంఘం సమావేశం జరుగుతుంది.",
               ["విశాఖపట్నం", "గుంటూరు", "వరంగల్"], ["బియ్యం", "పప్పు", "నూనె", "చక్కెర", "పాలు"]),
        "mr": ("सह्याद्री वीज वितरण — वीज बिल, %CITY%. वापर %N% युनिट. देय रक्कम ₹%A%. दिनांक %D%.",
               "जोशी किराणा, %CITY%. पावती %D%. %ITEMS% एकूण ₹%A%.", "सूचना: %D% रोजी मंडळाची सर्वसाधारण सभा होईल. सर्वांनी उपस्थित राहावे.",
               ["नाशिक", "कोल्हापूर", "औरंगाबाद"], ["तांदूळ", "डाळ", "तेल", "साखर", "गहू"]),
        "gu": ("સૌરાષ્ટ્ર વીજ વિતરણ — વીજળી બિલ, %CITY%. વપરાશ %N% યુનિટ. રકમ ₹%A%. તારીખ %D%.",
               "શાહ કિરાણા, %CITY%. રસીદ %D%. %ITEMS% કુલ ₹%A%.", "સૂચના: %D% ના રોજ સોસાયટીની સામાન્ય સભા યોજાશે.",
               ["રાજકોટ", "સુરત", "વડોદરા"], ["ચોખા", "દાળ", "તેલ", "ખાંડ", "ઘઉં"]),
        "kn": ("ಮೈಸೂರು ವಿದ್ಯುತ್ ಸರಬರಾಜು — ವಿದ್ಯುತ್ ಬಿಲ್, %CITY%. ಬಳಕೆ %N% ಯೂನಿಟ್. ಮೊತ್ತ ₹%A%. ದಿನಾಂಕ %D%.",
               "ಶ್ರೀ ಸ್ಟೋರ್ಸ್, %CITY%. ರಸೀದಿ %D%. %ITEMS% ಒಟ್ಟು ₹%A%.", "ಸೂಚನೆ: %D% ರಂದು ಸಂಘದ ಸಭೆ ನಡೆಯಲಿದೆ.",
               ["ಮೈಸೂರು", "ಹುಬ್ಬಳ್ಳಿ", "ಮಂಗಳೂರು"], ["ಅಕ್ಕಿ", "ಬೇಳೆ", "ಎಣ್ಣೆ", "ಸಕ್ಕರೆ", "ಹಾಲು"]),
        "ml": ("മലബാർ വൈദ്യുതി വിതരണം — വൈദ്യുതി ബിൽ, %CITY%. ഉപഭോഗം %N% യൂണിറ്റ്. തുക ₹%A%. തീയതി %D%.",
               "ജോസ് സ്റ്റോഴ്സ്, %CITY%. രസീത് %D%. %ITEMS% ആകെ ₹%A%.", "അറിയിപ്പ്: %D% ന് റസിഡന്റ്സ് അസോസിയേഷൻ യോഗം.",
               ["കോഴിക്കോട്", "തൃശ്ശൂർ", "കണ്ണൂർ"], ["അരി", "പരിപ്പ്", "എണ്ണ", "പഞ്ചസാര", "പാൽ"]),
    ]

    static func indicDoc(_ lang: String, _ r: inout R) -> String {
        guard let t = indic[lang] else { return "" }
        let d = String(format: "%02d/%02d/%d", r.int(1...28), r.int(1...12), r.pick([2025, 2026]))
        let template = [t.bill, t.shop, t.notice][r.int(0...2)]
        let items = (0..<r.int(2...4)).map { _ in "\(r.pick(t.items)) ₹\(r.int(20...500))" }.joined(separator: ", ") + "."
        return template.replacingOccurrences(of: "%CITY%", with: r.pick(t.cities)).replacingOccurrences(of: "%N%", with: String(r.int(60...500)))
            .replacingOccurrences(of: "%A%", with: String(r.int(200...4000))).replacingOccurrences(of: "%D%", with: d)
            .replacingOccurrences(of: "%ITEMS%", with: items)
    }
}
