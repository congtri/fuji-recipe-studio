import SwiftUI

/// Label + current value row above a styled dropdown. Options unsupported by
/// the selected generation are absent from the menu.
struct ParameterPickerView: View {
    let key: ParameterKey
    @Environment(AppState.self) private var appState

    private var spec: ParameterSpec { ParameterSpec.spec(for: key) }
    private var supported: Bool { appState.isSupported(key) }
    private var value: ParameterValue { appState.value(for: key) }

    private var options: [PopUpOption] {
        appState.options(for: key).map { PopUpOption(id: $0, title: $0) }
    }

    private var selectionBinding: Binding<String> {
        Binding(
            get: { appState.value(for: key).pickerID },
            set: { raw in
                appState.setParameter(key, to: .fromPickerString(raw, for: key))
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                TooltipLabel(
                    text: L(spec.labelKey),
                    tooltipKey: appState.tooltipKey(for: key)
                )
                Spacer(minLength: 4)
                if supported {
                    Text(value.displayText)
                        .font(.controlValue)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                        .accessibilityIdentifier("param.\(key.rawValue).value")
                } else {
                    NotSupportedBadge(modelDisplayName: appState.cameraModel.displayName)
                        .accessibilityIdentifier("param.\(key.rawValue).notSupported")
                }
            }
            PopUpPicker(
                options: options,
                selection: selectionBinding,
                placeholder: value.displayText,
                height: 28,
                fontSize: 12,
                isEnabled: supported,
                dimsWhenDisabled: false,
                accessibilityLabel: L(spec.labelKey),
                accessibilityIdentifier: "param.\(key.rawValue).picker"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(supported ? 1 : 0.38)
        .allowsHitTesting(supported)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("param.\(key.rawValue).group")
    }
}
