import SwiftUI
import UIKit
import Kingfisher
import CryptoKit
import FirebaseAuth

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

    @ViewBuilder
    var body: some View {
        let scope = PPImageIdentity.scope
        if let resource = resource(scope: scope) {
            KFImage(source: resource.convertToSource())
                .placeholder { loadingPlaceholder }
                .onFailureView { retryableFailurePlaceholder }
                .setProcessor(processor)
                .scaleFactor(UIScreen.main.scale)
                .originalCache(PPImageIdentity.diskOnlyOriginalCache)
                .cacheOriginalImage()
                .backgroundDecode()
                .loadDiskFileSynchronously(false)
                .retry(maxCount: retryCount, interval: .seconds(1))
                .fade(duration: reduceMotion || homeImageTransitionsDisabled ? 0 : fadeDuration)
                .cancelOnDisappear(true)
                .onSuccess { result in
                    guard PPImageIdentity.scope == scope else { return }
                    onImageLoaded?(result.image)
                }
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: contentMode)
                .id("\(resource.cacheKey)|\(retryID.uuidString)")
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

/// Shared imperative access for existing UIKit surfaces that consume the same
/// Kingfisher cache and request policy as ``AppRemoteImage``.
final class AppRemoteImageTask {
    private var task: DownloadTask?
    private let lock = NSLock()
    private var cancelled = false
    private var finished = false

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

enum AppRemoteImagePipeline {
    /// In-memory binding identity only. Do not log or persist this value.
    static var bindingScope: String { PPImageIdentity.scope }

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
            .loadDiskFileSynchronously(false),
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
        let download = KingfisherManager.shared.retrieveImage(
            with: resource,
            options: options
        ) { result in
            DispatchQueue.main.async {
                guard request.finish() else { return }
                // A scope change is a failed warm-up, never a delivery of
                // another user's image; allow the prefetch owner to release its slot.
                guard PPImageIdentity.scope == scope else {
                    if isPrefetch { completion(nil) }
                    return
                }
                completion(try? result.get().image)
            }
        }
        request.install(download)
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
