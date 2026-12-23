import SwiftUI

/// Notice reminding users that bundled entry policies must be confirmed before travel.
struct TravelConfirmationNotice: View {
    private var reflowedMessage: String {
        String(localized: "travel.warning.body")
            .replacingOccurrences(of: #"(?<=[。！？])\s*\n\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\n\s*"#, with: " ", options: .regularExpression)
    }

    var body: some View {
        Text(verbatim: reflowedMessage)
            .font(.footnote)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
