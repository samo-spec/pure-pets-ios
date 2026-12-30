import Vision
import SwiftUI
import UIKit

@available(iOS 16.0, *)
struct PPPetAdHeroGallery: View {
    let items: [PPPetAdMediaItem]
    @Binding var selection: Int
    let interactionState: PPPetAdViewerInteractionState
    let onOpen: (Int) -> Void
    var bottomViewType: PPGarBottomViewType = .thumbRails
    // The sheet owns the persistent horizontal media rail.
    var showsVerticalThumbnailRail = false
    var showsTrustJourneyBottomFade = false
    var onFirstImageLoaded: ((UIImage) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let thumbnailRailMaximumHeight: CGFloat = 320

    var body: some View {
        ZStack(alignment: .bottom) {
            gallery
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            contrastLayers

            if showsTrustJourneyBottomFade {
                trustJourneyBottomFade
            }

            if items.count > 1 {
                switch bottomViewType {
                case .indicator:
                    PPPetAdGalleryHandoff(
                        interactionState: interactionState
                    ) {
                        pageControl
                            .padding(.horizontal, PPSpace.screenMargin)
                            .padding(.bottom, PPSpace.xxxxl)
                    }
                case .thumbRails:
                    if showsVerticalThumbnailRail {
                        PPPetAdGalleryHandoff(
                            interactionState: interactionState
                        ) {
                            thumbnailRailOverlay
                        }
                    }
                case .contactPill:
                    EmptyView()
                @unknown default:
                    EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(edges: .top)
        .background(Color.clear)
        .onChange(of: selection) { value in
            guard items.indices.contains(value) else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            prefetchNeighbors(around: value)
        }
        .onAppear {
            selection = min(max(selection, 0), max(items.count - 1, 0))
            prefetchNeighbors(around: selection)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var gallery: some View {
        if items.isEmpty {
            emptyHero
                .ignoresSafeArea(edges: .top)
        } else {
            GeometryReader { viewport in
                let viewportMinX = viewport.frame(in: .global).minX
                let viewportWidth = max(viewport.size.width, 1)

                TabView(selection: $selection) {
                    ForEach(Array(items.enumerated()), id: \.element.id) {
                        index,
                        item in
                        PPPetAdGalleryMotionPage(
                            viewportMinX: viewportMinX,
                            viewportWidth: viewportWidth
                        ) {
                            mediaPage(item, index: index)
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .indexViewStyle(.page(backgroundDisplayMode: .never))
                .ignoresSafeArea(edges: .top)
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    @ViewBuilder
    private func mediaPage(
        _ item: PPPetAdMediaItem,
        index: Int
    ) -> some View {
        ZStack(alignment: .center) {
            PPPetAdHeroImageView(
                urlString: item.imageURL,
                blurHash: item.blurHash,
                cacheKey: item.id,
                interactionState: interactionState,
                accessibilityLabel: mediaAccessibilityLabel(index: index),
                onImageLoaded: index == 0 ? onFirstImageLoaded : nil
            )
            .ignoresSafeArea(edges: .top)

            if item.isVideo {
                PPPetAdGalleryHandoff(
                    interactionState: interactionState
                ) {
                    videoPlayIndicator
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .contentShape(Rectangle())
        .onTapGesture {
            onOpen(index)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(
            PPPetAdLocalization.text(
                "pet_ad_viewer_open_media_hint",
                fallback: "Opens the full-screen media viewer"
            )
        )
    }

    private var contrastLayers: some View {
        PPPetAdHeroAtmosphere(interactionState: interactionState)
    }

    private var trustJourneyBottomFade: some View {
        LinearGradient(
            colors: [
                Color.clear,
                Color.ppBackground.opacity(0.06),
                Color.ppBackground.opacity(0.42),
                Color.ppBackground.opacity(0.94)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(
            height:
                PPPetAdViewerLayoutMetrics
                .trustJourneyHeroBottomGradientHeight
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var videoPlayIndicator: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 62, height: 62)
            .ppGlassSurface(
                in: Circle(),
                tint: Color.black.opacity(0.16),
                fallback: Color.black.opacity(0.84),
                stroke: Color.white.opacity(0.22)
            )
            .shadow(color: .black.opacity(0.20), radius: 18, y: 8)
            .offset(x: 2)
            .accessibilityHidden(true)
    }

    private var pageControl: some View {
        HStack(spacing: 6) {
            ForEach(visibleIndicatorRange, id: \.self) { index in
                Capsule()
                    .fill(
                        index == selection
                            ? Color.ppTextPrimary
                            : Color.ppTextPrimary.opacity(0.28)
                    )
                    .frame(
                        width: index == selection ? 18 : 6,
                        height: 6
                    )
                    .animation(reduceMotion ? nil : PPPetAdViewerMotion.galleryChrome, value: selection)
            }
        }
        .padding(.horizontal, PPSpace.base)
        .frame(minHeight: 32)
        .background(
            PPPetAdViewerStyle.sheetBackground.opacity(0.90),
            in: Capsule()
        )
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(selection + 1) \(PPPetAdLocalization.text("of", fallback: "of")) \(items.count)"
        )
    }

    private var thumbnailRailOverlay: some View {
        GeometryReader { proxy in
            PPPetAdThumbnailRail(
                items: items,
                selection: $selection,
                axis: .vertical,
                maximumLength: min(
                    thumbnailRailMaximumHeight,
                    max(proxy.size.height - (PPSpace.base * 2), 0)
                )
            )
            .padding(.trailing, PPSpace.md)
            .padding(.vertical, PPSpace.base)
            .frame(
                width: proxy.size.width,
                height: proxy.size.height,
                alignment: .trailing
            )
        }
    }

    private var emptyHero: some View {
        ZStack {
            Rectangle()
                .fill(PPPetAdViewerStyle.heroPeachTop)
                .ignoresSafeArea(edges: .top)
            LinearGradient(
                colors: [
                    PPPetAdViewerStyle.heroPeachTop,
                    PPPetAdViewerStyle.heroPeachBottom
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea(edges: .top)

            RadialGradient(
                colors: [
                    Color.white.opacity(0.18),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 300
            )

            PPPetAdGalleryHandoff(
                interactionState: interactionState
            ) {
                VStack(spacing: PPSpace.md) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 42, weight: .medium))
                    Text(
                        PPPetAdLocalization.text(
                            "pet_ad_viewer_no_media",
                            fallback: "Photos are not available"
                        )
                    )
                    .font(PPPetAdTypography.headline)
                }
                .foregroundStyle(Color.ppTextSecondary.opacity(0.84))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var visibleIndicatorRange: Range<Int> {
        guard items.count > 0 else { return 0..<0 }
        if items.count <= 7 {
            return 0..<items.count
        }
        let start = min(max(selection - 3, 0), items.count - 7)
        return start..<(start + 7)
    }

    private func mediaAccessibilityLabel(index: Int) -> String {
        let type =
            items[index].isVideo
            ? PPPetAdLocalization.text("Video", fallback: "Video")
            : PPPetAdLocalization.text("Photo", fallback: "Photo")
        return
            "\(type) \(index + 1) \(PPPetAdLocalization.text("of", fallback: "of")) \(items.count)"
    }

    private func prefetchNeighbors(around index: Int) {
        guard !items.isEmpty else { return }
        let indexes = [index - 1, index, index + 1]
        let urls = indexes.compactMap { value -> String? in
            guard items.indices.contains(value) else { return nil }
            return items[value].imageURL
        }
        PPPetAdViewerLegacyBridge.prefetch(urls: urls)
    }
}

enum PPPetAdThumbnailRailAxis: Equatable {
    case vertical
    case horizontal
}

struct PPPetAdThumbnailRail: View {
    static let thumbnailSize: CGFloat = 44
    static let contentInset: CGFloat = 10
    static let thickness: CGFloat =
        thumbnailSize + (contentInset * 2)

    let items: [PPPetAdMediaItem]
    @Binding var selection: Int
    let axis: PPPetAdThumbnailRailAxis
    let maximumLength: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(scrollAxes, showsIndicators: false) {
                if axis == .vertical {
                    LazyVStack(spacing: PPSpace.sm) {
                        thumbnailButtons
                    }
                    .padding(Self.contentInset)
                } else {
                    LazyHStack(spacing: PPSpace.sm) {
                        thumbnailButtons
                    }
                    .padding(Self.contentInset)
                }
            }
            .frame(width: railWidth, height: railHeight)
            .ppGlassSurface(
                in: RoundedRectangle(
                    cornerRadius: 18,
                    style: .continuous
                ),
                tint: Color.black.opacity(0.20),
                fallback: Color.black.opacity(0.82),
                stroke: Color.white.opacity(0.24)
            )
            .onChange(of: selection) { value in
                guard items.indices.contains(value) else { return }
                if reduceMotion {
                    proxy.scrollTo(value, anchor: .center)
                } else {
                    withAnimation(PPPetAdViewerMotion.gallerySlide) {
                        proxy.scrollTo(value, anchor: .center)
                    }
                }
            }
            .onAppear {
                guard items.indices.contains(selection) else { return }
                proxy.scrollTo(selection, anchor: .center)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var thumbnailButtons: some View {
        ForEach(Array(items.enumerated()), id: \.element.id) {
            index,
            item in
            Button {
                if reduceMotion {
                    selection = index
                } else {
                    withAnimation(PPPetAdViewerMotion.gallerySlide) {
                        selection = index
                    }
                }
            } label: {
                PPPetAdRemoteImageView(
                    urlString: item.imageURL,
                    blurHash: item.blurHash,
                    contentMode: .fill,
                    accessibilityLabel:
                        mediaAccessibilityLabel(index: index),
                    showsRetryOnFailure: false,
                    cacheKey: item.id,
                    displaySize: CGSize(
                        width: Self.thumbnailSize,
                        height: Self.thumbnailSize
                    )
                )
                .frame(
                    width: Self.thumbnailSize,
                    height: Self.thumbnailSize
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 12,
                        style: .continuous
                    )
                )
                .overlay {
                    RoundedRectangle(
                        cornerRadius: 12,
                        style: .continuous
                    )
                    .strokeBorder(
                        index == selection
                            ? Color.white
                            : Color.white.opacity(0.24),
                        lineWidth: index == selection ? 2 : 0.75
                    )
                }
                .opacity(index == selection ? 1 : 0.72)
                .scaleEffect(
                    reduceMotion || index == selection ? 1 : 0.94
                )
                .animation(selectionAnimation, value: selection)
            }
            .buttonStyle(PPPetAdPressButtonStyle(pressedScale: 0.92))
            .id(index)
            .accessibilityValue(
                index == selection
                    ? PPPetAdLocalization.text(
                        "Selected",
                        fallback: "Selected"
                    )
                    : ""
            )
        }
    }

    private var scrollAxes: Axis.Set {
        axis == .vertical ? .vertical : .horizontal
    }

    private var selectionAnimation: Animation? {
        reduceMotion ? nil : PPPetAdViewerMotion.galleryChrome
    }

    private var railWidth: CGFloat {
        axis == .vertical ? Self.thickness : resolvedLength
    }

    private var railHeight: CGFloat {
        axis == .vertical ? resolvedLength : Self.thickness
    }

    private var resolvedLength: CGFloat {
        let count = max(items.count, 1)
        let spacing = PPSpace.sm * CGFloat(max(count - 1, 0))
        let neededLength =
            (Self.thumbnailSize * CGFloat(count))
            + spacing
            + (Self.contentInset * 2)
        return min(neededLength, max(maximumLength, 0))
    }

    private func mediaAccessibilityLabel(index: Int) -> String {
        let type =
            items[index].isVideo
            ? PPPetAdLocalization.text("Video", fallback: "Video")
            : PPPetAdLocalization.text("Photo", fallback: "Photo")
        return
            "\(type) \(index + 1) \(PPPetAdLocalization.text("of", fallback: "of")) \(items.count)"
    }
}

private struct PPPetAdGalleryMotionPage<Content: View>: View {
    let viewportMinX: CGFloat
    let viewportWidth: CGFloat
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        viewportMinX: CGFloat,
        viewportWidth: CGFloat,
        @ViewBuilder content: () -> Content
    ) {
        self.viewportMinX = viewportMinX
        self.viewportWidth = viewportWidth
        self.content = content()
    }

    var body: some View {
        GeometryReader { page in
            let distance =
                abs(page.frame(in: .global).minX - viewportMinX)
            let progress = min(
                max(distance / max(viewportWidth, 1), 0),
                1
            )

            content
                .frame(
                    width: page.size.width,
                    height: page.size.height
                )
                .scaleEffect(
                    reduceMotion
                        ? 1
                        : 1.012 - (0.012 * progress)
                )
                .opacity(
                    reduceMotion
                        ? 1
                        : Double(1 - (0.08 * progress))
                )
                .clipped()
        }
    }
}

private struct PPPetAdGalleryHandoff<Content: View>: View {
    @ObservedObject var interactionState: PPPetAdViewerInteractionState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let content: Content

    init(
        interactionState: PPPetAdViewerInteractionState,
        @ViewBuilder content: () -> Content
    ) {
        self.interactionState = interactionState
        self.content = content()
    }

    var body: some View {
        content
            .opacity(Double(interactionState.galleryLensOpacity))
            .offset(
                y: reduceMotion ? 0 : interactionState.galleryLensTranslation
            )
            .scaleEffect(
                reduceMotion
                    ? 1
                    : 0.98 + (0.02 * interactionState.galleryLensOpacity)
            )
            .allowsHitTesting(interactionState.galleryLensOpacity > 0.40)
            .accessibilityHidden(
                !interactionState.galleryLensOwnsAccessibility
            )
    }
}

private struct PPPetAdHeroAtmosphere: View {
    @ObservedObject var interactionState: PPPetAdViewerInteractionState

    var body: some View {
        LinearGradient(
            stops: [
                .init(
                    color: Color.clear,
                    location: 0
                ),
                .init(color: Color.clear, location: 0.42),
                .init(
                    color: Color.ppBackground.opacity(
                        Double(0.10 + (0.12 * interactionState.progress))
                    ),
                    location: 1
                )
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PPPetAdHeroImageView: View {
    let urlString: String?
    let blurHash: String?
    let cacheKey: String?
    @ObservedObject var interactionState: PPPetAdViewerInteractionState
    let accessibilityLabel: String
    var onImageLoaded: ((UIImage) -> Void)? = nil

    @State private var loadedImage: UIImage?
    @State private var blurHashImage: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        urlString: String?,
        blurHash: String?,
        cacheKey: String? = nil,
        interactionState: PPPetAdViewerInteractionState,
        accessibilityLabel: String,
        onImageLoaded: ((UIImage) -> Void)? = nil
    ) {
        self.urlString = urlString
        self.blurHash = blurHash
        self.cacheKey = cacheKey
        _interactionState = ObservedObject(wrappedValue: interactionState)
        self.accessibilityLabel = accessibilityLabel
        self.onImageLoaded = onImageLoaded
    }

    var body: some View {
        ZStack(alignment: .top) {
            heroPlaceholder

            AppRemoteImage(
                urlString: urlString,
                cacheKey: cacheKey,
                contentMode: .fill,
                onImageLoaded: { image in
                    loadedImage = image
                    onImageLoaded?(image)
                }
            ) {
                ZStack(alignment: .top) {
                    if let blurHashImage {
                        heroPlaceholder
                        Image(uiImage: blurHashImage)
                            .resizable()
                            .scaledToFill()
                        ProgressView()
                            .tint(.white)
                            .accessibilityLabel(
                                PPPetAdLocalization.text(
                                    "loading_images",
                                    fallback: "Loading image"
                                )
                            )
                    } else {
                        PPPeekabooMedia(kind: .photo)
                    }
                }
            } failurePlaceholder: {
                retryLabel
            }
            .opacity(loadedImage == nil ? 1 : 0)

            if let loadedImage {
                rendered(loadedImage)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .onAppear {
            decodeBlurHashIfNeeded()
        }
        .onChange(of: urlString) { _ in
            loadedImage = nil
        }
        .onChange(of: blurHash) { _ in
            decodeBlurHashIfNeeded()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isImage)
    }

    private func rendered(_ image: UIImage) -> some View {
        PPPetAdTopAnchoredFillImage(image: image, verticalAnchor: 0.42, ignoresTopSafeArea: true)
            .scaleEffect(
                reduceMotion ? 1 : interactionState.heroScale,
                anchor: .top
            )
            .offset(
                y: reduceMotion ? 0 : interactionState.heroTranslation
            )
            .saturation(Double(interactionState.heroSaturation))
            .opacity(Double(interactionState.focusedHeroOpacity))
            .clipped()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .transition(.opacity)
    }

    private var retryLabel: some View {
        Label(
            PPPetAdLocalization.text("Retry", fallback: "Retry"),
            systemImage: "arrow.clockwise"
        )
        .font(PPPetAdTypography.calloutBold)
        .foregroundStyle(.white)
        .padding(.horizontal, PPSpace.lg)
        .frame(minHeight: 46)
        .ppGlassSurface(
            in: Capsule(),
            tint: Color.black.opacity(0.16),
            fallback: Color.black.opacity(0.84)
        )
    }

    private func decodeBlurHashIfNeeded() {
        let normalizedHash = blurHash?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard let normalizedHash, !normalizedHash.isEmpty else {
            blurHashImage = nil
            return
        }
        PPBlurHashBridge.image(
            from: normalizedHash,
            size: CGSize(width: 40, height: 40),
            punch: 1
        ) { image in
            guard normalizedHash == blurHash?.trimmingCharacters(
                in: .whitespacesAndNewlines
            ) else {
                return
            }
            blurHashImage = image
        }
    }

    private var heroPlaceholder: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    PPPetAdViewerStyle.heroPeachTop,
                    PPPetAdViewerStyle.heroPeachBottom
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea(edges: .top)

            Image(systemName: "pawprint.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary.opacity(0.24))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

}

// MARK: - Vision Pet Face Focal Detector

final class PPPetFaceFocusDetector {
    static let shared = PPPetFaceFocusDetector()
    private let cache = NSCache<UIImage, NSValue>()

    private init() {
        cache.countLimit = 120
    }

    func cachedFocusPoint(for image: UIImage) -> CGPoint? {
        cache.object(forKey: image)?.cgPointValue
    }

    func detectFocusPoint(for image: UIImage, completion: @escaping (CGPoint) -> Void) {
        if let cached = cache.object(forKey: image) {
            completion(cached.cgPointValue)
            return
        }

        guard let cgImage = image.cgImage else {
            completion(CGPoint(x: 0.5, y: 0.5))
            return
        }

        let orientation = Self.cgImageOrientation(for: image.imageOrientation)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var detectedPoint: CGPoint?
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])

            // 1. Animal detection (dogs & cats) — target face/eyes/mouth center rather than top of ears.
            if #available(iOS 15.0, *) {
                let animalRequest = VNRecognizeAnimalsRequest()
                try? handler.perform([animalRequest])

                if let observations = animalRequest.results, !observations.isEmpty {
                    let primary = observations.max { lhs, rhs in
                        (lhs.boundingBox.width * lhs.boundingBox.height) < (rhs.boundingBox.width * rhs.boundingBox.height)
                    } ?? observations[0]
                    let box = primary.boundingBox
                    // Vision uses bottom-left origin; 0.58 up the animal box frames eyes, nose, and mouth cleanly.
                    let focusY = 1.0 - (box.origin.y + box.size.height * 0.58)
                    detectedPoint = CGPoint(x: box.midX, y: focusY)
                }
            }

            // 2. Attention-based saliency fallback (birds, rabbits, reptiles, close-ups).
            if detectedPoint == nil {
                let saliencyRequest = VNGenerateAttentionBasedSaliencyImageRequest()
                try? handler.perform([saliencyRequest])

                if let salientObjects = saliencyRequest.results?.first?.salientObjects, !salientObjects.isEmpty {
                    let primary = salientObjects.max { lhs, rhs in
                        (lhs.boundingBox.width * lhs.boundingBox.height) < (rhs.boundingBox.width * rhs.boundingBox.height)
                    } ?? salientObjects[0]
                    let box = primary.boundingBox
                    let focusY = 1.0 - (box.origin.y + box.size.height * 0.55)
                    detectedPoint = CGPoint(x: box.midX, y: focusY)
                }
            }

            // 3. Human face fallback.
            if detectedPoint == nil {
                let faceRequest = VNDetectFaceRectanglesRequest()
                try? handler.perform([faceRequest])

                if let topFace = faceRequest.results?.first {
                    let box = topFace.boundingBox
                    let focusY = 1.0 - (box.origin.y + box.size.height * 0.5)
                    detectedPoint = CGPoint(x: box.midX, y: focusY)
                }
            }

            let finalPoint = detectedPoint ?? CGPoint(x: 0.5, y: 0.5)
            self?.cache.setObject(NSValue(cgPoint: finalPoint), forKey: image)

            DispatchQueue.main.async {
                completion(finalPoint)
            }
        }
    }

    private static func cgImageOrientation(for orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

struct PPPetAdTopAnchoredFillImage: View {
    let image: UIImage
    let verticalAnchor: CGFloat
    let ignoresTopSafeArea: Bool
    @State private var focusPoint: CGPoint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        image: UIImage,
        verticalAnchor: CGFloat = 0.5,
        ignoresTopSafeArea: Bool = false
    ) {
        self.image = image
        self.verticalAnchor = verticalAnchor
        self.ignoresTopSafeArea = ignoresTopSafeArea
        _focusPoint = State(
            initialValue: PPPetFaceFocusDetector.shared.cachedFocusPoint(for: image) ?? CGPoint(x: 0.5, y: 0.5)
        )
    }

    var body: some View {
        Group {
            if ignoresTopSafeArea {
                framedImage.ignoresSafeArea(edges: .top)
            } else {
                framedImage
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onAppear {
            refreshFocus(for: image)
        }
        .onChange(of: ObjectIdentifier(image)) { _ in
            refreshFocus(for: image)
        }
    }

    private var framedImage: some View {
        GeometryReader { proxy in
            let imageSize = image.size
            let widthScale = proxy.size.width / max(imageSize.width, 1)
            let heightScale = proxy.size.height / max(imageSize.height, 1)
            let scale = max(widthScale, heightScale)
            let renderedW = imageSize.width * scale
            let renderedH = imageSize.height * scale

            let focalX = renderedW * min(max(focusPoint.x, 0), 1)
            let focalY = renderedH * min(max(focusPoint.y, 0), 1)

            let rawOffsetX = (proxy.size.width * 0.5) - focalX
            let rawOffsetY = (proxy.size.height * verticalAnchor) - focalY

            let clampedX = min(0, max(proxy.size.width - renderedW, rawOffsetX))
            let clampedY = min(0, max(proxy.size.height - renderedH, rawOffsetY))

            Image(uiImage: image)
                .resizable()
                .frame(width: renderedW, height: renderedH)
                .offset(x: clampedX, y: clampedY)
        }
    }

    private func refreshFocus(for targetImage: UIImage) {
        if let cached = PPPetFaceFocusDetector.shared.cachedFocusPoint(for: targetImage) {
            focusPoint = cached
            return
        }
        let targetID = ObjectIdentifier(targetImage)
        PPPetFaceFocusDetector.shared.detectFocusPoint(for: targetImage) { point in
            guard ObjectIdentifier(self.image) == targetID else { return }
            if reduceMotion {
                self.focusPoint = point
            } else {
                withAnimation(.easeOut(duration: 0.22)) {
                    self.focusPoint = point
                }
            }
        }
    }
}
