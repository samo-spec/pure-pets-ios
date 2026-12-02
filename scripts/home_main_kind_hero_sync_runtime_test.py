"""Compile the production context-carousel selection policy and check integration."""
from pathlib import Path
import subprocess
import tempfile
root=Path(__file__).resolve().parents[1]
home=root/"Pure Pets/MainApp/ModrenAppVC/SwiftUIHome"
store=(home/"State/HomeStore.swift").read_text()
model=(home/"State/HomeViewState.swift").read_text()
hero=(home/"Views/HomeHeroV2View.swift").read_text()
legacy=(home/"Views/PPHomeZoneComponents.swift").read_text()
assert "// MARK: - Context hero selection policy" in store, "Missing context hero selection policy"
policy=store.split("// MARK: - Context hero selection policy",1)[1].split("// MARK: - End context hero selection policy",1)[0]
harness=r"""
@main struct HeroSyncTests {
    static func main() {
        let market = "market"
        for count in 1...12 {
            for destination in 0..<count {
                var ids = (0..<count).map { "pet-\($0)" }
                ids[destination] = market
                for current in -1...count {
                    precondition(HomeContextHeroPaging.index(current: current, pageIDs: ids, marketplaceID: market, focusMarketplace: true) == destination)
                    precondition(HomeContextHeroPaging.index(current: current, pageIDs: ids, marketplaceID: market, focusMarketplace: false) == min(max(current, 0), count-1))
                }
            }
        }
        precondition(HomeContextHeroPaging.index(current: 0, pageIDs: ["pet","market"], marketplaceID: market, focusMarketplace: true) == 1)
        precondition(HomeContextHeroPaging.index(current: 1, pageIDs: ["pet","reminder","market"], marketplaceID: market, focusMarketplace: true) == 2)
        precondition(HomeContextHeroPaging.index(current: 2, pageIDs: ["market"], marketplaceID: market, focusMarketplace: true) == 0)
        precondition(HomeContextHeroPaging.index(current: 2, pageIDs: [], marketplaceID: market, focusMarketplace: true) == 0)
        precondition(HomeContextHeroPaging.index(current: 8, pageIDs: ["pet"], marketplaceID: market, focusMarketplace: true) == 0)
        print("PASS marketplace destination lookup across page counts, reordered/inserted pages, missing and empty data")
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)
    (p/"Policy.swift").write_text(policy)
    (p/"Harness.swift").write_text(harness)
    subprocess.run(["swiftc",str(p/"Policy.swift"),str(p/"Harness.swift"),"-o",str(p/"test")],check=True)
    subprocess.run([str(p/"test")],check=True)
category=store.split("func selectCategory(",1)[1].split("func selectPet(",1)[0]
assert category.count("rebuildState(focusMarketplace: true)") == 2
assert category.count("wasAlreadySelected && marketplaceWasVisible") == 2
assert "router.openCategory(category)" in category and "router.openAllCategories()" in category
assert "pendingCategoryNavigationWorkItem?.cancel()" in category
rebuild=store.split("private func rebuildPresentationSnapshot(",1)[1].split("private func synchronizeMarketplaceSignals",1)[0]
assert rebuild.index("state.heroPages = buildContextHeroPages()") < rebuild.index("HomeContextHeroPaging.index(")
assert "focusMarketplace: categoryHeroFocusActive" in rebuild
assert "if focusMarketplace || previousHeroIDs" in rebuild
for name in ["selectHero","advanceHero","selectPet"]:
    body=store.split("func "+name+"(",1)[1].split("\n    func ",1)[0]
    assert "categoryHeroFocusActive = false" in body, name
assert "var presentationID: String" in model and "case let .openMarketplace(category) = action" in model
assert ".id(page.presentationID)" in hero and "value: page.presentationID" in hero
assert ".id(page.presentationID)" in legacy and "value: page.presentationID" in legacy
assert "reduceMotion" in hero and "reduceMotion" in legacy
print("PASS both main-kind routes, direct focus, refresh protection, timer reset, manual paging release, scope-keyed visual transition")
