import SwiftUI
import UIKit

/// Loads pictures through the same connection as the rest of the app (server or trial data),
/// and keeps them in memory. A photo URL carries ?v=<time>, so a new photo is a new key.
@MainActor
enum ImageStore {
    private static let cache = NSCache<NSString, UIImage>()
    static func image(_ path: String, api: API) async -> UIImage? {
        if let hit = cache.object(forKey: path as NSString) { return hit }
        guard let data = try? await api.raw(path), let img = UIImage(data: data) else { return nil }
        cache.setObject(img, forKey: path as NSString)
        return img
    }
}

/// The doctor's photo when the admin has added one; otherwise the first letter, as before.
struct DoctorAvatar: View {
    @Environment(AppState.self) private var app
    let name: String
    let photoUrl: String?
    var gender: String? = nil
    var size: CGFloat = 56
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
                    .accessibilityLabel(L("صورة {name}", ["name": name]))
            } else {
                Initial(name: name, size: size, color: gender == "female" ? Palette.coral : Palette.teal)
            }
        }
        .task(id: photoUrl) {
            image = nil
            if let photoUrl, !photoUrl.isEmpty { image = await ImageStore.image(photoUrl, api: app.api) }
        }
    }
}
