from pathlib import Path
import re
root=Path(__file__).resolve().parents[2]
u=root/'Pure Pets IOS/Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
a=root/'Pure Pets Admin/PurePetsAdmin'
p=(u/'Presentation/PPHomePresentationPlan.swift').read_text()
v=(u/'Views/HomeView.swift').read_text()
b=(u/'Bridge/PPHomeDataBridge.m').read_text()
admin=(a/'Features/Operations/HomeControlView.swift').read_text()
legacy=(a/'HomeControl/PPHomeControlPanelViewController.m').read_text()
assert 'PPHomePartnerFeature(' not in v
assert 'publishedModulesInOrder' in p and 'publishedModulesInOrder' in v
assert 'prefix(PPHomePresentationLimits.commerceRails)' not in p
assert 'presentsCategoryBrowsing(' not in v
assert 'foodIndex' not in b
assert 'sectionID: 17, type: "PPHomeSectionMarketplaceHero"' in admin
catalog=re.findall(r'HomeSectionCatalogItem\(sectionID: (\d+), type: "([^"]+)", labelKey: "([^"]+)".*?defaultVisible: (true|false)',admin)
fallback=re.findall(r'HomeConfigSection\(id: (\d+), type: "([^"]+)", isVisible: (true|false)',(u/'State/HomeViewState.swift').read_text())
assert [(i,t,d) for i,t,k,d in catalog]==fallback
for lang in ('en','ar'):
    def strings(path):
        return dict(re.findall(r'^"([^"]+)"\s*=\s*"([^"]*)";',path.read_text(),re.M))
    x=strings(a/f'{lang}.lproj/Localizable.strings')
    y=strings(root/f'Pure Pets IOS/Pure Pets/{lang}.lproj/Localizable.strings')
    for i,t,k,d in catalog: assert x[k]==y[k], (lang,i,k)
assert 'moveRelative(sectionID: sectionID, offset: -1)' in admin and 'moveRelative(sectionID: sectionID, offset: 1)' in admin
assert 'let displayed = filteredSections' in admin and 'sections.insert(item, at: target)' in admin
assert 'expectedVersion' in admin and 'addSnapshotListenerWithIncludeMetadataChanges:YES' in b
print(f'PASS {len(catalog)} section identities, defaults, names and publication/render contracts')
