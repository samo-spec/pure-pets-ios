import {declaredBrandFonts,validBrandFont} from './brand-brief.mjs';
import {hasSubstantiveText,isRecord,sameStringSet} from '../evidence/primitives.mjs';

export const LUMA_TARGET_POINTS=97000;
export const LUMA_MINIMUM_DIMENSION=97;
const meaningful=v=>hasSubstantiveText(v,{minimumLength:24,minimumUniqueTokens:5});
const key=v=>typeof v==='string'&&/^[a-z][a-z0-9._-]{0,127}$/.test(v);
const positive=v=>Number.isFinite(v)&&v>0;
const boundedRect=r=>isRecord(r)&&[r.x,r.y,r.width,r.height].every(Number.isFinite)
 &&r.x>=0&&r.y>=0&&positive(r.width)&&positive(r.height);
const inside=(r,b)=>boundedRect(r)&&boundedRect(b)&&r.x>=b.x&&r.y>=b.y
 &&r.x+r.width<=b.x+b.width&&r.y+r.height<=b.y+b.height;
const overlap=(a,b)=>Math.min(a.x+a.width,b.x+b.width)>Math.max(a.x,b.x)
 &&Math.min(a.y+a.height,b.y+b.height)>Math.max(a.y,b.y);
const unique=values=>new Set(values).size===values.length;
const limit=(v,min,max)=>Array.isArray(v)&&v.length>=min&&v.length<=max;
const themeModes=['light','dark'];
const directions=['ltr','rtl'];
const fontScales=[1,2];
const lum=s=>{
 if(typeof s!=='string'||!/^#[a-f0-9]{6}$/i.test(s))return NaN;
 const [r,g,b]=[1,3,5].map(i=>parseInt(s.slice(i,i+2),16)/255)
  .map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4);
 return .2126*r+.7152*g+.0722*b;
};
function contrast(a,b){const x=lum(a),y=lum(b);return (Math.max(x,y)+.05)/(Math.min(x,y)+.05);}
function inspectLedger(v,errors){
 const rows=v.ledgerRows;
 if(!limit(rows,2,16)||!unique(rows.map(r=>r?.id))){
  errors.push('At least two representative ledger row layouts required: '+v.id);return;
 }
 const anchors={inline:[],stacked:[]};
 const baseline=(t)=>boundedRect(t)&&Number.isFinite(t.baseline)
  &&t.baseline>=t.y&&t.baseline<=t.y+t.height;
 const frames=[];
 for(const r of rows){
  if(!isRecord(r)||!key(r.id)||!['inline','stacked'].includes(r.layout)
   ||!inside(r.frame,v.content)||!inside(r.amount,r.frame)||!inside(r.identity,r.frame)
   ||!baseline(r.amount)||!baseline(r.identity)||r.amount.direction!=='ltr'){
   errors.push('Invalid ledger row, monetary direction or text geometry: '+v.id);continue;
  }
  if(overlap(r.amount,r.identity))errors.push('Ledger amount obscures identity: '+v.id+'/'+r.id);
  if(r.layout==='inline'){
   if(Math.abs(r.amount.baseline-r.identity.baseline)>2)
    errors.push('Ledger optical baseline mismatch: '+v.id+'/'+r.id);
   if(v.direction==='rtl'?r.amount.x>=r.identity.x:r.amount.x<=r.identity.x)
    errors.push('Ledger amount must occupy logical trailing column: '+v.id+'/'+r.id);
  }
  if(r.layout==='stacked'&&r.amount.y<r.identity.y+r.identity.height)
   errors.push('Stacked ledger amount overlaps or precedes identity: '+v.id+'/'+r.id);
  const anchor=r.layout==='stacked'||v.direction==='rtl'?r.amount.x:r.amount.x+r.amount.width;
  anchors[r.layout].push(anchor);
  frames.push(r.frame);
 }
 for(const group of Object.values(anchors))if(group.length>1&&Math.max(...group)-Math.min(...group)>2)
  errors.push('Ledger monetary column misaligned: '+v.id);
 for(let i=0;i<frames.length;i++)for(let j=i+1;j<frames.length;j++)if(overlap(frames[i],frames[j]))
  errors.push('Ledger rows overlap: '+v.id);
}
/** Check declared geometry and semantics; native pixels, actual action coverage and art quality require independent proof. */
export function evaluateLumaCraft(packet,request){
 const errors=[],metrics=[];
 const result=()=>({valid:errors.length===0,errors,metrics,targetCertified:false,
  renderedQualityVerified:false,sourceEvidenceResolved:false,
  status:errors.length?'BLOCKED/UNVERIFIED':'DECLARED_CRAFT_READY'});
 if(!isRecord(packet)||!['ios','ipados','android'].includes(request?.platform)
    ||!limit(request?.sourceEvidenceIds,1,128)){
  errors.push('Craft packet and explicit native platform required');return result();
 }
 const purePets = [packet.brandSystem,request.brandSystem,request.brandBrief?.brandSystem].includes('pure-pets')
    || /pure[ -]?pets|بيور ?بيتس/iu.test(String(request.target));
 const fonts = purePets ? ['beiruti'] : (packet.approvedFontFamilies ?? request.approvedFontFamilies);
 const allowed = name => purePets ? validBrandFont(name) : !fonts ||
   (Array.isArray(fonts) && typeof name==='string' && fonts.some(f=>typeof f==='string' && f.toLowerCase()===name.toLowerCase()));
 if(!declaredBrandFonts(packet).every(allowed)) errors.push('Unapproved brand typeface in layout');
 const bound=ids=>limit(ids,1,128)&&unique(ids)&&ids.every(id=>request.sourceEvidenceIds.includes(id));
 if(!['ledger','dashboard','task','form','detail','navigation'].includes(packet.screenType))
  errors.push('Specify screen task class');
 const sig=packet.signature;
 if(!isRecord(sig)||![sig.mechanism,sig.benefit,sig.falsifier].every(meaningful)||!bound(sig.sourceEvidenceIds))
  errors.push('Source-bound product mechanism, user benefit and falsifier required');
 if(!limit(packet.actions,1,128)||packet.actions.some(a=>!isRecord(a)||!key(a.id)
   ||!key(a.semanticKey)||typeof a.primary!=='boolean'||!bound(a.sourceEvidenceIds))){
  errors.push('Source-bound action inventory required');return result();
 }
 const actions=new Map(packet.actions.map(a=>[a.id,a]));
 if(actions.size!==packet.actions.length||!unique(packet.actions.map(a=>a.semanticKey)))
  errors.push('Duplicate semantic action identity');
 if(packet.actions.filter(a=>a.primary).length!==1)errors.push('Exactly one primary task action required');
 if(!limit(packet.variants,8,32)){errors.push('Complete responsive variant matrix required');return result();}
 const seen=new Set();
 let dataKeys=null;
 for(const v of packet.variants){
  if(!isRecord(v)||!key(v.id)||!directions.includes(v.direction)||!themeModes.includes(v.theme)
    ||!fontScales.includes(v.fontScale)||seen.has(v.id)){
   errors.push('Invalid or duplicate variant');continue;
  }
  seen.add(v.id);
  const frame={x:0,y:0,width:v.viewport?.width,height:v.viewport?.height};
  if(!boundedRect(frame)||frame.width>10000||frame.height>10000||!inside(v.safeArea,frame)
    ||!inside(v.content,v.safeArea)){
   errors.push('Invalid viewport, safe area or content geometry: '+v.id);continue;
  }
  const contentFraction=v.content.height/v.safeArea.height;
  if(packet.screenType==='ledger'){
   if(contentFraction<.35)errors.push('Ledger content crowded by chrome: '+v.id);
   inspectLedger(v,errors);
  }
  if(!limit(v.controls,1,128)){errors.push('Missing action controls: '+v.id);continue;}
  const ids=new Set(),actionIds=new Set(),inline=[];
  for(const c of v.controls){
   if(!isRecord(c)||!key(c.id)||ids.has(c.id)||!actions.has(c.actionId)){
    errors.push('Invalid or unknown action control: '+v.id);continue;
   }
   ids.add(c.id);
   if(actionIds.has(c.actionId))errors.push('Duplicate action on one surface: '+v.id+'/'+c.actionId);
   actionIds.add(c.actionId);
   if(c.menuId!==undefined){
    const anchor=v.controls.find(a=>a?.id===c.menuId);
    if(actions.get(c.actionId).primary||!anchor||anchor===c||anchor.menuId!==undefined
      ||!inside(anchor,v.safeArea))errors.push('Hidden primary or unreachable menu action: '+v.id+'/'+c.id);
    continue;
   }
   const min=request.platform==='android'?48:44;
   if(!inside(c,v.safeArea)||c.width<min||c.height<min)
    errors.push('Undersized or out-of-bounds control: '+v.id+'/'+c.id);
   else inline.push(c);
  }
  for(const actionId of actions.keys())if(!actionIds.has(actionId))errors.push('Missing action: '+v.id+'/'+actionId);
  for(let i=0;i<inline.length;i++)for(let j=i+1;j<inline.length;j++)if(overlap(inline[i],inline[j]))
   errors.push('Overlapping controls: '+v.id+'/'+inline[i].id+'/'+inline[j].id);
  if(!limit(v.data,0,128)||v.data.some(d=>!isRecord(d)||!key(d.id)||!key(d.semanticKey)||!bound(d.sourceEvidenceIds))
    ||!unique(v.data.map(d=>d.id))||!unique(v.data.map(d=>d.semanticKey)))errors.push('Invalid or invented data binding: '+v.id);
  else{
   const keys=v.data.map(d=>d.semanticKey);
   if(dataKeys===null)dataKeys=keys;
   else if(!sameStringSet(keys,dataKeys))errors.push('Data semantics changed across variants: '+v.id);
   if(packet.screenType==='ledger'&&!keys.length)errors.push('Ledger data binding required: '+v.id);
  }
  if(!limit(v.text,1,128)||!unique(v.text.map(t=>t?.id)))errors.push('Text role inventory required: '+v.id);
  else {
   const boxes=[];
   const hasFrames=v.text.some(t=>t && ['frame','bounds','x','y','width','height'].some(k=>Object.hasOwn(t,k)));
   for(const t of v.text){
    if(isRecord(t) && !declaredBrandFonts(t).every(allowed)) errors.push('Unapproved typeface: '+v.id+'/'+t.id);
    if(hasFrames && isRecord(t)){
     const box=t.frame ?? t.bounds ?? t;
     if(!inside(box,v.safeArea)) errors.push('Invalid or incomplete text bounds: '+v.id+'/'+t.id);
     else {
      for(const prev of boxes) if(overlap(box,prev.box)) errors.push('Overlapping text: '+v.id+'/'+prev.id+'/'+t.id);
      boxes.push({id:t.id,box});
     }
    }
   if(!isRecord(t)||!key(t.id)||!positive(t.fontSize)||!positive(t.lineHeight)||t.lineHeight<t.fontSize
     ||!(contrast(t.foreground,t.background)>=4.5))errors.push('Typography or contrast defect: '+v.id+'/'+t?.id);
  }
  }
  metrics.push({id:v.id,textGeometryChecked:Array.isArray(v.text)&&v.text.length>0&&v.text.every(t=>boundedRect(t?.frame??t?.bounds??t)),contentFraction,inlineControls:inline.length,declaredActions:actionIds.size});
 }
 for(const direction of directions)for(const theme of themeModes)for(const fontScale of fontScales)
  if(!packet.variants.some(v=>v?.direction===direction&&v?.theme===theme&&v?.fontScale===fontScale))
   errors.push('Missing variant: '+[direction,theme,fontScale].join('/'));
 return result();
}
