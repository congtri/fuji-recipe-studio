import XCTest
@testable import FujiRecipeStudio

/// Page math for the Recipe Library grid (3 columns × 2 rows = 6 cards per page).
final class RecipeLibraryPaginationTests: XCTestCase {

    func testPageCountUsesSixCardsPerPage() {
        XCTAssertEqual(RecipeLibraryPagination.columns, 3)
        XCTAssertEqual(RecipeLibraryPagination.rows, 2)
        XCTAssertEqual(RecipeLibraryPagination.pageSize, 6)

        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 0), 1, "An empty library still reports one (empty) page")
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 1), 1)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 5), 1)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 6), 1)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 7), 2)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 12), 2)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 13), 3)
    }

    func testClampedPageStaysWithinAvailablePages() {
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(-4, itemCount: 13), 0)
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(0, itemCount: 13), 0)
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(1, itemCount: 13), 1)
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(2, itemCount: 13), 2)
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(9, itemCount: 13), 2, "Past the last page clamps to the last page")
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(3, itemCount: 5), 0, "A single page clamps everything to page 0")
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(2, itemCount: 0), 0)
    }

    func testItemsSlicesRecipesIntoPagesOfSix() {
        let recipes = (1...13).map { $0 }

        XCTAssertEqual(RecipeLibraryPagination.items(recipes, page: 0), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(RecipeLibraryPagination.items(recipes, page: 1), [7, 8, 9, 10, 11, 12])
        XCTAssertEqual(RecipeLibraryPagination.items(recipes, page: 2), [13])
        // Forward and backward paging: first/last pages, clamped bounds.
        XCTAssertEqual(RecipeLibraryPagination.items(recipes, page: -1), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(RecipeLibraryPagination.items(recipes, page: 5), [13], "A page index past the end shows the last page")

        // Exact multiples of the page size do not create a trailing empty page.
        let twelve = Array(1...12)
        XCTAssertEqual(RecipeLibraryPagination.items(twelve, page: 1), [7, 8, 9, 10, 11, 12])
        XCTAssertEqual(RecipeLibraryPagination.items(twelve, page: 2), [7, 8, 9, 10, 11, 12])

        // Fewer than six recipes: one page with everything.
        XCTAssertEqual(RecipeLibraryPagination.items([1, 2, 3, 4, 5], page: 0), [1, 2, 3, 4, 5])
        XCTAssertEqual(RecipeLibraryPagination.items([Int](), page: 0), [])
        XCTAssertEqual(RecipeLibraryPagination.items([42], page: 0), [42])
    }

    func testFavoritesAreListedFirstPreservingRelativeOrder() {
        let items = [
            (name: "A", favorite: false),
            (name: "B", favorite: true),
            (name: "C", favorite: false),
            (name: "D", favorite: true),
            (name: "E", favorite: false)
        ]
        let ordered = RecipeLibraryPagination.favoritesFirst(items, isFavorite: { $0.favorite })
        XCTAssertEqual(ordered.map(\.name), ["B", "D", "A", "C", "E"])

        let none = items.map { (name: $0.name, favorite: false) }
        XCTAssertEqual(RecipeLibraryPagination.favoritesFirst(none, isFavorite: { $0.favorite }).map(\.name), ["A", "B", "C", "D", "E"])

        let all = items.map { (name: $0.name, favorite: true) }
        XCTAssertEqual(RecipeLibraryPagination.favoritesFirst(all, isFavorite: { $0.favorite }).map(\.name), ["A", "B", "C", "D", "E"])

        // Pagination then slices the favorites-first order into pages of six.
        let many = (1...8).map { (name: $0, favorite: $0 == 8 || $0 == 7) }
        let sortedMany = RecipeLibraryPagination.favoritesFirst(many, isFavorite: { $0.favorite }).map(\.name)
        XCTAssertEqual(sortedMany, [7, 8, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(RecipeLibraryPagination.items(sortedMany, page: 0), [7, 8, 1, 2, 3, 4])
        XCTAssertEqual(RecipeLibraryPagination.items(sortedMany, page: 1), [5, 6])
    }

    func testDeletingTheLastRecipeOnTheLastPageClampsToPreviousPage() {
        // 7 recipes → page 2 holds only recipe 7. After deleting it there are 6
        // recipes (one page), so the stored page index 1 must resolve to page 0.
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(1, itemCount: 7), 1)
        XCTAssertEqual(RecipeLibraryPagination.pageCount(itemCount: 6), 1)
        XCTAssertEqual(RecipeLibraryPagination.clampedPage(1, itemCount: 6), 0)
        XCTAssertEqual(RecipeLibraryPagination.items([1, 2, 3, 4, 5, 6], page: 1), [1, 2, 3, 4, 5, 6])
    }
}
