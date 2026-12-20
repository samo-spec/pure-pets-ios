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
        let baseline = [20,15,17,16,0,5,9,1,2,7,18,19,6,4,10,21,12,11,13,22,14,8,23]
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
        // A guest has no private pets, but the published public hero remains.
        var guestHome = HomeViewState(config: HomeConfigModel(sections: [
            HomeConfigSection(id: 0, type: "hero", isVisible: true)
        ]))
        guestHome.pets = []
        guestHome.featuredOrder = nil
        guestHome.heroPages = [HomeHeroPage(kind: .other)]
        precondition(PPHomePresentationResolver.plan(for: guestHome).containsModule(rawID: 0),
                     "Guest marketplace hero must remain visible after private pets are removed")
        guestHome.config = HomeConfigModel(sections: [HomeConfigSection(id: 0, type: "hero", isVisible: false)])
        precondition(!PPHomePresentationResolver.plan(for: guestHome).containsModule(rawID: 0),
                     "Admin visibility still controls public hero")
        // Contextual route policy: no account-only recommendation to guests.
        let guest = HomeSmartShortcutPolicy.routes(signedIn: false, hasCart: true, hasActiveOrder: true, hasPet: true, hasLocation: false)
        precondition(guest.first == .search)
        precondition(!guest.contains(.cart) && !guest.contains(.trackOrder) && !guest.contains(.pets) && !guest.contains(.orders))
        let active = HomeSmartShortcutPolicy.routes(signedIn: true, hasCart: true, hasActiveOrder: true, hasPet: true, hasLocation: true)
        precondition(active.first == .trackOrder && active.contains(.cart) && active.contains(.care))
        let empty = HomeSmartShortcutPolicy.routes(signedIn: true, hasCart: false, hasActiveOrder: false, hasPet: false, hasLocation: false)
        precondition(empty.first == .pets && !empty.contains(.cart) && !empty.contains(.nearby))
        for result in [guest, active, empty] {
            precondition(result.count == 5 && Set(result).count == result.count)
        }
        let reminder = HomeSmartShortcutPolicy.routes(signedIn: true, hasCart: true, hasActiveOrder: false, hasPet: true, hasLocation: true, hasCareReminder: true)
        precondition(reminder.first == .care && reminder.contains(.cart))
        let delivery = HomeSmartShortcutPolicy.routes(signedIn: true, hasCart: true, hasActiveOrder: true, hasPet: true, hasLocation: true, hasCareReminder: true)
        precondition(delivery.first == .trackOrder)
        let browsing = HomeSmartShortcutPolicy.routes(signedIn: false, hasCart: false, hasActiveOrder: false, hasPet: false, hasLocation: true, hasMarketplaceContext: true)
        precondition(browsing.first == .search && browsing.contains(.shop))
        let offline = HomeSmartShortcutPolicy.routes(signedIn: true, hasCart: false, hasActiveOrder: false, hasPet: false, hasLocation: true, isOnline: false)
        precondition(!offline.contains(.nearby))
        var contexts = 0
        for mask in 0..<32 {
            let signedIn = mask & 1 != 0
            let cart = mask & 2 != 0
            let activeOrder = mask & 4 != 0
            let pet = mask & 8 != 0
            let location = mask & 16 != 0
            let routes = HomeSmartShortcutPolicy.routes(signedIn: signedIn, hasCart: cart, hasActiveOrder: activeOrder, hasPet: pet, hasLocation: location)
            precondition(routes.count == 5 && Set(routes).count == 5)
            precondition(routes == HomeSmartShortcutPolicy.routes(signedIn: signedIn, hasCart: cart, hasActiveOrder: activeOrder, hasPet: pet, hasLocation: location))
            precondition(!routes.contains(.nearby) || location)
            precondition(!routes.contains(.care) || (signedIn && pet))
            precondition(!routes.contains(.cart) || (signedIn && cart))
            precondition(!routes.contains(.trackOrder) || (signedIn && activeOrder))
            if !signedIn {
                precondition(routes.first == .search)
                precondition(!routes.contains(.pets) && !routes.contains(.orders))
            } else if activeOrder {
                precondition(routes.first == .trackOrder)
            } else if cart {
                precondition(routes.first == .cart)
            } else {
                precondition(routes.first == (pet ? .care : .pets))
            }
            contexts += 1
        }
        // Shop remains in Explore, even when the guest hero also offers shopping.
        // A preceding Services link still removes the redundant Services row.
        var launch = HomeViewState(config: HomeConfigModel(sections: [
            HomeConfigSection(id: 0, type: "hero", isVisible: true),
            HomeConfigSection(id: 1, type: "quick", isVisible: true)
        ]))
        launch.priorityActions = ["shop", "food", "vet", "pharmacy", "services"].map { HomePriorityAction(id: $0) }
        let launchPlan = PPHomePresentationResolver.plan(for: launch)
        let guestHero = HomeLivingCompanionPolicy.resolve(signedIn: false, hasPet: false, hasOrder: false,
            hasCart: false, reminder: nil, online: true)
        let exploreIDs = ["shop", "food", "vet", "pharmacy"]
        precondition(
            PPHomePresentationResolver.ecosystemLauncherActions(
                for: launch, plan: launchPlan,
                precedingHero: guestHero
            ).map(\.id) == exploreIDs)
        var partial = launch
        partial.priorityActions.removeAll { $0.id == "shop" }
        precondition(
            PPHomePresentationResolver.ecosystemLauncherActions(
                for: partial, plan: launchPlan,
                precedingHero: guestHero
            ).map(\.id) == ["food", "vet", "pharmacy"])
        let hidden = HomeViewState(
            config: HomeConfigModel(sections: [
                HomeConfigSection(id: 1, type: "quick", isVisible: false),
            ]))
        precondition(
            PPHomePresentationResolver.ecosystemLauncherActions(
                for: launch,
                plan: PPHomePresentationResolver.plan(for: hidden), precedingHero: guestHero
            ).isEmpty)
        precondition(
            PPHomePresentationResolver.ecosystemLauncherActions(for: launch, plan: launchPlan)
                .map(\.id) == launch.priorityActions.map(\.id))
        // Exhaustive decision surface combinations; stale private flags on a guest must never leak.
        var livingChecks = 0
        let timings: [HomeLivingReminderTiming?] = [nil, .upcoming, .datePassed]
        for mask in 0..<32 {
            for reminder in timings {
                let signedIn = mask & 1 != 0
                let pet = mask & 2 != 0
                let order = mask & 4 != 0
                let cart = mask & 8 != 0
                let online = mask & 16 != 0
                let plan = HomeLivingCompanionPolicy.resolve(signedIn: signedIn, hasPet: pet, hasOrder: order, hasCart: cart, reminder: reminder, online: online)
                let expected: HomeLivingCompanionAction = !online ? .retry : !signedIn ? .shop : order ? .trackOrder : pet && reminder != nil ? .care : cart ? .cart : pet ? .stores : .pets
                precondition(plan.primary == expected)
                precondition(
                    PPHomePresentationResolver.ecosystemLauncherActions(
                        for: launch, plan: launchPlan, precedingHero: plan
                    ).map(\.id) == exploreIDs)
                if online && !signedIn { precondition(plan.primary.shortcut == .shop) }
                let all = [plan.primary] + plan.activity + plan.discovery
                precondition(Set(all).count == all.count && plan.activity.count <= 2)
                let expectedDestinations: [HomeLivingCompanionAction] = expected == .stores
                    ? [.services, .careDirectory] : [.stores, .services, .careDirectory]
                precondition(plan.discovery.filter { $0 != .pets } == expectedDestinations)
                precondition(!plan.discovery.contains(.care))
                if !signedIn { precondition(!all.contains(.trackOrder) && !all.contains(.care) && !all.contains(.cart) && !all.contains(.pets)) }
                if signedIn && !pet { precondition(all.contains(.pets) && !all.contains(.care)) }
                if !online { precondition(plan.primary == .retry) }
                livingChecks += 1
            }
        }
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        for (offset, expected) in [(0.0, HomeLivingReminderTiming.upcoming), (172800.0, .upcoming), (-172800.0, .datePassed), (-1.0, .datePassed)] {
            precondition(HomeLivingReminderTiming.resolve(date: now.addingTimeInterval(offset), now: now) == expected)
            livingChecks += 1
        }
        for offset in [-172801.0, 172801.0] {
            precondition(HomeLivingReminderTiming.resolve(date: now.addingTimeInterval(offset), now: now) == nil)
            livingChecks += 1
        }
        print("PASS \(livingChecks) Living Companion action, privacy, reachability and reminder boundary cases")
        print("PASS \(checks) executable Swift ordering, visibility, identity, duplicate and unknown-ID cases; \(contexts) shortcut context combinations")
    }
}
