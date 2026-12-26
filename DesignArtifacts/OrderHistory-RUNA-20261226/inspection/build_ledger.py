from pathlib import Path
import json
repo=Path.cwd()
root=repo/'DesignArtifacts/OrderHistory-RUNA-20261226'
inspect=root/'inspection'
snap=json.loads((inspect/'source-snapshot.json').read_text())
byname={Path(x['path']).name:x for x in snap['files'] if x.get('present')}
defs=[
('surface-view','PPOrderHistorySurfaceView.swift','source'),
('surface-models','PPOrderHistorySurfaceModels.swift','source'),
('surface-controller','PPOrderHistorySurfaceController.swift','source'),
('legacy-host','OrderHistoryViewController.m','source'),
('service-manager','ServicesManager.m','source'),
('service-model','PPServiceViewerScreen.swift','source'),
('product-model','PPOrder.m','source'),
('details-router','PPOrderDetailsRouter.m','source'),
('handoff-rail','PPOrderLivingHandoffRail.swift','source'),
('root-tabs','PPRootTabBarController.m','source'),
('design-system','PurePets-DesignSystem.swift','design-system'),
('tokens','PPDesignTokens.h','design-system'),
('localization-ar','Localizable.strings','localization'),
('unit-tests','PPOrderHistoryResultsTests.swift','test'),
('project-config','project.pbxproj','project-config'),
('image-loader','AppRemoteImage.swift','source')]
sources=[]
for sid,name,kind in defs:
    x=byname.get(name)
    if x: sources.append({'id':sid,'name':name,'kind':kind,'locator':x['path'],'sha256':x['sha256']})
def evidence(sid,loc,obs): return {'sourceId':sid,'locator':loc,'observation':obs}
def row(ident,req,refs,status='unverified',reason='Inspected source only; native runtime behavior was not verified in this phase.'):
    return {'id':ident,'requirement':req,'status':status,'sourceEvidence':refs,
            'targetVerification':{'method':'source-audit','status':status,'reason':reason}}
def na(ident,req,refs,reason):
    r=row(ident,req,refs,'not-applicable',reason); r['reason']=reason; return r
c={}
c['routesAndDeepLinks']=[row('product-and-service-details','Product and service cards open the existing detail routes with the correct record identity.',[
evidence('surface-models','PPOrderHistorySurfaceModels.swift: open(entry:)','Product opens by order ID; service opens by request ID and actor UID.'),
evidence('legacy-host','OrderHistoryViewController.m: PPOrderHistorySurfaceControllerDelegate','UIKit validates current account and presents existing detail routers.')])]
c['reachableStates']=[row('source-defined-states','Loading, populated, cached, empty, filtered-empty, permission-denied and error states remain truthful.',[
evidence('surface-view','PPOrderHistorySurfaceView.swift: notices / canShowEmpty / emptyState / pagination','Modern surface has independent product/service loading, cache, error and empty branches.'),
evidence('legacy-host','OrderHistoryViewController.m: updateEmptyState / finishFetchingWithErrorMessage','Legacy UIKit fallback owns separate loading and error states.')])]
c['rolesAndPermissions']=[row('customer-uid-boundary','Only the authenticated non-anonymous customer reads their own history.',[
evidence('legacy-host','OrderHistoryViewController.m: fetchOrdersReset','Orders query uses currentUserID as userId.'),
evidence('surface-controller','PPOrderHistorySurfaceController.swift: listenForServices','Service listener checks authenticated UID against snapshot customer UID.')])]
c['persistenceAndSchemas']=[row('separate-product-service-models','Keep distinct product/service schemas, timestamps, status models and amount semantics.',[
evidence('product-model','PPOrder.m: customerVisibleStatusKey / customerDisplayTotal','Product lifecycle and display total belong to PPOrder.'),
evidence('service-manager','ServicesManager.m: requestsForOffer','Service request documents are normalized separately.'),
evidence('service-model','PPServiceViewerScreen.swift: PPServiceRequestItem','Service request fields and lifecycle mapping are separate.')])]
c['analytics']=[row('order-history-analytics','Preserve existing Order History analytics events and payloads if present.',[
evidence('legacy-host','OrderHistoryViewController.m','Focused inspection did not establish a complete analytics event contract; verify before implementation.')])]
c['backendContracts']=[row('read-only-backend-boundary','Do not change Firestore schema, security rules, Cloud Functions or lifecycle contracts for this UI redesign.',[
evidence('service-manager','ServicesManager.m: requestsForOffer','Client query and metadata mapping inspected; backend authority not reopened.'),
evidence('legacy-host','OrderHistoryViewController.m: fetchOrdersReset','Client Orders query inspected; infra remains backend authority.')])]
c['loading']=[row('independent-source-loading','Product and service loading states remain independent.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: notices/loading','Each source has its own loading branch.')])]
c['empty']=[row('confirmed-empty-only','Do not show empty history while an applicable source is loading, cached-empty or errored.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: canShowEmpty / emptyState','Empty state is gated on applicable sources being ready and non-cached.')])]
c['partial']=[row('partial-pages','Represent partial product and service pages without implying full history.',[
evidence('surface-controller','PPOrderHistorySurfaceController.swift: listenForServices','Services use limit 30 plus one extra record.'),
evidence('legacy-host','OrderHistoryViewController.m: fetchOrdersReset','Products use page size 12 and a document cursor.')])]
c['stale']=[row('cached-data-honesty','Identify cached records and never present cached-empty as confirmed empty.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: notices / canShowEmpty','Cache notices are independent and cached-empty blocks empty state.')])]
c['delayedAndReconnecting']=[row('reconnect-retry','Keep source-specific retry actions after cached or delayed reads.',[
evidence('surface-view','PPOrderHistorySurfaceView.swift: notices','Product retry delegates to UIKit; service retry restarts its listener.'),
evidence('legacy-host','OrderHistoryViewController.m: scheduleLoadingTimeout','Product initial loading has a bounded timeout.')])]
c['offline']=[row('offline-source-separation','Preserve last available records and identify which source is cached.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: notices','Product and service cache banners are independent.')])]
c['permissionDenied']=[row('permission-denied-recovery','Permission-denied reads are not converted into empty history.',[
evidence('legacy-host','OrderHistoryViewController.m: handleOrdersSnapshot','Product permission denied has a localized error.'),
evidence('surface-controller','PPOrderHistorySurfaceController.swift: listenForServices','Service error remains in service state.')])]
c['error']=[row('source-errors','Show source errors without suppressing valid data from the other source.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: notices','Product and service errors can appear independently.')])]
c['retryAndRecovery']=[row('refresh-and-clear','Keep refresh, retry and clear-filter actions distinct.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: statusMenu / emptyState / notices','Refresh/retry is source-aware; filtered-empty offers clear query.')])]
c['cancellation']=[na('detail-owned-cancellation','The history list does not execute cancellation mutations.',[evidence('surface-models','PPOrderHistorySurfaceModels.swift: open(entry:)','List action only opens the existing detail workflow.')],'Cancellation is not executed by the list; service cancellation belongs to the authorized detail workflow.')]
c['debounce']=[row('search-update-rate','Review search update cadence and large loaded-history behavior before changing debounce.',[evidence('surface-models','PPOrderHistorySurfaceModels.swift: searchText / results','Search recomputes a local projection; no explicit debounce contract was identified.')])]
c['idempotency']=[na('read-only-list','Keep the history list read-only; no business mutation is issued from the list.',[evidence('surface-models','PPOrderHistorySurfaceModels.swift: PPOrderHistorySurfaceStore','Actions are local filters, refresh delegation, paging and detail routing.')],'The list has no write command; detail mutation idempotency belongs to existing detail owners.')]
c['repeatedInput']=[row('repeated-search-filter','Repeated search edits and scope/filter selection must remain stable.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: search / statusMenu','Search and filter are local state; repeated-input runtime behavior was not tested.')])]
c['navigationOwnership']=[row('single-uikit-router-owner','UIKit remains the owner of product/service detail presentation and support routing.',[evidence('legacy-host','OrderHistoryViewController.m: PPOrderHistorySurfaceControllerDelegate','SwiftUI delegates navigation to the existing UIKit host.')])]
c['stableIdentity']=[row('typed-record-identity','Same raw ID across product and service remains two distinct records.',[
evidence('surface-models','PPOrderHistorySurfaceModels.swift: PPOrderHistoryEntry.id','Entry identity includes type.'),
evidence('unit-tests','PPOrderHistoryResultsTests.swift: testSameIDAcrossTypesPromotesBothOnceAndInterleavesRemainingHistory','Existing unit test asserts typed identity.')])]
c['accessibility']=[row('spoken-order-summary','Cards, status, progress, search, filters, navigation and notices expose useful accessible names and values.',[evidence('surface-view','PPOrderHistorySurfaceView.swift: accessibilityLabel / accessibilityValue / spokenSummary','Accessibility labels and combined card summaries are source-defined; VoiceOver not exercised.')])]
c['rtlAndLocalization']=[row('arabic-first-layout','Arabic RTL and English LTR preserve reading order, Beiruti typography and LTR order references/currency.',[
evidence('surface-controller','PPOrderHistorySurfaceController.swift: viewDidLoad','Host sets semantic direction from Language.isRTL.'),
evidence('surface-models','PPOrderHistorySurfaceModels.swift: PPOrderHistoryTypography / PPOrderHistoryLocale','Beiruti and locale are explicitly selected.'),
evidence('localization-ar','Pure Pets/ar.lproj/Localizable.strings','Arabic Order History copy and status strings exist.')])]
c['motionLifecycle']=[row('visibility-and-reduce-motion','Motion respects visibility, app lifecycle, Reduce Motion and assistive interaction.',[
evidence('surface-view','PPOrderHistorySurfaceView.swift: scope animation / PPOrderHistoryPressStyle','Scope and press transitions have reduced-motion handling.'),
evidence('handoff-rail','PPOrderLivingHandoffRail.swift: companionStages / canonicalMotionAllowed','Shared rail gates ambient motion; order history disables continuous animation for exception markers.')])]
c['uploads']=[na('no-upload-surface','Order History list does not upload or attach files.',[evidence('surface-view','PPOrderHistorySurfaceView.swift','No upload action exists in this screen.')],'Uploads are not part of the Order History list.')]
c['paging']=[row('source-specific-paging','Preserve different product/service page sizes, cursor/limit semantics and load-more behavior.',[
evidence('legacy-host','OrderHistoryViewController.m: fetchOrdersReset','Products use page size 12 and document cursor.'),
evidence('surface-controller','PPOrderHistorySurfaceController.swift: listenForServices','Services use 30 plus one extra for hasMore.')])]
c['sorting']=[row('source-timestamp-sorting','Keep product and service source timestamps distinct; do not invent a shared event time.',[
evidence('legacy-host','OrderHistoryViewController.m: fetchOrdersReset','Products sort by createdAt descending.'),
evidence('service-manager','ServicesManager.m: requestsForOffer','Services sort by updatedAt descending.')])]
c['filtering']=[row('type-specific-status-filters','Search and status filtering preserve product/service status semantics and counts.',[
evidence('surface-view','PPOrderHistorySurfaceView.swift: statusMenu / filterAction','Status menu is grouped by Products and Services.'),
evidence('surface-models','PPOrderHistorySurfaceModels.swift: PPOrderHistoryResults','Combined results preserve typed identity and scope.')])]
c['validation']=[row('safe-search-and-state-normalization','Search normalization and status mapping remain bounded to customer-visible fields.',[
evidence('surface-models','PPOrderHistorySurfaceModels.swift: normalized search projection','Search normalizes digits and text.'),
evidence('unit-tests','PPOrderHistoryResultsTests.swift: testSearchUnderstandsArabicDigitsPetAndBusinessButExcludesPrivateInstructions','Test covers Arabic digits and excludes private notes.')])]
ledger={
"schemaVersion":"8.0",
"scope":{"target":"Pure Pets Users iOS — Order History screen (iPhone)","mode":"redesign","platform":"ios"},
"sources":sources,
"contracts":c,
"inspectionNotes":{
"phase":"inspect","modelTier":"inspection","modelConfirmedByUser":True,
"designDirectionStarted":False,"nativeBuildRun":False,"unitTestsRun":False,"nativeRuntimeCaptured":False,
"screenDataAccessed":"No live customer records; only supplied screenshots and source code.",
"testSource":"Five PPOrderHistoryResultsTests exist in Pure PetsTests; source inspected, not executed.",
"screenArchitecture":"iOS 17+ SwiftUI surface embedded in UIKit. iOS 15–16 legacy UIKit fallback. Shared bottom dock is global.",
"progressPresentation":"Normal service and product states use PPOrderHistorySteps. Product exceptions use PPOrderLivingHandoffRail with animatesContinuously=false. The rail is also shared by Home and Order Details.",
"sourceAudit":"RUNA audit_apple_ui_source is STATIC_HINT, not proof. Zero hints in modern surface/controller/models; four heuristic hints on the shared rail and eight on the legacy host. Source inspection shows the rail explicitly gates Reduce Motion, VoiceOver, Switch Control and app visibility; the order-history exception usage disables continuous animation. Legacy hero entrance is a candidate Reduce Motion review only if the iOS 15–16 fallback is included."
}}
notes=inspect/'behavior-ledger-notes.json'
if (inspect/'behavior-ledger.json').exists():
    notes.write_text((inspect/'behavior-ledger.json').read_text())
(inspect/'behavior-ledger.json').write_text(json.dumps(ledger,ensure_ascii=False,indent=2)+'\n')
print("Wrote schema 8.0 ledger",len(c),"domains",len(sources),"sources")
