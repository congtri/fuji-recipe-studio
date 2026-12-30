import AppKit
import SwiftUI

// MARK: - Pagination

/// Page math for the Recipe Library grid: 3 columns × 2 rows = 6 cards per page.
enum RecipeLibraryPagination {
    static let columns = 3
    static let rows = 2
    static let pageSize = columns * rows

    /// Number of pages needed for `itemCount` recipes (always at least 1).
    static func pageCount(itemCount: Int) -> Int {
        guard itemCount > 0 else { return 1 }
        return (itemCount + pageSize - 1) / pageSize
    }

    /// Keeps a page index inside `0..<pageCount`.
    static func clampedPage(_ page: Int, itemCount: Int) -> Int {
        min(max(0, page), pageCount(itemCount: itemCount) - 1)
    }

    /// The recipes shown on `page` (at most `pageSize`, empty when there are none).
    static func items<T>(_ items: [T], page: Int) -> [T] {
        guard !items.isEmpty else { return [] }
        let start = clampedPage(page, itemCount: items.count) * pageSize
        guard start < items.count else { return [] }
        return Array(items[start..<min(start + pageSize, items.count)])
    }

    /// Library display order: favorite recipes first, preserving the original
    /// relative order inside both the favorite and non-favorite groups.
    static func favoritesFirst<T>(_ items: [T], isFavorite: (T) -> Bool) -> [T] {
        var favorites: [T] = []
        var others: [T] = []
        for item in items {
            if isFavorite(item) {
                favorites.append(item)
            } else {
                others.append(item)
            }
        }
        return favorites + others
    }
}

// MARK: - Carousel rules

/// Pure carousel rules shared by Recipe Library cards and the Recipe Editor
/// image preview: which photos are shown, in what order, and how navigation
/// wraps around. Keeping this separate from the views makes the behaviour
/// unit-testable.
enum RecipeCarousel {
    /// Photos ordered for display: the selected cover photo first (when it
    /// exists among the photos), then the remaining photos in their stored
    /// order. With no valid cover the first photo is shown first.
    static func orderedPhotos(in assets: RecipeAssets, explicitCoverID: String?) -> [RecipePhotoAsset] {
        guard !assets.photos.isEmpty else { return [] }
        guard let coverID = assets.resolvedCoverPhotoID(explicit: explicitCoverID),
              let cover = assets.photos.first(where: { $0.id == coverID }) else {
            return assets.photos
        }
        return [cover] + assets.photos.filter { $0.id != coverID }
    }

    static func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(0, index), count - 1)
    }

    /// Index after navigating to the next image; wraps from the last to the first.
    static func nextIndex(from index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return (clampedIndex(index, count: count) + 1) % count
    }

    /// Index after navigating to the previous image; wraps from the first to the last.
    static func previousIndex(from index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return (clampedIndex(index, count: count) - 1 + count) % count
    }

    /// Arrows and pagination dots are only shown for recipes with 2+ photos.
    static func showsNavigation(photoCount: Int) -> Bool {
        photoCount > 1
    }
}

// MARK: - External recipe links

/// Validation and opening of optional recipe source links shared by the
/// Recipe Library cards. Only absolute http/https URLs become clickable.
enum RecipeLibraryLink {
    static func url(for recipe: Recipe) -> URL? {
        guard let url = recipe.recipeURL,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    @MainActor
    static func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Card metrics

/// Card metrics for the Recipe Library. Each card is dominated by a 4:3 image
/// container; the image height is derived from the card width so every card in
/// the grid has identical image dimensions.
enum RecipeLibraryCardLayout {
    static let cardPadding: CGFloat = 10
    static let imageCornerRadius: CGFloat = 8
    static let imageToInfoSpacing: CGFloat = 8
    static let infoHeight: CGFloat = 34
    /// Display decoding size for carousel images (about 2× the largest card width).
    static let imageDecodePixelSize = 1024
    static let gridHorizontalPadding: CGFloat = 17
    static let gridVerticalPadding: CGFloat = 8

    /// Everything in a card except the image itself: outer padding, the gap
    /// below the image and the fixed info row.
    static var cardChromeHeight: CGFloat {
        cardPadding * 2 + imageToInfoSpacing + infoHeight
    }

    static func cardWidth(containerWidth: CGFloat, horizontalPadding: CGFloat, gap: CGFloat) -> CGFloat {
        let columns = CGFloat(RecipeLibraryPagination.columns)
        return max(0, (containerWidth - horizontalPadding * 2 - gap * (columns - 1)) / columns)
    }

    /// Height of the 4:3 image container for a card `cardWidth` wide.
    static func imageHeight(forCardWidth cardWidth: CGFloat) -> CGFloat {
        max(0, (cardWidth - cardPadding * 2) * 3 / 4)
    }

    /// Total card height: padding + image + spacing + info block + padding.
    static func cardHeight(forCardWidth cardWidth: CGFloat) -> CGFloat {
        cardPadding + imageHeight(forCardWidth: cardWidth) + imageToInfoSpacing + infoHeight + cardPadding
    }

    /// Card metrics for a page of recipes. Cards keep their 4:3 image ratio:
    /// when the window is too short for the width-derived cards to fit both
    /// rows, the cards shrink proportionally so the whole page is visible
    /// without scrolling.
    struct GridMetrics: Equatable {
        let cardWidth: CGFloat
        let imageHeight: CGFloat
        let cardHeight: CGFloat
        let rowCount: Int
    }

    static func rowCount(itemCount: Int) -> Int {
        guard itemCount > 0 else { return 1 }
        let rows = (itemCount + RecipeLibraryPagination.columns - 1) / RecipeLibraryPagination.columns
        return min(max(1, rows), RecipeLibraryPagination.rows)
    }

    static func metrics(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        itemCount: Int,
        gap: CGFloat
    ) -> GridMetrics {
        let rows = rowCount(itemCount: itemCount)
        let naturalCardWidth = cardWidth(
            containerWidth: containerWidth,
            horizontalPadding: gridHorizontalPadding,
            gap: gap
        )
        let naturalImageHeight = imageHeight(forCardWidth: naturalCardWidth)

        let verticalOverhead = gridVerticalPadding * 2 + gap * CGFloat(rows - 1)
        let availableCardHeight = max(0, (containerHeight - verticalOverhead) / CGFloat(rows))
        let availableImageHeight = max(0, availableCardHeight - cardChromeHeight)
        let fittedImageHeight = min(naturalImageHeight, availableImageHeight)
        let heightDrivenCardWidth = fittedImageHeight * 4 / 3 + cardPadding * 2
        let fittedCardWidth = min(naturalCardWidth, heightDrivenCardWidth)
        let fittedCardHeight = fittedCardWidth > 0 ? fittedImageHeight + cardChromeHeight : 0

        return GridMetrics(
            cardWidth: fittedCardWidth,
            imageHeight: fittedImageHeight,
            cardHeight: fittedCardHeight,
            rowCount: rows
        )
    }
}

// MARK: - Recipe Library

/// Recipe Library: the single home of the user's saved recipes. Every card is
/// dominated by a large 4:3 image of the recipe's sample photos. When a recipe
/// has several photos, the card is a carousel: cover photo first, left/right
/// click zones with hover arrows, clickable pagination dots and wrap-around
/// navigation. The grid keeps the existing 3-column × 2-row pagination.
struct RecipeLibraryView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filmFilter = ""
    @State private var pageIndex = 0

    private var filteredRecipes: [Recipe] {
        let matches = appState.recipes.filter { recipe in
            let matchesSearch = searchText.isEmpty
                || recipe.name.localizedCaseInsensitiveContains(searchText)
            let matchesFilm = filmFilter.isEmpty
                || recipe.filmSimulation.rawValue == filmFilter
            return matchesSearch && matchesFilm
        }
        return RecipeLibraryPagination.favoritesFirst(matches, isFavorite: { $0.isFavorite })
    }

    private var pageCount: Int {
        RecipeLibraryPagination.pageCount(itemCount: filteredRecipes.count)
    }

    private var currentPage: Int {
        RecipeLibraryPagination.clampedPage(pageIndex, itemCount: filteredRecipes.count)
    }

    private var pageRecipes: [Recipe] {
        RecipeLibraryPagination.items(filteredRecipes, page: currentPage)
    }

    private var filmOptions: [PopUpOption] {
        [PopUpOption(id: "", title: L("recipes.allFilmSimulations"))]
            + FilmSimulation.allCases.map { PopUpOption(id: $0.rawValue, title: $0.rawValue) }
    }

    var body: some View {
        let compact = appState.isCompactHeight
        let outer: CGFloat = appState.areaSpacing

        PanelView(
            title: L("library.title"),
            hint: L("library.hint"),
            compact: compact,
            trailing: AnyView(headerActions),
            contentPadding: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        ) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    SearchField(
                        placeholder: L("library.searchPlaceholder"),
                        text: $searchText,
                        identifier: "library.search",
                        accessibilityLabel: L("library.searchPlaceholder")
                    )
                    .frame(width: 270)

                    PopUpPicker(
                        options: filmOptions,
                        selection: $filmFilter,
                        placeholder: L("recipes.allFilmSimulations"),
                        height: 28,
                        accessibilityLabel: L("recipes.filterLabel"),
                        accessibilityIdentifier: "library.filmFilter"
                    )
                    .frame(width: 220)

                    Spacer(minLength: 8)

                    Text(countText)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .accessibilityIdentifier("library.count")
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 11)

                Rectangle()
                    .fill(Color.line)
                    .frame(height: 1)

                libraryBody(compact: compact)
            }
        }
        .padding(outer)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgApp)
        .onChange(of: searchText) { _, _ in
            pageIndex = 0
        }
        .onChange(of: filmFilter) { _, _ in
            pageIndex = 0
        }
        .onChange(of: pageCount) { _, newCount in
            pageIndex = min(pageIndex, max(0, newCount - 1))
        }
    }

    private var countText: String {
        let count = filteredRecipes.count
        return count == 1 ? L("recipes.count.one") : LF("recipes.count.other", count)
    }

    /// Header trailing: page controls (only when more than one page exists)
    /// followed by the "+ New recipe" button.
    private var headerActions: some View {
        HStack(spacing: 10) {
            if pageCount > 1 {
                HStack(spacing: 4) {
                    Button {
                        pageIndex = max(0, currentPage - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(.smallBordered)
                    .disabled(currentPage == 0)
                    .help(L("library.previousPage"))
                    .accessibilityLabel(Text(L("library.previousPage")))
                    .accessibilityIdentifier("library.previousPage")

                    Text(LF("library.pageIndicator", currentPage + 1, pageCount))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("library.pageIndicator")

                    Button {
                        pageIndex = min(pageCount - 1, currentPage + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(.smallBordered)
                    .disabled(currentPage >= pageCount - 1)
                    .help(L("library.nextPage"))
                    .accessibilityLabel(Text(L("library.nextPage")))
                    .accessibilityIdentifier("library.nextPage")
                }
            }

            Button {
                appState.requestNewRecipe()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                    Text(L("recipes.new"))
                }
            }
            .buttonStyle(.appProminent)
            .accessibilityIdentifier("library.newRecipe")
        }
    }

    @ViewBuilder
    private func libraryBody(compact: Bool) -> some View {
        let recipes = pageRecipes
        if recipes.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Color.textTertiary)
                Text(appState.recipes.isEmpty ? L("library.noRecipes") : L("recipes.empty"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("library.empty")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { geometry in
                let top = RecipeLibraryCardLayout.gridVerticalPadding
                let bottom = RecipeLibraryCardLayout.gridVerticalPadding
                // Shared area spacing token between the cards of the grid.
                let gap: CGFloat = appState.areaSpacing
                let metrics = RecipeLibraryCardLayout.metrics(
                    containerWidth: geometry.size.width,
                    containerHeight: geometry.size.height,
                    itemCount: recipes.count,
                    gap: gap
                )
                let gridWidth = max(
                    0,
                    metrics.cardWidth * CGFloat(RecipeLibraryPagination.columns)
                        + gap * CGFloat(RecipeLibraryPagination.columns - 1)
                )
                let columns = Array(
                    repeating: GridItem(.fixed(metrics.cardWidth), spacing: gap, alignment: .top),
                    count: RecipeLibraryPagination.columns
                )

                // Cards keep their 4:3 image ratio and shrink to fit the
                // available height, so every row stays visible without a
                // ScrollView. Extra horizontal space is left empty when the
                // height is the limiting dimension.
                LazyVGrid(columns: columns, alignment: .leading, spacing: gap) {
                    ForEach(recipes) { recipe in
                        LibraryRecipeCard(
                            recipe: recipe,
                            imageHeight: metrics.imageHeight
                        )
                    }
                }
                .frame(width: gridWidth, alignment: .topLeading)
                .padding(.top, top)
                .padding(.bottom, bottom)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            }
        }
    }
}

// MARK: - Recipe card

/// One saved recipe: large 4:3 image carousel on top, compact info row below
/// (name + film/camera/date metadata on the left, Open / Duplicate / Delete on
/// the right). Navigation state is local to each card, so every recipe keeps
/// its own current image.
private struct LibraryRecipeCard: View {
    let recipe: Recipe
    let imageHeight: CGFloat
    @Environment(AppState.self) private var appState

    @State private var imageIndex = 0
    @State private var hoverZone: CarouselZone?
    @State private var coverThumbnail: NSImage?

    private enum CarouselZone: Equatable {
        case previous
        case next
    }

    // MARK: Data

    private var assets: RecipeAssets {
        appState.assets(for: recipe.id)
    }

    /// Embedded sample photos with the cover photo first.
    private var photos: [RecipePhotoAsset] {
        RecipeCarousel.orderedPhotos(in: assets, explicitCoverID: recipe.coverPhotoID)
    }

    /// Identifies the ordered photo set; any change (new/replaced photo, new
    /// cover) resets the card to its first image.
    private var photoSignature: String {
        photos.map { "\($0.id):\($0.metadata.checksum)" }.joined(separator: ",")
    }

    private var currentIndex: Int {
        RecipeCarousel.clampedIndex(imageIndex, count: photos.count)
    }

    private var thumbnailChecksum: String? {
        assets.thumbnail?.metadata.checksum
    }

    private var metadataLine: String {
        let date = recipe.updatedAt.formatted(.dateTime.month(.abbreviated).day().year())
        return "\(recipe.filmSimulation.rawValue) · \(recipe.cameraModel.displayName) · \(date)"
    }

    // MARK: Body

    var body: some View {
        let photos = self.photos
        VStack(alignment: .leading, spacing: 0) {
            imageArea(photos: photos, index: currentIndex)
                .frame(height: imageHeight)

            infoBlock
                .padding(.top, RecipeLibraryCardLayout.imageToInfoSpacing)
        }
        .padding(RecipeLibraryCardLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.bgPanel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.line, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.card.\(recipe.name)")
        // Low-resolution dedicated thumbnail shown instantly behind the cover
        // slide while the optimized photo is decoded.
        .task(id: "coverThumbnail|\(recipe.id.uuidString)|\(thumbnailChecksum ?? "")") {
            guard !photos.isEmpty else {
                coverThumbnail = nil
                return
            }
            if let cached = appState.thumbnailLoader.cachedImage(recipeID: recipe.id, checksum: thumbnailChecksum) {
                coverThumbnail = cached
                return
            }
            let loaded = await appState.thumbnailLoader.image(for: recipe.id, checksum: thumbnailChecksum)
            if !Task.isCancelled {
                coverThumbnail = loaded
            }
        }
        .onChange(of: photoSignature) { _, _ in
            imageIndex = 0
            hoverZone = nil
        }
        .onChange(of: hoverZone) { _, zone in
            // Warm the neighbor image as soon as the pointer enters a navigation
            // zone so the first switch feels instant.
            guard let zone, photos.count > 1 else { return }
            let index = currentIndex
            let target = zone == .next
                ? RecipeCarousel.nextIndex(from: index, count: photos.count)
                : RecipeCarousel.previousIndex(from: index, count: photos.count)
            prefetch(photos[target])
        }
    }

    // MARK: Image area

    @ViewBuilder
    private func imageArea(photos: [RecipePhotoAsset], index: Int) -> some View {
        ZStack {
            if photos.isEmpty {
                RecipeThumbnailPlaceholder(identifier: "library.thumbnailPlaceholder.\(recipe.name)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let photo = photos[index]
                LibraryCarouselSlide(
                    photo: photo,
                    maxPixelSize: RecipeLibraryCardLayout.imageDecodePixelSize,
                    backdrop: index == 0 ? coverThumbnail : nil
                )
                .id(photo.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)

                if RecipeCarousel.showsNavigation(photoCount: photos.count) {
                    navigationZones(photos: photos, index: index)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.wbFrame)
        .clipShape(RoundedRectangle(cornerRadius: RecipeLibraryCardLayout.imageCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: RecipeLibraryCardLayout.imageCornerRadius, style: .continuous)
                .stroke(Color.lineSoft, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
        // Dots live in a bottom-aligned overlay with their intrinsic size so
        // they never cover the left/right navigation zones above the image.
        .overlay(alignment: .bottom) {
            if !photos.isEmpty, RecipeCarousel.showsNavigation(photoCount: photos.count) {
                paginationDots(photos: photos, index: index)
                    .padding(.bottom, 8)
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(swipeGesture(count: photos.count))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.thumbnail.\(recipe.name)")
    }

    /// The image area is split into two large navigation zones: clicking the
    /// left half shows the previous photo, clicking the right half the next one.
    /// A subtle arrow fades in on the hovered side; the zones sit above the
    /// image but below the pagination dots.
    private func navigationZones(photos: [RecipePhotoAsset], index: Int) -> some View {
        HStack(spacing: 0) {
            navigationZone(.previous, count: photos.count, index: index)
            navigationZone(.next, count: photos.count, index: index)
        }
    }

    private func navigationZone(_ zone: CarouselZone, count: Int, index: Int) -> some View {
        Button {
            navigate(zone, count: count, index: index)
        } label: {
            // A practically transparent fill makes the whole half of the image
            // an easy click target (no need to hit a small arrow).
            Rectangle()
                .fill(Color.black.opacity(0.001))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: zone == .previous ? .leading : .trailing) {
            Image(systemName: zone == .previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.black.opacity(0.38)))
                .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 0.5))
                .padding(.horizontal, 8)
                .opacity(hoverZone == zone ? 1 : 0)
                .allowsHitTesting(false)
        }
        .onHover { hovering in
            if hovering {
                hoverZone = zone
            } else if hoverZone == zone {
                hoverZone = nil
            }
        }
        .animation(.easeOut(duration: 0.12), value: hoverZone)
        .accessibilityLabel(Text(L(zone == .previous ? "library.previousImage" : "library.nextImage")))
        .accessibilityIdentifier(
            zone == .previous
                ? "library.carousel.previous.\(recipe.name)"
                : "library.carousel.next.\(recipe.name)"
        )
    }

    /// Clickable pagination dots near the bottom of the image. Only rendered
    /// when the recipe has more than one photo.
    private func paginationDots(photos: [RecipePhotoAsset], index: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(photos.indices, id: \.self) { dotIndex in
                let isActive = dotIndex == index
                Button {
                    imageIndex = dotIndex
                } label: {
                    Capsule(style: .continuous)
                        .fill(isActive ? Color.white : Color.white.opacity(0.55))
                        .frame(width: isActive ? 14 : 6, height: 6)
                        .frame(width: 16, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LF("editor.samplePhoto.caption", dotIndex + 1, photos.count)))
                .accessibilityAddTraits(isActive ? [.isSelected] : [])
                .accessibilityIdentifier("library.carousel.dot.\(dotIndex + 1).\(recipe.name)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.34)))
        .animation(.easeOut(duration: 0.15), value: index)
    }

    /// Horizontal swipe on the image (trackpad click-drag or Magic Mouse):
    /// swipe left → next photo, swipe right → previous photo. A plain click
    /// stays a zone tap because taps fail once the pointer moves.
    private func swipeGesture(count: Int) -> some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { value in
                guard count > 1 else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 40, abs(dx) > abs(dy) else { return }
                let index = currentIndex
                imageIndex = dx < 0
                    ? RecipeCarousel.nextIndex(from: index, count: count)
                    : RecipeCarousel.previousIndex(from: index, count: count)
            }
    }

    private func navigate(_ zone: CarouselZone, count: Int, index: Int) {
        guard count > 1 else { return }
        imageIndex = zone == .next
            ? RecipeCarousel.nextIndex(from: index, count: count)
            : RecipeCarousel.previousIndex(from: index, count: count)
    }

    private func prefetch(_ photo: RecipePhotoAsset) {
        guard let url = photo.embeddedImageURL else { return }
        let version = photo.metadata.checksum
        let maxPixelSize = RecipeLibraryCardLayout.imageDecodePixelSize
        Task {
            _ = await SamplePhotoThumbnailCache.shared.image(for: url, version: version, maxPixelSize: maxPixelSize)
        }
    }

    // MARK: Info row

    @ViewBuilder
    private var recipeNameLabel: some View {
        if let url = RecipeLibraryLink.url(for: recipe) {
            Button {
                RecipeLibraryLink.open(url)
            } label: {
                Text(recipe.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.accent)
                    .underline(true, color: Color.accent.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .buttonStyle(.plain)
            .help(L("library.openSource"))
            .accessibilityLabel(Text(recipe.name))
            .accessibilityHint(Text(L("library.openSource")))
            .accessibilityIdentifier("library.name.\(recipe.name)")
        } else {
            Text(recipe.name)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityIdentifier("library.name.\(recipe.name)")
        }
    }

    private var infoBlock: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Button {
                        appState.toggleFavorite(recipe.id)
                    } label: {
                        Image(systemName: recipe.isFavorite ? "star.fill" : "star")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(recipe.isFavorite ? Color.accent : Color.textTertiary)
                            .frame(width: 14, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L(recipe.isFavorite ? "library.favorite.remove" : "library.favorite.add"))
                    .accessibilityLabel(Text(L(recipe.isFavorite ? "library.favorite.remove" : "library.favorite.add")))
                    .accessibilityAddTraits(recipe.isFavorite ? [.isSelected] : [])
                    .accessibilityIdentifier("library.favorite.\(recipe.name)")

                    recipeNameLabel
                }
                Text(metadataLine)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                Button {
                    appState.requestOpen(recipe)
                } label: {
                    Text(L("recipes.action.open"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("library.open.\(recipe.name)")

                Button {
                    appState.duplicate(recipe)
                } label: {
                    Text(L("recipes.action.duplicate"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("library.duplicate.\(recipe.name)")

                Button {
                    appState.requestDeleteRecipe(recipe)
                } label: {
                    Text(L("recipes.action.delete"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("library.delete.\(recipe.name)")
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: RecipeLibraryCardLayout.infoHeight)
    }
}

// MARK: - Carousel slide

/// One photo of the carousel, decoded off the main thread from the optimized
/// embedded copy at display resolution and served from the shared image cache.
private struct LibraryCarouselSlide: View {
    let photo: RecipePhotoAsset
    let maxPixelSize: Int
    /// Dedicated recipe thumbnail shown instantly behind the cover photo while
    /// the optimized photo is being decoded.
    let backdrop: NSImage?

    @State private var image: NSImage?

    private var url: URL? { photo.embeddedImageURL }
    private var version: String { photo.metadata.checksum }

    /// Synchronous cache hit lets an already-decoded photo render on the first
    /// frame when navigating back to it.
    private var displayedImage: NSImage? {
        if let image { return image }
        guard let url else { return nil }
        return SamplePhotoThumbnailCache.shared.cachedImage(
            for: url,
            version: version,
            maxPixelSize: maxPixelSize
        )
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.wbFrame
                if let displayedImage {
                    Image(nsImage: displayedImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else if let backdrop {
                    Image(nsImage: backdrop)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .task(id: "\(photo.id)|\(version)|\(maxPixelSize)") {
            guard let url else {
                image = nil
                return
            }
            if let cached = SamplePhotoThumbnailCache.shared.cachedImage(
                for: url,
                version: version,
                maxPixelSize: maxPixelSize
            ) {
                image = cached
                return
            }
            let loaded = await SamplePhotoThumbnailCache.shared.image(
                for: url,
                version: version,
                maxPixelSize: maxPixelSize
            )
            if !Task.isCancelled {
                image = loaded
            }
        }
    }
}
