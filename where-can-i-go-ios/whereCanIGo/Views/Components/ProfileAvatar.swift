import SwiftUI

struct ProfileAvatar: View {
    let photoData: Data?
    let size: CGFloat

    var body: some View {
        let maxPixels = max(64, Int((size * 3).rounded(.up)))
        Group {
            if let photoData,
               let image = ProfileAvatarCache.shared.image(for: photoData, maxPixelSize: maxPixels) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                    .padding(size * 0.23)
                    .frame(width: size, height: size)
                    .background(Color(uiColor: .tertiarySystemFill))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
