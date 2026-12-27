import SwiftUI

/// Label + current value + native SwiftUI slider for a numeric parameter.
/// Unsupported controls are dimmed to 38%, non-interactive, show the "Not
/// supported" badge instead of the value, and keep their stored value.
struct ParameterSliderView: View {
    let key: ParameterKey
    @Environment(AppState.self) private var appState

    private var spec: ParameterSpec { ParameterSpec.spec(for: key) }
    private var supported: Bool { appState.isSupported(key) }
    private var value: ParameterValue { appState.value(for: key) }
    private var range: ClosedRange<Double> { spec.doubleRange ?? 0...1 }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: {
                let current = appState.value(for: key)
                if let double = current.doubleValue { return double }
                if let integer = current.intValue { return Double(integer) }
                return 0
            },
            set: { newValue in
                appState.setParameter(key, to: .sliderValue(newValue, for: key))
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 6) {
                TooltipLabel(
                    text: L(spec.labelKey),
                    tooltipKey: appState.tooltipKey(for: key)
                )
                Spacer(minLength: 4)
                if supported {
                    Text(value.displayText)
                        .font(.controlValue)
                        .monospacedDigit()
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("param.\(key.rawValue).value")
                } else {
                    NotSupportedBadge(modelDisplayName: appState.cameraModel.displayName)
                        .accessibilityIdentifier("param.\(key.rawValue).notSupported")
                }
            }
            // Step snapping happens in the binding; passing `step:` to
            // SwiftUI's Slider draws tick marks on macOS, which the design
            // explicitly rejects.
            Slider(value: sliderBinding, in: range)
                .controlSize(.regular)
                .tint(Color.accent)
                .accessibilityLabel(Text(L(spec.labelKey)))
                .accessibilityValue(Text(value.displayText))
                .accessibilityIdentifier("param.\(key.rawValue).slider")
                .accessibilityHidden(!supported)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(supported ? 1 : 0.38)
        .allowsHitTesting(supported)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("param.\(key.rawValue).group")
    }
}
