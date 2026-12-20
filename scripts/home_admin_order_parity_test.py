from pathlib import Path
import re
root=Path(__file__).resolve().parents[2]
consumer=Path(__file__).resolve().parents[1]/'Pure Pets'
u=consumer/'MainApp/ModrenAppVC/SwiftUIHome'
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
    y=strings(consumer/f'{lang}.lproj/Localizable.strings')
    for i,t,k,d in catalog: assert x[k]==y[k], (lang,i,k)
assert 'moveRelative(sectionID: sectionID, offset: -1)' in admin and 'moveRelative(sectionID: sectionID, offset: 1)' in admin
assert 'let displayed = filteredSections' in admin and 'sections.insert(item, at: target)' in admin
assert 'expectedVersion' in admin and 'addSnapshotListenerWithIncludeMetadataChanges:YES' in b
print(f'PASS {len(catalog)} section identities, defaults, names and publication/render contracts')

# The backend, Swift registry, Obj-C bridge, both Admin editors and the
# actual renderer must agree, not just the two Swift fallback arrays.
backend=(root/'Pure Pets Infra/functions/homeConfig.js').read_text()
server=dict(re.findall(r'\[(\d+), "(PPHomeSection\w+)"\]',backend.split('const SECTION_TYPES = new Map([',1)[1].split(']);',1)[0]))
assert len(catalog)==23 and server=={i:t for i,t,k,d in catalog}
enum=(u.parents[2]/'EnumValues.h').read_text()
# Resolve the Obj-C type names from their persisted enum values.
enum_pairs=dict(re.findall(r'(PPHomeSection\w+)\s*=\s*(\d+)',enum.split('typedef NS_ENUM(NSInteger, PPHomeSection)',1)[1].split('};',1)[0]))
assert enum_pairs=={t:i for i,t,k,d in catalog}
bridge_order=b.split('- (NSArray<NSNumber *> *)defaultSectionOrder',1)[1].split('- (NSString *)defaultTypeForSectionID',1)[0]
assert re.findall(r'@\((PPHomeSection\w+)\)',bridge_order)==[t for i,t,k,d in catalog]
legacy_rows=re.findall(r'PPHomeSectionMetaWithValues\((PPHomeSection\w+), @"(PPHomeSection\w+)",.*?, (YES|NO), (YES|NO), (YES|NO)\)',legacy)
assert [(enum_pairs[t],t,str(v=="YES").lower()) for _,t,v,_,_ in legacy_rows]==fallback
assert 'catalogVersion": Self.catalogVersion' in admin and 'zip(rows, publishingSections)' in admin
assert 'HTTPSCallableWithName:@"publishHomeConfig"' in legacy and 'setData:payload' not in legacy
assert 'getDocument(source: .server)' in admin and 'FIRFirestoreSourceServer' in legacy
assert 'requirePermission(request, "home_control.manage")' in backend and 'writeAuditLog' in backend
assert 'configVersion' in backend and 'publishReceipt(nextVersion, commandId, sections)' in backend
assert 'sectionID != PPHomeSectionMarketplaceHero && sectionID != PPHomeSectionProviderCategoryNav' in b
print('PASS backend + native catalogs + bridge order + legacy publisher + server acknowledgement parity')

# Living Companion toggle sync is an additive global boolean, not a catalog row.
repo=(u/'Data/HomeRepository.swift').read_text()
model=(u/'State/HomeViewState.swift').read_text()
adapter=(u/'Data/HomeModelAdapter.swift').read_text()
store=(u/'State/HomeStore.swift').read_text()
header=(u/'Bridge/PPHomeDataBridge.h').read_text()
assert 'public var useLivingCompanion: Bool = true' in admin
assert 'loadedSettings.useLivingCompanion = (data["useLivingCompanion"] as? Bool) ?? true' in admin
assert 'binding: $viewModel.globalSettings.useLivingCompanion' in admin
assert '"useLivingCompanion": publishingSettings.useLivingCompanion' in admin
assert 'response["useLivingCompanion"] as? Bool == publishingSettings.useLivingCompanion' in admin
assert '"useLivingCompanion",' in backend.split('const BOOLEAN_FIELDS',1)[1].split(']);',1)[0]
assert 'result.useLivingCompanion = config.useLivingCompanion' in backend
assert 'PPHomeBridgeConfigLivingCompanionKey = @"useLivingCompanion"' in b
assert 'PPHomeBridgeBoolValue(payload[PPHomeBridgeConfigLivingCompanionKey], YES)' in b
assert 'PPHomeBridgeBoolValue(data[PPHomeBridgeConfigLivingCompanionKey], YES)' in b
assert 'PPHomeBridgeConfigLivingCompanionKey : @(useLivingCompanion)' in b
assert b.count('glowsFaded, pureLensVisible, useLivingCompanion,') == 2
assert 'BOOL useLivingCompanion,' in header
assert 'useLivingCompanion: Bool,' in repo and 'useLivingCompanion: useLivingCompanion' in repo
assert 'var useLivingCompanion: Bool = true' in model
assert 'useLivingCompanion: useLivingCompanion' in adapter and 'useLivingCompanion: useLivingCompanion' in store
assert 'if previousLivingCompanion != state.config.useLivingCompanion {\n                restartHeroRotation()' in store
assert 'heroRotationTask?.cancel()' in store and '!state.config.useLivingCompanion' in store
assert 'if store.state.config.useLivingCompanion {' in v and 'store.state.config.useLivingCompanion && plan.containsModule(rawID: 0)' in v
assert 'static let UseLivingCompanion' not in v
for lang in ('ar','en'):
    strings=(a/f'{lang}.lproj/Localizable.strings').read_text()
    assert strings.count('"HomeControl_LivingCompanion"')==1
    assert strings.count('"HomeControl_LivingCompanion_Description"')==1
print('PASS Living Companion toggle sync: Admin draft/receipt, backend, cache/listener, Swift bridge/store, hero and timer selection')
