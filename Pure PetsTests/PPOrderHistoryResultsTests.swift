import XCTest
@testable import Pure_Pets

@MainActor
final class PPOrderHistoryResultsTests: XCTestCase {
    private func product(_ id: String, _ time: TimeInterval, active: Bool = true) -> PPOrderHistoryItemDescriptor {
        let item = PPOrderHistoryItemDescriptor()
        item.identifier = id
        item.reference = "PP-" + id
        item.createdAt = Date(timeIntervalSince1970: time)
        item.searchIndex = item.reference + " Cat food"
        item.isActive = active
        item.filterKey = active ? "processing" : "delivered"
        return item
    }

    private func service(_ id: String, _ time: TimeInterval, _ status: String) throws -> PPServiceRequestItem {
        try XCTUnwrap(PPServiceRequestItem(dict: [
            "requestId": id, "updatedAtMs": time * 1000, "status": status,
            "serviceTitle": "Grooming", "providerName": "Care House",
            "petName": "لولو", "notes": "private instructions"
        ]))
    }

    private var completedRequest: [String: Any] {
        ["requestId": "request", "serviceId": "grooming", "status": "completed",
         "customerUid": "customer", "providerUid": "provider", "serverConfirmed": true,
         "serviceTitle": "Grooming", "providerName": "Care House", "petName": "لولو"]
    }

    func testCompletionReviewUsesTheServiceAndTheSignedInCustomer() throws {
        let item = try XCTUnwrap(PPServiceRequestItem(dict: completedRequest))
        let target = try XCTUnwrap(PPServiceCompletion(item, actorUID: "customer"))
        XCTAssertEqual(target.id, "request")
        XCTAssertEqual(target.serviceID, "grooming")
        XCTAssertEqual(target.providerUID, "provider")
        XCTAssertEqual(target.customerUID, "customer")
        XCTAssertEqual(target.pet, "لولو")
        XCTAssertNil(PPServiceCompletion(item, actorUID: nil))
        XCTAssertNil(PPServiceCompletion(item, actorUID: "other"))
    }

    func testCompletionReviewRequiresConfirmedStatusAndSafeIdentities() throws {
        let invalid: [[String: Any]] = [
            ["serverConfirmed": false], ["status": "in_progress"], ["status": "disputed"],
            ["status": "cancelled_by_customer"], ["providerUid": "customer"], ["providerUid": ""],
            ["serviceId": ""], ["requestId": "../request"], ["serviceId": "nested/doc"]
        ]
        for changes in invalid {
            let data = completedRequest.merging(changes) { _, new in new }
            let item = try XCTUnwrap(PPServiceRequestItem(dict: data))
            XCTAssertNil(PPServiceCompletion(item, actorUID: "customer"), "\(changes)")
        }
        let legacy = try XCTUnwrap(PPServiceRequestItem(dict: completedRequest.filter { $0.key != "serverConfirmed" }))
        XCTAssertNil(PPServiceCompletion(legacy, actorUID: "customer"))
    }

    func testCompletionReviewRechecksTheLiveRequestBeforeWriting() throws {
        let item = try XCTUnwrap(PPServiceRequestItem(dict: completedRequest))
        let target = try XCTUnwrap(PPServiceCompletion(item, actorUID: "customer"))
        let live = completedRequest.filter { $0.key != "serverConfirmed" }
        XCTAssertTrue(target.matches(live))
        XCTAssertFalse(target.matches(nil))
        for field in ["requestId", "serviceId", "providerUid", "customerUid", "status"] {
            var changed = live
            changed[field] = field == "status" ? "disputed" : "different"
            XCTAssertFalse(target.matches(changed), field)
            changed.removeValue(forKey: field)
            XCTAssertFalse(target.matches(changed), field)
        }
    }

    func testSameIDAcrossTypesPromotesBothOnceAndInterleavesRemainingHistory() throws {
        let orders = [product("closed", 50, active: false), product("shared", 40), product("older", 10)]
        let requests = try [service("shared", 45, "accepted"), service("done", 30, "completed"),
                            service("other", 20, "requested")]
        let result = PPOrderHistoryResults(products: orders.map(PPOrderHistoryItem.init),
                                           services: requests, search: "", scope: .all, status: "all")
        XCTAssertNil(result.hero)
        XCTAssertEqual(result.tracking.map(\.id), ["service:shared", "product:shared", "product:older"])
        XCTAssertEqual(result.remaining.map(\.id), ["product:closed", "service:done", "service:other"])
        XCTAssertEqual(result.count(for: .all), 6)
    }

    func testRunningOrdersChooseOneHeroOrAllTrackersAfterFiltering() throws {
        let products = [product("123", 30), product("456", 20), product("done", 12, active: false)]
        let services = try [service("work", 24, "in_progress"), service("reply", 17, "requested"),
                            service("review", 15, "disputed"), service("done", 10, "completed")]
        func result(_ scope: PPOrderHistoryScope, _ query: String = "", _ status: String = "all") -> PPOrderHistoryResults {
            PPOrderHistoryResults(products: products.map(PPOrderHistoryItem.init), services: services,
                                  search: query, scope: scope, status: status)
        }

        XCTAssertEqual(result(.all).tracking.map(\.id), ["service:work", "product:123", "product:456"])
        XCTAssertNil(result(.all).hero)
        XCTAssertNil(result(.products).hero)
        XCTAssertEqual(result(.products).tracking.count, 2)
        XCTAssertEqual(result(.services).hero?.id, "service:work")
        XCTAssertEqual(result(.services).remaining.map(\.id), ["service:reply", "service:review", "service:done"])
        XCTAssertEqual(result(.all, "٤٥٦").hero?.id, "product:456")
        XCTAssertNil(result(.services, "", "requested").hero)
        XCTAssertNil(result(.services, "", "disputed").hero)
        XCTAssertNil(result(.products, "", "delivered").hero)
        XCTAssertTrue(result(.all, "missing").tracking.isEmpty)
    }

    func testTwoActiveServicesCollapseToOneThenNoneAsStatusesChange() throws {
        func result(_ a: String, _ b: String) throws -> PPOrderHistoryResults {
            let services = try [service("a", 5, a), service("b", 4, b)]
            return PPOrderHistoryResults(products: [], services: services, search: "", scope: .all, status: "all")
        }
        let running = try result("in_progress", "accepted")
        XCTAssertEqual(running.tracking.map(\.id), ["service:a", "service:b"])
        XCTAssertNil(running.hero)
        XCTAssertTrue(running.remaining.isEmpty)
        XCTAssertEqual(try result("completed", "accepted").hero?.id, "service:b")
        let done = try result("completed", "cancelled_by_customer")
        XCTAssertNil(done.hero)
        XCTAssertTrue(done.tracking.isEmpty)
        XCTAssertEqual(done.remaining.count, 2)
    }

    @available(iOS 17.0, *)
    func testNextStepUsesTheCustomerStatusAndDoesNotAdvanceExceptions() throws {
        let descriptor = product("order", 4)
        descriptor.statusKey = "ready_for_delivery"
        let progress = try XCTUnwrap(PPOrderHistoryProgress(.product(PPOrderHistoryItem(descriptor))))
        XCTAssertEqual(progress.step, 1)
        XCTAssertEqual(progress.nextKey, "order_history_next_dispatch")
        descriptor.statusKey = "on_the_way"
        XCTAssertEqual(PPOrderHistoryProgress(.product(PPOrderHistoryItem(descriptor)))?.step, 2)
        for status in ["checkout_card_payment_pending", "partial_delivery", "unknown", "delivery_failed"] {
            descriptor.statusKey = status
            XCTAssertNil(PPOrderHistoryProgress(.product(PPOrderHistoryItem(descriptor))), status)
        }
        let care = try service("g", 2, "in_progress")
        XCTAssertEqual(PPOrderHistoryProgress(.service(care))?.nextKey, "order_history_next_completion")
        XCTAssertNil(PPOrderHistoryProgress(.service(try service("g", 3, "disputed"))))
    }

    func testGroomingArtRequiresKnownCategoryOrExactLegacyLabel() throws {
        func symbol(_ title: String, category: String = "") throws -> String {
            try XCTUnwrap(PPServiceRequestItem(dict: [
                "requestId": "r", "serviceTitle": title, "serviceCategory": category
            ])).historySymbol
        }
        XCTAssertEqual(try symbol("العناية بالمظهر"), "scissors")
        XCTAssertEqual(try symbol("Grooming"), "scissors")
        XCTAssertEqual(try symbol("Grooming", category: "walking"), "pawprint")
        XCTAssertEqual(try symbol("Grooming consultation"), "pawprint")
        XCTAssertEqual(try symbol("Custom", category: "medicated care"), "drop")
    }

    func testOnlyClosedRecordsDoNotCreateAnActiveTracker() throws {
        let closed = ["completed", "declined", "cancelled_by_customer", "cancelled_by_provider",
                      "cancelled_by_admin", "unknown"]
        let requests = try closed.map { try service($0, 1, $0) }
        let result = PPOrderHistoryResults(products: [PPOrderHistoryItem(product("1", 10, active: false))],
                                           services: requests, search: "", scope: .all, status: "all")
        XCTAssertTrue(result.tracking.isEmpty)
        XCTAssertEqual(result.remaining.count, 7)
        XCTAssertNil(try service("review", 2, "disputed").trackingStep)
    }

    func testSearchUnderstandsArabicDigitsPetAndBusinessButExcludesPrivateInstructions() throws {
        let request = try service("a", 2, "in_progress")
        let item = PPOrderHistoryItem(product("123", 1))
        func matches(_ query: String) -> [String] {
            PPOrderHistoryResults(products: [item], services: [request], search: query,
                                  scope: .all, status: "all").tracking.map(\.id)
        }
        XCTAssertEqual(matches("pp-١٢٣"), ["product:123"])
        XCTAssertEqual(matches("لولو"), ["service:a"])
        XCTAssertEqual(matches("care house"), ["service:a"])
        XCTAssertTrue(matches("private instructions").isEmpty)
    }

    func testServiceStatusFilterKeepsQuoteOutOfProductTotal() throws {
        let store = PPOrderHistorySurfaceStore()
        let descriptor = PPOrderHistorySnapshotDescriptor()
        descriptor.customerUID = "customer"
        descriptor.items = [product("1", 2)]
        descriptor.totalSpentText = "80 QAR"
        store.apply(descriptor)
        let quoted = try XCTUnwrap(PPServiceRequestItem(dict: [
            "requestId": "2", "status": "accepted", "quotedPrice": 150,
            "currency": "QAR", "serviceCategory": "grooming"
        ]))
        store.services = PPOrderServiceHistory(items: [quoted, try service("3", 1, "completed")], isLoading: false)
        store.select(.services, status: "accepted")
        XCTAssertEqual(store.results.tracking.map(\.id), ["service:2"])
        XCTAssertTrue(store.results.remaining.isEmpty)
        XCTAssertEqual(store.results.count(for: .all), 3)
        XCTAssertEqual(quoted.historySymbol, "scissors")
        XCTAssertFalse(quoted.price.isEmpty)
        XCTAssertEqual(store.snapshot.totalSpentText, "80 QAR")
    }

    func testAccountChangeClearsPreviousRequestsSearchAndFilter() throws {
        let store = PPOrderHistorySurfaceStore()
        let descriptor = PPOrderHistorySnapshotDescriptor()
        descriptor.customerUID = "first"
        descriptor.items = [product("1", 1)]
        store.apply(descriptor)
        store.services = PPOrderServiceHistory(items: [try service("2", 2, "requested")], isLoading: false)
        store.searchText = "لولو"
        store.select(.services, status: "requested")
        store.apply(descriptor)
        XCTAssertTrue(store.results.tracking.isEmpty)
        XCTAssertEqual(store.results.remaining.map(\.id), ["service:2"])
        XCTAssertEqual(store.selectedFilterID, "requested")
        XCTAssertEqual(store.searchText, "لولو")
        let next = PPOrderHistorySnapshotDescriptor()
        next.customerUID = "second"
        store.apply(next)
        XCTAssertTrue(store.services.items.isEmpty)
        XCTAssertEqual(store.results.count(for: .all), 0)
        XCTAssertEqual(store.scope, .all)
        XCTAssertFalse(store.hasActiveQuery)
    }
}
