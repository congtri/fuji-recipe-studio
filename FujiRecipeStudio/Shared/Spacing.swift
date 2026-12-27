import CoreGraphics

/// Shared layout spacing tokens.
enum Spacing {
    /// `Spacing.area` at windows at least 1440 pt wide.
    static let areaWide: CGFloat = 10
    /// `Spacing.area` at windows narrower than 1440 pt.
    static let areaCompact: CGFloat = 8

    /// The one area spacing token shared by every screen:
    /// 10 pt when the window is at least 1440 pt wide, 8 pt otherwise.
    static func area(forWindowWidth width: CGFloat) -> CGFloat {
        width >= 1440 ? areaWide : areaCompact
    }
}
