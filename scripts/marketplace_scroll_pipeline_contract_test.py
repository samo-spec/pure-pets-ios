from pathlib import Path
r=Path(__file__).resolve().parents[1]/'Pure Pets'
d=r/'MainApp/ModrenAppVC/PPDataView'
screen=(d/'PPMarketplaceDataViewScreen.swift').read_text()
store=(d/'PPMarketplaceDataViewStore.swift').read_text()
bridge=(d/'PPMarketplaceDataViewBridge.m').read_text()
card=(r/'MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text()
assert '@StateObject private var seamDriver' not in screen
assert 'PPMarketplaceSeamLifetime' in screen
assert 'discoveryFittingHeight(' not in screen
# A replacement that retains a model ID must still invalidate the columns.
assert 'didSet { recordsRevision = UUID() }' in store
assert 'revision: store.recordsRevision' in screen
assert 'if geometryKey == key, cachedRevision == revision { return cachedColumns }' in screen
assert screen.index('cachedRevision == revision') < screen.index('let incomingIDs = records.map')
assert 'recordObjects' not in screen
assert 'bridge.hydrateProviderIdentities(' not in store
assert bridge.count('[self hydrateProviderIdentitiesForItems:self.viewModel.items') == 2
assert 'marketplaceThumbnailSize' in screen and 'marketplaceThumbnailSize' in card
assert 'prefetchMarketplaceImages' in store and 'cancelMarketplacePrefetch' in store
assert 'isHomeFeedShelf || marketplaceThumbnailSize != nil' in card
assert 'scheduleProviderIdentityRefresh' in store
assert 'self.itemsDidAppend(indexPaths ?: @[]);\n        } else if (self.itemsDidChange)' in bridge
assert 'record.id == records.last?.id' not in store
print('PASS marketplace scroll / image / data source contracts')
