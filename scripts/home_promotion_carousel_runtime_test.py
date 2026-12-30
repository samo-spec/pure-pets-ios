from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
home=root/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
store=(home/'State/HomeStore.swift').read_text()
hero=(home/'Views/HomeHeroV2View.swift').read_text()
view=(home/'Views/HomeView.swift').read_text()
# Compile the exact production pure paging policy, independently of UIKit.
assert '// MARK: - Promotion carousel paging policy' in store, 'Missing production circular paging policy'
policy=store.split('// MARK: - Promotion carousel paging policy',1)[1].split('// MARK: - End promotion carousel paging policy',1)[0]
harness=r'''
@main struct PromotionPagingTests {
 static func main() {
  for count in 0...64 {
   for index in 0..<max(count,1) {
    for step in [-1,1] {
     let result=HomePromotionPaging.next(index: index, direction: step, count: count)
     if count<2 { precondition(result==0) }
     else { precondition(result == (index+step+count)%count) }
    }
   }
  }
  for count in 2...20 {
   var page=0
   for _ in 0..<(count*100) { page=HomePromotionPaging.next(index:page,direction:1,count:count) }
   precondition(page==0)
   for _ in 0..<(count*100) { page=HomePromotionPaging.next(index:page,direction:-1,count:count) }
   precondition(page==0)
  }
  precondition(HomePromotionPaging.direction(from: 3, to: 0, count: 4)==1)
  precondition(HomePromotionPaging.direction(from: 0, to: 3, count: 4) == -1)
  precondition(HomePromotionPaging.direction(from: 0, to: 1, count: 2)==1)
  precondition(HomePromotionPaging.reconciledIndex(previousIDs:["a","b","c"],newIDs:["c","b","a"],selectedIndex:2)==0)
  precondition(HomePromotionPaging.reconciledIndex(previousIDs:["a","b","c"],newIDs:["a"],selectedIndex:2)==0)
  precondition(HomePromotionPaging.reconciledIndex(previousIDs:["a"],newIDs:[],selectedIndex:0)==0)
  precondition(HomePromotionPaging.physicalSign(direction:1,isRTL:false)==1)
  precondition(HomePromotionPaging.physicalSign(direction:1,isRTL:true) == -1)
  precondition(HomePromotionPaging.physicalSign(direction:-1,isRTL:true)==1)
  for rtl in [false,true] {
   for sign in [-1.0,1.0] {
    let expected = (sign < 0 ? 1 : -1) * (rtl ? -1 : 1)
    precondition(HomePromotionPaging.swipeDirection(dx:sign*80,dy:6,vx:sign*400,vy:20,isRTL:rtl)==expected)
    precondition(HomePromotionPaging.swipeDirection(dx:sign*20,dy:2,vx:sign*650,vy:10,isRTL:rtl)==expected)
    precondition(HomePromotionPaging.swipeDirection(dx:sign*10,dy:90,vx:sign*100,vy:700,isRTL:rtl)==0)
    precondition(HomePromotionPaging.swipeDirection(dx:sign*20,dy:2,vx:-sign*650,vy:10,isRTL:rtl)==0)
    for count in 2...8 {
     var page=0
     for _ in 0..<count {
      page=HomePromotionPaging.next(index:page,direction:expected,count:count)
     }
     precondition(page==0)
    }
   }
  }
  precondition(HomePromotionPaging.swipeDirection(dx:0,dy:0,vx:0,vy:0,isRTL:false)==0)
  print("PASS circular navigation, both directions, 100 cycles, RTL, live data reordering")
 }
}
'''
with tempfile.TemporaryDirectory() as td:
 p=Path(td); (p/'Policy.swift').write_text(policy); (p/'Harness.swift').write_text(harness)
 subprocess.run(['swiftc',str(p/'Policy.swift'),str(p/'Harness.swift'),'-o',str(p/'test')],check=True)
 subprocess.run([str(p/'test')],check=True)
rail = view.split("private struct HomeCampaignRail: View", 1)[1].split("private struct HomeCampaignViewport", 1)[0]
assert 'HomeHeroPagingPan(' in rail and 'HomePromotionPaging.physicalSign' in rail
assert 'onScrollVisibilityChange(threshold: 0.5)' in view
assert 'Task.sleep(nanoseconds: 1_000_000_000)' in rail and 'onExposure(page)' in rail
assert 'page.campaignLoops || promotionIndex < state.promotionPages.count - 1' in store
assert 'page.autoScrollInterval > 0' in store and '!promotionUserPaused' in store
assert 'state.promotionPages[promotionIndex].campaignIdentity == page.campaignIdentity' in store
assert 'store.recordVisibleCampaign' in view and 'page.campaignEnd.map' in store
assert 'onAdvance: store.advancePromotion' in view
assert 'promotionMotionDirection: store.promotionSelection.direction' in view
assert 'setPromotionStageVisible(true)' in view and 'setPromotionStageVisible(false)' in view
assert 'HomePromotionPaging.next' in store and 'promotionStageVisible' in store
assert 'promotionPageTransition' in hero and 'HomePromotionPaging.physicalSign' in hero
assert 'HomeHeroPagingPan(' in hero
assert 'HomePromotionPaging.swipeDirection(' in hero
assert 'gestureRecognizerShouldBegin' in hero and 'shouldRecognizeSimultaneouslyWith' in hero
assert 'onAdvance: store.advanceHero' in view
assert 'HomeHeroPagingPan(' in (home/'Views/PPHomeZoneComponents.swift').read_text()
print('PASS promotion-only routing, one timer owner, directional motion and visibility wiring (source checks)')
