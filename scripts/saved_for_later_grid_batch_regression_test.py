#!/usr/bin/env python3
"""Regression guard for Saved for Later UICollectionView batch-update ordering."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/CartViewController.m"
source = SOURCE.read_text(encoding="utf-8")
implementation = source.index("@implementation PPSavedForLaterGridTableCell")
start = source.index("- (void)configureWithItems:(NSArray<CartItem *> *)items completion:", implementation)
end = source.index("- (void)setPendingItemID:", start)
method = source[start:end]

batch = method.index("[self.collectionView performBatchUpdates:")
block_open = method.index("^{", batch)
insert = method.index("[self.collectionView insertItemsAtIndexPaths:", block_open)
items_assignment = method.index("self.items = nextItems;")
signatures_assignment = method.index("self.itemSignatures = nextSignatures;")

assert method.find("self.items = nextItems;") >= batch, (
    "Saved-for-Later data source is mutated before UICollectionView captures its pre-update count."
)
assert block_open < items_assignment < insert, (
    "self.items must switch to the new snapshot inside performBatchUpdates and before item insertions."
)
assert block_open < signatures_assignment < insert, (
    "itemSignatures must be committed with the same collection-view snapshot."
)
print("PASS: Saved for Later collection data source is committed inside its batch-update transaction.")
