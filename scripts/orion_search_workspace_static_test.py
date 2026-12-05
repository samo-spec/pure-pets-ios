"""Source contracts only. These assertions do not establish native visual proof."""
from pathlib import Path
import re, subprocess
root=Path(__file__).resolve().parents[1]
relative='Pure Pets/MainApp/ModrenAppVC/Search/PPSearchViewController.m'
source=(root/relative).read_text()
baseline=subprocess.check_output(['git','show','HEAD:'+relative],cwd=root,text=True)
def method(s,sig):
    a=s.index(sig); b=re.search(r'^[-+] \(',s[a+len(sig):],re.M)
    return s[a:a+len(sig)+b.start()] if b else s[a:]
checks=[]
def check(label,ok):
    assert ok,label
    checks.append(label)
    print('PASS',label)
for sig in ['- (void)executeSearchForQuery:', '- (NSArray<id> *)rankedResultsFromItems:', '- (void)performSearchDebounced:', '- (void)applySegmentFilter', '- (void)didTapImageSearchButton', '- (void)pp_presentImageSearchSourceSheet', '- (void)PPUniversalCell_tapCard:', '- (void)pp_novaButtonTapped']:
    check('Preserved '+sig,method(source,sig)==method(baseline,sig))
field=method(source,'- (void)setupSearch')
check('Top-anchored input', '[container.topAnchor constraintEqualToAnchor:safe.topAnchor]' in field)
check('48pt photo control','[camera.widthAnchor constraintEqualToConstant:48]' in field and '[camera.heightAnchor constraintEqualToConstant:48]' in field)
check('Native placeholder', 'field.attributedPlaceholder' in field)
check('Keyboard layout guides', 'self.view.keyboardLayoutGuide.topAnchor' in method(source,'- (void)setupCollectionView'))
check('No decorative backdrop', 'CAGradientLayer' not in method(source,'- (void)setupBackdrop'))
check('Scope selection is accessible', 'UIAccessibilityTraitSelected' in method(source,'- (void)pp_applySegmentButton:'))
check('RTL direction and expandable scopes','Language.semanticAttributeForCurrentLanguage' in method(source,'- (void)setupHeroHeader') and 'equalWidth.priority = UILayoutPriorityDefaultHigh' in source)
check('Accessibility grid','UIContentSizeCategoryIsAccessibilityCategory' in method(source,'- (void)setupCollectionView'))
check('Examples use real query owner','[self searchTextFieldEditingChanged:self.searchTextField]' in method(source,'- (void)pp_searchExampleTapped:'))
check('Text search invalidates old requests','self.currentSearchRequestID += 1;' in method(source,'- (void)handleSearchQueryUpdateWithRawText:'))
check('Image search cancels old debounce','dispatch_block_cancel(self.pendingDebounceBlock)' in method(source,'- (void)runDirectImageSearch:'))
check('Persistent image recovery','strongSelf.imageSearchFailed = YES;' in method(source,'- (void)runDirectImageSearch:') and 'self.imageSearchFailed' in method(source,'- (void)pp_searchRecoveryTapped'))
check('No delayed reusable-cell animations','dispatch_after' not in method(source,'- (void)pp_animateVisibleImageSearchResultsIfNeeded'))
rail=method(source,'- (void)pp_updateSearchProgress')
check('Rail follows actual work','self.isSearching || self.imageSearchLoadingVisible' in rail)
check('Activity respects app lifecycle and Reduce Motion','UIApplicationStateActive' in rail and '!UIAccessibilityIsReduceMotionEnabled()' in rail and 'self.searchPresentationVisible' in rail)
check('RTL sweep and stop','rtl ? width + extent/2 : -extent/2' in rail and 'removeAnimationForKey:@"pp.search.activity"' in rail)
check('No per-layout restart','animationForKey:@"pp.search.activity"' in rail and 'self.searchProgressWidth-width' in rail)
check('No invented progress fraction','position.x' in rail and 'progress =' not in rail)
check('Motion stops on departure','self.searchPresentationVisible = NO;' in method(source,'- (void)viewWillDisappear:'))
for lang in ['en','ar']:
    text=(root/f'Pure Pets/{lang}.lproj/Localizable.strings').read_text()
    keys=set(re.findall(r'@"(SearchDock[^"]+)"',source))
    check(lang+' localization keys',all(f'"{k}" =' in text for k in keys))
print(f'{len(checks)}/{len(checks)} source-contract checks passed')
