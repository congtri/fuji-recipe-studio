import SwiftUI

/// Conditional manual Color Temperature (Kelvin) slider shown below the
/// White Balance picker when `.colorTemperature` is selected.
///
/// The slider indexes into the camera's reported settable Kelvin values, so it
/// never produces a value the connected camera (or the selected model's
/// fallback) does not support.
struct KelvinSliderView: View {
    @Environment(AppState.self) private var appState

    private var capabilities: ColorTemperatureCapabilities {
        appState.colorTemperatureCapabilities
    }

    private var kelvin: Int {
        appState.currentRecipe.parameters.whiteBalanceKelvin
    }

    private var sliderBinding: Binding<Double> {
        Binding(
            get: {
                guard let index = capabilities.index(nearestTo: kelvin) else { return 0 }
                return Double(index)
            },
            set: { newValue in
                let values = capabilities.supportedValues
                guard !values.isEmpty else { return }
                let index = min(max(Int(newValue.rounded()), 0), values.count - 1)
                appState.setWhiteBalanceKelvin(values[index])
            }
        )
    }

    private var sliderUpperBound: Double {
        Double(max(1, capabilities.supportedValues.count - 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 6) {
                TooltipLabel(
                    text: L("param.whiteBalanceKelvin.label"),
                    tooltipKey: "tooltip.whiteBalanceKelvin"
                )
                Spacer(minLength: 4)
                if capabilities.isSupported {
                    Text(ParameterFormatter.kelvin(kelvin))
                        .font(.controlValue)
                        .monospacedDigit()
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityIdentifier("param.whiteBalanceKelvin.value")
                } else {
                    NotSupportedBadge(modelDisplayName: appState.cameraModel.displayName)
                        .accessibilityIdentifier("param.whiteBalanceKelvin.notSupported")
                }
            }

            Slider(value: sliderBinding, in: 0...sliderUpperBound)
                .controlSize(.regular)
                .tint(Color.accent)
                .disabled(!capabilities.isSupported || capabilities.supportedValues.count <= 1)
                .accessibilityLabel(Text(L("param.whiteBalanceKelvin.label")))
                .accessibilityValue(Text(ParameterFormatter.kelvin(kelvin)))
                .accessibilityIdentifier("param.whiteBalanceKelvin.slider")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(capabilities.isSupported ? 1 : 0.38)
        .allowsHitTesting(capabilities.isSupported)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("param.whiteBalanceKelvin.group")
    }
}
