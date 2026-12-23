import test from "node:test";
import assert from "node:assert/strict";
import {purePetsBrief} from "./helpers/brand-fixture.mjs";
import {inventionRequest} from "./helpers/invention-fixture.mjs";
import {craftFixture,craftRequest} from "./helpers/luma-craft-fixture.mjs";
import {encodeRgbPng,encodeSyntheticScreenPng} from "./helpers/png.mjs";
import {validateBrandBrief} from "../src/core/brand-brief.mjs";
import {evaluateLumaCraft} from "../src/core/luma-craft.mjs";
import {harmonizePerceptualChroma} from "../src/core/chroma-harmonizer.mjs";
import {analyzeSemanticTopology} from "../src/core/topology-graph.mjs";
import {planInventionStrategy,prepareInventionRound} from "../src/core/invention-strategy.mjs";
import {auditAppleUISource} from "../src/analyzers/apple-ui-source.mjs";
import {simulateSpringPhysics} from "../src/core/spring-physics.mjs";
import {stressDynamicTypeReflow} from "../src/core/type-stress.mjs";
import {calibrateOpticalTypography} from "../src/analyzers/typography.mjs";
import {measurePngCapture,appearanceContradictions,perceptualDistinctnessContradictions} from "../src/core/visual-metrics-policy.mjs";
import {createToolRegistry} from "../src/mcp/tool-registry.mjs";

// C05, N01 and M10 reuse the complete journey, domain and review tests in their own suites.
const brand = edit => {const b=purePetsBrief();edit(b);return validateBrandBrief(b);};
function craft(edit){
  const packet=craftFixture("ios"),request={...craftRequest("ios"),brandSystem:"pure-pets"};
  edit(packet.variants[0],packet);
  return evaluateLumaCraft(packet,request);
}
const palette={ppPrimary:"#CB2654",ppBackground:"#FFFFFF",ppTextPrimary:"#2A1D21",ppSurface:"#FFFFFF",ppError:"#FF3B30",ppTextSecondary:"#75666B"};
const roles={ppDestructive:{token:"ppError",source:"Fixture / approved shared error treatment"}};
test("B01 valid structure is insufficient for approval",()=>{
  const r=validateBrandBrief(purePetsBrief());
  assert.ok(r.valid && !r.brandReadyForImplementation && !r.purePetsReady);
});
test("B02 unknown token evidence",()=>assert.equal(brand(b=>b.colorRoles[0].sourceEvidenceId="missing").valid,false));
test("B03 artwork protection",()=>assert.equal(brand(b=>b.logoUse.reconstructionForbidden=false).valid,false));
test("B04 normalize and reject repeated logo restrictions",()=>{
  for(const rules of [["trace","trace","trace"],["Trace"," trace!","distort"],["stretch","","draw"]])assert.equal(brand(b=>b.logoUse.prohibited=rules).valid,false);
});
test("B05 prevent substitution of another business",()=>{
  assert.equal(brand(b=>b.brandName="Example Insurance").valid,false);
  assert.ok(brand(b=>b.brandName="بيور بيتس").valid);
});
test("B06 Arabic-first order",()=>assert.equal(brand(b=>b.localeOrder=["en","ar"]).valid,false));
test("B07 semantic primary color",()=>assert.equal(brand(b=>b.colorRoles[0].token="#CB2654").valid,false));
test("B08 explicit role binding, collision and evidence",async()=>{
  const call = roleBindings => createToolRegistry().call("harmonize_perceptual_chroma",{palette,mode:"light",roleBindings});
  const r=await call(roles);
  assert.ok(r.valid && r.coverage.missing.length===0 && !r.resolvedRoles[0].authorityVerified);
  assert.ok((await call({})).coverage.missing.includes("ppDestructive"));
  assert.equal((await call({ppDestructive:{token:"ppError",source:" "}})).valid,false);
  assert.equal(harmonizePerceptualChroma({palette:{...palette,ppDestructive:"#000000"},roleBindings:roles}).valid,false);
  assert.ok(!Object.hasOwn(palette,"ppDestructive"));
});
test("B09 detect unauthorized typography in briefs and text runs",()=>{
  for(const fontFamily of ["Comic Sans MS","Beiruti Fake"]){
    assert.equal(brand(b=>b.typography={fontFamily}).valid,false);
    assert.equal(craft(v=>v.text[0].fontFamily=fontFamily).valid,false);
  }
  const b=purePetsBrief();b.typography={fontFamily:"Beiruti-SemiBold",sourceEvidenceId:"pp-source"};
  const authority={brandAuthorityResolved:true,tokenValuesVerified:true,approvedLogoVerified:true};
  assert.equal(validateBrandBrief(b,authority).purePetsReady,false);
  assert.ok(validateBrandBrief(b,{...authority,typographyVerified:true}).purePetsReady);
  assert.ok(craft(v=>v.text[0].fontFamily="Beiruti").valid);
});
test("B10 light and dark secondary text",()=>{
  for(const mode of ["light","dark"]){
    const colors=mode==="light"?palette:{...palette,ppBackground:"#22171C",ppTextPrimary:"#FFFFFF",ppTextSecondary:"#CDC1C5"};
    const r=harmonizePerceptualChroma({palette:colors,roleBindings:roles,mode});
    assert.ok(r.contrastEvaluations.some(c=>c.pair.includes("Secondary")&&c.contrastRatio>=4.5));
  }
});
const request=inventionRequest({platform:"ios",profile:"OMEGA",budgetMinutes:90});
const first={id:"one",topology:{dominantContainer:"cards",navigationFlow:"bottom sheet",interactionModel:"tap",stateDistribution:"local"},mechanisms:["Tap product","Choose size"]};
const compare=next=>analyzeSemanticTopology({domain:"shopping",concepts:[first,{...next,id:"two"}]}).comparisons[0].verdict;
function probe(id,...phrases){
  for(const fact of phrases){
    const result=prepareInventionRound({request,round:2,priorDiscoveries:[fact]}).execution.comparison;
    assert.ok(result.experiments.some(e=>e.id===id && e.evidence===fact),fact);
  }
}
test("C01 require divergent prototypes and adaptive rounds",()=>{
  const s=planInventionStrategy(request).strategy;
  assert.ok(s.minimumConcepts>=6 && s.minimumRounds>=3);
});
test("C02 renamed duplicate",()=>assert.match(compare({...first,name:"Renamed"}),/DUPLICATE/u));
test("C03 same selection task in Arabic",()=>{
  const translated={topology:{dominantContainer:"بطاقات",navigationFlow:"ورقة سفلية",interactionModel:"نقرة",stateDistribution:"محلي"},mechanisms:["اضغط على المنتج","اختر المقاس"]};
  assert.match(compare(translated),/DUPLICATE/u);
  translated.topology.dominantContainer="واجهات مصغّرة";
  assert.doesNotMatch(compare(translated),/GENUINE/u);
});
test("C04 conversational alternative with a different owner",()=>{
  assert.match(compare({topology:{dominantContainer:"chat",navigationFlow:"stack",interactionModel:"swipe",stateDistribution:"distributed"},
    mechanisms:["Discuss preferences","Review assistant proposal"]}),/GENUINE/u);
});
test("C06 screen reader access",()=>probe("direct-access","Screen reader focus skips the final action.","قارئ الشاشة لا يصل إلى التأكيد"));
test("C07 slow image on reuse",()=>probe("reuse","Delayed image after scroll","تظهر صورة أخرى بعد التمرير"));
test("C08 recover dropped connection without duplicate quantity",()=>probe("recovery","Offline retry doubled the order quantity.","تضاعفت الكمية بعد انقطاع الاتصال","تكرار الطلب بعد المحاولة"));
test("C09 interrupted transitions",()=>probe("continuity","Interrupt animation before reaching the cart.","توقفت الحركة عند العودة إلى السلة"));
test("C10 mixed direction price",()=>probe("reading-order","RTL price overlaps the currency symbol.","تداخل السعر مع النص العربي"));
const scan=(source,id)=>auditAppleUISource(source,"swiftui").findingIds.includes(id);
const spring = (overrides={})=>simulateSpringPhysics({spring:{response:0.24,dampingRatio:0.9,...overrides}});
test("M01 reject invalid parameters",()=>{
  for(const opts of [{response:0},{dampingRatio:-1},{initialVelocity:Infinity}])assert.equal(spring(opts).valid,false);
});
test("M02 slow tap warning",()=>assert.ok(spring({response:1.1}).tactileAssessment.hazards.some(h=>h.kind==="sluggish-feedback-hazard")));
test("M03 excessive bounce warning",()=>assert.ok(spring({dampingRatio:.35,allowOvershoot:false}).tactileAssessment.hazards.some(h=>h.kind==="forbidden-overshoot")));
test("M04 repeating animation needs a lifecycle",()=>{
  for(const id of ["decorative-infinite-animation","repeating-motion-lifecycle-missing"])assert.ok(scan("Color.red.animation(.easeIn.repeatForever(),value:x)",id));
});
test("M05 velocity survives serialization",()=>{
  const a=spring(),b=spring({initialVelocity:8});
  assert.notEqual(a.swiftCodeRecommendation,b.swiftCodeRecommendation);
  assert.match(b.swiftCodeRecommendation,/initialVelocity: 8\)/u);
  assert.notEqual(a.analyticalParameters.settlingTimeSeconds,b.analyticalParameters.settlingTimeSeconds);
});
test("M06 preserve the card press physics",()=>{
  const r=spring();
  assert.ok(Math.abs(r.analyticalParameters.settlingTimeSeconds-.202)<.002);
  assert.equal(r.analyticalParameters.overshootPercent,.2);
  assert.ok(r.tactileAssessment.passedBudget);
});
test("M07 unrounded SwiftUI physics for all three spring regimes",()=>{
  for(const dampingRatio of [.4,1,1.25])for(const velocity of [0,8,-1.25]){
    const r=spring({dampingRatio,initialVelocity:velocity,mass:1.125});
    const {mass,stiffness,damping,initialVelocity}=r.physicalInputs;
    assert.equal(r.swiftCodeRecommendation,"Animation.interpolatingSpring(mass: "+mass+", stiffness: "+stiffness+", damping: "+damping+", initialVelocity: "+initialVelocity+")");
    assert.ok(Math.abs(damping/(2*Math.sqrt(mass*stiffness))-dampingRatio)<1e-9);
  }
});
const motionWarning=s=>scan(s,"reduce-motion-missing");
test("M08 respect inline Reduce Motion",()=>{
  assert.ok(motionWarning("Image().animation(.default, value: x)"));
  assert.ok(!motionWarning("Image().animation(reduceMotion ? nil : .default, value: x)"));
});
test("M09 resolve the referenced computed property within its own type",()=>{
  const body="struct Card { var body: some View { Image().animation(placementAnimation, value: state.isPresented) } ";
  const prop="var placementAnimation: Animation? { guard state.isEnabled, !reduceMotion else { return nil }; return .default }";
  assert.ok(!motionWarning(body+prop+"}"));
  assert.ok(motionWarning(body+"} struct Other { "+prop+"}"));
  assert.ok(motionWarning(body+prop.replace("placementAnimation","other")+"}"));
});
test("N02 removed action",()=>assert.ok(craft(v=>v.controls.pop()).errors.some(e=>e.includes("Missing action"))));
test("N03 duplicate action",()=>assert.ok(craft(v=>v.controls[1].actionId=v.controls[0].actionId).errors.some(e=>e.includes("Duplicate action"))));
test("N04 stable reusable item identity",()=>{
  assert.ok(scan("ForEach(items.indices, id: \\.self) { i in show(items[i]) }","mutable-index-identity"));
  assert.ok(!scan("ForEach(items, id: \\.id) { item in show(item) }","mutable-index-identity"));
});
test("N05 equivalent action without gesture",()=>{
  const s="Image().onTapGesture { choose() }", k="gesture-only-essential-action";
  assert.ok(scan(s,k) && !scan(s+".accessibilityAction { choose() }",k));
});
test("N06 check both target dimensions",()=>{
  for(const [w,h,ok] of [[36,36,false],[44,38,false],[44,44,true]])assert.equal(craft(v=>Object.assign(v.controls[2],{width:w,height:h})).valid,ok);
});
test("N07 physical and logical directions",()=>{
  const id="physical-direction-layout";
  assert.ok(!scan("view.leadingAnchor.constraint(equalTo: other.trailingAnchor)",id));
  for(const side of ["left","right"])assert.ok(scan("view."+side+"Anchor",id));
});
test("N08 task suspension versus blocking",()=>{
  const id="main-thread-blocking";
  assert.ok(!scan("try? await Task.sleep(nanoseconds: 3_500_000_000)",id));
  assert.ok(!scan("try await Task<Void, Never>.sleep(for: .seconds(1))",id));
  assert.ok(scan("try await Task.sleep(for: .seconds(1)); Thread.sleep(forTimeInterval: 1)",id));
  assert.ok(scan("sleep(1)",id));
});
test("N09 labels cannot leak between buttons",()=>{
  const bare='Button { if ok { buy() } } label: { Image(systemName:"cart") }';
  const named=bare+'.frame(height:44).accessibilityLabel("Buy")';
  for(const s of [bare+named,named+bare,'Button(action: buy) { Image("cart") }'+named]){
    assert.equal(auditAppleUISource(s).findings.filter(f=>f.id==="accessibility-name-missing").length,1);
  }
  assert.ok(!scan(named+named,"accessibility-name-missing"));
});
const reflow=(opts={})=>stressDynamicTypeReflow({container:{id:"item",orientation:"adaptive",availableWidthPt:175,
  elements:[{id:"price",type:"text",baseWidthPt:50,baseHeightPt:18},{id:"stock",type:"text",baseWidthPt:96,baseHeightPt:18}],...opts}});
test("N10 Dynamic Type reflow",()=>{
  const s=reflow().scaleEvaluations;
  assert.equal(Object.keys(s).length,12);
  assert.ok(s.large.fitsInSingleRow && s.accessibility5.reflowToVerticalRequired);
});
const screens=[3,134,905].map(seed=>measurePngCapture(encodeSyntheticScreenPng({width:320,height:480,seed})));
test("V01 pixel appearance",()=>{
  for(const s of screens) {
    assert.equal(appearanceContradictions(s,{colorScheme:"light"},"sample").length,0);
    assert.ok(appearanceContradictions(s,{colorScheme:"dark"},"sample").some(x=>x.includes("dark")));
  }
});
test("V02 different screen hashes and duplicates",()=>{
  assert.equal(perceptualDistinctnessContradictions(new Map(screens.entries())).length,0);
  assert.ok(perceptualDistinctnessContradictions(new Map([["a",screens[0]],["b",screens[0]]])).length>0);
});
test("V03 measure foreground on the declared surface",()=>{
  for(const [foreground,background,ok] of [["#75666B","#FFFFFF",true],["#FF3B30","#FFEDEC",false],["#FF9500","#FFF5E8",false],["#34C759","#EDFAF0",false]]){
    assert.equal(craft(v=>Object.assign(v.text[0],{foreground,background})).valid,ok);
  }
});
test("V04 find local low contrast on a legible page and exclude solid icons",()=>{
  const w=360,h=480;
  for(const [ink,strokes,expected] of [[[255,59,48],8,true],[[36,24,30],8,false],[[255,59,48],2,false]]){
    const rgb=Buffer.alloc(w*h*3,255);
    for(let y=0;y<h;y++)for(let x=0;x<w;x++){
      if(y<42)rgb.set([25,25,32],(w*y+x)*3);
      if(y>=270 && y<304 && x>=90 && x<210){
        const glyph=y>279 && y<295 && x>=103 && x<103+strokes*11 && (x-103)%11<5;
        rgb.set(glyph?ink:[255,237,236],(w*y+x)*3);
      }
    }
    const m=measurePngCapture(encodeRgbPng(w,h,rgb));
    assert.ok(m.statistics.estimatedTextContrast>7 && m.localContrast.scanComplete);
    assert.equal(appearanceContradictions(m,{colorScheme:"light"},"card").some(e=>e.includes("low-contrast label")),expected);
  }
});
test("V05 text bounds outside ledgers",()=>{
  for(const field of ["frame","bounds","inline"])for (const x of [100,140]){
    const result=craft((v,p)=>{
      p.screenType="task";
      const box={x:40,y:300,width:100,height:22};
      const role=(id,x)=>({...v.text[0],id,...(field==="inline"?{...box,x}:{[field]:{...box,x}})});
      v.text=[role("title",40),role("fact",x)];
    });
    assert.equal(result.valid,x===140,result.errors.join());
  }
});
test("V06 prevent inaccessible controls",()=>{
  assert.ok(craft(v=>Object.assign(v.controls[2],v.controls[1],{id:"logout",actionId:"logout"})).errors.some(e=>e.includes("Overlapping")));
  assert.ok(craft(v=>v.controls[0].x=300).errors.some(e=>e.includes("out-of-bounds")));
});
test("V07 price baseline in both directions",()=>{
  for(const direction of ["ltr","rtl"])assert.ok(craft((v,p)=>{
    p.variants.find(row=>row.direction===direction).ledgerRows[0].amount.baseline-=7;
  }).errors.some(e=>e.includes("baseline")));
});
test("V08 all direction, theme and size combinations",()=>{
  assert.ok(craft((v,p)=>p.variants.pop()).errors.some(e=>e.includes("matrix")));
});
test("V09 spacing, padding, reflow and malformed geometry",()=>{
  const r=reflow({availableWidthPt:148,spacingPt:6}).scaleEvaluations.large;
  assert.ok(r.reflowToVerticalRequired && r.totalHorizontalWidthPt===152 && r.requiredHeightPt===42);
  assert.ok(reflow({availableWidthPt:150,horizontalPaddingPt:3}).scaleEvaluations.large.reflowToVerticalRequired);
  assert.ok(!reflow({spacing:-1}).valid && !reflow({spacingPt:4,spacing:7}).valid);
});
test("V10 Arabic diacritics and currency",()=>{
  for(const [lineHeightMultiplier,warning] of [[1.10,true],[1.40,false]]){
    const r=calibrateOpticalTypography({mixedStringSample:"قِطَط ٩٥ ر.ق QAR",lineHeightMultiplier,hasTashkeel:true});
    assert.equal(r.hazards.some(h=>h.kind.includes("tashkeel")),warning);
  }
});
