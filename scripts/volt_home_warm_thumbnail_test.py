"""Run real Home image update methods against in-memory UIKit and pipeline doubles.
This tests binding order and cancellation, not native rendering or timing.
"""
from pathlib import Path
import subprocess

views = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views"
card = (views / "HomeUniversalCard.swift").read_text().split("struct HomePreparedProductImage:",1)[1].split("private struct HomeProductInformationHeightEnvironmentKey",1)[0]
hero = (views / "HomeHeroV2View.swift").read_text().split("private struct HomeHeroV2MainKindArtwork:",1)[1]
def update(source):
    return source[source.index("    func updateUIView("):source.index("    static func dismantleUIView(")]
coordinator = card[card.index("    final class Coordinator {"):card.index("\n}",card.index("    final class Coordinator {"))]
heroCoordinator = hero[hero.index("    final class Coordinator {"):hero.index("    func makeCoordinator(")]
fixture = r"""
import Foundation
import CoreGraphics
final class UIImage {
    enum Mode { case alwaysOriginal }
    init() {}
    init?(systemName: String) {}
    func withRenderingMode(_ mode: Mode) -> UIImage { self }
}
class UIView {
    static func performWithoutAnimation(_ action: () -> Void) { action() }
    var bounds = CGRect.zero
    func setNeedsLayout() {}
    func layoutIfNeeded() {}
}
class UIImageView: UIView {
    enum Color { case secondaryLabel }
    var tintColor = Color.secondaryLabel
    var writes = 0
    var image: UIImage? { didSet { writes += 1 } }
}
final class PPUniversalAdaptiveProductImageView: UIImageView { var adaptivePlaceholder: UIImage? }
final class AppRemoteImageTask {
    var cancelled = false
    func cancel() { cancelled = true }
}
enum AppRemoteImagePipeline {
    static var bindingScope = "a"
    static var hits = [String:UIImage]()
    static var probes = [CGSize]()
    static var loads = [(UIImage?)->Void]()
    static func cachedThumbnail(urlString: String?, displaySize: CGSize) -> UIImage? {
        probes.append(displaySize)
        return hits[bindingScope + (urlString ?? "")]
    }
    static func load(urlString: String?, cacheKey: String? = nil, displaySize: CGSize, isPrefetch: Bool = false,
                     completion: @escaping (UIImage?)->Void) -> AppRemoteImageTask? {
        loads.append(completion)
        return AppRemoteImageTask()
    }
}
struct Card {
    var url: String?
    var localImage: UIImage?
    var placeholder: UIImage?
    var isHomeFeedShelf = true
    var homeVerticalScrollActive = true
    var homeShelfCardOrdinal = 7
    class Context { let coordinator = Coordinator() }
""" + coordinator + "\n" + update(card) + r"""
}
struct Hero {
    var urlString: String
    var placeholder: UIImage?
    class Context { let coordinator = Coordinator() }
""" + heroCoordinator + update(hero) + r"""
}
typealias Pipeline = AppRemoteImagePipeline
let placeholder = UIImage(), cached = UIImage(), next = UIImage()
Pipeline.hits["aphoto"] = cached
let view = PPUniversalAdaptiveProductImageView(), ctx = Card.Context()
var card = Card(url: "photo", placeholder: placeholder)
card.updateUIView(view, context: ctx)
precondition(view.writes == 1 && view.image === cached && !ctx.coordinator.deferredForVerticalScroll)
precondition(Pipeline.probes == [CGSize(width:240,height:144)] && Pipeline.loads.isEmpty)
card.localImage = UIImage()
card.updateUIView(view, context: ctx)
precondition(view.writes == 1 && Pipeline.probes.count == 1)
card.url = "next"
card.updateUIView(view, context: ctx)
precondition(view.image == nil && ctx.coordinator.deferredForVerticalScroll && Pipeline.loads.isEmpty)
Pipeline.hits["anext"] = next
card.homeVerticalScrollActive = false
card.updateUIView(view, context: ctx)
precondition(view.image === next && !ctx.coordinator.deferredForVerticalScroll && Pipeline.loads.isEmpty)
Pipeline.bindingScope = "b"
card.updateUIView(view, context: ctx)
precondition(view.image == nil && Pipeline.loads.count == 1)
let pending = ctx.coordinator.task!
Pipeline.bindingScope = "a"
card.updateUIView(view, context: ctx)
Pipeline.loads[0](UIImage())
precondition(pending.cancelled && view.image === next)
card.url = nil
card.updateUIView(view, context: ctx)
precondition(view.image === card.localImage && Pipeline.loads.count == 1)

let heroView = UIImageView(), heroContext = Hero.Context()
heroContext.coordinator.imageView = heroView
var hero = Hero(urlString: "photo", placeholder: placeholder)
hero.updateUIView(heroView, context: heroContext)
precondition(heroView.writes == 1 && heroView.image === cached)
precondition(Pipeline.probes.last == CGSize(width:320,height:320) && Pipeline.loads.count == 1)
hero.urlString = "cold"
hero.updateUIView(heroView, context: heroContext)
precondition(heroView.image === placeholder && Pipeline.loads.count == 2)
let heroPending = heroContext.coordinator.task!
hero.urlString = "photo"
hero.updateUIView(heroView, context: heroContext)
Pipeline.loads[1](UIImage())
precondition(heroPending.cancelled && heroView.image === cached && heroView.writes == 3)
print("PASS Home warm binds, deferred cold miss, scope switch, local fallback, cancellation and stale delivery")
"""
subprocess.run(["swift","-"],input=fixture,text=True,check=True)

