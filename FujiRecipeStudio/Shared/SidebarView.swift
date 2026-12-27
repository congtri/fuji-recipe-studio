import SwiftUI

/// Dark graphite navigation sidebar. Collapses to icons only below 1100 pt
/// window width.
struct SidebarView: View {
    @Environment(AppState.self) private var appState

    private var collapsed: Bool { appState.sidebarWidth < 100 }

    var body: some View {
        let area = appState.areaSpacing
        VStack(alignment: collapsed ? .center : .leading, spacing: 0) {
            // Keep the native window buttons (close / minimize / zoom), which
            // overlay the top-left of the full-height sidebar, clear of content.
            Color.clear
                .frame(height: 26)
                .accessibilityHidden(true)
            appHeader
            section(titleKey: "sidebar.workspace", screens: AppScreen.workspace)
            // Keep Preferences directly after Workspace; only the footer note
            // is pushed to the bottom of the sidebar.
            Color.clear
                .frame(height: collapsed ? 10 : 16)
                .accessibilityHidden(true)
            section(titleKey: "sidebar.preferences", screens: AppScreen.preferences)
            Spacer(minLength: 10)
            if !collapsed {
                Text(L("sidebar.note"))
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.sidebarNote)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 5)
            }
        }
        // Shared area spacing token: sidebar top, bottom, left and right padding.
        .padding(area)
        .frame(width: appState.sidebarWidth, alignment: collapsed ? .center : .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.bgSidebar)
        .accessibilityElement(children: .contain)
    }

    private var appHeader: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.accent)
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: "camera")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.white)
                )
                .accessibilityHidden(true)
            if !collapsed {
                VStack(alignment: .leading, spacing: 1) {
                    Text("FUJI RECIPE")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.sidebarText)
                        .tracking(0.5)
                        .lineLimit(1)
                    Text(L("sidebar.subtitle"))
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(Color.sidebarSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .padding(.horizontal, collapsed ? 0 : 4)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
    }

    private func section(titleKey: String, screens: [AppScreen]) -> some View {
        VStack(alignment: collapsed ? .center : .leading, spacing: 4) {
            if collapsed {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 30, height: 1)
                    .padding(.vertical, 6)
            } else {
                Text(L(titleKey))
                    .font(.sectionLabel)
                    .tracking(1.3)
                    .foregroundStyle(Color.sidebarSection)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
            }
            ForEach(screens) { screen in
                SidebarItemView(screen: screen, collapsed: collapsed)
            }
        }
    }
}

private struct SidebarItemView: View {
    let screen: AppScreen
    let collapsed: Bool
    @Environment(AppState.self) private var appState
    @State private var isHovering = false

    private var isSelected: Bool { appState.screen == screen }
    private var title: String { L(screen.titleKey) }

    var body: some View {
        Button {
            appState.hideAllTooltips()
            appState.screen = screen
        } label: {
            HStack(spacing: 11) {
                Image(systemName: screen.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 18)
                    .foregroundStyle(isSelected ? Color.sidebarIconSelected : Color.sidebarSecondary)
                if !collapsed {
                    Text(title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.sidebarText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, collapsed ? 0 : 12)
            .frame(width: collapsed ? 44 : nil, height: 40)
            .frame(maxWidth: collapsed ? nil : .infinity, alignment: collapsed ? .center : .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(backgroundColor)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help(collapsed ? title : "")
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isSelected ? L("common.selected") : ""))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("sidebar.\(screen.rawValue)")
    }

    private var backgroundColor: Color {
        if isSelected { return Color.bgSidebarSelected }
        if isHovering { return Color.bgSidebarHover }
        return Color.clear
    }
}
