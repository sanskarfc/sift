import Foundation

/// Every user-facing string goes through here so it can be translated (docs/PLAN.md 2f).
/// The key is the English text. Strings live in `<lang>.lproj/Localizable.strings`, in the app bundle or in
/// SwiftPM's resource bundle beside it; a missing table or key falls back to the key itself.
func L(_ key: String, _ args: CVarArg...) -> String {
    let format = Localization.bundle.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? format : String(format: format, locale: .current, arguments: args)
}

enum Localization {
    /// `Sift_SiftApp.bundle` when SwiftPM built resources for the app target, else the app bundle.
    static let bundle: Bundle = {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Sift_SiftApp.bundle"), let b = Bundle(url: url) { return b }
        return .main
    }()
}
