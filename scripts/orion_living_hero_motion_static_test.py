"""Source checks for isolated hero motion. Not a runtime animation certification."""
from pathlib import Path
root = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp'
home = (root / 'ModrenAppVC/SwiftUIHome/Views/HomeView.swift').read_text()
rail = (root / 'PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift').read_text()
companion = rail.split('private func visibleCompanionStages', 1)[1].split('/// Seven authoritative handoffs', 1)[0]
style = home.split('private struct HomeCompanionDestinationPressStyle', 1)[1].split('// MARK: - Sovereign V12 contextual shortcut deck', 1)[0]
checks = {
    'Motion waits for launch and idle scrolling': 'allowsOrderMotion: isInitialPresentationReady && !verticalScrollActive && presentedOrder == nil' in home,
    'Motion limited to companion instance': 'animatesContinuously: allowsOrderMotion' in home,
    'Visible lifecycle with older iOS fallback': '.onScrollVisibilityChange(threshold: 0.5)' in companion and '.onAppear { companionVisible = true }' in companion and companion.count('.onDisappear { companionVisible = false }') == 2,
    'Background, assistive navigation and reduced motion gate': 'companionVisible && !reduceMotion' in companion and '!voiceOverEnabled && !switchControlEnabled && !terminal && companionApplicationActive' in companion,
    'UIKit activation and visible pulse': 'UIApplication.didBecomeActiveNotification' in rail and 'UIApplication.willResignActiveNotification' in rail and '1 + 0.24 * breath' in companion,
    'Terminal states settle': 'normalizedStatusKey == "delivered" || normalizedStatusKey == "completed"' in companion,
    'Only current marker runs local timeline': companion.count('TimelineView(') == 1 and companion.index('if index == current') < companion.index('TimelineView('),
    'No simulated progress': 'index <= current ? companionForeground : Color.clear' in companion,
    'Future steps remain static': 'TimelineView' not in companion.split('if index == current',1)[0],
    '24 FPS cap and bounded breath': 'minimumInterval: 1.0 / 24.0' in companion and 'dividingBy: 2.4' in companion,
    'Fixed rail and marker geometry': '.frame(height: presentation.railHeight)' in companion and '.frame(width: diameter, height: diameter)' in companion,
    'Confirmed changes receive scoped transition': 'value: current)' in companion and '.transition(.opacity)' in companion,
    'Discovery responds to press only': 'configuration.isPressed' in style and 'TimelineView' not in style and 'repeatForever' not in style,
    'Reduced motion preserves press contrast': 'pressed ? 0.16 : 0.055' in style and 'pressed && !reduceMotion' in style,
    'Touch geometry and accessibility': 'minHeight: HomeVisualTokens.minimumTouchTarget' in style and '.contentShape(Rectangle())' in style and '.accessibilityHidden(true)' in style,
    'RTL uses system reading direction': 'chevron.forward' in style and '.environment(\\.layoutDirection, resolvedLayoutDirection)' in rail,
    'Existing discovery action and identifier': 'Button { onSelect(action) }' in home and 'home.livingCompanion.explore.' in home,
}
for name, valid in checks.items():
    assert valid, name
    print('PASS', name)
print(f'{len(checks)}/{len(checks)} motion source-contract checks passed')
