import SwiftUI

private struct SheetContainer<Content: View>: View {
    let title: String
    let message: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Font.system(size: 15, weight: Font.Weight.bold))
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                content()
            }
            .padding(.top, 6)
        }
        .padding(22)
        .frame(width: 430, alignment: .leading)
        .background(Color.bgPanel)
    }
}

/// "Save changes to <name>?" — Save / Discard / Cancel.
struct UnsavedChangesSheet: View {
    let prompt: UnsavedPrompt
    @Environment(AppState.self) private var appState

    var body: some View {
        SheetContainer(
            title: LF("sheet.unsaved.title", prompt.recipeName),
            message: L("sheet.unsaved.message")
        ) {
            Button {
                appState.resolveUnsavedPrompt(.cancel)
            } label: {
                Text(L("common.cancel"))
            }
            .buttonStyle(.appBordered)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("sheet.unsaved.cancel")

            Button {
                appState.resolveUnsavedPrompt(.discard)
            } label: {
                Text(L("sheet.unsaved.discard"))
            }
            .buttonStyle(.appBordered)
            .accessibilityIdentifier("sheet.unsaved.discard")

            Button {
                appState.resolveUnsavedPrompt(.save)
            } label: {
                Text(L("common.save"))
            }
            .buttonStyle(.appProminent)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("sheet.unsaved.save")
        }
    }
}

/// Overwrite confirmation for a filled camera slot.
struct OverwriteSheet: View {
    let pending: PendingOverwrite
    @Environment(AppState.self) private var appState

    var body: some View {
        let slotTitle = "C\(pending.slotIndex + 1)"
        SheetContainer(
            title: LF("sheet.overwrite.title", slotTitle),
            message: LF("sheet.overwrite.message", slotTitle, pending.existingName)
        ) {
            Button {
                appState.cancelOverwrite()
            } label: {
                Text(L("common.cancel"))
            }
            .buttonStyle(.appBordered)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("sheet.overwrite.cancel")

            Button {
                appState.confirmOverwrite()
            } label: {
                Text(L("sheet.overwrite.confirm"))
            }
            .buttonStyle(.appProminent)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("sheet.overwrite.overwrite")
        }
    }
}

/// Destructive confirmation for deleting a recipe or a profile.
struct DeleteConfirmationSheet: View {
    let deletion: PendingDeletion
    @Environment(AppState.self) private var appState

    var body: some View {
        let isProfile = deletion.isProfile
        SheetContainer(
            title: isProfile ? L("sheet.deleteProfile.title") : L("sheet.deleteRecipe.title"),
            message: isProfile
                ? LF("sheet.deleteProfile.message", deletion.name)
                : LF("sheet.deleteRecipe.message", deletion.name)
        ) {
            Button {
                appState.cancelDeletion()
            } label: {
                Text(L("common.cancel"))
            }
            .buttonStyle(.appBordered)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("sheet.delete.cancel")

            Button {
                appState.confirmDeletion()
            } label: {
                Text(L("common.delete"))
            }
            .buttonStyle(.appDestructive)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("sheet.delete.confirm")
        }
    }
}
