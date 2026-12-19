#!/usr/bin/env python3
"""Exercise the production record/projection/masonry logic in a host Swift harness.

This is not an iOS application build or a device scroll benchmark.
"""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "Pure Pets/MainApp/Accessories/AccessFiles/PPSellerProfileSwiftUI.swift").read_text()
record_types = source[source.index("struct PPSellerProfileCatalogRecord:"):source.index("@MainActor\nfinal class PPSellerProfileStore:")]
projection = source[source.index("private final class PPSellerProfileCatalogProjection"):source.index("/// Like Data View, lazy cards")]
fixtures = r'''
import Foundation
final class PetAccessory {
    let accessoryID: String
    let name: String
    init(_ id: String, _ name: String) { accessoryID = id; self.name = name }
}
final class PPUniversalCellViewModel {
    let modelObject: Any
    init(_ model: Any) { modelObject = model }
}
enum PPMarketplaceContentGeometry { static let mosaicLineSpacing: CGFloat = 12 }
'''
checks = r'''
private let partition = PPSellerProfilePinterestPartition()
private let projection = PPSellerProfileCatalogProjection()
let models = (0..<1000).map { PPUniversalCellViewModel(PetAccessory(String($0), $0 % 2 == 0 ? "طعام قطط" : "Dog Food")) }
let initial = PPSellerProfileCatalogSnapshot(models: models + [models[0], PPUniversalCellViewModel(PetAccessory("", "invalid")), PPUniversalCellViewModel("invalid")])
precondition(initial.records.count == 1000, "invalid and duplicate IDs must be excluded")
precondition(initial.records[5].viewModel === models[5])
let arabic = projection.records(in: initial, query: "قطط", locale: Locale(identifier: "ar"))
precondition(arabic.count == 500 && arabic.first?.id == "0")
let english = projection.records(in: initial, query: "dog FOOD", locale: Locale(identifier: "en"))
precondition(english.count == 500 && english.first?.id == "1")
precondition(projection.records(in: initial, query: "missing", locale: Locale(identifier: "en")).isEmpty)
let all = projection.records(in: initial, query: "", locale: Locale(identifier: "en"))
precondition(all.count == 1000)
var calls = 0
private func pack(_ snapshot: PPSellerProfileCatalogSnapshot, records: [PPSellerProfileCatalogRecord]? = nil, width: CGFloat = 170, context: String = "all", count: Int = 2) -> [[PPSellerProfilePinterestItem]] {
    partition.columns(records: records ?? snapshot.records, revision: snapshot.revision, count: count, width: width, context: context) { record in
        calls += 1
        return 280 + CGFloat(Int(record.id)! % 4) * 25
    }
}
private func ids(_ columns: [[PPSellerProfilePinterestItem]]) -> [[String]] { columns.map { $0.map(\.id) } }
private let first = pack(initial)
precondition(calls == 1000)
for _ in 0..<500 { precondition(ids(pack(initial)) == ids(first)) }
precondition(calls == 1000, "unchanged grid must not remeasure or repartition")
let appended = PPSellerProfileCatalogSnapshot(models: models + [PPUniversalCellViewModel(PetAccessory("1000", "New cat food"))])
private let extended = pack(appended)
precondition(extended.flatMap { $0 }.count == 1001)
for col in first.indices { precondition(Array(ids(extended)[col].prefix(first[col].count)) == ids(first)[col]) }
var updated = models
updated[0] = PPUniversalCellViewModel(PetAccessory("0", "Updated"))
let replacement = PPSellerProfileCatalogSnapshot(models: updated)
private let replaced = pack(replacement)
precondition(replaced.flatMap { $0 }.first { $0.id == "0" }!.record.viewModel === updated[0])
let filtered = projection.records(in: replacement, query: "dog", locale: Locale(identifier: "en"))
private let filteredColumns = pack(replacement, records: filtered, context: "dog")
precondition(filteredColumns.flatMap{$0}.count == 500)
for entry in filteredColumns.flatMap({$0}) { precondition(filtered[entry.sourceIndex].id == entry.id) }
private let resized = pack(replacement, width: 220, count: 3)
precondition(resized.count == 3 && resized.flatMap{$0}.count == 1000)
precondition(pack(PPSellerProfileCatalogSnapshot(), context: "empty").allSatisfy{$0.isEmpty})
print("PASS 1000 stable records; 500 repeated layouts without remeasurement; append, refresh, search, RTL text, resize, empty and duplicate cases")
'''
with tempfile.TemporaryDirectory() as tmp:
    swift = Path(tmp) / "main.swift"
    swift.write_text(fixtures + record_types + projection + checks)
    binary = Path(tmp) / "test"
    subprocess.run(["swiftc", str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
