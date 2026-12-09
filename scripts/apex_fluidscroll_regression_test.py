"""Source guards for FluidScroll, not frame timing or native build evidence."""
from pathlib import Path
import unittest
R = Path(__file__).resolve().parents[1] / 'Pure Pets'
D = R / 'MainApp/ModrenAppVC/SwiftUIHome'
S = (D/'State/HomeStore.swift').read_text()
STATE = (D/'State/HomeViewState.swift').read_text()
H = (D/'Views/HomeView.swift').read_text()
L = (D/'Views/HomeHeroView.swift').read_text()
B = (D/'Bridge/PPHomeDataBridge.m').read_text()
O = (R/'MainApp/PAYMENTS/Models/Orders/PPOrder.m').read_text()
def region(s,a,b): return s.split(a,1)[1].split(b,1)[0]
class FluidScroll(unittest.TestCase):
    def test_scope_results_share_public_scheduler(self):
        callback = region(S,'private func requestCategoryShelves(', 'private func scopedInventory(')
        self.assertIn('self.scopedShelves.finish(key, token: token, result: result)',callback)
        self.assertIn('self.state.selectedMainKindID == categoryID',callback)
        self.assertIn('self.pendingScopedSources.insert(key)',callback)
        self.assertIn('self.schedulePublicEventFlush()',callback)
        self.assertNotIn('self.rebuildState()',callback)
    def test_urgent_event_is_one_drain(self):
        handle = region(S,'private func handle(_ event:', 'private func schedulePublicEventFlush()')
        self.assertIn('flushPublicEvents(including: [event])',handle)
        self.assertIn('guard state.connectivity != connectivity',handle)
        self.assertIn('pendingPublicEvents + immediate',S)
        self.assertIn('$0.categoryID == currentCategory',S)
    def test_narrow_rebuilds_preserve_dependencies(self):
        promo = region(S,'private func rebuildPromotionPresentation()', 'private func rebuildShelfPresentation()')
        self.assertIn('HomePromotionPaging.reconciledIndex',promo)
        self.assertNotIn('buildSections()',promo)
        shelf = region(S,'private func rebuildShelfPresentation()', 'private func rebuildState(')
        self.assertIn('state.heroPages = buildContextHeroPages()',shelf)
        self.assertIn('state.sections = buildSections()',shelf)
        self.assertNotIn('state.featuredOrder =',shelf)
        self.assertIn('case .loaded, .partial: return true',S)
    def test_revisions_are_in_atomic_snapshot(self):
        self.assertIn('var sectionDataRevisions: [Int: Int] = [:]',STATE)
        self.assertIn('state.sectionDataRevisions = revisions',S)
        self.assertNotIn('@Published private(set) var sectionDataRevisions',S)
        self.assertIn('remaining.subtract(changed)',S)
    def test_adoption_motion_gated_and_finite(self):
        a = region(H,'private struct HomeAdoptionSection:', 'private struct HomeOrderContextSheet:')
        self.assertIn('!scrollActive && !reduceMotion && !voiceOverEnabled && !switchControlEnabled',a)
        self.assertIn('guard canPlay, !hasPlayed else',a)
        self.assertIn('playbackEnabled: playing && canPlay',a)
        self.assertNotIn('repeatCount(',a)
        self.assertIn('uiView.isPlaybackEnabled = false',L)
    def test_listener_identity_and_serial_decoding(self):
        b = region(B,'- (void)refreshOrdersListenerIfNeededForce:', '#pragma mark - Home configuration')
        self.assertIn('DISPATCH_QUEUE_SERIAL',B)
        self.assertIn('dispatch_async(self.ordersDecodeQueue',b)
        self.assertGreaterEqual(b.count('generation != self.ordersListenerGeneration'),2)
        self.assertGreaterEqual(b.count('[[self currentUserID] isEqualToString:uid]'),2)
        self.assertIn('self.ordersDidChange(decoded)',b)
        self.assertIn('queryLimitedTo:PPHomeBridgeOrderLimit',b)
        self.assertIn('queryWhereField:@"userId" isEqualTo:uid',b)
        self.assertIn('@synchronized (formatter)',O)
        self.assertIn('@synchronized (fallbackFormatter)',O)
    def test_lifecycle_drains_and_reentrant_pan(self):
        lifecycle = region(S, 'func setSceneActive(_ active:', 'private func refreshOnVisibilityIfNeeded')
        self.assertIn('sceneActive = active', lifecycle)
        self.assertIn('notificationBadge.setActive(visible && sceneActive)', lifecycle)
        self.assertIn('if !active {\n            verticalScrollActive = false\n            flushPublicEvents()', lifecycle)
        self.assertIn('private func beginTrackedRefresh() -> Int? {\n        flushPublicEvents()',S)
        self.assertIn('gesture.state == .began || !active',H)
        self.assertIn('ReloadPlaybackKey(revision: revision, suppressed: motionIsSuppressed)',H)
if __name__ == '__main__': unittest.main()
