from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Pure Pets"
home=root/"MainApp/ModrenAppVC/SwiftUIHome"
store=(home/"State/HomeStore.swift").read_text()
hero=(home/"Views/HomeHeroV2View.swift").read_text()
image=(root/"Shared/Components/AppRemoteImage.swift").read_text()
loader=(root/"MainApp/ModrenAppVC/Helpers/PPImageLoaderManager.m").read_text()
owner=(root/"MainApp/ModrenAppVC/PPHomeViewController.m").read_text()
host=(home/"Hosting/PPHomeHostingController.swift").read_text()
checks={
"visibility refresh uses freshness gate":"refreshOnVisibilityIfNeeded()" in store and "visibilityRefreshInterval" in store,
"public events batched before rebuilding":"pendingPublicEvents" in store and "handleBatch(" in store,
"same image identity used by SwiftUI and imperative loader":image.count("PPImageIdentity.cacheKey(")>=2,
"Home hero shares Kingfisher pipeline":"AppRemoteImagePipeline.load(" in hero and "PPImageLoaderManager.shared().setImage(" not in hero,
"stale UIKit request rejected before assignment":"PPImageRequestIdentityKey" in loader and "!= requestIdentity" in loader,
"image URL not exposed in signposts":'url=%{public}@' not in loader,
"hero motion is phase-gated and contour work stops during scroll":"motionEnabled: mounted && !reduceMotion && !verticalScrollActive" in hero and 'membrane.removeAnimation(forKey: "home.plate.contour")' in hero and "scroll.observe(" not in hero,
"Home stops rotation before outgoing transition":"homeWillDisappear" in owner and "func homeWillDisappear()" in host,
}
failed=[name for name,ok in checks.items() if not ok]
for name,ok in checks.items():print(("PASS " if ok else "FAIL ")+name)
assert not failed, failed
