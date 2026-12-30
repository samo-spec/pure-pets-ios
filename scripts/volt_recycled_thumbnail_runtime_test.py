"""Exercise the production iOS 16+ card binding in a host Swift interpreter.

Run from the Users iOS repository root. No app build, device, or network.
Only the UIKit surfaces, account, Kingfisher memory store, and asynchronous
transport are doubles. The binding, coordinator, and RAM lookup come from source.
"""
import hashlib
import subprocess
import unittest
from pathlib import Path


ROOT = Path.cwd() / "Pure Pets"
CARD = ROOT / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"
PIPELINE = ROOT / "Shared/Components/AppRemoteImage.swift"


def member(source, declaration):
    """Keep the complete Swift member through its matching indentation."""
    start = source.index("    " + declaration)
    return source[start:source.index("\n    }", start) + 6]


def fixture():
    card = CARD.read_text().split("private struct PPUniversalImageRepresentable:", 1)[1]
    pipeline = PIPELINE.read_text()
    identity = pipeline.split("private enum PPImageIdentity {", 1)[1]
    api = pipeline.split("enum AppRemoteImagePipeline {", 1)[1]
    body = "\n".join(member(card, name) for name in (
        "func updateUIView(", "static func dismantleUIView(", "final class Coordinator {"
    ))
    helpers = "\n".join(member(api, name) for name in (
        "static func cachedThumbnail(", "fileprivate static func memoryImage(",
        "private static func normalizedURL(", "private static func normalized("
    ))
    scope = "user:حساب"
    url = "https://img.example/p.jpg?v=1&token=a"
    # Independent reference for the application's stored key format.
    material = f"{len(scope.encode())}:{scope}{url}".encode()
    expected = "pp.image.v1." + hashlib.sha256(material).hexdigest()
    return (DOUBLES
            + "\nenum PPImageIdentity {\n"
            + member(identity, "static var scope: String") + "\n"
            + member(identity, "static func cacheKey(") + "\n}\n"
            + "enum AppRemoteImagePipeline {\n"
            + next(line for line in api.splitlines() if "static var bindingScope:" in line)
            + "\n" + helpers + "\n" + TRANSPORT + "}\n"
            + INPUTS + body + "\n}\n"
            + CASES.replace("__EXPECTED__", expected).replace("__URL__", url))


DOUBLES = r"""
import Foundation
import CoreGraphics
import CryptoKit

func expect(_ ok: Bool, _ message: String) {
    if !ok { print("FAIL: \(message)"); exit(1) }
}

struct User { let uid: String }
final class Auth {
    static let shared = Auth()
    static func auth() -> Auth { shared }
    var currentUser: User?
}

protocol ImageProcessor { var size: CGSize { get } }
struct DownsamplingImageProcessor: ImageProcessor { let size: CGSize }
enum Option { case processor(any ImageProcessor) }
enum AppFeedImageTrace {
    static var hits = 0, misses = 0
    static func probe(hit: Bool) {
        if hit { hits += 1 } else { misses += 1 }
    }
}
final class Memory {
    var entries: [(String, CGSize, UIImage)] = []
    var probes = 0
    func retrieveImageInMemoryCache(forKey key: String, options: [Option]) -> UIImage? {
        probes += 1
        guard options.count == 1, case let .processor(processor) = options[0] else { return nil }
        return entries.first { $0.0 == key && $0.1 == processor.size }?.2
    }
}
final class KingfisherManager {
    static let shared = KingfisherManager()
    let cache = Memory()
    var defaultOptions: [String] = []
}

final class UIImage { init(systemName: String = "thumbnail") {} }
enum UIAccessibility { static let isReduceMotionEnabled = false }
class UIView {
    enum Animation { case transitionCrossDissolve, allowAnimatedContent }
    static func performWithoutAnimation(_ action: () -> Void) { action() }
    static func transition(with view: UIView, duration: Double, options: [Animation],
                           animations: () -> Void) { animations() }
    var bounds = CGRect.zero
    var isHidden = false
    var alpha: CGFloat = 1
    func setNeedsLayout() {}
    func layoutIfNeeded() {}
}
class UIImageView: UIView {
    var writes: [UIImage?] = []
    var image: UIImage? { didSet { writes.append(image) } }
}
final class PPUniversalMirroredImageView: UIImageView {
    enum Mode { case scaleAspectFit, scaleAspectFill }
    var contentMode = Mode.scaleAspectFit
    var usesAspectFitContainment = true
    var adaptivePlaceholder: UIImage?
    var adaptiveProductMedia = false
    func configurePetFaceFocus(enabled: Bool, signature: String, placeholder: UIImage?) {}
}
class PPUniversalGradientView: UIView {}
final class PPUniversalMediaContainerView: PPUniversalGradientView {
    var topCornerRadius: CGFloat = 0
    var bottomCornerRadius: CGFloat = 0
    var backgroundImageView: UIImageView?
    var washView: UIView?
    var primaryImageView: PPUniversalMirroredImageView?
}
final class References {
    var imageContainer: PPUniversalGradientView?
    var imageView: PPUniversalMirroredImageView?
}
struct TypeSize { var isAccessibilitySize = false }
final class AppRemoteImageTask {
    var cancelled = false
    func cancel() { cancelled = true }
}
"""

TRANSPORT = r"""
    struct Request {
        let task: AppRemoteImageTask
        let size: CGSize
        let complete: (UIImage?) -> Void
    }
    static var loads: [Request] = []
    static func load(urlString: String?, cacheKey: String?, displaySize: CGSize,
                     isPrefetch: Bool, completion: @escaping (UIImage?) -> Void) -> AppRemoteImageTask? {
        let task = AppRemoteImageTask()
        loads.append(Request(task: task, size: displaySize, complete: completion))
        return task
    }
"""

INPUTS = r"""
struct Card {
    struct Context { let coordinator: Coordinator }
    let references = References()
    var signature = "product"
    var homeServiceImageIdentity: String?
    var imageURL: String?
    var cacheKey: String? = "catalog-identity"
    var placeholder: UIImage? = UIImage()
    var placeholderSystemImage = "box"
    let topCornerRadius: CGFloat = 5
    let bottomCornerRadius: CGFloat = 5
    let usesAspectFitContainment = true
    let contained = true
    let fillsEmptyAreaWithImageBackground = true
    let focusesPetFace = false
    var adaptiveProductMedia = true
    var imageLoader: ((UIImageView, String?, UIImage?, UIView) -> Void)?
    var isHomeFeedShelf = true
    var homeVerticalScrollActive = true
    var homeShelfCardOrdinal = 6
    var marketplaceThumbnailSize: CGSize?
    var dynamicTypeSize = TypeSize()
"""

CASES = r"""
typealias Pipeline = AppRemoteImagePipeline
let cache = KingfisherManager.shared.cache
let scope = User(uid: "حساب")
Auth.shared.currentUser = scope
let url = "__URL__"
let key = "__EXPECTED__"
let regular = CGSize(width: 240, height: 144)
let large = CGSize(width: 320, height: 144)
let warm = UIImage()
cache.entries = [(key, regular, warm)]
expect(Pipeline.cachedThumbnail(urlString: " \(url)\n", displaySize: regular) === warm,
       "exact normalized URL and account including UTF-8 byte length")
expect(Pipeline.cachedThumbnail(urlString: url + "b", displaySize: regular) == nil,
       "authorization query items must affect the cache key")
expect(Pipeline.cachedThumbnail(urlString: url, displaySize: large) == nil,
       "a different processor size must miss")
expect(AppFeedImageTrace.hits == 1 && AppFeedImageTrace.misses == 2, "one hit and two distinct misses")
let probes = cache.probes
expect(Pipeline.cachedThumbnail(urlString: url, displaySize: .zero) == nil &&
       Pipeline.cachedThumbnail(urlString: "file:///local", displaySize: regular) == nil &&
       cache.probes == probes, "invalid URL and size must not probe cache")
KingfisherManager.shared.defaultOptions = ["custom"]
expect(Pipeline.cachedThumbnail(urlString: url, displaySize: regular) == nil &&
       cache.probes == probes, "custom request policy must not be bypassed")
KingfisherManager.shared.defaultOptions = []

let container = PPUniversalMediaContainerView()
let view = PPUniversalMirroredImageView()
let background = UIImageView()
var context = Card.Context(coordinator: Card.Coordinator())
func attach() {
    context.coordinator.imageView = view
    context.coordinator.backgroundImageView = background
}
attach()
var card = Card(imageURL: url)
func render() { card.updateUIView(container, context: context) }
render()
expect(view.writes.count == 1 && view.image === warm && background.image === warm &&
       !context.coordinator.deferredForVerticalScroll && Pipeline.loads.isEmpty,
       "restored card 7 must bind synchronously on a fling, with no blank or request")
let hitProbes = cache.probes
card.homeVerticalScrollActive = false
card.signature = "changed label"
card.placeholder = UIImage()
render()
expect(view.writes.count == 1 && Pipeline.loads.isEmpty && cache.probes == hitProbes,
       "idle and appearance changes must not rebind a hot card")

card.dynamicTypeSize.isAccessibilitySize = true
render()
expect(view.image == nil && Pipeline.loads.count == 1 && Pipeline.loads[0].size == large,
       "accessibility needs a cold 320x144 variant")
let old = Pipeline.loads[0]
card.dynamicTypeSize.isAccessibilitySize = false
render()
old.complete(UIImage())
expect(old.task.cancelled && view.image === warm && Pipeline.loads.count == 1,
       "cancelled callback must not replace a rebound warm thumbnail")

card.homeVerticalScrollActive = true
card.imageURL = url + "b"
render()
expect(view.image == nil && context.coordinator.deferredForVerticalScroll && Pipeline.loads.count == 1,
       "a genuine offscreen miss defers cold work")
let lateWarm = UIImage()
cache.entries.append((PPImageIdentity.cacheKey(URL(string: card.imageURL!)!, scope: Pipeline.bindingScope),
                      regular, lateWarm))
card.homeVerticalScrollActive = false
render()
expect(view.image === lateWarm && !context.coordinator.deferredForVerticalScroll &&
       Pipeline.loads.count == 1, "prefetch completed during defer must win on idle")

Auth.shared.currentUser = nil
render()
expect(view.image == nil && Pipeline.loads.count == 2, "sign-out cannot reuse signed-in pixels")
let guest = Pipeline.loads[1]
Auth.shared.currentUser = scope
guest.complete(UIImage())
expect(view.image == nil, "old-account callback after auth switch must be ignored")
render()
expect(view.image === lateWarm && guest.task.cancelled, "returning to scoped RAM hit")

Card.dismantleUIView(container, coordinator: context.coordinator)
context = Card.Context(coordinator: Card.Coordinator())
attach()
view.writes.removeAll()
card.isHomeFeedShelf = false
card.imageURL = url
card.marketplaceThumbnailSize = regular
render()
expect(view.image === warm && view.writes.count == 1 && Pipeline.loads.count == 2,
       "new Marketplace binding shares a matching Home processor without a blank frame")
card.marketplaceThumbnailSize = large
render()
expect(Pipeline.loads.count == 3, "cold Marketplace binding must issue one load")
let departed = Pipeline.loads[2]
Card.dismantleUIView(container, coordinator: context.coordinator)
let before = view.writes.count
departed.complete(UIImage())
expect(departed.task.cancelled && view.writes.count == before, "teardown rejects late results")
print("PASS: recycled Home and Marketplace thumbnails")
"""


class RecycledThumbnailTests(unittest.TestCase):
    def test_production_binding(self):
        run = subprocess.run(["swift", "-"], input=fixture(), capture_output=True,
                             text=True, timeout=90)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn("PASS: recycled Home and Marketplace thumbnails", run.stdout)


if __name__ == "__main__":
    unittest.main()
