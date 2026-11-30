import Foundation

#if canImport(FoundationModels)
import FoundationModels

@available(macOS 26, *)
@Generable
struct FileFacts {
    @Guide(description: "What the file is. One of: invoice, receipt, bill, statement, payslip, tax, ticket, boardingPass, booking, itinerary, contract, resume, letter, report, screenshot, document")
    var kind: String
    @Guide(description: "The organisation or person that issued or sent it, exactly as printed. Empty if not printed.")
    var who: String
    @Guide(description: "A 2-5 word subject in Title Case, without the kind word, date or amount. Empty if the kind says it all.")
    var what: String
    @Guide(description: "The final total paid or due with its currency symbol, as printed. Empty if none.")
    var amount: String
    @Guide(description: "The document's own date (issue or travel date) as YYYY-MM-DD. Empty if none.")
    var date: String
}

/// Apple's on-device foundation model (macOS 26+). Nothing leaves the Mac.
@available(macOS 26, *)
public struct AppleIntelligenceRefiner: NameRefiner {
    public init() {}

    public static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    public func refine(_ a: Analysis, extraction x: Extraction) async -> Analysis? {
        let text = String((x.transcript ?? x.text).prefix(3000))
        guard text.count > 20 else { return nil }
        let session = LanguageModelSession(instructions: """
            You read text extracted from a file on a Mac and report facts used to name it. \
            Use only facts written in the text. Never invent a sender, date or amount.
            """)
        let prompt = "File name: \(x.url.lastPathComponent)\nFirst guess: \(a.kind.rawValue), from \(a.who ?? "unknown")\n---\n\(text)"
        guard let r = try? await session.respond(to: prompt, generating: FileFacts.self).content else { return nil }
        var reply = LocalModelRefiner.Reply()
        reply.kind = r.kind; reply.who = r.who; reply.what = r.what; reply.amount = r.amount; reply.date = r.date
        var out = LocalModelRefiner(endpoint: URL(string: "http://127.0.0.1")!).merge(a, reply, x)
        out.engine = "Apple Intelligence"
        return out
    }
}
#endif

public enum Engines {
    /// The best refiner available right now: Apple Intelligence on macOS 26, else the local model if it's running.
    /// Namer (Apple Intelligence, else the local model) followed by Kev's second opinion when enabled.
    public static func refiner(settings: Settings) async -> NameRefiner? {
        var steps: [NameRefiner] = []
        #if canImport(FoundationModels)
        if settings.engine == "apple", #available(macOS 26, *), AppleIntelligenceRefiner.isAvailable { steps.append(AppleIntelligenceRefiner()) }
        #endif
        if settings.engine == "local", let u = URL(string: settings.localModelEndpoint) {
            let local = LocalModelRefiner(endpoint: u)
            if await local.isReachable() { steps.append(local) }
        }
        if settings.useKev, let u = URL(string: settings.kevEndpoint) {
            let kev = KevRefiner(endpoint: u)
            if await kev.isReachable() { steps.append(kev) }
        }
        switch steps.count {
        case 0: return nil
        case 1: return steps[0]
        default: return ChainRefiner(steps: steps)
        }
    }

    public static var appleIntelligenceAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return AppleIntelligenceRefiner.isAvailable }
        #endif
        return false
    }
}
