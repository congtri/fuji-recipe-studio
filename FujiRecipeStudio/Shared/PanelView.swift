import SwiftUI

/// Rounded white container with a title/hint header, optional trailing
/// control, non-scrolling body, and optional footer bar.
struct PanelView<Content: View>: View {
    let title: String
    let hint: String?
    let hintLineLimit: Int
    let compact: Bool
    let trailing: AnyView?
    let footer: AnyView?
    let contentPadding: EdgeInsets
    let footerPadding: EdgeInsets
    private let content: () -> Content

    init(
        title: String,
        hint: String? = nil,
        hintLineLimit: Int = 2,
        compact: Bool = false,
        trailing: AnyView? = nil,
        footer: AnyView? = nil,
        contentPadding: EdgeInsets = EdgeInsets(top: 10, leading: 17, bottom: 14, trailing: 17),
        footerPadding: EdgeInsets = EdgeInsets(top: 11, leading: 17, bottom: 11, trailing: 17),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.hint = hint
        self.hintLineLimit = hintLineLimit
        self.compact = compact
        self.trailing = trailing
        self.footer = footer
        self.contentPadding = contentPadding
        self.footerPadding = footerPadding
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(contentPadding)
            if let footer {
                Rectangle()
                    .fill(Color.line)
                    .frame(height: 1)
                footer
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(footerPadding)
                    .background(Color.bgPanelFooter)
            }
        }
        .background(Color.bgPanel)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.line, lineWidth: 1)
        )
        .panelShadow()
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.panelTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if let hint, !hint.isEmpty {
                    Text(hint)
                        .font(.panelHint)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(hintLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                trailing
            }
        }
        .padding(.horizontal, 17)
        .padding(.vertical, compact ? 11 : 15)
    }
}
