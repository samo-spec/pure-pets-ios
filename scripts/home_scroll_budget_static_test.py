from pathlib import Path
d=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
store=(d/'State/HomeStore.swift').read_text()
home=(d/'Views/HomeView.swift').read_text()
hero=(d/'Views/HomeHeroV2View.swift').read_text()
zones=(d/'Views/PPHomeZoneComponents.swift').read_text()
checks={
 'one vertical virtualization boundary': 'return ForEach(Array(rows.enumerated())' in home and 'content(resolvedPlan)\n                        Color.clear' in home,
 'atomic snapshot commits': 'withStateBatch' in store and 'committedState = finalState' in store,
 'vertical scroll lifecycle gate': 'HomeScrollActivityProbe' in home and 'setVerticalScrollActive' in store,
 'automatic carousels pause while scrolling': store.count('!verticalScrollActive') >= 2 and store.count('!self.verticalScrollActive') >= 2,
 'marketplace viewport does not publish every coordinate': '@State private var latestViewportFrame' not in zones,
 'ambient tracks respect scroll phase': zones.count('homeVerticalScrollActive') >= 4,
 'separate carousel observation': 'HomeCarouselSelection' in store and 'HomeSelectedCarousel(selection:' in home and '@Published private(set) var promotionIndex' not in store,
 'public snapshot deduplication': 'pendingPublicEvents[index] = event' in store,
 'hero avoids per-frame offset observation and stops mask animation': 'scroll.observe(' not in hero and 'scheduleMotionUpdate' not in hero and 'membrane.removeAnimation(forKey: "home.plate.contour")' in hero,
 'feed suppresses implicit animation transactions during active scroll': 'if verticalScrollActive' in home and 'transaction.disablesAnimations = true' in home,
}
for name, passed in checks.items(): print(('PASS ' if passed else 'FAIL ')+name)
assert all(checks.values())
