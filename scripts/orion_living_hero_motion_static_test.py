"""Source checks for isolated hero motion. Not a runtime animation certification."""
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp'
home = (root / 'ModrenAppVC/SwiftUIHome/Views/HomeView.swift').read_text()
rail = (root / 'PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift').read_text()
history = (root / 'PAYMENTS/CartAndOrdersFiles/PPOrderHistorySurfaceView.swift').read_text()
companion = rail.split('if presentation == .companion {', 1)[1].split('private func visibleCanonicalRail', 1)[0]
order = home.split('private func orderFooter(', 1)[1].split('private func carePanel(', 1)[0]
current = companion.split('if index == current {', 1)[1].split('.transition(.opacity)', 1)[0]
gates = home.split('allowsOrderMotion: isInitialPresentationReady', 1)[1].split('onSelect:', 1)[0]
allowed = home.split('private var statusMotionAllowed:', 1)[1].split('}', 1)[0]
style = home.split('private struct HomeCompanionDestinationPressStyle', 1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck', 1)[0]


def marker_fits():
    # Full expansion (jewel core + expanding sonar halo) clears vertical bounds and ends.
    height, diameter = map(float, re.findall(r'case \.companion: return ([\d.]+)', rail))
    count = rail.split('private static let journeySteps:', 1)[1].split('private static func normalizedKey', 1)[0].count('key: "')
    gap = float(re.search(r'HStack\(spacing: ([\d.]+)\)', companion)[1])
    growth = float(re.search(r'scaleEffect\(1 \+ ([\d.]+) \* breath\)', companion)[1])
    ripple_growth = float(re.search(r'let rippleScale = 1 \+ ([\d.]+) \* ripple', companion)[1])
    minimum = float(re.search(r'frame\(minWidth: ([\d.]+), maxWidth:', order)[1])
    assert '.padding(.horizontal, PPSpace.xs)' in companion
    tokens = (root.parent / 'DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift').read_text()
    inset = float(re.search(r'static let xs: CGFloat\s*=\s*([\d.]+)', tokens)[1])
    half_step = (minimum - 2 * inset - gap * (count - 1)) / (2 * count)
    core_radius = diameter * (1 + growth) / 2
    ripple_radius = diameter * (1 + ripple_growth) / 2
    return (
        count == 7
        and 0 < core_radius <= min(height / 2, half_step + inset, half_step + gap)
        and ripple_radius <= height / 2
    )


dial = home.split('private struct HomeCompanionOrderDial:', 1)[1].split('private struct HomeLivingCompanionSurface', 1)[0]
checks = {
    'Peak pulse and sonar halo clear vertical bounds and ends': marker_fits(),
    'Motion waits for launch and idle scrolling': 'allowsOrderMotion: isInitialPresentationReady && !verticalScrollActive && presentedOrder == nil' in home,
    'Offline and inactive states settle': (
        '&& state.connectivity == .online' in gates
        and 'applicationActive' in allowed
        and 'scenePhase == .active' not in allowed
        and 'UIApplication.didBecomeActiveNotification' in home
        and 'UIApplication.willResignActiveNotification' in home
    ),
    'Running Home companion order uses brand primary across all steps': (
        'let isRunningOrder = normalizedStatus != "delivered" && normalizedStatus != "completed"' in order
        and 'let railAccent: Color = isRunningOrder' in order
        and '? .ppPrimary' in order
        and 'let railForeground: Color = isRunningOrder ? .ppPrimary : secondaryInk' in order
        and 'accent: railAccent,' in order
        and 'companionForeground: railForeground,' in order
    ),
    'Order History keeps canonical status accent and no continuous motion': (
        'Color(uiColor: PPOrderStatusAccentColorForKey(item.statusKey))' in history
        and 'animatesContinuously: false' in history
    ),
    'Motion limited to companion instance': (
        'presentation: .companion' in order
        and 'animatesContinuously: statusMotionAllowed' in order
    ),
    'Visible lifecycle fires on appear and scroll visibility': (
        '.onAppear { companionVisible = true }' in companion
        and '.onScrollVisibilityChange(threshold: 0.5)' in companion
        and '.onDisappear { companionVisible = false }' in companion
    ),
    'Background, assistive navigation and reduced motion gate': (
        'companionVisible && !reduceMotion' in companion
        and '!voiceOverEnabled && !switchControlEnabled && !terminal && companionApplicationActive' in companion
    ),
    'UIKit activation and alive multi-layer current step': (
        'UIApplication.didBecomeActiveNotification' in rail
        and 'UIApplication.willResignActiveNotification' in rail
        and 'let rippleScale = 1 + 0.78 * ripple' in companion
        and '1 + 0.18 * breath' in companion
        and 'LinearGradient(' in companion
    ),
    'Terminal states settle': 'normalizedStatusKey == "delivered" || normalizedStatusKey == "completed"' in companion,
    'Only current step runs local timeline': (
        companion.count('TimelineView(') == 1
        and 'TimelineView(' in current
        and 'if motion {' in current
    ),
    'No simulated future progress': (
        'index < current' in companion
        and 'companionForeground.opacity(completedOpacity)' in companion
        and 'companionForeground.opacity(upcomingOpacity)' in companion
        and 'currentIndex' not in current
        and 'offset(' not in current
    ),
    'Stable static marker fallback': (
        'isAnimating: false' in current
        and '.fill(ink)' in companion
    ),
    'Home stage and order identity are preserved': (
        'PPOrderLivingHandoffRail.companionJourney(for: order.statusKey)' in home
        and 'Text(verbatim: journey.stage)' in order
        and 'let key = normalizedKey(statusKey)' in rail
        and 'return CompanionJourney(steps: journeySteps, current: index)' in rail
        and '.id(order.id)' in order
    ),
    'Motion is confined to the current circular marker': (
        dial.count('TimelineView(') == 1
        and 'TimelineView(' in dial.split('private var marker:', 1)[1].split('private var dot:', 1)[0]
        and 'allowsMotion: isRunningOrder && statusMotionAllowed' in order
        and 'if allowsMotion && visible' in dial
        and '.onScrollVisibilityChange(threshold: 0.5)' in dial
        and '.onDisappear { visible = false }' in dial
        and 'minimumInterval: 1.0 / 30.0' in dial
        and 'repeatForever' not in dial
    ),
    'The same journey drives both reading directions and all seven stops': (
        'let count = CGFloat(journey.steps.count)' in dial
        and 'Double(journey.current) + 0.5' in dial
        and 'direction == .rightToLeft ? -1 : 1' in dial
        and 'index <= journey.current ? accent : future' in dial
        and 'journey.steps.indices' in home
    ),
    'Future steps remain static': (
        'TimelineView' not in companion.split('.transition(.opacity)', 1)[1]
    ),
    '30 FPS cap and bounded 2s cycle': 'minimumInterval: 1.0 / 30.0' in companion and 'dividingBy: 2.0' in companion,
    'Fixed rail and marker geometry': (
        '.frame(height: presentation.railHeight)' in companion
        and '.frame(width: diameter, height: diameter)' in companion
    ),
    'Confirmed changes receive scoped transition': 'value: current)' in companion and '.transition(.opacity)' in companion,
    'Discovery responds to press only': (
        'configuration.isPressed' in style
        and 'TimelineView' not in style
        and 'repeatForever' not in style
    ),
    'Reduced motion preserves press contrast': 'pressed ? 0.16 : 0.055' in style and 'pressed && !reduceMotion' in style,
    'Touch geometry and accessibility': (
        'minHeight: HomeVisualTokens.minimumTouchTarget' in style
        and '.contentShape(Rectangle())' in style
        and '.accessibilityHidden(true)' in style
    ),
    'RTL uses system reading direction': (
        'chevron.forward' in style
        and '.environment(\\.layoutDirection, resolvedLayoutDirection)' in rail
    ),
    'Existing discovery action and identifier': (
        'Button { onSelect(action) }' in home
        and 'home.livingCompanion.explore.' in home
    ),
}
for name, valid in checks.items():
    assert valid, name
    print('PASS', name)
print(f'{len(checks)}/{len(checks)} motion source-contract checks passed')
