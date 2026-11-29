import Foundation

/// One category and one data source can load, fail and retry independently.
struct HomeScopeKey: Hashable {
    let categoryID: Int
    let source: Int
}

struct HomeScopedShelfCache<Value> {
    struct Entry {
        var value: Value?
        var failure: String?
        var request: UUID?
        var needsRefresh = true
    }

    private var entries: [HomeScopeKey: Entry] = [:]

    subscript(key: HomeScopeKey) -> Entry { entries[key] ?? Entry() }

    mutating func begin(_ key: HomeScopeKey) -> UUID? {
        var entry = self[key]
        guard entry.needsRefresh, entry.request == nil else { return nil }
        let token = UUID()
        entry.request = token
        entry.failure = nil
        entry.needsRefresh = false
        entries[key] = entry
        return token
    }

    /// A retry supersedes an older response while retaining the last good value.
    mutating func invalidate(_ key: HomeScopeKey) {
        var entry = self[key]
        entry.needsRefresh = true
        entry.request = nil
        entry.failure = nil
        entries[key] = entry
    }

    mutating func invalidateSettled(source: Int) {
        for key in Array(entries.keys) where key.source == source && self[key].request == nil {
            invalidate(key)
        }
    }

    @discardableResult
    mutating func finish(_ key: HomeScopeKey, token: UUID, result: Result<Value, Error>) -> Bool {
        var entry = self[key]
        guard entry.request == token else { return false }
        entry.request = nil
        switch result {
        case let .success(value): entry.value = value
        case let .failure(error): entry.failure = error.localizedDescription
        }
        entries[key] = entry
        return true
    }
}
