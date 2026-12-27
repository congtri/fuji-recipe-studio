import SwiftUI
import AppKit
import CoreGraphics

enum SampleImage {
    static let names = ["sample_01", "sample_02", "sample_03"]

    static func nsImage(named name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "SampleImages") {
            return NSImage(contentsOf: url)
        }
        return nil
    }
}

/// Image preview panel for the Recipe Editor: header with "Change photo",
/// live recipe preview image, three thumbnails and a sample caption.
struct PreviewPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState
    @State private var sampleIndex = 0

    var body: some View {
        PanelView(
            title: L("editor.preview.title"),
            hint: L("editor.preview.hint"),
            compact: compact,
            trailing: AnyView(
                Button {
                    sampleIndex = (sampleIndex + 1) % SampleImage.names.count
                } label: {
                    Text(L("editor.preview.changePhoto"))
                }
                .buttonStyle(.appBordered)
                .accessibilityIdentifier("editor.changePhoto")
            ),
            contentPadding: EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16)
        ) {
            PreviewCard(sampleIndex: $sampleIndex)
        }
    }
}

struct PreviewCard: View {
    @Binding var sampleIndex: Int
    @Environment(AppState.self) private var appState

    @State private var renderer = PreviewRenderer()
    @State private var renderedImage: CGImage?
    @State private var lastRenderStart: ContinuousClock.Instant?

    private var request: PreviewRequest {
        PreviewRequest(
            sampleName: SampleImage.names[max(0, min(sampleIndex, SampleImage.names.count - 1))],
            filmSimulation: appState.currentRecipe.filmSimulation,
            parameters: appState.currentRecipe.parameters,
            quality: appState.settings.previewQuality,
            showGrain: appState.settings.showGrainInPreview
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                ZStack {
                    Color.wbFrame
                    if let renderedImage {
                        FilledImage(image: Image(decorative: renderedImage, scale: 1, orientation: .up))
                    }
                    LinearGradient(
                        colors: [Color.black.opacity(0.02), Color.black.opacity(0.28)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .topLeading) {
                    Text(L("preview.tag"))
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(.ultraThinMaterial)
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.black.opacity(0.38))
                            }
                        }
                        .padding(.top, 12)
                        .padding(.leading, 12)
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.currentRecipe.name)
                            .font(.previewTitle)
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text("\(appState.currentRecipe.filmSimulation.rawValue) · \(appState.cameraModel.displayName)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.85))
                            .lineLimit(1)
                    }
                    .shadow(color: Color.black.opacity(0.55), radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("\(L("editor.preview.accessibilityLabel")): \(appState.currentRecipe.name), \(appState.currentRecipe.filmSimulation.rawValue)"))
                .accessibilityIdentifier("editor.previewImage")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 180)

            HStack(spacing: 6) {
                ForEach(SampleImage.names.indices, id: \.self) { index in
                    SampleThumbnail(name: SampleImage.names[index], isSelected: index == sampleIndex)
                        .onTapGesture {
                            sampleIndex = index
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(Text(LF("preview.thumbnailLabel", index + 1)))
                        .accessibilityIdentifier("editor.thumbnail.\(index + 1)")
                }
                Spacer(minLength: 8)
                Text(LF("preview.sampleCaption", sampleIndex + 1, SampleImage.names.count))
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(Color.textTertiary)
                    .lineLimit(1)
                    .accessibilityIdentifier("editor.sampleCaption")
            }
            .frame(height: 32)
        }
        .task(id: request) {
            await renderLatest(request)
        }
    }

    /// Throttles renders to at most one every 50 ms; the final value always
    /// renders because the newest task is never cancelled once it settles.
    private func renderLatest(_ request: PreviewRequest) async {
        let clock = ContinuousClock()
        let minimumInterval = Duration.milliseconds(50)
        if let lastRenderStart {
            let elapsed = lastRenderStart.duration(to: clock.now)
            if elapsed < minimumInterval {
                do {
                    try await Task.sleep(for: minimumInterval - elapsed)
                } catch {
                    return
                }
            }
        }
        if Task.isCancelled { return }
        lastRenderStart = clock.now
        let image = await renderer.render(request)
        if Task.isCancelled { return }
        renderedImage = image
    }
}

/// Resizable image scaled to fill its container, cropped around 48% vertically.
private struct FilledImage: View {
    let image: Image

    var body: some View {
        GeometryReader { geometry in
            let container = geometry.size
            let size = fittedSize(in: container)
            image
                .resizable()
                .interpolation(.high)
                .frame(width: size.width, height: size.height)
                .offset(
                    x: 0,
                    y: (container.height - size.height) * 0.48
                )
                .frame(width: container.width, height: container.height, alignment: .top)
                .clipped()
        }
    }

    private func fittedSize(in container: CGSize) -> CGSize {
        let sourceAspect: CGFloat = 1.6
        let containerAspect = container.width / max(container.height, 1)
        if containerAspect > sourceAspect {
            let width = container.width
            return CGSize(width: width, height: width / sourceAspect)
        } else {
            let height = container.height
            return CGSize(width: height * sourceAspect, height: height)
        }
    }
}

private struct SampleThumbnail: View {
    let name: String
    let isSelected: Bool

    var body: some View {
        Group {
            if let nsImage = SampleImage.nsImage(named: name) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.wbFrame
            }
        }
        .frame(width: 42, height: 32)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isSelected ? Color.accent : Color.line.opacity(0.7), lineWidth: isSelected ? 2 : 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
