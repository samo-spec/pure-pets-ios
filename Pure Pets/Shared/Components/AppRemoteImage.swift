import SwiftUI
import UIKit
import Kingfisher
import CryptoKit
import FirebaseAuth
import os

/// Exact URL identity (including authorization/version query items), scoped
/// to the signed-in user. Presentation IDs are not content versions.
private enum PPImageIdentity {
    static var scope: String {
        Auth.auth().currentUser.map { "user:" + $0.uid } ?? "guest"
    }
    // Isolate full-resolution original payloads onto disk only so camera-sized
    // uploads never evict warm downsampled thumbnails from the 80 MB RAM cache.
    static let diskOnlyOriginalCache: ImageCache = {
        let cache = ImageCache(name: "com.purepets.kingfisher.originals.v1")
        cache.memoryStorage.config.expiration = .expired
        cache.memoryStorage.config.totalCostLimit = 1
        cache.memoryStorage.config.countLimit = 1
        cache.diskStorage.config.sizeLimit = 200 * 1024 * 1024
        cache.diskStorage.config.expiration = .days(30)
        return cache
    }()
    // Kingfisher defaults to an unbounded disk cache. Bound the shared cache
    // and keep decoded thumbnails warm for common back-navigation sessions.
    static let configureCache: Void = {
        ImageCache.default.memoryStorage.config.totalCostLimit = 80 * 1024 * 1024
        ImageCache.default.memoryStorage.config.expiration = .seconds(600)
        ImageCache.default.diskStorage.config.sizeLimit = 200 * 1024 * 1024
        _ = diskOnlyOriginalCache
    }()
    static func cacheKey(_ url: URL, scope: String) -> String {
        let material = "\(scope.utf8.count):\(scope)\(url.absoluteString)"
        // Preserve the exact existing cache key; avoid 32 formatted-string
        // allocations on each SwiftUI body/image binding.
        let alphabet = Array("0123456789abcdef".utf8)
        var hex = [UInt8]()
        hex.reserveCapacity(64)
        for byte in SHA256.hash(data: Data(material.utf8)) {
            hex.append(alphabet[Int(byte >> 4)])
            hex.append(alphabet[Int(byte & 0x0f)])
        }
        return "pp.image.v1." + String(decoding: hex, as: UTF8.self)
    }
}


private struct HomeImageTransitionsDisabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var homeImageTransitionsDisabled: Bool {
        get { self[HomeImageTransitionsDisabledKey.self] }
        set { self[HomeImageTransitionsDisabledKey.self] = newValue }
    }
}

/// The single SwiftUI owner for remote-image retrieval, processing, caching,
/// placeholders, retry, transitions, and cancellation.
struct AppRemoteImage: View {
    let url: URL?
    let cacheKey: String?
    let displaySize: CGSize?
    let contentMode: SwiftUI.ContentMode

    private let retryCount: Int
    private let fadeDuration: TimeInterval
    private let showsRetryAction: Bool
    private let loadingPlaceholder: AnyView
    private let failurePlaceholder: AnyView
    private let onImageLoaded: ((UIImage) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeImageTransitionsDisabled) private var homeImageTransitionsDisabled
    @State private var retryID = UUID()

    init(
        url: URL?,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        contentMode: SwiftUI.ContentMode = .fill,
        retryCount: Int = 2,
        fadeDuration: TimeInterval = 0.2,
        showsRetryAction: Bool = true,
        onImageLoaded: ((UIImage) -> Void)? = nil
    ) {
        self.init(
            resolvedURL: Self.normalized(url),
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: contentMode,
            retryCount: retryCount,
            fadeDuration: fadeDuration,
            showsRetryAction: showsRetryAction,
            onImageLoaded: onImageLoaded,
            loadingPlaceholder: AnyView(Self.defaultLoadingPlaceholder),
            failurePlaceholder: AnyView(Self.defaultFailurePlaceholder)
        )
    }

    init(
        urlString: String?,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        contentMode: SwiftUI.ContentMode = .fill,
        retryCount: Int = 2,
        fadeDuration: TimeInterval = 0.2,
        showsRetryAction: Bool = true,
        onImageLoaded: ((UIImage) -> Void)? = nil
    ) {
        self.init(
            resolvedURL: Self.normalizedURL(urlString),
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: contentMode,
            retryCount: retryCount,
            fadeDuration: fadeDuration,
            showsRetryAction: showsRetryAction,
            onImageLoaded: onImageLoaded,
            loadingPlaceholder: AnyView(Self.defaultLoadingPlaceholder),
            failurePlaceholder: AnyView(Self.defaultFailurePlaceholder)
        )
    }

    init<LoadingPlaceholder: View, FailurePlaceholder: View>(
        url: URL?,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        contentMode: SwiftUI.ContentMode = .fill,
        retryCount: Int = 2,
        fadeDuration: TimeInterval = 0.2,
        showsRetryAction: Bool = true,
        onImageLoaded: ((UIImage) -> Void)? = nil,
        @ViewBuilder placeholder: () -> LoadingPlaceholder,
        @ViewBuilder failurePlaceholder: () -> FailurePlaceholder
    ) {
        self.init(
            resolvedURL: Self.normalized(url),
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: contentMode,
            retryCount: retryCount,
            fadeDuration: fadeDuration,
            showsRetryAction: showsRetryAction,
            onImageLoaded: onImageLoaded,
            loadingPlaceholder: AnyView(placeholder()),
            failurePlaceholder: AnyView(failurePlaceholder())
        )
    }

    init<LoadingPlaceholder: View, FailurePlaceholder: View>(
        urlString: String?,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        contentMode: SwiftUI.ContentMode = .fill,
        retryCount: Int = 2,
        fadeDuration: TimeInterval = 0.2,
        showsRetryAction: Bool = true,
        onImageLoaded: ((UIImage) -> Void)? = nil,
        @ViewBuilder placeholder: () -> LoadingPlaceholder,
        @ViewBuilder failurePlaceholder: () -> FailurePlaceholder
    ) {
        self.init(
            resolvedURL: Self.normalizedURL(urlString),
            cacheKey: cacheKey,
            displaySize: displaySize,
            contentMode: contentMode,
            retryCount: retryCount,
            fadeDuration: fadeDuration,
            showsRetryAction: showsRetryAction,
            onImageLoaded: onImageLoaded,
            loadingPlaceholder: AnyView(placeholder()),
            failurePlaceholder: AnyView(failurePlaceholder())
        )
    }

    private init(
        resolvedURL: URL?,
        cacheKey: String?,
        displaySize: CGSize?,
        contentMode: SwiftUI.ContentMode,
        retryCount: Int,
        fadeDuration: TimeInterval,
        showsRetryAction: Bool,
        onImageLoaded: ((UIImage) -> Void)?,
        loadingPlaceholder: AnyView,
        failurePlaceholder: AnyView
    ) {
        self.url = resolvedURL
        self.cacheKey = Self.normalizedString(cacheKey)
        self.displaySize = Self.normalized(displaySize)
        self.contentMode = contentMode
        self.retryCount = max(0, retryCount)
        self.fadeDuration = max(0, fadeDuration)
        self.showsRetryAction = showsRetryAction
        self.onImageLoaded = onImageLoaded
        self.loadingPlaceholder = loadingPlaceholder
        self.failurePlaceholder = failurePlaceholder
    }

    private struct FeedBinding: Hashable {
        let key: String
        let processor: String
        let retry: UUID
    }

    @ViewBuilder
    var body: some View {
        if homeImageTransitionsDisabled, url != nil {
            AppFeedImageScope { scope in
                remoteImage(scope: scope)
            }
        } else {
            remoteImage(scope: PPImageIdentity.scope)
        }
    }

    @ViewBuilder
    private func remoteImage(scope: String) -> some View {
        if let resource = resource(scope: scope) {
            let imageProcessor = processor
            let base = KFImage(source: resource.convertToSource())
                .placeholder { loadingPlaceholder }
                .onFailureView { retryableFailurePlaceholder }
                .setProcessor(imageProcessor)
                .scaleFactor(UIScreen.main.scale)
                .originalCache(PPImageIdentity.diskOnlyOriginalCache)
                .cacheOriginalImage()
                .backgroundDecode()
                .loadDiskFileSynchronously(false)
                .retry(maxCount: retryCount, interval: .seconds(1))
                .fade(duration: reduceMotion || homeImageTransitionsDisabled ? 0 : fadeDuration)
                .cancelOnDisappear(true)
                .resizable()
                .interpolation(.high)

            // Kingfisher installs memory/disk hits before onSuccess fires.
            // Verify the active account again at the point of rendering.
            let image = homeImageTransitionsDisabled ? base.contentConfigure { rendered in
                AppFeedImageVisibility.content(rendered, scope: scope, placeholder: loadingPlaceholder)
            } : base

            // Home and Marketplace opt into the same feed policy. Preserve
            // application request modifiers and other surfaces' bindings.
            if homeImageTransitionsDisabled, image.options.requestModifier == nil {
                AppFeedImageBinding(
                    key: resource.cacheKey, processor: imageProcessor, scope: scope,
                    onImageLoaded: onImageLoaded, placeholder: loadingPlaceholder
                ) {
                    AppFeedRemoteImage(image: image, scope: scope, onImageLoaded: onImageLoaded)
                }
                .aspectRatio(contentMode: contentMode)
                .id(FeedBinding(key: resource.cacheKey, processor: imageProcessor.identifier, retry: retryID))
            } else {
                image.onSuccess { result in
                    guard PPImageIdentity.scope == scope else { return }
                    onImageLoaded?(result.image)
                }
                .aspectRatio(contentMode: contentMode)
                .id("\(resource.cacheKey)|\(retryID.uuidString)")
            }
        } else {
            failurePlaceholder
        }
    }

    private func resource(scope: String) -> KF.ImageResource? {
        guard let url else { return nil }
        _ = PPImageIdentity.configureCache
        return KF.ImageResource(
            downloadURL: url,
            cacheKey: PPImageIdentity.cacheKey(url, scope: scope)
        )
    }

    private var processor: any ImageProcessor {
        guard let displaySize else {
            return DefaultImageProcessor.default
        }
        return DownsamplingImageProcessor(size: displaySize)
    }

    @ViewBuilder
    private var retryableFailurePlaceholder: some View {
        if showsRetryAction {
            Button {
                retryID = UUID()
            } label: {
                failurePlaceholder
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                Text(NSLocalizedString("Retry", comment: "Retry loading image"))
            )
            .accessibilityHint(
                Text(
                    NSLocalizedString(
                        "load_error_retry",
                        comment: "Image loading retry hint"
                    )
                )
            )
        } else {
            failurePlaceholder
        }
    }

    private static var defaultLoadingPlaceholder: some View {
        PPPeekabooMedia(kind: .photo)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static var defaultFailurePlaceholder: some View {
        ZStack {
            Color(uiColor: .secondarySystemBackground)
            Image(systemName: "photo.badge.exclamationmark")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Color(uiColor: .tertiaryLabel))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static func normalized(_ url: URL?) -> URL? {
        guard let url else { return nil }
        guard let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return url
    }

    private static func normalizedURL(_ urlString: String?) -> URL? {
        guard let value = normalizedString(urlString),
              let url = URL(string: value) else {
            return nil
        }
        return normalized(url)
    }

    private static func normalizedString(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func normalized(_ size: CGSize?) -> CGSize? {
        guard let size, size.width > 0, size.height > 0 else {
            return nil
        }
        return size
    }
}

// Consult RAM once per binding, before Kingfisher creates its placeholder.
// A miss delegates to the existing loader for the lifetime of this binding.
private struct AppFeedImageBinding<Loader: View>: View {
    private final class InitialImage: ObservableObject {
        let image: UIImage?
        init(key: String, processor: any ImageProcessor, scope: String) {
            image = AppRemoteImagePipeline.memoryImage(key: key, processor: processor, scope: scope)
        }
    }

    @StateObject private var initial: InitialImage
    private let scope: String
    private let onImageLoaded: ((UIImage) -> Void)?
    private let placeholder: AnyView
    private let loader: () -> Loader

    init(key: String, processor: any ImageProcessor, scope: String,
         onImageLoaded: ((UIImage) -> Void)?, placeholder: AnyView, @ViewBuilder loader: @escaping () -> Loader) {
        _initial = StateObject(wrappedValue: InitialImage(key: key, processor: processor, scope: scope))
        self.scope = scope
        self.onImageLoaded = onImageLoaded
        self.placeholder = placeholder
        self.loader = loader
    }

    var body: some View {
        if scope != PPImageIdentity.scope {
            placeholder
        } else if let image = initial.image {
            Image(uiImage: image).resizable().interpolation(.high)
                .onAppear {
                    guard scope == PPImageIdentity.scope else { return }
                    onImageLoaded?(image)
                }
        } else {
            loader()
        }
    }
}

// One Firebase listener while feed images are mounted. Re-key existing
// SwiftUI bindings even when the backing URL is unchanged on sign-in/out.
@MainActor
final class AppFeedImageScopeObserver: ObservableObject {
    private static weak var active: AppFeedImageScopeObserver?
    static var shared: AppFeedImageScopeObserver {
        if let active { return active }
        let observer = AppFeedImageScopeObserver()
        active = observer
        return observer
    }

    @Published private(set) var scope = PPImageIdentity.scope
    private var handle: AuthStateDidChangeListenerHandle?

    private init() {
        // Firebase always delivers this callback on the main thread.
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            guard let self else { return }
            let current = PPImageIdentity.scope
            if current != self.scope { self.scope = current }
        }
    }

    deinit {
        if let handle { Auth.auth().removeStateDidChangeListener(handle) }
    }
}

struct AppFeedImageScope<Content: View>: View {
    @ObservedObject private var observer = AppFeedImageScopeObserver.shared
    let content: (String) -> Content

    var body: some View { content(observer.scope) }
}

private enum AppFeedImageVisibility {
    @MainActor
    static func content(_ image: Image, scope: String, placeholder: AnyView) -> AnyView {
        PPImageIdentity.scope == scope ? AnyView(image) : placeholder
    }
}

private enum AppImagePriority {
    // Kingfisher coalesces by URL. A visible subscriber can join an existing
    // low-priority prefetch. Promote that transfer without restarting it.
    static let visible: @Sendable (DownloadTask) -> Void = { download in
        guard let transfer = download.sessionTask?.task,
              transfer.priority == URLSessionTask.lowPriority else { return }
        transfer.priority = URLSessionTask.defaultPriority
    }
}

private struct AppFeedRemoteImage: View {
    let image: KFImage
    let scope: String
    let onImageLoaded: ((UIImage) -> Void)?
    @State private var owner = AppRemoteImageTask()

    var body: some View {
        let request = owner
        // onSuccess yields a fresh Kingfisher context for this binding.
        let configured = image.onSuccess { result in
            guard request.finish(), PPImageIdentity.scope == scope else { return }
            AppFeedImageTrace.completed(result.cacheType)
            onImageLoaded?(result.image)
        }.onFailure { _ in
            // Release the completed transfer while the retry affordance is visible.
            request.install(nil)
        }
        var options = configured.options
        // A zero-duration fade still schedules an animated update in Kingfisher.
        options.transition = .none
        options.asyncCacheTypeCheck = true
        options.requestModifier = AppImageDownloadGate(
            owner: request, scope: scope, onAccepted: AppImagePriority.visible
        )
        configured.options = options
        return configured
            .id(ObjectIdentifier(request))
            .onDisappear {
                // A cache probe may have no linked download to cancel yet.
                // Keep successful bindings warm across a navigation pop.
                guard request === owner, request.acceptsDownload else { return }
                request.cancel()
                owner = AppRemoteImageTask()
            }
    }
}

/// Shared imperative access for existing UIKit surfaces that consume the same
/// Kingfisher cache and request policy as ``AppRemoteImage``.
// State is lock protected because the cache probe and each retry can start
// on a different queue. Never cancel a Kingfisher task while holding the lock.
final class AppRemoteImageTask: @unchecked Sendable {
    private var task: DownloadTask?
    private let lock = NSLock()
    private var cancelled = false
    private var finished = false

    fileprivate var acceptsDownload: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !cancelled && !finished
    }

    fileprivate func install(_ download: DownloadTask?) {
        lock.lock()
        if cancelled || finished {
            let shouldCancel = cancelled
            lock.unlock()
            if shouldCancel { download?.cancel() }
            return
        }
        task = download
        lock.unlock()
    }

    fileprivate func finish() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !cancelled, !finished else { return false }
        finished = true
        task = nil
        return true
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let download = task
        task = nil
        lock.unlock()
        download?.cancel()
    }
}

// Kingfisher returns an unlinked handle during an async disk metadata check.
// Validate at the network boundary and retain the linked handle for every
// attempt, including original-cache fallback and delayed retries.
private struct AppImageDownloadGate: AsyncImageDownloadRequestModifier {
    let owner: AppRemoteImageTask
    let scope: String
    var onAccepted: (@Sendable (DownloadTask) -> Void)? = nil

    func modified(for request: URLRequest) async -> URLRequest? {
        owner.acceptsDownload && PPImageIdentity.scope == scope ? request : nil
    }

    var onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)? {
        { [owner, scope, onAccepted] download in
            guard PPImageIdentity.scope == scope else {
                download?.cancel()
                return
            }
            owner.install(download)
            if let download, owner.acceptsDownload { onAccepted?(download) }
        }
    }
}

enum AppRemoteImagePipeline {
    /// In-memory binding identity only. Do not log or persist this value.
    static var bindingScope: String { PPImageIdentity.scope }

    // Same account, exact URL (including version/query) and display processor
    // as load(). No disk probe, file read, decode, new cache or network task.
    static func cachedThumbnail(urlString: String?, displaySize: CGSize) -> UIImage? {
        guard let url = normalizedURL(urlString), displaySize.width.isFinite,
              displaySize.height.isFinite, displaySize.width > 0, displaySize.height > 0 else { return nil }
        let scope = PPImageIdentity.scope
        return memoryImage(key: PPImageIdentity.cacheKey(url, scope: scope),
                           processor: DownsamplingImageProcessor(size: displaySize), scope: scope)
    }

    fileprivate static func memoryImage(key: String, processor: any ImageProcessor, scope: String) -> UIImage? {
        let manager = KingfisherManager.shared
        // Never skip a custom refresh, transformer, target cache or auth policy.
        guard manager.defaultOptions.isEmpty, PPImageIdentity.scope == scope else { return nil }
        let image = manager.cache.retrieveImageInMemoryCache(forKey: key, options: [.processor(processor)])
        AppFeedImageTrace.probe(hit: image != nil)
        return image
    }

    @discardableResult
    static func load(
        urlString: String?,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        retryCount: Int = 2,
        isPrefetch: Bool = false,
        completion: @escaping (UIImage?) -> Void
    ) -> AppRemoteImageTask? {
        guard let url = normalizedURL(urlString) else {
            DispatchQueue.main.async {
                completion(nil)
            }
            return nil
        }

        _ = PPImageIdentity.configureCache
        let scope = PPImageIdentity.scope
        let resource = KF.ImageResource(
            downloadURL: url,
            cacheKey: PPImageIdentity.cacheKey(url, scope: scope)
        )
        var options: KingfisherOptionsInfo = [
            .scaleFactor(UIScreen.main.scale),
            .originalCache(PPImageIdentity.diskOnlyOriginalCache),
            .cacheOriginalImage,
            .backgroundDecode,
            .retryStrategy(
                DelayRetryStrategy(
                    maxRetryCount: max(0, retryCount),
                    retryInterval: .seconds(1)
                )
            )
        ]
        if isPrefetch { options.append(.downloadPriority(URLSessionTask.lowPriority)) }
        if let displaySize, displaySize.width > 0, displaySize.height > 0 {
            options.append(
                .processor(DownsamplingImageProcessor(size: displaySize))
            )
        }

        let request = AppRemoteImageTask()
        let manager = KingfisherManager.shared
        // Never override an application-supplied authentication modifier.
        let hasCustomModifier = manager.defaultOptions.contains {
            if case .requestModifier = $0 { return true }
            return false
        }
        if !hasCustomModifier {
            options.append(.asyncCacheTypeCheck)
            options.append(.requestModifier(AppImageDownloadGate(
                owner: request, scope: scope, onAccepted: isPrefetch ? nil : AppImagePriority.visible
            )))
        }
        let download = manager.retrieveImage(
            with: resource,
            options: options,
            downloadTaskUpdated: { task in
                if hasCustomModifier { request.install(task) }
            }
        ) { result in
            DispatchQueue.main.async {
                guard request.finish() else { return }
                // A scope change is a failed warm-up, never a delivery of
                // another user's image; allow the prefetch owner to release its slot.
                guard PPImageIdentity.scope == scope else {
                    if isPrefetch { completion(nil) }
                    return
                }
                let resolved = try? result.get()
                if isPrefetch { AppFeedImageTrace.prefetch(success: resolved != nil) }
                else { AppFeedImageTrace.completed(resolved?.cacheType) }
                completion(resolved?.image)
            }
        }
        if hasCustomModifier { request.install(download) }
        return request
    }

    private static func normalizedURL(_ value: String?) -> URL? {
        guard let value = normalized(value),
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return url
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !value.isEmpty else {
            return nil
        }
        return value
    }
}

// Instruments events carry no item, user, path, URL or image information.
// A probe is a cache lookup. A successful uncached completion may include
// processing from an original and is not proof of an HTTP transfer.
private enum AppFeedImageTrace {
    static let log = OSLog(subsystem: "com.purepets.ios", category: "FeedImage")

    static func probe(hit: Bool) {
        guard log.signpostsEnabled else { return }
        if hit { os_signpost(.event, log: log, name: "image.feed.memory_hit") }
        else { os_signpost(.event, log: log, name: "image.feed.memory_miss") }
    }

    static func completed(_ source: Kingfisher.CacheType?) {
        guard log.signpostsEnabled else { return }
        switch source {
        case .some(.memory): os_signpost(.event, log: log, name: "image.pipeline.memory")
        case .some(.disk): os_signpost(.event, log: log, name: "image.pipeline.disk")
        case .some(.none): os_signpost(.event, log: log, name: "image.pipeline.uncached")
        case nil: os_signpost(.event, log: log, name: "image.pipeline.failed")
        @unknown default: break
        }
    }

    static func prefetch(success: Bool) {
        guard log.signpostsEnabled else { return }
        if success { os_signpost(.event, log: log, name: "image.prefetch.ready") }
        else { os_signpost(.event, log: log, name: "image.prefetch.failed") }
    }
}
