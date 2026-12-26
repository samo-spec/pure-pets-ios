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

    func testSameIDAcrossTypesPromotesBothOnceAndInterleavesRemainingHistory() throws {
        let orders = [product("closed", 50, active: false), product("shared", 40), product("older", 10)]
        let requests = try [service("shared", 45, "accepted"), service("done", 30, "completed"),
                            service("other", 20, "requested")]
        let result = PPOrderHistoryResults(products: orders.map(PPOrderHistoryItem.init),
                                           services: requests, search: "", scope: .all, status: "all")
        XCTAssertEqual(result.tracking.map(\.id), ["service:shared", "product:shared"])
        XCTAssertEqual(result.remaining.map(\.id), ["product:closed", "service:done", "service:other", "product:older"])
        XCTAssertEqual(result.count(for: .all), 6)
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
        XCTAssertEqual(store.results.tracking.map(\.id), ["service:2"])
        let next = PPOrderHistorySnapshotDescriptor()
        next.customerUID = "second"
        store.apply(next)
        XCTAssertTrue(store.services.items.isEmpty)
        XCTAssertEqual(store.results.count(for: .all), 0)
        XCTAssertEqual(store.scope, .all)
        XCTAssertFalse(store.hasActiveQuery)
    }
}
