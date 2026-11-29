import Foundation

// Run with the production HomeScopedShelfCache.swift followed by this file on swift's stdin.
private var checks = 0
private func expect(_ value: Bool, _ description: String) {
    precondition(value, description)
    checks += 1
    print("PASS \(description)")
}
private enum ReadError: Error { case disconnected }
private var cache = HomeScopedShelfCache<[String]>()
private let catFood = HomeScopeKey(categoryID: 1, source: 3)
private let birdFood = HomeScopeKey(categoryID: 2, source: 3)
private let catAds = HomeScopeKey(categoryID: 1, source: 4)

private let first = cache.begin(catFood)!
expect(cache.begin(catFood) == nil, "Duplicate in-flight request coalesces")
private let bird = cache.begin(birdFood)!
private let ad = cache.begin(catAds)!
expect(cache.finish(birdFood, token: bird, result: .success(["bird"])), "Different category finishes independently")
expect(cache.finish(catAds, token: ad, result: .failure(ReadError.disconnected)), "Different source can fail independently")
expect(cache[catAds].failure != nil && cache[catAds].value == nil, "Failure is distinguishable from empty content")
expect(cache.begin(catAds) == nil, "Rebuilding a failed section does not start a retry loop")
cache.invalidate(catAds)
private let retried = cache.begin(catAds)!
expect(cache.finish(catAds, token: retried, result: .success([])), "Retry can return a genuine empty result")
expect(cache[catAds].value == [] && cache[catAds].failure == nil, "Successful empty remains a settled result")
cache.invalidate(catFood)
private let second = cache.begin(catFood)!
expect(!cache.finish(catFood, token: first, result: .success(["stale"])), "Late superseded success cannot replace a new request")
expect(cache.finish(catFood, token: second, result: .success(["correct"])), "Newest request publishes the correct scope")
cache.invalidateSettled(source: 3)
private let refreshing = cache.begin(catFood)!
expect(cache[catFood].value == ["correct"], "Refresh keeps the last good content visible")
cache.invalidateSettled(source: 3)
expect(cache.begin(catFood) == nil, "A global update coalesces with an in-flight scoped update")
expect(cache.finish(catFood, token: refreshing, result: .failure(ReadError.disconnected)), "Refresh error is recorded")
expect(cache[catFood].value == ["correct"] && cache[catFood].failure != nil, "Failed refresh retains prior values and a retry state")
expect(cache[birdFood].value == ["bird"] && cache[catAds].value == [], "A failure cannot change a sibling source or category")
expect(cache.begin(catAds) == nil, "Invalidating inventory leaves settled ads alone")
print("\(checks) scoped cache checks passed")
