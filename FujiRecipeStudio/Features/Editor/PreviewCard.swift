import SwiftUI
import AppKit
import CoreGraphics
import UniformTypeIdentifiers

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

private struct LoadedReferenceImage {
    let url: URL
    let image: NSImage
}

/// Image preview panel for the Recipe Editor: header with a Live/Reference
/// mode toggle and "Change photo" picker, preview image and controls below it.
struct PreviewPanel: View {
    let compact: Bool
    @Environment(AppState.self) private var appState
    @State private var sampleIndex = 0
    @State private var selectedPhotoID: String?
    @State private var loadedReference: LoadedReferenceImage?

    private enum PhotoPickIntent {
        case addNew
        case replaceSelected
    }

    private var assets: RecipeAssets { appState.currentRecipeAssets }
    private var photos: [RecipePhotoAsset] { assets.photos }

    private var selectedPhoto: RecipePhotoAsset? {
        assets.selectedPhoto(forSelectedID: selectedPhotoID, explicitCoverID: appState.currentRecipe.coverPhotoID)
    }

    /// URL shown in the preview: the selected embedded sample photo, or the
    /// legacy single reference photo for recipes saved before sample photos.
    private var previewImageURL: URL? {
        if !photos.isEmpty {
            return selectedPhoto?.previewURL
        }
        return appState.currentReferenceImageURL
    }

    private var displayedReferenceImage: NSImage? {
        guard let url = previewImageURL, loadedReference?.url == url else { return nil }
        return loadedReference?.image
    }

    var body: some View {
        let mode = appState.currentRecipe.previewMode
        let customImage = displayedReferenceImage
        PanelView(
            title: L("editor.preview.title"),
            hint: mode == .reference ? L("editor.preview.referenceHint") : L("editor.preview.hint"),
            compact: compact,
            trailing: AnyView(
                HStack(spacing: 8) {
                    PreviewModeToggle(
                        mode: Binding(
                            get: { appState.currentRecipe.previewMode },
                            set: { appState.setPreviewMode($0) }
                        )
                    )
                    Button {
                        // "Change photo" adds the first sample photo, or
                        // replaces the sample photo currently shown.
                        pickPhoto(photos.isEmpty ? .addNew : .replaceSelected)
                    } label: {
                        Text(L("editor.preview.changePhoto"))
                    }
                    .buttonStyle(.appBordered)
                    .accessibilityIdentifier("editor.changePhoto")
                }
            ),
            contentPadding: EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16)
        ) {
            PreviewCard(
                sampleIndex: $sampleIndex,
                selectedPhotoID: $selectedPhotoID,
                mode: mode,
                customImage: customImage,
                customImageURL: previewImageURL,
                onAddPhoto: { pickPhoto(.addNew) },
                onSetCover: { photoID in
                    Task { await appState.setCoverPhoto(id: photoID) }
                },
                onRemovePhoto: { photoID in
                    appState.removeSamplePhoto(id: photoID)
                }
            )
        }
        .task(id: previewImageURL) {
            guard let url = previewImageURL else {
                loadedReference = nil
                return
            }
            let image = NSImage(contentsOf: url)
            if Task.isCancelled { return }
            loadedReference = image.map { LoadedReferenceImage(url: url, image: $0) }
        }
        .onChange(of: appState.currentRecipe.id) { _, _ in
            selectedPhotoID = nil
        }
        .alert(
            L("preview.referenceErrorTitle"),
            isPresented: Binding(
                get: { appState.photoErrorMessage != nil },
                set: { presented in
                    if !presented { appState.photoErrorMessage = nil }
                }
            )
        ) {
            Button(L("common.ok"), role: .cancel) {
                appState.photoErrorMessage = nil
            }
        } message: {
            Text(appState.photoErrorMessage ?? "")
        }
    }

    @MainActor
    private func pickPhoto(_ intent: PhotoPickIntent) {
        let replacing = intent == .replaceSelected ? selectedPhoto : nil
        let panel = NSOpenPanel()
        panel.title = replacing == nil
            ? L("preview.addPhotoPickerTitle")
            : L("preview.replacePhotoPickerTitle")
        panel.prompt = L("preview.addPhotoPickerPrompt")
        panel.allowedContentTypes = [.jpeg, .heic, .png]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        let handleSelection: (NSApplication.ModalResponse) -> Void = { [appState] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                if let replacing {
                    await appState.replaceSamplePhoto(id: replacing.id, from: url)
                } else {
                    await appState.addSamplePhoto(from: url)
                }
            }
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: handleSelection)
        } else {
            handleSelection(panel.runModal())
        }
    }
}

private extension RecipeAssets {
    /// Currently previewed sample photo: explicit selection, else the cover
    /// photo, else the first photo.
    func selectedPhoto(forSelectedID selectedID: String?, explicitCoverID: String?) -> RecipePhotoAsset? {
        if let selectedID, let match = photos.first(where: { $0.id == selectedID }) {
            return match
        }
        if let coverID = resolvedCoverPhotoID(explicit: explicitCoverID),
           let match = photos.first(where: { $0.id == coverID }) {
            return match
        }
        return photos.first
    }
}

/// Sliding two-state control for the preview mode.
private struct PreviewModeToggle: View {
    @Binding var mode: PreviewMode
    @Namespace private var selectionNamespace

    var body: some View {
        HStack(spacing: 2) {
            segment(.live)
            segment(.reference)
        }
        .padding(2)
        .background(Capsule(style: .continuous).fill(Color.controlBg))
        .overlay(Capsule(style: .continuous).stroke(Color.line, lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
        .animation(.easeOut(duration: 0.18), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L("preview.modeLabel")))
    }

    private func segment(_ value: PreviewMode) -> some View {
        let selected = mode == value
        let title = value == .live ? L("preview.mode.live") : L("preview.mode.reference")
        return Button {
            mode = value
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? Color.white : Color.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    if selected {
                        Capsule(style: .continuous)
                            .fill(Color.darkButton)
                            .matchedGeometryEffect(id: "previewModeSelection", in: selectionNamespace)
                    }
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("editor.previewMode.\(value.rawValue)")
    }
}

/// Aspect-fit calculations for the preview image. The whole image is always
/// visible and centered; leftover area stays the preview's black background.
enum PreviewImageFit {
    static func fittedSize(container: CGSize, sourceAspect: CGFloat) -> CGSize {
        let width = max(container.width, 0)
        let height = max(container.height, 0)
        guard width > 0, height > 0 else { return .zero }
        let aspect = sourceAspect.isFinite && sourceAspect > 0 ? sourceAspect : 1.6
        if width / height > aspect {
            return CGSize(width: height * aspect, height: height)
        }
        return CGSize(width: width, height: width / aspect)
    }
}

private struct PreviewRenderTrigger: Equatable {
    let request: PreviewRequest
    let showsReference: Bool
}

struct PreviewCard: View {
    @Binding var sampleIndex: Int
    @Binding var selectedPhotoID: String?
    let mode: PreviewMode
    let customImage: NSImage?
    let customImageURL: URL?
    let onAddPhoto: () -> Void
    let onSetCover: (String) -> Void
    let onRemovePhoto: (String) -> Void
    @Environment(AppState.self) private var appState

    @State private var renderer = PreviewRenderer()
    @State private var renderedImage: CGImage?
    @State private var rawSampleImage: NSImage?
    @State private var lastRenderStart: ContinuousClock.Instant?

    private var isReferenceMode: Bool { mode == .reference }

    // Embedded sample photos of the current recipe.
    private var assets: RecipeAssets { appState.currentRecipeAssets }
    private var photos: [RecipePhotoAsset] { assets.photos }
    private var coverPhotoID: String? {
        assets.resolvedCoverPhotoID(explicit: appState.currentRecipe.coverPhotoID)
    }
    private var selectedPhoto: RecipePhotoAsset? {
        assets.selectedPhoto(forSelectedID: selectedPhotoID, explicitCoverID: appState.currentRecipe.coverPhotoID)
    }
    private var selectedPhotoIndex: Int? {
        guard let selectedPhoto else { return nil }
        return photos.firstIndex(where: { $0.id == selectedPhoto.id })
    }

    private var currentSampleName: String {
        SampleImage.names[max(0, min(sampleIndex, SampleImage.names.count - 1))]
    }

    private var request: PreviewRequest {
        PreviewRequest(
            sampleName: currentSampleName,
            customImageURL: isReferenceMode ? nil : customImageURL,
            filmSimulation: appState.currentRecipe.filmSimulation,
            parameters: appState.currentRecipe.parameters,
            quality: appState.settings.previewQuality,
            showGrain: appState.settings.showGrainInPreview
        )
    }

    private var renderTrigger: PreviewRenderTrigger {
        PreviewRenderTrigger(request: request, showsReference: isReferenceMode)
    }

    var body: some View {
        let trigger = renderTrigger
        let renderedAspect: CGFloat = {
            if let renderedImage, renderedImage.height > 0 {
                return CGFloat(renderedImage.width) / CGFloat(renderedImage.height)
            }
            return customImage.map { aspectRatio(of: $0) } ?? 1.6
        }()
        VStack(spacing: 8) {
            GeometryReader { geometry in
                ZStack {
                    Color.black
                    if isReferenceMode {
                        if let customImage {
                            AspectFitImage(
                                image: Image(nsImage: customImage),
                                sourceAspect: aspectRatio(of: customImage)
                            )
                        } else if customImageURL == nil, let rawSampleImage {
                            AspectFitImage(
                                image: Image(nsImage: rawSampleImage),
                                sourceAspect: aspectRatio(of: rawSampleImage)
                            )
                        }
                    } else if let renderedImage {
                        AspectFitImage(
                            image: Image(decorative: renderedImage, scale: 1, orientation: .up),
                            sourceAspect: renderedAspect
                        )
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
                    Text(L(isReferenceMode ? "preview.referenceTag" : "preview.tag"))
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
                .accessibilityLabel(
                    Text("\(L(isReferenceMode ? "preview.referenceAccessibilityLabel" : "editor.preview.accessibilityLabel")): \(appState.currentRecipe.name), \(appState.currentRecipe.filmSimulation.rawValue)")
                )
                .accessibilityIdentifier("editor.previewImage")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 180)
            // The scaled-to-fill image can overflow its clipped bounds; make
            // the non-interactive image area transparent to hit testing so it
            // never blocks the panel header controls above it.
            .allowsHitTesting(false)

            if !photos.isEmpty {
                samplePhotoRow
            } else if let customImage {
                customImageRow(customImage)
            } else {
                sampleRow
            }
        }
        .task(id: trigger) {
            guard !trigger.showsReference else { return }
            await renderLatest(trigger.request)
        }
        .task(id: currentSampleName) {
            rawSampleImage = SampleImage.nsImage(named: currentSampleName)
        }
    }

    private var sampleRow: some View {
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

    private func customImageRow(_ image: NSImage) -> some View {
        HStack(spacing: 8) {
            ReferenceThumbnail(image: image)
                .accessibilityHidden(true)
            Text(L(isReferenceMode ? "preview.referenceCaption" : "preview.liveCustomCaption"))
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
                .accessibilityIdentifier("editor.referenceCaption")
            Spacer(minLength: 8)
            Button {
                appState.clearReferenceImage()
            } label: {
                Text(L("preview.useSample"))
            }
            .buttonStyle(.smallBordered)
            .accessibilityIdentifier("editor.useSamplePhoto")
        }
        .frame(height: 32)
    }

    /// Strip of the recipe's own embedded sample photos with the cover badge,
    /// "Set as cover" and "Add photo" controls. Clicking a thumbnail selects it
    /// for the preview; right-click offers cover/remove actions.
    private var samplePhotoRow: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        let isSelected = photo.id == selectedPhoto?.id
                        let isCover = photo.id == coverPhotoID
                        SamplePhotoThumbnailView(url: photo.previewURL, version: photo.metadata.checksum)
                            .frame(width: 42, height: 32)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(isSelected ? Color.accent : Color.line.opacity(0.7), lineWidth: isSelected ? 2 : 0.5)
                            )
                            .overlay(alignment: .topTrailing) {
                                if isCover {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 6.5, weight: .bold))
                                        .foregroundStyle(Color.white)
                                        .padding(2.5)
                                        .background(Circle().fill(Color.accent))
                                        .padding(2)
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .onTapGesture {
                                selectedPhotoID = photo.id
                            }
                            .contextMenu {
                                Button(L("editor.samplePhoto.setCover")) {
                                    onSetCover(photo.id)
                                }
                                .disabled(isCover)
                                Button(L("common.delete"), role: .destructive) {
                                    onRemovePhoto(photo.id)
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(Text(samplePhotoAccessibilityLabel(index: index, isCover: isCover)))
                            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                            .accessibilityIdentifier("editor.samplePhoto.\(index + 1)")
                    }
                }
            }
            .frame(maxWidth: photos.count <= 4 ? CGFloat(photos.count * 48) : nil)

            if let index = selectedPhotoIndex, let selectedPhoto {
                Text(selectedPhoto.id == coverPhotoID
                    ? LF("editor.samplePhoto.captionWithCover", index + 1, photos.count)
                    : LF("editor.samplePhoto.caption", index + 1, photos.count))
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("editor.samplePhotoCaption")

                Spacer(minLength: 4)

                Button {
                    onSetCover(selectedPhoto.id)
                } label: {
                    Text(L("editor.samplePhoto.setCover"))
                }
                .buttonStyle(.smallBordered)
                .disabled(selectedPhoto.id == coverPhotoID)
                .accessibilityIdentifier("editor.setCoverPhoto")
            }

            Button {
                onAddPhoto()
            } label: {
                Text(L("editor.samplePhoto.add"))
            }
            .buttonStyle(.smallBordered)
            .disabled(photos.count >= RecipePackageConstants.maxPhotoCount)
            .accessibilityIdentifier("editor.addPhoto")
        }
        .frame(height: 32)
    }

    private func samplePhotoAccessibilityLabel(index: Int, isCover: Bool) -> String {
        let base = LF("editor.samplePhoto.selectedLabel", index + 1)
        return isCover ? "\(base), \(L("editor.samplePhoto.coverLabel"))" : base
    }

    private func aspectRatio(of image: NSImage) -> CGFloat {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return 1.6 }
        return size.width / size.height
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

/// Resizable image scaled proportionally to fit entirely inside its container
/// (no crop, no stretch), centered over the preview's black background.
private struct AspectFitImage: View {
    let image: Image
    let sourceAspect: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let container = geometry.size
            let size = PreviewImageFit.fittedSize(container: container, sourceAspect: sourceAspect)
            image
                .resizable()
                .interpolation(.high)
                .frame(width: size.width, height: size.height)
                .frame(width: container.width, height: container.height, alignment: .center)
        }
    }
}

private struct ReferenceThumbnail: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 42, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Color.accent, lineWidth: 2)
            )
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
