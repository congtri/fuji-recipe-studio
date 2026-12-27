import SwiftUI

struct MyRecipesView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filmFilter = ""

    private var filteredRecipes: [Recipe] {
        appState.recipes.filter { recipe in
            let matchesSearch = searchText.isEmpty
                || recipe.name.localizedCaseInsensitiveContains(searchText)
            let matchesFilm = filmFilter.isEmpty
                || recipe.filmSimulation.rawValue == filmFilter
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
            title: L("recipes.title"),
            hint: L("recipes.hint"),
            compact: compact,
            trailing: AnyView(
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
                .accessibilityIdentifier("recipes.new")
            ),
            contentPadding: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        ) {
            VStack(spacing: 0) {
                toolbar
                Rectangle()
                    .fill(Color.line)
                    .frame(height: 1)
                RecipeTable(
                    recipes: filteredRecipes,
                    selectedID: appState.selectedRecipeID,
                    compact: compact
                )
            }
        }
        .padding(outer)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgApp)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            SearchField(
                placeholder: L("recipes.searchPlaceholder"),
                text: $searchText,
                identifier: "recipes.search",
                accessibilityLabel: L("recipes.searchPlaceholder")
            )
            .frame(width: 270)

            PopUpPicker(
                options: filmOptions,
                selection: $filmFilter,
                placeholder: L("recipes.allFilmSimulations"),
                height: 28,
                accessibilityLabel: L("recipes.filterLabel"),
                accessibilityIdentifier: "recipes.filmFilter"
            )
            .frame(width: 220)

            Spacer(minLength: 8)

            Text(countText)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .accessibilityIdentifier("recipes.count")
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 11)
    }

    private var countText: String {
        let count = filteredRecipes.count
        return count == 1 ? L("recipes.count.one") : LF("recipes.count.other", count)
    }
}

private struct RecipeTable: View {
    let recipes: [Recipe]
    let selectedID: UUID?
    let compact: Bool
    @Environment(AppState.self) private var appState
    @FocusState private var tableFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            let horizontal: CGFloat = 17
            let spacing: CGFloat = 10
            let thumbnailWidth: CGFloat = 56
            let actionsWidth: CGFloat = 204
            let updatedWidth: CGFloat = 108
            let cameraWidth: CGFloat = 78
            let contentWidth = max(0, geometry.size.width - horizontal * 2)
            let remaining = max(0, contentWidth - thumbnailWidth - actionsWidth - updatedWidth - cameraWidth - spacing * 5)
            let filmWidth = max(110, remaining * 0.46)
            let nameWidth = max(90, remaining - filmWidth)

            VStack(spacing: 0) {
                header(
                    horizontal: horizontal,
                    spacing: spacing,
                    thumbnailWidth: thumbnailWidth,
                    nameWidth: nameWidth,
                    filmWidth: filmWidth,
                    cameraWidth: cameraWidth,
                    updatedWidth: updatedWidth,
                    actionsWidth: actionsWidth
                )
                Rectangle()
                    .fill(Color.line)
                    .frame(height: 1)

                if recipes.isEmpty {
                    HStack {
                        Text(L("recipes.empty"))
                            .font(.tableCell)
                            .foregroundStyle(Color.textSecondary)
                            .accessibilityIdentifier("recipes.empty")
                        Spacer()
                    }
                    .padding(.horizontal, horizontal)
                    .padding(.vertical, 20)
                    Spacer(minLength: 0)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(recipes) { recipe in
                                row(
                                    recipe,
                                    horizontal: horizontal,
                                    spacing: spacing,
                                    thumbnailWidth: thumbnailWidth,
                                    nameWidth: nameWidth,
                                    filmWidth: filmWidth,
                                    cameraWidth: cameraWidth,
                                    updatedWidth: updatedWidth,
                                    actionsWidth: actionsWidth
                                )
                                Rectangle()
                                    .fill(Color.lineSoft)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
        .focusable()
        .focused($tableFocused)
        .focusEffectDisabled()
        .onKeyPress(.delete) {
            guard let selectedID,
                  let recipe = recipes.first(where: { $0.id == selectedID }) else {
                return .ignored
            }
            appState.requestDeleteRecipe(recipe)
            return .handled
        }
    }

    private func header(
        horizontal: CGFloat,
        spacing: CGFloat,
        thumbnailWidth: CGFloat,
        nameWidth: CGFloat,
        filmWidth: CGFloat,
        cameraWidth: CGFloat,
        updatedWidth: CGFloat,
        actionsWidth: CGFloat
    ) -> some View {
        HStack(spacing: spacing) {
            Color.clear.frame(width: thumbnailWidth, height: 1)
            headerCell(L("recipes.col.name"), width: nameWidth)
            headerCell(L("recipes.col.film"), width: filmWidth)
            headerCell(L("recipes.col.camera"), width: cameraWidth)
            headerCell(L("recipes.col.updated"), width: updatedWidth)
            Color.clear.frame(width: actionsWidth, height: 1)
        }
        .padding(.horizontal, horizontal)
        .padding(.vertical, 9)
    }

    private func headerCell(_ title: String, width: CGFloat) -> some View {
        Text(title)
            .font(.tableHeader)
            .tracking(0.6)
            .foregroundStyle(Color.textSecondary)
            .lineLimit(1)
            .frame(width: width, alignment: .leading)
    }

    private func row(
        _ recipe: Recipe,
        horizontal: CGFloat,
        spacing: CGFloat,
        thumbnailWidth: CGFloat,
        nameWidth: CGFloat,
        filmWidth: CGFloat,
        cameraWidth: CGFloat,
        updatedWidth: CGFloat,
        actionsWidth: CGFloat
    ) -> some View {
        let isSelected = selectedID == recipe.id
        return HStack(spacing: spacing) {
            // Dedicated 4:3 library thumbnail (async, cached, never the
            // full-resolution sample photo); placeholder when unavailable.
            RecipeThumbnailView(
                recipeID: recipe.id,
                checksum: appState.thumbnailChecksum(for: recipe.id),
                identifier: "recipes.thumbnail.\(recipe.name)",
                cornerRadius: 6
            )
            .frame(width: thumbnailWidth, height: thumbnailWidth * 3 / 4)
            Text(recipe.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: nameWidth, alignment: .leading)
            Text(recipe.filmSimulation.rawValue)
                .font(.tableCell)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: filmWidth, alignment: .leading)
            Text(recipe.cameraModel.displayName)
                .font(.tableCell)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .frame(width: cameraWidth, alignment: .leading)
            Text(recipe.updatedAt.formatted(.dateTime.month(.abbreviated).day().year()))
                .font(.tableCell)
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .frame(width: updatedWidth, alignment: .leading)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Button {
                    appState.requestOpen(recipe)
                } label: {
                    Text(L("recipes.action.open"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("recipes.open.\(recipe.name)")

                Button {
                    appState.duplicate(recipe)
                } label: {
                    Text(L("recipes.action.duplicate"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("recipes.duplicate.\(recipe.name)")

                Button {
                    appState.requestDeleteRecipe(recipe)
                } label: {
                    Text(L("recipes.action.delete"))
                }
                .buttonStyle(.smallBordered)
                .accessibilityIdentifier("recipes.delete.\(recipe.name)")
            }
            .frame(width: actionsWidth, alignment: .trailing)
        }
        .padding(.horizontal, horizontal)
        .padding(.vertical, compact ? 9 : 11)
        .background(isSelected ? Color.accentSoft.opacity(0.45) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selectedRecipeID = recipe.id
            tableFocused = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recipes.row.\(recipe.name)")
    }
}
