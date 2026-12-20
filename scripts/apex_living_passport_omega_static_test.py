"""Source-bound Living Passport checks; not native rendering or motion proof."""
from pathlib import Path
import unittest
R = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
H = (R/'Views/HomeView.swift').read_text()
C = (R/'Views/HomeComponents.swift').read_text()
S = (R/'State/HomeStore.swift').read_text()
P = (R/'Presentation/PPHomePresentationPlan.swift').read_text()
V = H.split('private struct HomeLivingCompanionSurface',1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck',1)[0]
PRIMARY = V.split('private var primaryAction:',1)[1].split('private func primaryDetail',1)[0]
DECK = V.split('// MARK: - Discovery deck',1)[1].split('private func destinationName',1)[0]
class PassportTests(unittest.TestCase):
    def test_order_is_one_button_and_stage_is_visible(self):
        self.assertEqual(PRIMARY.count('Button { onSelect(action) }'),1)
        self.assertIn('PPOrderLivingHandoffRail.stageDescription(for:', PRIMARY)
        self.assertIn('Text(verbatim: stage)', PRIMARY)
        self.assertIn('primaryRouteLabel(actionTitle, action: action)', PRIMARY)
        self.assertNotIn('.background(primaryInk, in: Circle())', PRIMARY)
        self.assertIn('.id(order.id)', PRIMARY)
        self.assertIn('home.hero.primaryAction', PRIMARY)
    def test_causal_motion_only_on_confirmed_status(self):
        self.assertIn('enabled: statusMotionAllowed && isOrder', PRIMARY)
        self.assertIn('primaryHeadlineBlock(headline, explanation: explanation, isOrder: true)', PRIMARY)
        self.assertIn('primaryHeadlineBlock(headline, explanation: explanation, isOrder: false)', PRIMARY)
        self.assertIn('allowsOrderMotion && !reduceMotion && !voiceOverEnabled && !switchControlEnabled && scenePhase == .active', V)
        self.assertIn('.contentTransition(.opacity)', V)
        self.assertIn('.animation(.easeInOut(duration: 0.18), value: value)', V)
        self.assertIn('if #available(iOS 16.0, *), enabled', V)
        # The requested decorative halo is the only local timeline; order
        # status transitions and the surrounding panel remain finite/static.
        halo = V.split('private var primaryEmblemHalo:',1)[1].split('private var primaryAction:',1)[0]
        self.assertEqual(V.count('TimelineView('),1)
        self.assertIn('TimelineView(',halo)
        self.assertIn('if orbitMotionAllowed',halo)
        self.assertNotIn('TimelineView',PRIMARY)
    def test_compact_identity_is_opt_in(self):
        self.assertIn('passportStyle: true', H)
        self.assertIn('var passportStyle = false', C)
        self.assertIn('compactPassport: true', C)
        self.assertIn('var compactPassport = false', C)
        self.assertIn('compactPassport ? 54 : 64', C)
        self.assertIn('onOpenProfiles: store.openPetProfiles', H)
    def test_duplicate_is_removed_only_when_same_action_exists(self):
        self.assertIn('if signedIn && !hasPet && order != nil', DECK)
        self.assertIn('return plan.discovery.filter { $0 != .pets }', DECK)
        self.assertIn('return plan.discovery', DECK)
        self.assertIn('if hasPet {', V)
        self.assertNotIn('home_living_welcome', V)
        self.assertIn('Button(action: onOpenProfiles)', C)
        self.assertIn('case .pets: openPetProfiles()', S)
        self.assertIn('ForEach(actions)', DECK)
    def test_semantic_care_and_scope(self):
        self.assertIn('reminderTiming == .datePassed ? .ppWarning : .ppCareAccent', V)
        self.assertIn('home_living_saved_activity', V)
        self.assertIn('scopeAccent: store.usesCategoryAccentColors ? store.selectedCategory?.accent : nil', H)
        self.assertIn('onRestore: store.restorePetContext', H)
        self.assertIn('home.hero.restorePetScope', C)
        self.assertIn('scopeAccent, traits: traits, on: UIColor.ppSecondarySurface', C)
    def test_destinations_have_fallback_and_policy_unchanged(self):
        self.assertIn('router.openHeroAction(.openMarketplace(selectedMainKind))', S)
        self.assertIn('router.openServices(mainKind: selectedMainKind)', S.split('func performLivingCompanionAction',1)[1].split('func openSelectedPetCare',1)[0])
        self.assertIn('guard state.selectedMainKindID == categoryID', S)
        self.assertIn('if hasOrder { facts.append(.trackOrder) }', P)
        self.assertIn('abs(interval) <= 48 * 3600', P)
    def test_native_accessibility_reflow_and_distinct_destinations(self):
        self.assertIn('typeSize >= .xxLarge', DECK)
        self.assertIn('ForEach(actions)', DECK)
        self.assertIn('case .services: return scheme == .dark ? .ppCareAccent : .ppCarePrimaryAction', DECK)
        self.assertIn('case .careDirectory: return .ppMenuPetsAccent', DECK)
        self.assertIn('minHeight: HomeVisualTokens.minimumTouchTarget', V)
        self.assertIn('chevron.forward', V)
        self.assertIn('isRightToLeft: Language.isRTL()', PRIMARY)
    def test_primary_panel_corners_and_gentle_greeting_when_no_pet_or_guest(self):
        # Inner burgundy panel matches outer hero corner radius (HomeVisualTokens.cardCorner)
        panel_shape = V.split('private var primaryPanelShape:', 1)[1].split('private let primaryPanelInset', 1)[0]
        self.assertIn('RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)', panel_shape)
        # Gentle greeting renders only when no pet profile is active (guest or signed-in without pet)
        self.assertIn('} else {\n                gentleGreeting', V)
        self.assertIn('home.hero.gentleGreeting', V)
        # Guest privacy: never expose cached user name when not signed in
        self.assertIn('guard store.state.isUserLoggedIn', H)
        self.assertIn('greetingUserName: petID == nil ? livingCompanionGreetingName : nil', H)
        # Localized greeting keys present in both Arabic and English
        base = Path(__file__).resolve().parents[1] / 'Pure Pets'
        for lang in ('ar', 'en'):
            strings = (base / f'{lang}.lproj' / 'Localizable.strings').read_text()
            for key in (
                'home_living_greeting_morning',
                'home_living_greeting_afternoon',
                'home_living_greeting_evening',
                'home_living_greeting_morning_name',
                'home_living_greeting_afternoon_name',
                'home_living_greeting_evening_name',
                'home_living_greeting_guest_subtitle',
                'home_living_greeting_signed_subtitle',
            ):
                self.assertIn(f'"{key}"', strings)
if __name__ == '__main__': unittest.main()
