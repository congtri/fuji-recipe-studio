import SwiftUI

struct RecipeLibraryView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filmFilter = ""

    private var filteredItems: [LibraryItem] {
        appState.library.filter { item in
            let matchesSearch = searchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(searchText)
            let matchesFilm = filmFilter.isEmpty
                || item.filmSimulation.rawValue == filmFilter
            return matchesSearch && matchesFilm
        }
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
    }

    private var countText: String {
        let count = filteredItems.count
        return count == 1 ? L("library.count.one") : LF("library.count.other", count)
    }

    @ViewBuilder
    private func libraryBody(compact: Bool) -> some View {
        let items = filteredItems
        if items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "books.vertical")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(Color.textTertiary)
                Text(L("recipes.empty"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("library.empty")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { geometry in
                let horizontal: CGFloat = 17
                let top: CGFloat = 12
                let bottom: CGFloat = 14
                // Shared area spacing token between the cards of the grid.
                let gap: CGFloat = appState.areaSpacing
                let bodyHeight = max(0, geometry.size.height - top - bottom)
                let cardHeight = max(160, (bodyHeight - gap) / 2)
                let columns = Array(
                    repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: gap, alignment: .top),
                    count: 3
                )

                LazyVGrid(columns: columns, alignment: .leading, spacing: gap) {
                    ForEach(items) { item in
                        LibraryCard(item: item, compact: compact)
                            .frame(height: cardHeight)
                    }
                }
                .padding(.horizontal, horizontal)
                .padding(.top, top)
                .padding(.bottom, bottom)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            }
        }
    }
}

private struct LibraryCard: View {
    let item: LibraryItem
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var isAdded: Bool {
        appState.hasRecipe(named: item.name)
    }

    /// The recipe in My Recipes that this library item was added as, if any.
    private var addedRecipe: Recipe? {
        appState.recipe(named: item.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                // Dedicated 4:3 thumbnail of the matching recipe in My Recipes;
                // a neutral placeholder when the sample recipe has no saved
                // thumbnail of its own.
                thumbnail
                    .frame(width: 84, height: 63)

                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(item.filmSimulation.rawValue)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .padding(.top, 2)

                    HStack(spacing: 6) {
                        ForEach(Array(item.compatibleModels.prefix(3)), id: \.rawValue) { model in
                            Text(model.displayName)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.textSecondary)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(Color.line, lineWidth: 1)
                                )
                        }
                        if item.compatibleModels.count > 3 {
                            Text("+\(item.compatibleModels.count - 3)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.textTertiary)
                        }
                    }
                    .padding(.top, compact ? 7 : 9)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer(minLength: 8)

            HStack(alignment: .center, spacing: 8) {
                Text(L("library.sampleRecipe"))
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Button {
                    appState.addFromLibrary(item)
                } label: {
                    Text(isAdded ? L("library.added") : L("library.add"))
                }
                .buttonStyle(ProminentButtonStyle(compact: true))
                .disabled(isAdded)
                .accessibilityIdentifier("library.add.\(item.name)")
            }
        }
        .padding(compact ? 13 : 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.bgPanel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.line, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.card.\(item.name)")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let recipe = addedRecipe {
            RecipeThumbnailView(
                recipeID: recipe.id,
                checksum: appState.thumbnailChecksum(for: recipe.id),
                identifier: "library.thumbnail.\(item.name)"
            )
        } else {
            RecipeThumbnailPlaceholder(identifier: "library.thumbnail.\(item.name)")
        }
    }
}
