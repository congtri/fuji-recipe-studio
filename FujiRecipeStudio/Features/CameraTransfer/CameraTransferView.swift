import SwiftUI

struct CameraTransferView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        GeometryReader { proxy in
            let compact = appState.isCompactHeight
            let area = appState.areaSpacing
            let gap: CGFloat = area
            let outer: CGFloat = area
            let innerWidth = max(0, proxy.size.width - outer * 2)
            let leftWidth: CGFloat = appState.windowSize.width < 1280 ? 260 : 300
            let rightWidth = max(0, innerWidth - leftWidth - gap)

            HStack(alignment: .top, spacing: gap) {
                SlotsPanel(compact: compact)
                    .frame(width: leftWidth)
                TransferDetailPanel(compact: compact)
                    .frame(width: rightWidth)
            }
            .padding(outer)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(Color.bgApp)
    }
}

// MARK: - Left: custom slots

private struct SlotsPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
        PanelView(
            title: L("transfer.slotsTitle"),
            hint: L("transfer.slotsHint"),
            compact: compact,
            trailing: AnyView(
                StatusPill(text: LF("transfer.usedFormat", appState.usedSlotCount), kind: .success)
                    .accessibilityIdentifier("transfer.usedPill")
            ),
            contentPadding: EdgeInsets(top: compact ? 8 : 12, leading: 16, bottom: compact ? 10 : 14, trailing: 16)
        ) {
            VStack(spacing: 8) {
                ForEach(appState.slots) { slot in
                    SlotRow(slot: slot, isSelected: appState.selectedSlotIndex == slot.index)
                        .frame(maxHeight: .infinity)
                }
            }
        }
    }
}

private struct SlotRow: View {
    let slot: CameraSlot
    let isSelected: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
        let isEmpty = slot.recipe == nil
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let dash: [CGFloat] = (isEmpty && !isSelected) ? [4, 3] : []

        Button {
            appState.selectSlot(slot.index)
        } label: {
            HStack(spacing: 12) {
                Text(slot.title)
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isEmpty ? Color.textTertiary : Color.accent)
                    .frame(width: 30, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    if let recipe = slot.recipe {
                        Text(recipe.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(recipe.filmSimulation.rawValue)
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                    } else {
                        Text(L("transfer.slot.empty"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.textSecondary)
                        Text(L("transfer.slot.emptySubtitle"))
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(Color.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                shape.fill(isSelected ? Color.accentSoft : (isEmpty ? Color.bgPanel : Color.bgPanel))
            )
            .overlay(
                shape.strokeBorder(
                    isSelected ? Color.accent : (isEmpty ? Color.line : Color.line),
                    style: StrokeStyle(lineWidth: 1, dash: dash)
                )
            )
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.selectedRing : Color.clear, lineWidth: 2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityValue(Text(isSelected ? L("common.selected") : ""))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("transfer.slot.\(slot.index + 1)")
    }

    private var accessibilityLabel: String {
        if let recipe = slot.recipe {
            return "\(slot.title), \(recipe.name), \(recipe.filmSimulation.rawValue)"
        }
        return "\(slot.title), \(L("transfer.slot.empty")), \(L("transfer.slot.emptySubtitle"))"
    }
}

// MARK: - Right: recipe to write

private struct TransferDetailPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState

    private var slotOptions: [PopUpOption] {
        appState.slots.map { slot in
            let suffix = slot.recipe?.name ?? L("transfer.slot.empty")
            return PopUpOption(id: String(slot.index), title: "\(slot.title) · \(suffix)")
        }
    }

    private var slotBinding: Binding<String> {
        Binding(
            get: { String(appState.selectedSlotIndex) },
            set: { raw in
                if let index = Int(raw) { appState.selectSlot(index) }
            }
        )
    }

    private var selectedSlot: CameraSlot {
        appState.slots.indices.contains(appState.selectedSlotIndex)
            ? appState.slots[appState.selectedSlotIndex]
            : CameraSlot(index: appState.selectedSlotIndex)
    }

    private var primaryButtonTitle: String {
        let slot = selectedSlot
        return slot.recipe == nil
            ? LF("transfer.writeButton", slot.title)
            : LF("transfer.overwriteButton", slot.title)
    }

    private var isReadingOrLoading: Bool {
        appState.isReadingCameraSlots || appState.isLoadingCameraData
    }

    private var isBusy: Bool {
        isReadingOrLoading || appState.isBackingUpCameraRecipes
    }

    var body: some View {
        let slot = selectedSlot

        PanelView(
            title: L("transfer.detailTitle"),
            hint: appState.isConnected ? L("transfer.detailHint.connected") : L("transfer.detailHint"),
            compact: compact,
            trailing: AnyView(
                HStack(spacing: 8) {
                    Text(L("transfer.writeTo"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                    PopUpPicker(
                        options: slotOptions,
                        selection: slotBinding,
                        height: 28,
                        accessibilityLabel: L("transfer.writeTo"),
                        accessibilityIdentifier: "transfer.slotPicker"
                    )
                    .frame(width: 172)
                }
            ),
            footer: AnyView(footer),
            contentPadding: EdgeInsets(top: compact ? 8 : 12, leading: 18, bottom: compact ? 8 : 12, trailing: 18),
            footerPadding: EdgeInsets(top: 10, leading: 18, bottom: 11, trailing: 18)
        ) {
            if appState.isConnected {
                // Connected: compare the recipe currently stored in the
                // selected slot with the new recipe from the Recipe Editor.
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                        currentRecipeSection(for: slot)
                        Rectangle()
                            .fill(Color.line)
                            .frame(height: 1)
                            .accessibilityIdentifier("transfer.recipeDivider")
                        newRecipeSection(alwaysShowNote: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                newRecipeSection(alwaysShowNote: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    // MARK: Recipe sections

    @ViewBuilder
    private func currentRecipeSection(for slot: CameraSlot) -> some View {
        let name = slot.recipe?.name ?? L("transfer.slot.empty")
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            sectionSummary(
                LF("transfer.currentRecipeHeading", name),
                identifier: "transfer.currentRecipeSummary"
            )

            if slot.recipe != nil {
                if let plan = appState.selectedSlotPlan {
                    entriesView(for: plan, identifier: "transfer.parameterList")
                    if !plan.skipped.isEmpty {
                        skippedNoteView(for: plan, identifier: "transfer.skippedNote")
                    }
                } else {
                    invalidPlanText()
                }
            }
        }
    }

    @ViewBuilder
    private func newRecipeSection(alwaysShowNote: Bool) -> some View {
        let plan = appState.writePlan
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            sectionSummary(
                LF("transfer.newRecipeHeading", appState.currentRecipe.name),
                identifier: "transfer.newRecipeSummary"
            )
            entriesView(for: plan, identifier: "transfer.newParameterList")
            if alwaysShowNote || !plan.skipped.isEmpty {
                skippedNoteView(for: plan, identifier: "transfer.newSkippedNote")
            }
        }
    }

    private func sectionSummary(_ title: String, identifier: String) -> some View {
        Text(title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.textPrimary)
            .lineLimit(2)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func entriesView(for plan: WritePlan, identifier: String) -> some View {
        if plan.entries.isEmpty {
            invalidPlanText()
        } else {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: compact ? 2 : 3) {
                ForEach(Array(plan.entries.enumerated()), id: \.element.id) { index, entry in
                    GridRow {
                        Text(L(entry.labelKey))
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(1)
                            .gridColumnAlignment(.leading)
                        Text(entry.valueText)
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Color.textPrimary)
                            .lineLimit(1)
                    }
                    if index < plan.entries.count - 1 {
                        GridRow {
                            DottedSeparator()
                                .gridCellColumns(2)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
        }
    }

    private func invalidPlanText() -> some View {
        Text(L("transfer.invalidPlan"))
            .font(.system(size: 12))
            .foregroundStyle(Color.danger)
    }

    private func skippedNoteView(for plan: WritePlan, identifier: String) -> some View {
        Text(skippedNote(for: plan))
            .font(.system(size: 10, weight: .regular))
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(identifier)
    }

    private func skippedNote(for plan: WritePlan) -> String {
        if plan.skipped.isEmpty {
            return L("transfer.allSupported")
        }
        let names = plan.skipped.map { L($0.labelKey) }.joined(separator: ", ")
        return LF("transfer.skippedFormat", names)
    }

    private var transportNote: String {
        if appState.usesDemoTransport, case .connected = appState.connectionState {
            return L("transfer.note.demo")
        }
        switch appState.connectionState {
        case .connected(let model):
            return LF("transfer.note.connected", model.displayName)
        case .connecting:
            return L("transfer.note.connecting")
        case .disconnecting:
            return L("connection.disconnecting")
        case .notConnected:
            return L("transfer.note.notConnected")
        case .failed(let message):
            return message
        }
    }

    private var transportNoteIsError: Bool {
        if appState.usesDemoTransport { return false }
        if case .failed = appState.connectionState { return true }
        return false
    }

    private func progressText(for progress: CameraWriteProgress) -> String {
        switch progress {
        case .preparing:
            return L("transfer.progress.preparing")
        case .writingWhiteBalanceMode:
            return L("transfer.progress.whiteBalanceMode")
        case .writingColorTemperature(let kelvin):
            return LF("transfer.progress.colorTemperatureFormat", ParameterFormatter.kelvin(kelvin))
        case .verifyingColorTemperature(let kelvin):
            return LF("transfer.progress.verifyingColorTemperatureFormat", ParameterFormatter.kelvin(kelvin))
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let progress = appState.transferProgress {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(progressText(for: progress))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("transfer.progress")
                }
            }
            if let status = appState.transferStatus {
                Text(status)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(appState.transferStatusIsError ? Color.danger : Color.success)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("transfer.status")
            }
            HStack(alignment: .center, spacing: 10) {
                Text(transportNote)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(transportNoteIsError ? Color.danger : Color.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("transfer.transportNote")
                Spacer(minLength: 8)
                Button {
                    appState.readCameraSlots()
                } label: {
                    HStack(spacing: 5) {
                        if isReadingOrLoading {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(L(isReadingOrLoading ? "transfer.reading" : "transfer.readButton"))
                    }
                }
                .buttonStyle(.appBordered)
                .disabled(!appState.isConnected || isBusy)
                .help(L("transfer.readHelp"))
                .accessibilityIdentifier("transfer.readButton")

                Button {
                    appState.requestCameraRecipeBackup()
                } label: {
                    HStack(spacing: 5) {
                        if appState.isBackingUpCameraRecipes {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        Text(L(appState.isBackingUpCameraRecipes ? "transfer.backingUp" : "transfer.backupButton"))
                    }
                }
                .buttonStyle(.appBordered)
                .disabled(!appState.isConnected || isBusy)
                .help(L("transfer.backupHelp"))
                .accessibilityIdentifier("transfer.backupButton")

                Button {
                    appState.requestWriteToSlot(appState.selectedSlotIndex)
                } label: {
                    Text(primaryButtonTitle)
                }
                .buttonStyle(.appProminent)
                .disabled(!appState.hasValidWritePlan || isBusy)
                .accessibilityIdentifier("transfer.writeButton")
            }
        }
    }
}

/// Light-gray dotted rule between recipe setting rows.
private struct DottedSeparator: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let y = proxy.size.height / 2
                path.move(to: CGPoint(x: 0.5, y: y))
                path.addLine(to: CGPoint(x: max(0.5, proxy.size.width - 0.5), y: y))
            }
            .stroke(
                Color.line,
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.1, 4.5])
            )
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}
