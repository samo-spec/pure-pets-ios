// Compiled together with the production PPHomePresentationPlan.swift.
// Minimal fixture types isolate its pure behavior from UIKit/Firebase.
import Foundation
enum HomeSectionID: String, Hashable { case currentOrder, buyAgain, recommendations, accessories, advertisements, food, medicines, nearbyAdvertisements, services }
struct HomeConfigSection { let id: Int; let type: String; let isVisible: Bool }
struct HomeConfigModel { let sections: [HomeConfigSection]; var pureLensVisible = true }
struct HomeHeroPage { enum Kind { case reminder, other }; let kind: Kind }
struct HomePriorityAction { let id: String }
struct HomeSectionModel { let id: Int; let kind: HomeSectionID }
struct HomeViewState {
    var config: HomeConfigModel
    var priorityActions = [HomePriorityAction(id: "pet")]
    var pets = [1]
    var heroPages = [HomeHeroPage(kind: .other)]
    var promotionPages = [HomeHeroPage(kind: .other)]
    var marketplaceHeroPage: HomeHeroPage? = HomeHeroPage(kind: .other)
    var featuredOrder: Int? = 1
    var categories = [1]
    var sections: [HomeSectionModel] = [7,18,19,6,10,21,12,11,14].map { HomeSectionModel(id: $0, kind: .accessories) }
}
@main struct HomePublishedOrderTests {
    static func main() {
        let baseline = [20,15,17,16,0,5,9,1,2,7,18,19,6,4,10,21,12,11,13,22,14,8]
        var checks = 0
        func verify(_ ids: [Int], hidden: Set<Int> = [], lens: Bool = true) {
            let rows = ids.map { HomeConfigSection(id: $0, type: "section-\($0)", isVisible: !hidden.contains($0)) }
            let state = HomeViewState(config: HomeConfigModel(sections: rows, pureLensVisible: lens))
            let plan = PPHomePresentationResolver.plan(for: state)
            var seen = Set<Int>()
            let expected = ids.filter { seen.insert($0).inserted && baseline.contains($0) && !hidden.contains($0) && (lens || $0 != 20) }
            let result = plan.publishedModulesInOrder(ids)
            precondition(result.map(\.rawID) == expected, "order mismatch \(ids)")
            precondition(result.allSatisfy { $0.type == "section-\($0.rawID)" })
            checks += 1
        }
        verify(baseline)
        verify(Array(baseline.reversed()))
        for i in 0..<baseline.count-1 {
            var reordered = baseline
            reordered.swapAt(i,i+1)
            verify(reordered)
            verify(reordered, hidden: [reordered[i]])
            reordered.swapAt(i,i+1)
            verify(reordered)
        }
        for id in baseline { verify(baseline, hidden: [id]) }
        verify(baseline, lens: false)
        verify([999] + baseline + [20, 8])
        verify([], hidden: [])
        print("PASS \(checks) executable Swift ordering, visibility, identity, duplicate and unknown-ID cases")
    }
}
