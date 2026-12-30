#!/usr/bin/env python3
"""Compile the actual production masonry partition with lightweight fixtures."""
from pathlib import Path
import tempfile, subprocess
root=Path(__file__).resolve().parents[1]
source=(root/'Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewScreen.swift').read_text()
start=source.index('@available(iOS 15.0, *)\nprivate struct PPMarketplacePinterestItem')
production=source[start:]
fixtures=r'''
import Foundation
final class TestModel {}
struct PPMarketplaceItemRecord { let id: String; let viewModel: TestModel }
enum PPMarketplaceContentGeometry { static let mosaicLineSpacing: CGFloat = 12 }
'''
checks=r'''
let partition = PPMarketplacePinterestPartition()
let rows = (0..<250).map { PPMarketplaceItemRecord(id: String($0), viewModel: TestModel()) }
var calls = 0
let firstRevision = UUID()
func pack(_ records: [PPMarketplaceItemRecord], revision: UUID = UUID(), width: CGFloat = 170, context: String = "all", count: Int = 2) -> [[PPMarketplacePinterestItem]] {
    partition.columns(records: records, revision: revision, count: count, width: width, context: context) { record in
        calls += 1
        return 280 + CGFloat(Int(record.id)! % 4) * 25
    }
}
func ids(_ result: [[PPMarketplacePinterestItem]]) -> [[String]] { result.map { $0.map(\.id) } }
let first = pack(rows, revision: firstRevision)
precondition(calls == 250)
for _ in 0..<500 { precondition(ids(pack(rows, revision: firstRevision)) == ids(first)) }
precondition(calls == 250, "unchanged feed must not measure/repack cards")
let extended = rows + [PPMarketplaceItemRecord(id:"250", viewModel:TestModel())]
let appended = pack(extended)
precondition(appended.flatMap{$0}.count == 251)
for col in first.indices { precondition(Array(ids(appended)[col].prefix(first[col].count)) == ids(first)[col]) }
var updated = extended
updated[0] = PPMarketplaceItemRecord(id:"0", viewModel:TestModel())
let replaced = pack(updated)
precondition(replaced.flatMap{$0}.first{$0.id=="0"}!.record.viewModel === updated[0].viewModel)
let filtered = pack(Array(updated.reversed()), context:"filtered")
precondition(Set(filtered.flatMap{$0}.map(\.id)).count == 251)
let resized = pack(updated, revision: firstRevision, width:220, count:3)
let beforeWidthChange = calls
_ = pack(updated, revision: firstRevision, width:260, count:3)
precondition(calls == beforeWidthChange + updated.count)
let beforeLocaleChange = calls
_ = pack(updated, revision: firstRevision, width:260, context:"ar", count:3)
precondition(calls == beforeLocaleChange + updated.count)
precondition(resized.count == 3)
precondition(resized.flatMap{$0}.count == 251)
precondition(pack([], context:"empty").allSatisfy{$0.isEmpty})
print("PASS 500 repeated layouts without remeasurement; append, replacement, reorder, resize, empty cases")
'''
# Private types require private top-level bindings and functions in Swift.
checks=checks.replace('let partition =','private let partition =').replace('func pack(', 'private func pack(').replace('func ids(', 'private func ids(')
for name in ['first','appended','replaced','filtered','resized']:
    checks=checks.replace('let '+name+' =', 'private let '+name+' =')
with tempfile.TemporaryDirectory() as tmp:
    f=Path(tmp)/'main.swift'
    f.write_text(fixtures+production+checks)
    out=Path(tmp)/'test'
    subprocess.run(['swiftc',str(f),'-o',str(out)],check=True)
    subprocess.run([str(out)],check=True)
