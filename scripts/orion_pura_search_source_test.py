"""Focused source contract checks; not native runtime or independent visual proof."""
from pathlib import Path
import subprocess
root=Path(__file__).resolve().parents[1]
nova='Pure Pets/MainApp/GEMENI/PPNovaChatViewController.m'
bubble='Pure Pets/MainApp/GEMENI/PPNovaMessageBubbleCell.m'
search='Pure Pets/MainApp/ModrenAppVC/Search/PPSearchViewController.m'
composer='Pure Pets/MainApp/GEMENI/ChatBarView.swift'
def read(p): return (root/p).read_text()
def original(p): return subprocess.check_output(['git','show','HEAD:'+p],cwd=root,text=True)
def method(s,signature):
 a=s.index(signature); a=s.index('{',a); i=a; depth=0
 # Compare exact source slice bounded by next Objective-C method.
 import re
 m=re.search(r'^[-+] \(',s[a+1:],re.M)
 return s[a:a+1+m.start()] if m else s[a:]
for p,signatures in [(nova,['- (void)pp_dispatchNovaRequest:','- (void)pp_startNovaRequestWatchdogForGeneration:','- (void)pp_handleNovaAgentProxyReply:','- (void)showNovaTyping {','- (void)hideNovaTyping {','- (void)pp_handleNovaSmartSuggestionPillTapped:','- (void)novaInputBarDidTapAttachment:','- (void)novaInputBarDidTapMicrophone:']), (search,['- (void)executeSearchForQuery:','- (void)applySegmentFilter','- (void)didTapImageSearchButton','- (void)performSearchDebounced:'])]:
 for sig in signatures:
  # Exact definitions, skipping any forward declarations.
  current=method(read(p),sig)
  baseline=method(original(p),sig)
  # V3 adds a bounded answer-envelope projection before the existing response handler.
  # Continue requiring every other line of that handler to match the baseline.
  if sig=='- (void)pp_handleNovaAgentProxyReply:':
   line='    if (![self pp_novaBoolFromValue:responseData[@"cardsRequired"] defaultValue:NO]) replyText = [self pp_puraV3PresentationText:responseData fallback:replyText];\n'
   assert current.count(line)==1
   current=current.replace(line,'',1)
   assert baseline.count(line)<=1
   baseline=baseline.replace(line,'',1)
  assert current==baseline,sig
print('PASS 12 existing request, search, image, voice, attachment and suggestion action contracts')
n=read(nova);b=read(bubble);s=read(search);c=read(composer)
assert 'self.view.safeAreaLayoutGuide.topAnchor' in method(n,'- (void)setupNovaHeader {')
assert 'allSuggestionsButton.accessibilityLabel' in n and '@selector(pp_orionOpenSuggestionPicker:)' in n
assert 'pp_showNovaSmartSuggestionPickerAnimated:YES' in method(n,'- (void)pp_orionOpenSuggestionPicker:')
assert 'repeatCount = 3' in method(b,'- (void)pp_startTypingAnimation {') and 'UIAccessibilityIsReduceMotionEnabled()' in method(b,'- (void)pp_startTypingAnimation {')
assert 'self.typingAnimationView.hidden = YES' in method(b,'- (void)pp_startTypingAnimation {')
assert 'HUGE_VALF' not in method(n,'- (void)pp_startHeaderLiveAnimations {')
assert 'HUGE_VALF' not in method(s,'- (void)animateHeroIfNeeded')
assert '[container.topAnchor constraintEqualToAnchor:safe.topAnchor]' in method(s,'- (void)setupSearch')
assert 'self.view.keyboardLayoutGuide.topAnchor' in method(s,'- (void)setupCollectionView')
assert 'Color.ppBackground' in c and 'RoundedRectangle(cornerRadius: 19' in c
print('PASS 10 ORION source geometry, accessibility, finite motion and composer isolation checks')
