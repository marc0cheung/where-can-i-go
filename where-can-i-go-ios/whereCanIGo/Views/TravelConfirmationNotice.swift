import SwiftUI

/// Footer note reminding users that bundled entry policies must be confirmed before travel.
struct TravelConfirmationNotice: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("travel.warning.body")
            .font(.footnote)
            .foregroundStyle(colorScheme == .dark ? Color.orange : Color(red: 0.72, green: 0.34, blue: 0.0))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
