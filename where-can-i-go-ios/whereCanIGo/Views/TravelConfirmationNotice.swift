import SwiftUI

/// Notice reminding users that bundled entry policies must be confirmed before travel.
struct TravelConfirmationNotice: View {
    @Environment(\.locale) private var locale

    nonisolated private static let paragraphBreakRegex = try? NSRegularExpression(
        pattern: #"[ \t]*\r?\n(?:[ \t]*\r?\n)+[ \t]*"#
    )
    nonisolated private static let cjkNewlineRegex = try? NSRegularExpression(
        pattern: #"(?<=[。！？])[ \t]*\r?\n[ \t]*"#
    )
    nonisolated private static let singleNewlineRegex = try? NSRegularExpression(
        pattern: #"[ \t]*\r?\n[ \t]*"#
    )

    private var reflowedMessage: String {
        let bundle = Self.localizedBundle(for: locale)
        let localized = NSLocalizedString("travel.warning.body", bundle: bundle, comment: "")
        return Self.reflow(localized)
    }

    nonisolated static func localizedBundle(for locale: Locale, in baseBundle: Bundle = .main) -> Bundle {
        let identifier = locale.identifier
        let hyphenated = identifier.replacingOccurrences(of: "_", with: "-")
        var candidates: [String] = [identifier, hyphenated]
        if let languageCode: String = locale.language.languageCode?.identifier {
            if let script: String = locale.language.script?.identifier {
                candidates.append("\(languageCode)-\(script)")
            }
            candidates.append(languageCode)
        }

        for candidate in candidates {
            if let path = baseBundle.path(forResource: candidate, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                return bundle
            }
        }
        let availableLocalizations = baseBundle.localizations.filter { $0 != "Base" }
        if let matched = Bundle.preferredLocalizations(
            from: availableLocalizations,
            forPreferences: candidates
        ).first,
           let path = baseBundle.path(forResource: matched, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return baseBundle
    }

    nonisolated static func reflow(_ text: String) -> String {
        let sentinel = "\u{0000}"
        var result = replacingMatches(in: text, using: paragraphBreakRegex, with: sentinel)
        result = replacingMatches(in: result, using: cjkNewlineRegex, with: "")
        result = replacingMatches(in: result, using: singleNewlineRegex, with: " ")
        return result.replacingOccurrences(of: sentinel, with: "\n\n")
    }

    nonisolated private static func replacingMatches(
        in string: String,
        using regex: NSRegularExpression?,
        with template: String
    ) -> String {
        guard let regex else { return string }
        let range = NSRange(string.startIndex..., in: string)
        return regex.stringByReplacingMatches(in: string, range: range, withTemplate: template)
    }

    var body: some View {
        Text(verbatim: reflowedMessage)
            .font(.footnote)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
