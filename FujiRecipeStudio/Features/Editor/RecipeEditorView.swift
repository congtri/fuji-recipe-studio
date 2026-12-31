import SwiftUI
import AppKit

/// Editor column layout. The Recipe settings column is 30% narrower than the
/// original concept layout; the freed width expands the left column.
enum RecipeEditorLayout {
    static let settingsWidthScale: CGFloat = 0.70
    static let pickerColumnCount = 2

    static func widths(innerWidth: CGFloat, gap: CGFloat) -> (left: CGFloat, right: CGFloat) {
        let available = max(0, innerWidth - gap)
        let baseLeft = min(max(400, available * 0.44), 640)
        let baseRight = max(0, available - baseLeft)
        let right = baseRight * settingsWidthScale
        return (max(0, available - right), right)
    }
}

struct RecipeEditorView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GeometryReader { proxy in
            let compact = appState.isCompactHeight
            // Shared area spacing token: outer padding of the content area and
            // the gap between panels in both directions.
            let area = appState.areaSpacing
            let gap: CGFloat = area
            let outer: CGFloat = area
            let innerWidth = max(0, proxy.size.width - outer * 2)
            let columnHeight = max(0, proxy.size.height - outer * 2)
            let columns = RecipeEditorLayout.widths(innerWidth: innerWidth, gap: gap)
            let leftWidth = columns.left
            let rightWidth = columns.right
            // The WB Shift panel is only as tall as its pad stage + body
            // padding; the Image preview takes all remaining left-column height.
            let wbHeight = WBShiftPanelLayout.panelHeight(
                windowHeight: appState.windowSize.height,
                compact: compact
            )
            let previewHeight = max(0, columnHeight - gap - wbHeight)

            HStack(alignment: .top, spacing: gap) {
                VStack(spacing: gap) {
                    PreviewPanel(compact: compact)
                        .frame(width: leftWidth, height: previewHeight)
                    WBShiftPanel(compact: compact)
                        .frame(width: leftWidth, height: wbHeight)
                }
                RecipeSettingsPanel(compact: compact, panelWidth: rightWidth)
                    .frame(width: rightWidth, height: columnHeight)
            }
            .padding(outer)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(Color.bgApp)
    }
}

// MARK: - WB Shift panel

/// Size and padding rules for the WB Shift panel (design spec sections 4.5 and 5.1).
enum WBShiftPanelLayout {
    static let shortWindowThreshold: CGFloat = 860

    static func isShortWindow(height: CGFloat) -> Bool {
        height < shortWindowThreshold
    }

    /// `min(200, 20% of window height)` below 860 pt; otherwise the section
    /// 4.5 rule `min(220, 22% of window height)`.
    static func padSize(windowHeight height: CGFloat) -> CGFloat {
        let clamped = max(0, height)
        return isShortWindow(height: height)
            ? min(200, clamped * 0.20)
            : min(220, clamped * 0.22)
    }

    /// Panel height: pad stage (`padSize + 44 pt` for the axis labels) plus the
    /// body padding. The Image preview panel takes the rest of the left column.
    static func panelHeight(windowHeight height: CGFloat, compact: Bool) -> CGFloat {
        let padding = bodyPadding(windowHeight: height, compact: compact)
        return padSize(windowHeight: height) + 44 + padding.top + padding.bottom
    }

    /// Windows shorter than 860 pt use 10 pt top, 16 pt sides and 12 pt bottom.
    /// Taller windows keep the existing panel body insets.
    static func bodyPadding(windowHeight height: CGFloat, compact: Bool) -> EdgeInsets {
        if isShortWindow(height: height) {
            return EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16)
        }
        return EdgeInsets(
            top: compact ? 6 : 8,
            leading: 16,
            bottom: compact ? 8 : 12,
            trailing: 16
        )
    }
}

private struct WBShiftPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var padSize: CGFloat {
        WBShiftPanelLayout.padSize(windowHeight: appState.windowSize.height)
    }

    private var bodyPadding: EdgeInsets {
        WBShiftPanelLayout.bodyPadding(
            windowHeight: appState.windowSize.height,
            compact: compact
        )
    }

    var body: some View {
        let params = appState.currentRecipe.parameters
        let readout = ParameterFormatter.wbShiftReadout(r: params.wbShiftR, b: params.wbShiftB)
        let padSupported = appState.isSupported(.wbShift)

        // Two columns: the WB Shift pad on the left, and the WB Shift heading,
        // readout, White Balance picker and notes on the right.
        HStack(alignment: .center, spacing: compact ? 12 : 14) {
            WBShiftPadStage(size: padSize)
                .opacity(padSupported ? 1 : 0.38)
                .allowsHitTesting(padSupported)

            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        TooltipLabel(
                            text: L("param.wbShift.label"),
                            tooltipKey: "tooltip.wbShift",
                            font: .panelTitle
                        )
                        Text(L("editor.wb.hint"))
                            .font(.panelHint)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 8)
                    Text(readout)
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(padSupported ? Color.accent : Color.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("editor.wbReadout")
                }

                VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                    ParameterPickerView(key: .whiteBalance)
                    if params.whiteBalance == .colorTemperature {
                        KelvinSliderView()
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("wb.note.vertical"))
                        Text(L("wb.note.horizontal"))
                        Text(L("wb.note.drag"))
                        Text(L("wb.note.shift"))
                    }
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color.textSecondary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .opacity(padSupported ? 1 : 0.38)
                .allowsHitTesting(padSupported)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(bodyPadding)
        .background(Color.bgPanel)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.line, lineWidth: 1)
        )
        .panelShadow()
    }
}

// MARK: - Recipe settings panel

private struct RecipeSettingsPanel: View {
    let compact: Bool
    let panelWidth: CGFloat
    @Environment(AppState.self) private var appState

    private var generationPickerWidth: CGFloat {
        if panelWidth >= 600 { return 228 }
        if panelWidth >= 430 { return 186 }
        return 158
    }

    private var generationOptions: [PopUpOption] {
        CameraGeneration.allCases.map { generation in
            PopUpOption(id: String(generation.rawValue), title: generation.pickerTitle)
        }
    }

    private var generationBinding: Binding<String> {
        Binding(
            get: { String(appState.editorGeneration.rawValue) },
            set: { raw in
                if let value = Int(raw), let generation = CameraGeneration(rawValue: value) {
                    appState.setEditorGeneration(generation)
                }
            }
        )
    }

    var body: some View {
        PanelView(
            title: L("editor.settings.title"),
            hint: L("editor.settings.hint"),
            hintLineLimit: 3,
            compact: compact,
            trailing: AnyView(headerControls),
            contentPadding: EdgeInsets(
                top: compact ? 6 : 12,
                leading: compact ? 16 : 18,
                bottom: compact ? 12 : 16,
                trailing: compact ? 16 : 18
            )
        ) {
            VStack(alignment: .leading, spacing: 0) {
                sliderSection
                Rectangle()
                    .fill(Color.lineSoft)
                    .frame(height: 1)
                    .padding(.vertical, compact ? 8 : 12)
                pickerGrid
                Rectangle()
                    .fill(Color.lineSoft)
                    .frame(height: 1)
                    .padding(.vertical, compact ? 8 : 12)
                additionalSettingsSection
                Spacer(minLength: compact ? 6 : 8)
                RecipeLinkRow(
                    urlString: appState.currentRecipe.recipeURL?.absoluteString ?? "",
                    recipeID: appState.currentRecipe.id,
                    onCommit: { appState.setRecipeURL($0) }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Manual camera settings kept with the recipe as guidance. They are not
    /// parameters written to the camera, so they are shown as read-only text.
    private var additionalSettingsSection: some View {
        let setting = appState.currentRecipe.additionalSetting
        return VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("editor.additionalSettings.title"))
                    .font(.panelTitle)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(L("editor.additionalSettings.manual"))
                    .font(.panelHint)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 14) {
                AdditionalSettingValue(
                    label: L("editor.additionalSettings.iso"),
                    tooltipKey: "tooltip.additionalISO",
                    value: setting.isoSetting,
                    recipeID: appState.currentRecipe.id,
                    identifier: "editor.additionalSettings.isoSetting",
                    onCommit: { appState.setAdditionalISOSetting($0) }
                )
                AdditionalSettingValue(
                    label: L("editor.additionalSettings.exposureCompensation"),
                    tooltipKey: "tooltip.additionalExposureCompensation",
                    value: setting.exposureCompensation,
                    recipeID: appState.currentRecipe.id,
                    identifier: "editor.additionalSettings.exposureCompensation",
                    onCommit: { appState.setAdditionalExposureCompensation($0) }
                )
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("editor.additionalSettings")
            VStack(alignment: .leading, spacing: 2) {
                Text(L("editor.additionalSettings.dynamicRangeCommentLabel"))
                    .font(.controlLabel)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityIdentifier("editor.additionalSettings.dynamicRangeCommentLabel")
                Text(L("editor.isoNote"))
                    .font(.helperText)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("editor.isoNote")
            }
        }
    }

    private var headerControls: some View {
        HStack(spacing: 8) {
            PopUpPicker(
                options: generationOptions,
                selection: generationBinding,
                height: 28,
                fontSize: 12,
                accessibilityLabel: L("editor.cameraModel.label"),
                accessibilityIdentifier: "editor.cameraModel"
            )
            .frame(width: generationPickerWidth)

            Menu {
                Button {
                    appState.revert()
                } label: {
                    Text(L("editor.more.reset"))
                }
                .disabled(!appState.isDirty)
                Button {
                    appState.duplicate(appState.currentRecipe)
                } label: {
                    Text(L("editor.more.duplicate"))
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                    .frame(width: 30, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.controlBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.line, lineWidth: 1)
                    )
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel(Text(L("editor.more.label")))
            .accessibilityIdentifier("editor.more")
        }
    }

    private var sliderSection: some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(alignment: .top, spacing: 14) {
                ParameterSliderView(key: .highlight)
                ParameterSliderView(key: .shadow)
            }
            ParameterSliderView(key: .color)
            ParameterSliderView(key: .sharpness)
            ParameterSliderView(key: .clarity)
            ParameterSliderView(key: .highISONR)
            if appState.showsMonochromaticRow() {
                HStack(alignment: .top, spacing: 14) {
                    ParameterSliderView(key: .monochromaticWC)
                    ParameterSliderView(key: .monochromaticMG)
                }
            }
        }
    }

    private var pickerGrid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 0, maximum: .infinity), spacing: compact ? 10 : 14, alignment: .top),
            count: RecipeEditorLayout.pickerColumnCount
        )
        return LazyVGrid(columns: columns, alignment: .leading, spacing: compact ? 10 : 11) {
            ForEach(ParameterKey.gridKeys, id: \.self) { key in
                ParameterPickerView(key: key)
            }
        }
    }
}

/// Label/value pair for one manual camera setting. Double-clicking the value
/// turns it into an inline text field; Return (or clicking away) commits,
/// Escape cancels.
private struct AdditionalSettingValue: View {
    let label: String
    let tooltipKey: String
    let value: String
    let recipeID: UUID
    let identifier: String
    let onCommit: (String) -> Void

    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let displayedValue = value.isEmpty ? L("editor.additionalSettings.notSet") : value
        VStack(alignment: .leading, spacing: 2) {
            TooltipLabel(text: label, tooltipKey: tooltipKey)
            if isEditing {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.controlValue)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.controlBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.accent.opacity(0.75), lineWidth: 1)
                    )
                    .focused($fieldFocused)
                    .onSubmit { commit() }
                    .onExitCommand { cancel() }
                    .onAppear { fieldFocused = true }
                    .onChange(of: fieldFocused) { _, focused in
                        if !focused, isEditing { commit() }
                    }
                    .accessibilityLabel(Text(label))
                    .accessibilityIdentifier("\(identifier).field")
            } else {
                Text(displayedValue)
                    .font(.controlValue)
                    .foregroundStyle(value.isEmpty ? Color.textTertiary : Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { beginEditing() }
                    .help(L("editor.additionalSettings.editHelp"))
                    .accessibilityIdentifier(identifier)
                    .accessibilityLabel(Text(label))
                    .accessibilityValue(Text(displayedValue))
                    .accessibilityHint(Text(L("editor.additionalSettings.editHelp")))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isEditing {
                ClickOutsideMonitor { commit() }
            }
        }
        .onChange(of: recipeID) { _, _ in cancel() }
    }

    private func beginEditing() {
        draft = value
        isEditing = true
    }

    private func commit() {
        guard isEditing else { return }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        fieldFocused = false
        if trimmed != value {
            onCommit(trimmed)
        }
    }

    private func cancel() {
        isEditing = false
        fieldFocused = false
        draft = value
    }
}

/// Recipe source link row. Double-clicking the value edits it inline in the
/// same way as the manual ISO and exposure compensation values.
private struct RecipeLinkRow: View {
    let urlString: String
    let recipeID: UUID
    let onCommit: (String) -> Void

    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let hasLink = !urlString.isEmpty
        let displayedValue = hasLink ? urlString : L("editor.additionalSettings.notSet")
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(L("editor.additionalSettings.linkLabel"))
                .font(.controlLabel)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(1)
            if isEditing {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.controlValue)
                    .foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.controlBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.accent.opacity(0.75), lineWidth: 1)
                    )
                    .focused($fieldFocused)
                    .onSubmit { commit() }
                    .onExitCommand { cancel() }
                    .onAppear { fieldFocused = true }
                    .onChange(of: fieldFocused) { _, focused in
                        if !focused, isEditing { commit() }
                    }
                    .accessibilityLabel(Text(L("editor.additionalSettings.linkLabel")))
                    .accessibilityIdentifier("editor.recipeLink.field")
            } else {
                Text(displayedValue)
                    .font(.controlValue)
                    .foregroundStyle(hasLink ? Color.textSecondary : Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(2)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { beginEditing() }
                    .help(L("editor.additionalSettings.editHelp"))
                    .accessibilityIdentifier("editor.recipeLink")
                    .accessibilityLabel(Text(L("editor.additionalSettings.linkLabel")))
                    .accessibilityValue(Text(displayedValue))
                    .accessibilityHint(Text(L("editor.additionalSettings.editHelp")))
                    .contextMenu {
                        if let url = URL(string: urlString) {
                            Button(L("editor.additionalSettings.openLink")) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isEditing {
                ClickOutsideMonitor { commit() }
            }
        }
        .onChange(of: recipeID) { _, _ in cancel() }
    }

    private func beginEditing() {
        draft = urlString
        isEditing = true
    }

    private func commit() {
        guard isEditing else { return }
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        fieldFocused = false
        if trimmed != urlString {
            onCommit(trimmed)
        }
    }

    private func cancel() {
        isEditing = false
        fieldFocused = false
        draft = urlString
    }
}

/// Reports mouse clicks outside the active text field so inline editing also
/// commits when the user clicks empty space or another non-focusable view.
private struct ClickOutsideMonitor: NSViewRepresentable {
    let onOutsideClick: () -> Void

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.onOutsideClick = onOutsideClick
        return view
    }

    func updateNSView(_ nsView: MonitorView, context: Context) {
        nsView.onOutsideClick = onOutsideClick
    }

    final class MonitorView: NSView {
        var onOutsideClick: (() -> Void)?
        private var monitor: Any?
        private var isHandlingClick = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                installMonitor()
            } else {
                removeMonitor()
            }
        }

        private func installMonitor() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                self?.handle(event)
                return event
            }
        }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }

        private func handle(_ event: NSEvent) {
            guard !isHandlingClick, let window, event.window === window else { return }
            let editor = window.firstResponder as? NSTextView
            let field = (editor?.delegate as? NSTextField)
                ?? ancestor(of: editor, type: NSTextField.self)
            let point = window.contentView?.convert(event.locationInWindow, from: nil)
                ?? event.locationInWindow
            let hit = window.contentView?.hitTest(point)
            if let editor, let hit, hit === editor || hit.isDescendant(of: editor) {
                return
            }
            if let field, let hit, hit === field || hit.isDescendant(of: field) {
                return
            }
            isHandlingClick = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onOutsideClick?()
                self.isHandlingClick = false
            }
        }

        private func ancestor<T: NSView>(of view: NSView?, type: T.Type) -> T? {
            var current = view?.superview
            while let candidate = current {
                if let match = candidate as? T { return match }
                current = candidate.superview
            }
            return nil
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil {
                removeMonitor()
            }
            super.viewWillMove(toWindow: newWindow)
        }
    }
}
