"""Run the card's actual Swift observation and selection logic with host Combine."""
from pathlib import Path
import subprocess
import os

source = Path(os.environ.get(
    "VOLT_CARD_SOURCE",
    Path(__file__).resolve().parents[1] /
    "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"
)).read_text()


def member(start):
    pos = source.index("    " + start)
    return source[pos:source.index("\n    }", pos) + 6]


phase = source[source.index("private enum PPUniversalCartPhase:"):source.index("private struct PPUniversalVariantSelection:")]
fixture = r"""
import Foundation
import Combine
""" + phase + r"""
@MainActor
private final class Card: ObservableObject {
    @Published private(set) var cartPhase: PPUniversalCartPhase = .idle
    private var cartIsVisible = false
    var isFavoritesLibrary = false
    var viewModel: String? = "product"
    var model: (favoriteDocumentID: String?, isFavorite: Bool) = ("id", false)
    var loadedFavoriteIdentity = "favorite-A"
    var accountIdentity = "favorite-A"
    var identityReads = 0
    var favoriteIdentity: String { identityReads += 1; return accountIdentity }
    func reply(_ saved: Bool?) { favoriteStatus = saved }
    func setCart(_ phase: PPUniversalCartPhase) { cartPhase = phase }
""" + "\n".join(member(start) for start in (
    "private(set) var favoriteStatus: Bool?",
    "var isFavoriteSelected: Bool",
    "func cartVisibilityChanged(_ visible: Bool)"
)) + r"""
}

@MainActor
func exercise() {
    let store = Card()
    var changes = 0
    let sink = store.objectWillChange.sink { _ in changes += 1 }
    defer { sink.cancel() }
    for _ in 0..<1000 {
        store.cartVisibilityChanged(true)
        store.cartVisibilityChanged(false)
        store.reply(false)
        precondition(store.favoriteStatus == false && !store.isFavoriteSelected)
        store.reply(nil)
        precondition(store.favoriteStatus == nil && !store.isFavoriteSelected)
    }
    precondition(changes == 0 && store.identityReads == 0)
    store.reply(true)
    precondition(store.isFavoriteSelected && changes == 1 && store.identityReads == 1)
    store.accountIdentity = "favorite-B"
    precondition(!store.isFavoriteSelected)
    store.loadedFavoriteIdentity = store.accountIdentity
    store.reply(true)
    precondition(store.isFavoriteSelected && changes == 2)
    store.reply(false)
    precondition(!store.isFavoriteSelected && changes == 3)
    store.viewModel = nil
    store.model = (nil, true)
    precondition(store.isFavoriteSelected)
    store.model = (nil, false)
    store.isFavoritesLibrary = true
    precondition(store.isFavoriteSelected)
    let request = PPUniversalCartPhase.pending(UUID(), from: 1, to: 2)
    store.setCart(request)
    store.cartVisibilityChanged(false)
    precondition(store.cartPhase == request && changes == 4)
    store.setCart(.confirmed(UUID()))
    store.cartVisibilityChanged(false)
    precondition(store.cartPhase == .idle && changes == 6)
    store.setCart(.failed)
    store.cartVisibilityChanged(false)
    precondition(store.cartPhase == .idle && changes == 8)
    print("PASS 1000 inactive card cycles, identity isolation, saved state, pending writes, confirmation and failure")
}
await exercise()
"""
subprocess.run(["swift", "-"], input=fixture, text=True, check=True)

