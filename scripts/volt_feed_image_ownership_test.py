"""Host-only exercise of the real feed image lifecycle with controllable transfer handles.
No app, device, network or disk cache is used. See also volt_home_marketplace_runtime_test.py.
"""
from pathlib import Path
import subprocess

source = (Path(__file__).resolve().parents[1] / "Pure Pets/Shared/Components/AppRemoteImage.swift").read_text()
card = (Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceCompatibilityCard.swift").read_text()
assert "AppFeedImageScope { scope in" in card and ".id(MediaIdentity(scope: scope," in card
assert "if let loaded, scope == AppRemoteImagePipeline.bindingScope" in card
assert "private struct AppFeedRemoteImage: View" in source
assert "if homeImageTransitionsDisabled, image.options.requestModifier == nil" in source
assert "processor: imageProcessor.identifier" in source
assert "onAccepted: isPrefetch ? nil : AppImagePriority.visible" in source
assert "if !hasCustomModifier" in source
assert "AppFeedImageScope { scope in" in source
assert "base.contentConfigure { rendered in" in source
assert "AppFeedImageVisibility.content(rendered, scope: scope, placeholder: loadingPlaceholder)" in source
observer = source[source.index("@MainActor\nfinal class AppFeedImageScopeObserver"):source.index("private enum AppImagePriority {")]
gate = source[source.index("final class AppRemoteImageTask:"):source.index("enum AppRemoteImagePipeline {")]
binding = source[source.index("private enum AppImagePriority {"):source.index("/// Shared imperative access")]
fixture = r"""
import Foundation
import Combine

enum PPImageIdentity { static var scope = "a" }
protocol AsyncImageDownloadRequestModifier: Sendable {
    func modified(for request: URLRequest) async -> URLRequest?
    var onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)? { get }
}
final class Transfer {
    var priority = URLSessionTask.lowPriority
}
final class Session {
    let task = Transfer()
}
final class DownloadTask {
    let sessionTask: Session?
    var cancelled = false
    init(_ session: Session = Session()) { sessionTask = session }
    func cancel() { cancelled = true }
}

// Capture the SwiftUI callbacks without relying on timing or an actual UI.
@MainActor protocol View {}
@propertyWrapper final class ObservedObject<Value> {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
typealias AuthStateDidChangeListenerHandle = NSObject
final class Auth {
    static let instance = Auth()
    static func auth() -> Auth { instance }
    var registrations = 0
    var callback: ((Auth, String?) -> Void)?
    func addStateDidChangeListener(_ listener: @escaping (Auth, String?) -> Void) -> NSObject {
        registrations += 1
        callback = listener
        return NSObject()
    }
    func removeStateDidChangeListener(_ handle: NSObject) {
        registrations -= 1
        callback = nil
    }
}
struct Image: View { let value: String }
struct AnyView: View {
    let value: String
    init(_ image: Image) { value = image.value }
}
@propertyWrapper final class State<Value> {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
struct UIImage {}
struct ResultImage { let image = UIImage(); let cacheType = 0 }
enum AppFeedImageTrace {
    static var accepted = 0
    static func completed(_ type: Int?) { accepted += 1 }
}
enum Transition { case none, fade }
struct Options {
    var transition = Transition.fade
    var asyncCacheTypeCheck = false
    var requestModifier: (any AsyncImageDownloadRequestModifier)?
}
final class KFImage: View {
    var options = Options()
    var success: ((ResultImage) -> Void)?
    var failure: ((Int) -> Void)?
    func onFailure(_ callback: @escaping (Int) -> Void) -> KFImage {
        failure = callback
        return self
    }
    var disappear: (() -> Void)?
    func onSuccess(_ callback: @escaping (ResultImage) -> Void) -> KFImage {
        let copy = KFImage()
        copy.options = options
        copy.success = callback
        return copy
    }
    func id(_ id: ObjectIdentifier) -> KFImage { self }
    func onDisappear(perform block: @escaping () -> Void) -> KFImage {
        disappear = block
        return self
    }
}
""" + gate + observer + binding + r"""
@MainActor func testScope() {
    let auth = Auth.auth()
    let first = AppFeedImageScope { Image(value: $0) }
    let second = AppFeedImageScope { Image(value: $0) }
    precondition(auth.registrations == 1)
    precondition((first.body as! Image).value == "a")
    let cached = Image(value: "user a photo")
    let loading = AnyView(Image(value: "loading"))
    precondition(AppFeedImageVisibility.content(cached, scope: "a", placeholder: loading).value == "user a photo")
    PPImageIdentity.scope = "b"
    // Old memory and disk results must remain hidden even before Firebase's callback runs.
    precondition(AppFeedImageVisibility.content(cached, scope: "a", placeholder: loading).value == "loading")
    auth.callback?(auth, "a")
    precondition((first.body as! Image).value == "b" && (second.body as! Image).value == "b")
    PPImageIdentity.scope = "guest"
    auth.callback?(auth, nil)
    precondition((first.body as! Image).value == "guest")
    precondition(auth.registrations == 1)
    PPImageIdentity.scope = "a"
}
@MainActor func testFeed() async {
    testScope()
    precondition(Auth.auth().registrations == 0)
    var deliveries = 0
    let base = KFImage()
    let cell = AppFeedRemoteImage(image: base, scope: "a", onImageLoaded: { _ in deliveries += 1 })
    let first = cell.body as! KFImage
    precondition(first.options.asyncCacheTypeCheck && !base.options.asyncCacheTypeCheck)
    precondition(first.options.transition == .none && base.options.transition == .fade)
    let failed = AppFeedRemoteImage(image: base, scope: "a", onImageLoaded: nil)
    let failedImage = failed.body as! KFImage
    weak var retained: DownloadTask?
    do {
        let task = DownloadTask()
        retained = task
        failedImage.options.requestModifier!.onDownloadTaskStarted?(task)
    }
    precondition(retained != nil)
    failedImage.failure!(1)
    precondition(retained == nil)
    let probe = first.options.requestModifier!
    let req = URLRequest(url: URL(string: "https://example.invalid/thumbnail")!)
    first.disappear!()
    let rejected = await probe.modified(for: req)
    precondition(rejected == nil)
    let late = DownloadTask()
    probe.onDownloadTaskStarted?(late)
    precondition(late.cancelled && late.sessionTask!.task.priority == URLSessionTask.lowPriority)
    first.success!(ResultImage())
    precondition(deliveries == 0)

    let second = cell.body as! KFImage
    let current = second.options.requestModifier!
    let accepted = await current.modified(for: req)
    precondition(accepted != nil)
    let session = Session()
    let warmup = DownloadTask(session)
    let prefetch = AppImageDownloadGate(owner: AppRemoteImageTask(), scope: "a")
    prefetch.onDownloadTaskStarted?(warmup)
    precondition(session.task.priority == URLSessionTask.lowPriority)
    let visible = DownloadTask(session)
    current.onDownloadTaskStarted?(visible)
    precondition(session.task.priority == URLSessionTask.defaultPriority)
    first.disappear!()
    precondition(!visible.cancelled)
    let retry = DownloadTask()
    retry.sessionTask!.task.priority = URLSessionTask.highPriority
    current.onDownloadTaskStarted?(retry)
    precondition(retry.sessionTask!.task.priority == URLSessionTask.highPriority)
    second.disappear!()
    precondition(retry.cancelled && !warmup.cancelled)
    second.success!(ResultImage())
    precondition(deliveries == 0)

    let third = cell.body as! KFImage
    PPImageIdentity.scope = "b"
    let crossed = DownloadTask()
    third.options.requestModifier!.onDownloadTaskStarted?(crossed)
    third.success!(ResultImage())
    precondition(crossed.cancelled && deliveries == 0)
    PPImageIdentity.scope = "a"
    let active = AppFeedRemoteImage(image: base, scope: "a", onImageLoaded: { _ in deliveries += 1 })
    let loaded = active.body as! KFImage
    loaded.success!(ResultImage())
    loaded.success!(ResultImage())
    precondition(AppFeedImageTrace.accepted == 1)
    loaded.disappear!()
    precondition(deliveries == 1)
}
await testFeed()
print("PASS shared auth observer, registration lifetime, warm hit render guard, sign-in/out, feed owner, async probe cancellation, rebind, late/retry, scope, shared priority and exactly-once completion")
"""
subprocess.run(["swift", "-"], input=fixture, text=True, check=True)
