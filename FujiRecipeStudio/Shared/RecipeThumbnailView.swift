import AppKit
import SwiftUI

/// Fixed 4:3 container for a recipe's dedicated library thumbnail.
///
/// The thumbnail asset is loaded asynchronously through `RecipeThumbnailLoader`
/// (memory cache → disk cache → managed `thumbnail.jpg`); full-resolution
/// sample photos are never decoded for Recipe Library display. The image is
/// shown with `aspectFill` inside the 4:3 frame and clipped to rounded corners
/// that match the existing card design. A neutral placeholder is shown when
/// the recipe has no thumbnail.
struct RecipeThumbnailView: View {
    let recipeID: UUID
    let checksum: String?
    let identifier: String
    var cornerRadius: CGFloat = 8

    @Environment(AppState.self) private var appState
    @State private var image: NSImage?

    /// Display container aspect ratio (4:3) shared by every library thumbnail.
    static let aspectRatio: CGFloat = CGFloat(RecipeThumbnailService.displayAspectRatio)

    private var loadID: String {
        "\(recipeID.uuidString)|\(checksum ?? "")"
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.wbFrame
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: max(10, min(geometry.size.height * 0.34, 18)), weight: .regular))
                        .foregroundStyle(Color.textTertiary)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .aspectRatio(Self.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.lineSoft, lineWidth: 0.75)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(image == nil ? L("recipes.thumbnail.placeholder") : L("recipes.thumbnail.label")))
        .accessibilityIdentifier(identifier)
        .task(id: loadID) {
            image = appState.thumbnailLoader.cachedImage(recipeID: recipeID, checksum: checksum)
            guard image == nil else { return }
            let loaded = await appState.thumbnailLoader.image(for: recipeID, checksum: checksum)
            if !Task.isCancelled {
                image = loaded
            }
        }
    }
}

/// Placeholder used where no recipe exists yet (for example a sample recipe
/// that has not been added to My Recipes). Same 4:3 frame and rounded corners.
struct RecipeThumbnailPlaceholder: View {
    let identifier: String
    var cornerRadius: CGFloat = 8

    var body: some View {
        ZStack {
            Color.wbFrame
            Image(systemName: "photo")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Color.textTertiary)
        }
        .aspectRatio(CGFloat(RecipeThumbnailService.displayAspectRatio), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.lineSoft, lineWidth: 0.75)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("recipes.thumbnail.placeholder")))
        .accessibilityIdentifier(identifier)
    }
}
