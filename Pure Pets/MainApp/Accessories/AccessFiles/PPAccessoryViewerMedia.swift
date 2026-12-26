import AVFoundation
import AVKit
import Combine
import SwiftUI
import UIKit

struct PPAccessoryRemoteImageView: View {
    let urlString: String?
    let blurHash: String?
    let contentMode: ContentMode
    let accessibilityLabel: String
    var isAvatar: Bool = false
    var fallbackInitials: String? = nil
    var cacheKey: String? = nil
    var displaySize: CGSize? = nil
    /// Opts an avatar out of the default fill behaviour.
    ///
    /// Avatars fill by default because a photograph must cover its frame. A brand
    /// mark is authored inside its own canvas, so filling crops it; those callers
    /// pass `true` and supply their own inset plate.
    var avatarFitsContent: Bool = false
    var isRemoteLoadingEnabled: Bool = true
    var fadeDuration: TimeInterval = 0.2
    /// Uses the Universal Cell's `PPUniversalAdaptiveProductImageView` canvas so
    /// product photographs stay aspect-fit (zero cropping) while extending the
    /// nearest edge pixels seamlessly across any unused container space.
    var usesAdaptiveProductMedia: Bool = false
    var onImageLoaded: ((UIImage) -> Void)? = nil

    @State private var blurHashImage: UIImage?
    @State private var loadedAdaptiveImage: UIImage?
    @State private var loadedAdaptiveURL: String?
    @State private var loadedAdaptiveScope: String?
    @Environment(\.ppAccessoryAccentTheme) private var accentTheme

    init(
        urlString: String?,
        blurHash: String?,
        contentMode: ContentMode,
        accessibilityLabel: String,
        isAvatar: Bool = false,
        fallbackInitials: String? = nil,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        avatarFitsContent: Bool = false,
        isRemoteLoadingEnabled: Bool = true,
        fadeDuration: TimeInterval = 0.2,
        usesAdaptiveProductMedia: Bool = false,
        onImageLoaded: ((UIImage) -> Void)? = nil
    ) {
        self.urlString = urlString
        self.blurHash = blurHash
        self.contentMode = contentMode
        self.accessibilityLabel = accessibilityLabel
        self.isAvatar = isAvatar
        self.fallbackInitials = fallbackInitials
        self.cacheKey = cacheKey
        self.displaySize = displaySize
        self.avatarFitsContent = avatarFitsContent
        self.isRemoteLoadingEnabled = isRemoteLoadingEnabled
        self.fadeDuration = max(0, fadeDuration)
        self.usesAdaptiveProductMedia = usesAdaptiveProductMedia
        self.onImageLoaded = onImageLoaded
    }

    /// Resolved aspect behaviour for the rendered image.
    private var resolvedContentMode: ContentMode {
        if isAvatar {
            return avatarFitsContent ? .fit : .fill
        }
        if usesAdaptiveProductMedia {
            return .fit
        }
        return contentMode
    }

    var body: some View {
        ZStack {
            if isAvatar {
                // A fitted avatar is composited onto a plate the caller owns, so
                // painting a second ground here would show as an inner square.
                if avatarFitsContent {
                    Color.clear
                } else {
                    PPAccessoryPalette.appBackground
                }
            } else {
                PPAccessorySubviewBackground.mediaFill
            }

            if urlString == "purepets://support-logo" {
                if let image = UIImage(named: "newlogo") {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: resolvedContentMode)
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .aspectRatio(contentMode: resolvedContentMode)
                        .foregroundStyle(accentTheme.ink)
                }
            } else if isRemoteLoadingEnabled {
                remoteImageContent
            } else {
                loadingPlaceholder
            }
        }
        .clipped()
        .onAppear {
            decodeBlurHashIfNeeded()
        }
        .onChange(of: blurHash) { _ in
            decodeBlurHashIfNeeded()
        }
        .onChange(of: urlString) { _ in
            loadedAdaptiveImage = nil
            loadedAdaptiveURL = nil
            loadedAdaptiveScope = nil
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var remoteImageContent: some View {
        let expectedURL = urlString
        let expectedScope = AppRemoteImagePipeline.bindingScope
        AppRemoteImage(
            urlString: urlString,
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: resolvedContentMode,
            fadeDuration: fadeDuration,
            showsRetryAction: !isAvatar,
            onImageLoaded: { image in
                if usesAdaptiveProductMedia,
                   !isAvatar,
                   expectedURL == urlString,
                   expectedScope == AppRemoteImagePipeline.bindingScope {
                    loadedAdaptiveImage = image
                    loadedAdaptiveURL = expectedURL
                    loadedAdaptiveScope = expectedScope
                }
                onImageLoaded?(image)
            }
        ) {
            loadingPlaceholder
        } failurePlaceholder: {
            remoteFailurePlaceholder
        }

        if usesAdaptiveProductMedia,
           !isAvatar,
           let loadedAdaptiveImage,
           loadedAdaptiveURL == urlString,
           loadedAdaptiveScope == expectedScope {
            PPAccessoryAdaptiveProductImageRepresentable(image: loadedAdaptiveImage)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var remoteFailurePlaceholder: some View {
        if isAvatar {
            avatarFallback
        } else {
            VStack(spacing: 10) {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.system(size: 26, weight: .semibold))
                Text(PPAccessoryViewerL10n.text("Retry"))
                    .font(PPAccessoryTypography.calloutBold)
            }
            .foregroundStyle(PPAccessoryPalette.inkSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
    }

    private var loadingPlaceholder: some View {
        ZStack {
            if isAvatar {
                PPPeekabooAvatar(name: fallbackInitials ?? accessibilityLabel ?? "")
            } else if let blurHashImage {
                Image(uiImage: blurHashImage)
                    .resizable()
                    .aspectRatio(
                        contentMode: usesAdaptiveProductMedia
                            ? .fill
                            : resolvedContentMode
                    )
                if isRemoteLoadingEnabled {
                    ProgressView()
                        .tint(accentTheme.ink)
                        .accessibilityLabel(
                            PPAccessoryViewerL10n.text(
                                "accessory_view_loading_image"
                            )
                        )
                }
            } else {
                PPPeekabooMedia(kind: .photo)
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            if isAvatar {
                avatarFallback
            } else {
                PPAccessorySubviewBackground.mediaFill
                Image(systemName: "photo")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(PPAccessoryPalette.inkSecondary.opacity(0.54))
            }
        }
    }

    private var avatarFallback: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.ppElevatedSurface,
                    PPAccessoryPalette.appBackground
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let initials = cleanInitials(from: fallbackInitials), !initials.isEmpty {
                Text(initials)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(accentTheme.ink)
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(accentTheme.ink.opacity(0.85))
            }
        }
    }

    private func cleanInitials(from text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let components = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        if components.count >= 2, let first = components.first?.first, let second = components[1].first {
            return String([first, second]).uppercased()
        } else if let first = text.first {
            return String(first).uppercased()
        }
        return nil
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
            size: CGSize(width: 44, height: 44),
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
}

/// Bridges the Universal Cell's `PPUniversalAdaptiveProductImageView` into the
/// product detail media gallery so product imagery fills its canvas edge-to-edge
/// while staying aspect-fit without cropping.
private struct PPAccessoryAdaptiveProductImageRepresentable: UIViewRepresentable {
    let image: UIImage

    @available(iOS 16.0, *)
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: PPUniversalAdaptiveProductImageView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height,
              width.isFinite, height.isFinite, width > 0, height > 0 else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    func makeUIView(context: Context) -> PPUniversalAdaptiveProductImageView {
        let view = PPUniversalAdaptiveProductImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.adaptiveProductMedia = true
        return view
    }

    func updateUIView(_ view: PPUniversalAdaptiveProductImageView, context: Context) {
        view.adaptivePlaceholder = nil
        view.adaptiveProductMedia = true
        if view.image !== image {
            view.image = image
        }
        if !view.bounds.isEmpty {
            view.setNeedsLayout()
            view.layoutIfNeeded()
        }
    }
}

enum PPAccessoryVideoState {
    case loading
    case ready
    case failed
}

@MainActor
final class PPAccessoryVideoPlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var state: PPAccessoryVideoState = .loading
    @Published private(set) var isPlaying = false

    private let url: URL
    private var wantsToPlay = false
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?

    init(url: URL) {
        self.url = url
    }

    deinit {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }

    func play() {
        wantsToPlay = true
        if player.currentItem == nil {
            configurePlayer()
        } else if state == .ready {
            player.play()
        }
    }

    func pause() {
        wantsToPlay = false
        player.pause()
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func retry() {
        configurePlayer()
    }

    private func configurePlayer() {
        statusObservation = nil
        timeControlObservation = nil
        state = .loading
        isPlaying = false

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause

        statusObservation = item.observe(
            \.status,
            options: [.initial, .new]
        ) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                switch item.status {
                case .readyToPlay:
                    self.state = .ready
                    if self.wantsToPlay {
                        self.player.play()
                    }
                case .failed:
                    self.state = .failed
                case .unknown:
                    self.state = .loading
                @unknown default:
                    self.state = .failed
                }
            }
        }

        timeControlObservation = player.observe(
            \.timeControlStatus,
            options: [.initial, .new]
        ) { [weak self] player, _ in
            Task { @MainActor in
                guard let self else { return }
                switch player.timeControlStatus {
                case .playing:
                    self.isPlaying = true
                    self.state = .ready
                case .waitingToPlayAtSpecifiedRate:
                    self.isPlaying = false
                    if self.wantsToPlay {
                        self.state = .loading
                    }
                case .paused:
                    self.isPlaying = false
                    if player.currentItem?.status == .readyToPlay {
                        self.state = .ready
                    }
                @unknown default:
                    self.isPlaying = false
                }
            }
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.player.seek(to: .zero)
                self?.isPlaying = false
            }
        }
    }
}

struct PPAccessoryVideoView: View {
    let url: URL
    let isActive: Bool
    @StateObject private var model: PPAccessoryVideoPlayerModel

    init(url: URL, isActive: Bool) {
        self.url = url
        self.isActive = isActive
        _model = StateObject(
            wrappedValue: PPAccessoryVideoPlayerModel(url: url)
        )
    }

    var body: some View {
        ZStack {
            Color.black
            VideoPlayer(player: model.player)

            switch model.state {
            case .loading:
                ProgressView()
                    .tint(.white)
                    .accessibilityLabel(
                        PPAccessoryViewerL10n.text(
                            "accessory_view_loading_video"
                        )
                    )
            case .failed:
                Button {
                    model.retry()
                    if isActive {
                        model.play()
                    }
                } label: {
                    Label(
                        PPAccessoryViewerL10n.text("Retry"),
                        systemImage: "arrow.clockwise"
                    )
                    .font(PPAccessoryTypography.calloutBold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 48)
                    .ppAccessorySubviewBackground(
                        PPAccessorySubviewBackground.videoChromeFill,
                        in: Capsule(),
                        stroke: Color.white.opacity(0.16)
                    )
                }
            case .ready:
                EmptyView()
            }
        }
        .onAppear {
            if isActive {
                model.play()
            }
        }
        .onChange(of: isActive) { active in
            active ? model.play() : model.pause()
        }
        .onDisappear {
            model.pause()
        }
    }
}

struct PPAccessoryFullScreenMediaViewer: View {
    let items: [PPAccessoryViewerMediaItem]
    @Binding var selection: Int
    let productTitle: String
    let onDismiss: () -> Void
    let onShare: () -> Void

    @State private var chromeVisible = true
    @State private var dismissOffset: CGFloat = 0
    @State private var activeImageIsZoomed = false
    @State private var zoomCommand = PPAccessoryZoomCommand(
        token: 0,
        action: .reset
    )
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(Array(items.enumerated()), id: \.element.id) {
                    index,
                    item in
                    media(item, index: index)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .offset(y: dismissOffset)
            .opacity(dismissOpacity)
            .simultaneousGesture(dismissGesture)

            if chromeVisible {
                chrome
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .statusBar(hidden: true)
        .onAppear {
            selection = min(max(selection, 0), max(items.count - 1, 0))
        }
        .onChange(of: selection) { _ in
            UISelectionFeedbackGenerator().selectionChanged()
            activeImageIsZoomed = false
            sendZoomCommand(.reset)
        }
    }

    @ViewBuilder
    private func media(
        _ item: PPAccessoryViewerMediaItem,
        index: Int
    ) -> some View {
        if item.isVideo,
           let rawURL = item.videoURL,
           let url = URL(string: rawURL) {
            PPAccessoryVideoView(url: url, isActive: index == selection)
                .onTapGesture(perform: toggleChrome)
                .accessibilityLabel(mediaLabel(index: index))
                .accessibilityAddTraits(.isImage)
                .accessibilityAction(.default, toggleChrome)
        } else {
            PPAccessoryZoomableImage(
                item: item,
                accessibilityLabel: mediaLabel(index: index),
                isActive: index == selection,
                zoomCommand: zoomCommand,
                isActiveImageZoomed: $activeImageIsZoomed,
                onSingleTap: toggleChrome
            )
        }
    }

    private var chrome: some View {
        VStack {
            HStack(spacing: 14) {
                mediaButton(
                    symbol: "xmark",
                    label: PPAccessoryViewerL10n.text("Close"),
                    action: onDismiss
                )

                Spacer()

                Text(
                    PPAccessoryViewerL10n.formatted(
                        "accessory_view_media_count_spaced_format",
                        PPAccessoryViewerL10n.integer(selection + 1),
                        PPAccessoryViewerL10n.integer(items.count)
                    )
                )
                    .font(PPAccessoryTypography.captionBold)
                    .monospacedDigit()
                    .foregroundStyle(PPAccessoryPalette.ink)
                    .padding(.horizontal, 15)
                    .frame(minHeight: 42)
                    .ppAccessorySubviewBackground(
                        PPAccessorySubviewBackground.fullScreenChromeFill,
                        in: Capsule(),
                        stroke: Color.white.opacity(0.16),
                        lineWidth: 0.8
                    )

                mediaButton(
                    symbol: "square.and.arrow.up",
                    label: PPAccessoryViewerL10n.text("Share"),
                    action: onShare
                )
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)

            Spacer()

            if currentItem?.isVideo != true {
                zoomControls
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
            } else {
                pagingControls
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
            }
        }
    }

    private var zoomControls: some View {
        HStack(spacing: 12) {
            pagingButton(
                symbol: "chevron.backward",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_previous_media"
                ),
                enabled: selection > 0
            ) {
                selection = max(selection - 1, 0)
            }

            Spacer(minLength: 4)

            mediaButton(
                symbol: "minus.magnifyingglass",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_zoom_out"
                )
            ) {
                sendZoomCommand(.zoomOut)
            }

            mediaButton(
                symbol: "1.magnifyingglass",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_reset_zoom"
                )
            ) {
                sendZoomCommand(.reset)
            }

            mediaButton(
                symbol: "plus.magnifyingglass",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_zoom_in"
                )
            ) {
                sendZoomCommand(.zoomIn)
            }

            Spacer(minLength: 4)

            pagingButton(
                symbol: "chevron.forward",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_next_media"
                ),
                enabled: selection < items.count - 1
            ) {
                selection = min(selection + 1, items.count - 1)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var pagingControls: some View {
        HStack {
            pagingButton(
                symbol: "chevron.backward",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_previous_media"
                ),
                enabled: selection > 0
            ) {
                selection = max(selection - 1, 0)
            }

            Spacer()

            pagingButton(
                symbol: "chevron.forward",
                label: PPAccessoryViewerL10n.text(
                    "accessory_view_next_media"
                ),
                enabled: selection < items.count - 1
            ) {
                selection = min(selection + 1, items.count - 1)
            }
        }
    }

    private func mediaButton(
        symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(PPAccessoryPalette.ink)
                .frame(width: 48, height: 48)
                .ppAccessorySubviewBackground(
                    PPAccessorySubviewBackground.fullScreenChromeFill,
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous),
                    stroke: Color.white.opacity(0.16),
                    lineWidth: 0.8
                )
        }
        .buttonStyle(PPAccessoryPressStyle(pressedScale: 0.90))
        .accessibilityLabel(label)
    }

    private func pagingButton(
        symbol: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        mediaButton(
            symbol: symbol,
            label: label,
            action: action
        )
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.36)
    }

    private func toggleChrome() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            chromeVisible.toggle()
        }
    }

    private func mediaLabel(index: Int) -> String {
        PPAccessoryViewerL10n.formatted(
            "accessory_view_media_accessibility_format",
            productTitle,
            PPAccessoryViewerL10n.integer(index + 1),
            PPAccessoryViewerL10n.integer(items.count)
        )
    }

    private var currentItem: PPAccessoryViewerMediaItem? {
        guard items.indices.contains(selection) else { return nil }
        return items[selection]
    }

    private var dismissOpacity: Double {
        let progress = min(abs(dismissOffset) / 360, 0.45)
        return 1 - progress
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                guard !activeImageIsZoomed,
                      abs(value.translation.height) >
                        abs(value.translation.width) * 1.2 else {
                    return
                }
                dismissOffset = value.translation.height
            }
            .onEnded { value in
                guard !activeImageIsZoomed else {
                    dismissOffset = 0
                    return
                }
                let projected = value.predictedEndTranslation.height
                if abs(value.translation.height) > 120 ||
                    abs(projected) > 220 {
                    onDismiss()
                    return
                }
                withAnimation(
                    reduceMotion
                        ? nil
                        : .easeOut(duration: 0.24)
                ) {
                    dismissOffset = 0
                }
            }
    }

    private func sendZoomCommand(
        _ action: PPAccessoryZoomAction
    ) {
        zoomCommand = PPAccessoryZoomCommand(
            token: zoomCommand.token + 1,
            action: action
        )
    }
}

private enum PPAccessoryZoomAction: Equatable {
    case zoomIn
    case zoomOut
    case reset
}

private struct PPAccessoryZoomCommand: Equatable {
    let token: Int
    let action: PPAccessoryZoomAction
}

private struct PPAccessoryZoomableImage: View {
    let item: PPAccessoryViewerMediaItem
    let accessibilityLabel: String
    let isActive: Bool
    let zoomCommand: PPAccessoryZoomCommand
    @Binding var isActiveImageZoomed: Bool
    let onSingleTap: () -> Void

    @State private var committedScale: CGFloat = 1
    @GestureState private var gestureScale: CGFloat = 1
    @State private var committedOffset: CGSize = .zero
    @GestureState private var gestureOffset: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scale = resolvedScale
            let offset = boundedOffset(
                CGSize(
                    width: committedOffset.width + gestureOffset.width,
                    height: committedOffset.height + gestureOffset.height
                ),
                scale: scale,
                viewport: proxy.size
            )

            PPAccessoryRemoteImageView(
                urlString: item.imageURL,
                blurHash: item.blurHash,
                contentMode: .fit,
                accessibilityLabel: accessibilityLabel,
                cacheKey: item.id
            )
            .frame(width: proxy.size.width, height: proxy.size.height)
            .scaleEffect(scale)
            .offset(offset)
            .contentShape(Rectangle())
            .simultaneousGesture(magnificationGesture(viewport: proxy.size))
            .gesture(
                dragGesture(viewport: proxy.size),
                including: scale > 1.01 ? .all : .none
            )
        }
        .onTapGesture(count: 2) {
            setScale(committedScale > 1 ? 1 : 2.2)
        }
        .onTapGesture(count: 1, perform: onSingleTap)
        .onChange(of: zoomCommand) { command in
            guard isActive else { return }
            switch command.action {
            case .zoomIn:
                setScale(min(committedScale + 0.75, 4))
            case .zoomOut:
                setScale(max(committedScale - 0.75, 1))
            case .reset:
                setScale(1)
            }
        }
        .onChange(of: isActive) { active in
            if !active {
                setScale(1)
            } else {
                isActiveImageZoomed = committedScale > 1.01
            }
        }
        .accessibilityAction(
            named: Text(
                PPAccessoryViewerL10n.text(
                    "accessory_view_zoom_in"
                )
            )
        ) {
            setScale(min(committedScale + 0.75, 4))
        }
        .accessibilityAction(
            named: Text(
                PPAccessoryViewerL10n.text(
                    "accessory_view_zoom_out"
                )
            )
        ) {
            setScale(max(committedScale - 0.75, 1))
        }
    }

    private var resolvedScale: CGFloat {
        min(max(committedScale * gestureScale, 1), 4)
    }

    private func magnificationGesture(
        viewport: CGSize
    ) -> some Gesture {
        MagnificationGesture()
            .updating($gestureScale) { value, state, _ in
                state = value
            }
            .onEnded { value in
                let nextScale = min(
                    max(committedScale * value, 1),
                    4
                )
                committedScale = nextScale
                committedOffset = boundedOffset(
                    committedOffset,
                    scale: nextScale,
                    viewport: viewport
                )
                updateZoomState()
            }
    }

    private func dragGesture(
        viewport: CGSize
    ) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($gestureOffset) { value, state, _ in
                guard resolvedScale > 1.01 else { return }
                state = value.translation
            }
            .onEnded { value in
                guard resolvedScale > 1.01 else {
                    committedOffset = .zero
                    return
                }
                committedOffset = boundedOffset(
                    CGSize(
                        width: committedOffset.width +
                            value.translation.width,
                        height: committedOffset.height +
                            value.translation.height
                    ),
                    scale: resolvedScale,
                    viewport: viewport
                )
            }
    }

    private func boundedOffset(
        _ candidate: CGSize,
        scale: CGFloat,
        viewport: CGSize
    ) -> CGSize {
        guard scale > 1 else { return .zero }
        let maximumX = max(0, viewport.width * (scale - 1) / 2)
        let maximumY = max(0, viewport.height * (scale - 1) / 2)
        return CGSize(
            width: min(max(candidate.width, -maximumX), maximumX),
            height: min(max(candidate.height, -maximumY), maximumY)
        )
    }

    private func setScale(_ scale: CGFloat) {
        let changes = {
            committedScale = min(max(scale, 1), 4)
            if committedScale <= 1.01 {
                committedOffset = .zero
            }
            updateZoomState()
        }
        if reduceMotion {
            changes()
        } else {
            withAnimation(.easeInOut(duration: 0.24), changes)
        }
    }

    private func updateZoomState() {
        if isActive {
            isActiveImageZoomed = committedScale > 1.01
        }
    }
}

// MARK: - Product media comparison and seller inquiry

/// Always use the listing's own photograph and poster. The gallery can crop
/// proportionally. The paired comparison and fullscreen viewer keep the whole item.
struct PPAccessoryPetMediaPreview: View {
    let item: PPAccessoryViewerMediaItem
    let isEnabled: Bool
    var thumbnail = false
    var compares = false

    var body: some View {
        PPAccessorySubviewBackground.mediaFill
        .overlay {
            if let url = item.imageURL, !url.isEmpty {
                PPAccessoryRemoteImageView(
                    urlString: url,
                    blurHash: item.blurHash,
                    contentMode: compares ? .fit : .fill,
                    accessibilityLabel: "",
                    cacheKey: item.id,
                    displaySize: thumbnail ? CGSize(width: 44, height: 44) : nil,
                    isRemoteLoadingEnabled: isEnabled,
                    fadeDuration: 0.08
                )
            }
            if item.isVideo {
                Image(systemName: "play.fill")
                    .font(.system(size: thumbnail ? 12 : 19, weight: .semibold))
                    .foregroundStyle(thumbnail ? Color.white : PPAccessoryPalette.ink)
                    .frame(width: thumbnail ? 36 : 48, height: thumbnail ? 36 : 48)
                    .background(thumbnail ? Color.black.opacity(0.32) : Color.ppForeground.opacity(0.92), in: Circle())
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

struct PPAccessoryPetPanel: Identifiable {
    let id = UUID()
    let comparing: Bool
    let selectedIndex: Int
    let productID: String
    let sellerID: String
    let accountID: String?
}

@available(iOS 16.0, *)
struct PPAccessoryInquirySheet: View {
    @ObservedObject var store: PPAccessoryViewerStore
    let snapshot: PPAccessoryViewerSnapshot
    let panel: PPAccessoryPetPanel
    @Binding var draft: String
    let onContinue: (String) -> Void
    @State private var asksSeller = false
    @State private var mediaIndex = 0
    @State private var showsViewer = false
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.ppAccessoryAccentTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var composing: Bool { !panel.comparing || asksSeller }
    private var question: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var titleKey: String { composing ? "accessory_view_ask_seller" : "pet_check_media" }
    private var canAsk: Bool {
        store.canPreparePetInquiry && snapshot.id == panel.productID &&
            panel.sellerID == snapshot.accessory.ownerID &&
            panel.accountID == PPAccessoryViewerLegacyBridge.currentUserID()
    }

    /// A selected video is compared with the first photo. A selected photo is
    /// compared with the first video. Both indices refer to the original gallery.
    private var pair: [Int] {
        let media = snapshot.media
        let chosen = media.indices.contains(panel.selectedIndex) ? panel.selectedIndex : nil
        let photo: Int? = chosen.flatMap { media[$0].isVideo ? nil : $0 } ??
            media.firstIndex { !$0.isVideo && $0.imageURL != nil }
        let video: Int? = chosen.flatMap { media[$0].isVideo ? $0 : nil } ??
            media.firstIndex { $0.isVideo && $0.videoURL != nil }
        return [photo, video].compactMap { $0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.lg) {
                    if composing, let owner = store.owner {
                        HStack(spacing: PPSpace.md) {
                            PPAccessoryPetSellerAvatar(owner: owner, side: 46)
                            VStack(alignment: .leading, spacing: PPSpace.xs) {
                                Text(owner.name).font(PPAccessoryTypography.headline)
                                Text(snapshot.displayTitle)
                                    .font(PPAccessoryTypography.subheadline)
                                    .foregroundStyle(PPAccessoryPalette.inkSecondary)
                            }
                        }
                    }
                    if !pair.isEmpty && !editing {
                        HStack(alignment: .top, spacing: PPSpace.sm) {
                            ForEach(pair, id: \.self) { index in
                                preview(index)
                            }
                        }
                    }
                    if composing {
                        composer
                    } else {
                        comparisonNote
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(.bottom, PPSpace.base)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .foregroundStyle(PPAccessoryPalette.ink)
        .background(Color.ppForeground.ignoresSafeArea())
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.fraction(0.77), .large])
        .presentationDragIndicator(.visible)
        .fullScreenCover(isPresented: $showsViewer) {
            PPMediaViewer(
                items: PPMediaItem.from(accessoryMedia: snapshot.media),
                selection: $mediaIndex, title: snapshot.displayTitle,
                onDismiss: { showsViewer = false }, onShare: store.share
            )
        }
        .onChange(of: snapshot.media) { items in
            mediaIndex = min(mediaIndex, max(items.count - 1, 0))
            if items.isEmpty { showsViewer = false }
            if !composing && !snapshot.comparisonAvailable { dismiss() }
        }
        .onChange(of: snapshot.id) { _ in dismiss() }
        .onChange(of: snapshot.accessory.ownerID) { _ in dismiss() }
    }

    private var header: some View {
        HStack(spacing: PPSpace.md) {
            Text(PPAccessoryViewerL10n.text(titleKey))
                .font(PPAccessoryTypography.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Color.ppSecondarySurface, in: Circle())
            }
            .accessibilityLabel(PPAccessoryViewerL10n.text("pet_check_close"))
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.top, PPSpace.xl)
        .padding(.bottom, PPSpace.base)
    }

    private func preview(_ index: Int) -> some View {
        let item = snapshot.media[index]
        let label = PPAccessoryViewerL10n.text(item.isVideo ? "pet_check_video" : "pet_check_photo")
        return Button {
            mediaIndex = index
            showsViewer = true
        } label: {
            VStack(spacing: PPSpace.sm) {
                PPAccessoryPetMediaPreview(item: item, isEnabled: store.shouldLoadRemoteMedia, compares: !composing)
                    .frame(maxWidth: .infinity)
                    .frame(height: composing ? 124 : 258)
                    .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                if !composing {
                    Text(label).font(PPAccessoryTypography.subheadlineBold)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PPAccessoryPressStyle(pressedScale: 0.98))
        .accessibilityLabel(label)
        .accessibilityHint(PPAccessoryViewerL10n.text("accessory_view_open_gallery"))
    }

    private var comparisonNote: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(PPAccessoryViewerL10n.text("pet_check_compare_title"))
                .font(PPAccessoryTypography.title)
            Text(PPAccessoryViewerL10n.text("pet_check_compare_note"))
                .font(PPAccessoryTypography.body)
                .foregroundStyle(PPAccessoryPalette.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack {
                Text(PPAccessoryViewerL10n.text("pet_check_draft"))
                    .font(PPAccessoryTypography.headline)
                Spacer()
                Button(PPAccessoryViewerL10n.text(editing ? "pet_check_done" : "pet_check_edit")) {
                    editing.toggle()
                }
                .font(PPAccessoryTypography.bodyBold)
                .foregroundStyle(theme.ink)
                .frame(minWidth: 44, minHeight: 44)
            }
            TextEditor(text: $draft)
                .focused($editing)
                .scrollContentBackground(.hidden)
                .font(PPAccessoryTypography.body)
                .frame(minHeight: typeSize.isAccessibilitySize ? 190 : 124)
                .padding(PPSpace.md)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium))
                .accessibilityLabel(PPAccessoryViewerL10n.text("pet_check_draft"))
                .accessibilityIdentifier("pp.petCheck.draft")
            Text(PPAccessoryViewerL10n.text(question.utf16.count > 4000
                ? "pet_check_too_long" : "pet_check_unsent"))
                .font(PPAccessoryTypography.callout)
                .foregroundStyle(question.utf16.count > 4000 ? PPAccessoryPalette.error : PPAccessoryPalette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if canAsk {
            Button {
                if composing {
                    editing = false
                    onContinue(question)
                } else {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                        asksSeller = true
                    }
                }
            } label: {
                Label(PPAccessoryViewerL10n.text(composing ? "pet_check_continue" : "accessory_view_ask_seller"),
                      systemImage: composing ? "bubble.left.and.bubble.right" : "message")
                    .font(PPAccessoryTypography.headline)
                    .foregroundStyle(theme.onFill)
                    .padding(.vertical, PPSpace.sm)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(theme.fill, in: RoundedRectangle(cornerRadius: PPCorner.medium))
            }
            .accessibilityIdentifier(composing ? "pp.petCheck.continue" : "pp.petCheck.compareAsk")
            .buttonStyle(PPAccessoryPressStyle(pressedScale: 0.98))
            .disabled(composing && (question.isEmpty || question.utf16.count > 4000))
            .opacity(composing && (question.isEmpty || question.utf16.count > 4000) ? 0.55 : 1)
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.vertical, PPSpace.md)
        } else if composing {
            Text(PPAccessoryViewerL10n.text("accessory_view_contact_unavailable"))
                .font(PPAccessoryTypography.body)
                .padding(PPSpace.base)
        }
    }
}
