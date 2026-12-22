import FirebaseCore
import FirebaseStorage
import Foundation
import ImageIO
import Kingfisher
import UIKit

/// Numeric MainKinds IDs are stable across languages. The two rabbit records
/// and the two bird species intentionally have independent Storage objects.
enum HomeHeroPetArt: Int, CaseIterable, Sendable {
    case bird = 1
    case camel = 2
    case horse = 3
    case sheep = 4
    case cat = 5
    case dog = 6
    case fish = 7
    case lopRabbit = 8
    case monkey = 9
    case gazelle = 10
    case falcon = 11
    case rabbit = 12
    case hamster = 13
    case sugarGlider = 14
    case turtle = 15

    // Display only. The All category has no MainKinds ID.
    static let allCategoriesPortrait: HomeHeroPetArt = .dog

    private var name: String {
        switch self {
        case .bird: return "Bird"
        case .camel: return "Camel"
        case .horse: return "Horse"
        case .sheep: return "Sheep"
        case .cat: return "Cat"
        case .dog: return "Dog"
        case .fish: return "Fish"
        case .lopRabbit: return "LopRabbit"
        case .monkey: return "Monkey"
        case .gazelle: return "Gazelle"
        case .falcon: return "Falcon"
        case .rabbit: return "Rabbit"
        case .hamster: return "Hamster"
        case .sugarGlider: return "SugarGlider"
        case .turtle: return "Turtle"
        }
    }

    var fallbackAsset: String { "homeHero" + name }

    var storagePath: String {
        let prefix = rawValue < 10 ? "0" : ""
        return "AppData/Portraits/\(prefix)\(rawValue)-\(name).png"
    }
}

/// These are public catalog illustrations only. Never accept a profile URL,
/// a customer photo, or a server-supplied path in this shared cache.
actor HomeHeroPortraitStore {
    static let shared = HomeHeroPortraitStore()

    private static let bucket = "pure-pets-49199.firebasestorage.app"
    private static let maximumBytes: Int64 = 4 * 1024 * 1024
    private static let recheckInterval: TimeInterval = 6 * 60 * 60
    private var pending: [HomeHeroPetArt: Task<UIImage?, Never>] = [:]
    private var retryAfter: [HomeHeroPetArt: Date] = [:]

    // Isolate public art from account-specific URL caches and keep a bounded
    // set of decoded thumbnails. Kingfisher handles memory-pressure eviction.
    private lazy var cache: ImageCache = {
        let cache = ImageCache(name: "pp-home-portraits-v1")
        cache.memoryStorage.config.totalCostLimit = 12 * 1024 * 1024
        cache.diskStorage.config.sizeLimit = 20 * 1024 * 1024
        cache.diskStorage.config.expiration = .days(30)
        return cache
    }()

    private init() {}

    func cached(_ art: HomeHeroPetArt) async -> UIImage? {
        let result = try? await cache.retrieveImage(forKey: art.storagePath, options: [.backgroundDecode])
        return result?.image
    }

    /// A visible hero displays its cached portrait immediately. A stale entry
    /// stays usable while we check the object generation and during any error.
    func refreshed(_ art: HomeHeroPetArt, cached: UIImage?) async -> UIImage? {
        if let request = pending[art] { return await request.value }
        if let retry = retryAfter[art], retry > Date() { return nil }

        // Another hero may have finished the same load during the view's debounce.
        let current = cache.retrieveImageInMemoryCache(forKey: art.storagePath) ?? cached
        let stampKey = "pp.home.portrait.v1." + art.storagePath
        let stamp = UserDefaults.standard.dictionary(forKey: stampKey)
        if current != nil, let checked = stamp?["checked"] as? Date,
            (0..<Self.recheckInterval).contains(Date().timeIntervalSince(checked))
        {
            return current === cached ? nil : current
        }

        let generation = stamp?["generation"] as? String
        let request = Task<UIImage?, Never> {
            do {
                return try await self.fetch(art, cached: current, generation: generation, stampKey: stampKey)
            } catch {
                // No replacement on failure. Avoid repeatedly hitting a missing
                // or temporarily inaccessible image while Home rebinds.
                self.retryAfter[art] = Date().addingTimeInterval(30)
                return nil
            }
        }
        pending[art] = request
        defer { pending[art] = nil }
        return await request.value
    }

    private func fetch(
        _ art: HomeHeroPetArt, cached: UIImage?, generation: String?, stampKey: String
    ) async throws -> UIImage {
        guard let app = FirebaseApp.app(), app.options.projectID == "pure-pets-49199" else {
            throw URLError(.resourceUnavailable)
        }
        let storage = Storage.storage(app: app, url: "gs://" + Self.bucket)
        let ref = storage.reference(withPath: art.storagePath)
        let metadata = try await ref.getMetadata()
        guard metadata.contentType == "image/png", metadata.generation > 0,
            metadata.size > 0, metadata.size <= Self.maximumBytes
        else {
            throw URLError(.badServerResponse)
        }

        let version = String(metadata.generation)
        let image: UIImage
        if let cached, version == generation {
            image = cached
        } else {
            let data = try await ref.data(maxSize: Self.maximumBytes)
            guard Int64(data.count) == metadata.size, let decoded = Self.thumbnail(data) else {
                throw URLError(.cannotDecodeContentData)
            }
            image = decoded
            do {
                try await cache.store(
                    image, forKey: art.storagePath, cacheSerializer: FormatIndicatedCacheSerializer.png)
            } catch {
                // Still present this successful download if persistent storage
                // is full. Never mark an older disk entry as freshly verified.
                UserDefaults.standard.removeObject(forKey: stampKey)
                retryAfter[art] = Date().addingTimeInterval(60)
                return image
            }
        }
        retryAfter[art] = nil
        UserDefaults.standard.set(["generation": version, "checked": Date()] as [String: Any], forKey: stampKey)
        return image
    }

    /// Decode a single bounded PNG off the main actor. 432 pixels covers the
    /// widest 139 pt illustration on a 3x display, including the larger macaw.
    private static func thumbnail(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let type = CGImageSourceGetType(source), type as String == "public.png",
            CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            (1...4096).contains(width), (1...4096).contains(height)
        else { return nil }
        let settings: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 432,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, settings as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
