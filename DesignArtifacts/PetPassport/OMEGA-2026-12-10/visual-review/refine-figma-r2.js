// Design-only Figma construction. No production app code.
const page = await figma.getNodeByIdAsync('9:2');
if (!page || page.type !== 'PAGE') throw new Error('Selected Folio page is unavailable');
await figma.setCurrentPageAsync(page);
const original = await figma.getNodeByIdAsync('9:144');
const portraitSource = await figma.getNodeByIdAsync('9:155');
if (!original || original.type !== 'FRAME' || original.parent?.id !== page.id) throw new Error('Baseline board is unavailable');
if (!portraitSource || portraitSource.type !== 'FRAME' || portraitSource.parent?.id !== '9:148') throw new Error('Sample portrait is unavailable');
if (page.children.some(n => n.name === 'R2 — Provenance Folio · approval board')) throw new Error('R2 already exists; inspect before retry');
await Promise.all(['Regular', 'Medium', 'SemiBold', 'Bold'].map(style => figma.loadFontAsync({ family:'Beiruti', style })));
const ids = [];
const rgb = h => ({r:parseInt(h.slice(0,2),16)/255,g:parseInt(h.slice(2,4),16)/255,b:parseInt(h.slice(4,6),16)/255});
const paint = h => [{type:'SOLID',color:rgb(h)}];
const light={bg:'F8F8F9',surface:'FFFFFF',warm:'F7F1ED',ink:'2A1D21',muted:'75666B',border:'E6DADD',rose:'FDF3F6',action:'CB2654',accent:'CB2654'};
const dark={bg:'0E0B0C',surface:'171214',warm:'2B2024',ink:'FFF8FA',muted:'C2B4B9',border:'3B2D32',rose:'21191C',action:'CB2654',accent:'E05A7E'};
function remember(n){ids.push(n.id);return n;}
function frame(parent,name,w,h,fill,radius=0){const n=remember(figma.createFrame());n.name=name;n.resize(w,h);n.fills=fill?paint(fill):[];n.cornerRadius=radius;n.clipsContent=false;parent.appendChild(n);return n;}
function column(parent,name,w,gap=8,fill=null,pad=0){const n=remember(figma.createAutoLayout('VERTICAL'));n.name=name;n.resize(w,10);n.primaryAxisSizingMode='AUTO';n.counterAxisSizingMode='FIXED';n.itemSpacing=gap;n.paddingTop=pad;n.paddingBottom=pad;n.paddingLeft=pad;n.paddingRight=pad;n.fills=fill?paint(fill):[];parent.appendChild(n);return n;}
function row(parent,name,w,gap=8,fill=null,pad=0){const n=remember(figma.createAutoLayout('HORIZONTAL'));n.name=name;n.resize(w,10);n.primaryAxisSizingMode='FIXED';n.counterAxisSizingMode='AUTO';n.counterAxisAlignItems='CENTER';n.itemSpacing=gap;n.paddingTop=pad;n.paddingBottom=pad;n.paddingLeft=pad;n.paddingRight=pad;n.fills=fill?paint(fill):[];parent.appendChild(n);return n;}
function text(parent,str,size,width,color,style='Regular',align='LEFT'){const n=remember(figma.createText());n.fontName={family:'Beiruti',style};n.fontSize=size;n.lineHeight={unit:'PIXELS',value:Math.ceil(size*1.38)};n.characters=str;n.fills=paint(color);n.textAlignHorizontal=align;n.textAutoResize='HEIGHT';n.resize(width,Math.ceil(size*1.38));parent.appendChild(n);n.name=str.slice(0,65);return n;}
function line(parent,w,color){const n=remember(figma.createRectangle());n.name='Separator';n.resize(w,1);n.fills=paint(color);parent.appendChild(n);return n;}
function at(n,x,y){n.x=x;n.y=y;return n;}
const right=Math.max(...page.children.map(n=>n.x+n.width));
const board=frame(page,'R2 — Provenance Folio · approval board',1830,2220,'F7F1ED',22);at(board,right+160,0);
at(text(board,'PURE PETS / PET PASSPORT',15,1100,light.accent,'Bold'),44,32);
at(text(board,'A companion first. A record with a source.',34,1600,light.ink,'Bold'),44,60);
at(text(board,'R2 · Editable design proposal · Fictional sample · Native implementation requires approval',17,1600,light.muted),44,112);
const components=frame(board,'Local PP mockup components',1740,200,'FFFFFF',18);at(components,44,1940);
const button=remember(figma.createComponent());components.appendChild(button);button.name='PP / Primary action / design mockup';button.layoutMode='HORIZONTAL';button.resize(350,52);button.primaryAxisSizingMode='FIXED';button.counterAxisSizingMode='FIXED';button.primaryAxisAlignItems='CENTER';button.counterAxisAlignItems='CENTER';button.cornerRadius=18;button.fills=paint(light.action);at(button,20,20);button.description='Design-only native action: 52pt height; localized label; action ownership remains in the host.';
const buttonLabel=text(button,'Preview sharing',18,310,'FFFFFF','Bold','CENTER');
const buttonKey=button.addComponentProperty('Label','TEXT','Preview sharing');buttonLabel.componentPropertyReferences={characters:buttonKey};
const portrait=remember(figma.createComponent());components.appendChild(portrait);portrait.name='PP / Fictional portrait placeholder';portrait.resize(120,128);portrait.fills=paint('F7F1ED');portrait.cornerRadius=18;portrait.clipsContent=true;at(portrait,400,20);portrait.description='Existing editable fictional-pet placeholder; replace with an approved pet image at implementation. This is not a logo or medical evidence.';
for(const child of portraitSource.children){if(child.type==='TEXT')continue;const c=remember(child.clone());portrait.appendChild(c);c.x=(child.x-27)*0.78;c.y=(child.y-15)*0.78;c.resize(child.width*0.78,child.height*0.78);}
function makeNavigation(rtl){const n=remember(figma.createComponent());components.appendChild(n);n.name=rtl?'PP / Folio navigation / RTL':'PP / Folio navigation / LTR';n.resize(350,44);n.fills=[];at(n,rtl?570:570,rtl?92:20);const nt=text(n,'Pet Passport',19,250,light.ink,'Bold','CENTER');at(nt,50,8);const back=text(n,rtl?'›':'‹',29,44,light.ink,'Medium','CENTER');at(back,rtl?306:0,0);const k=n.addComponentProperty('Title','TEXT','Pet Passport');nt.componentPropertyReferences={characters:k};return {node:n,key:k};}
const navLTR=makeNavigation(false),navRTL=makeNavigation(true);
function instance(c,parent){const n=remember(c.createInstance());parent.appendChild(n);return n;}
const labels={
 en:{title:'Pet Passport',name:'Miso',kind:'Dog · Shiba Inu',sample:'Fictional sample pet',owner:'Added by the owner',private:'Private to you',detail:'Identity details',sex:'Sex',dob:'Date of birth',missing:'Not added',edit:'Edit pet details',journal:'Care journal',journalHint:'Owner entries, kept separate from clinical records.',records:'View care records',legal:'Personal pet record · not a travel document',preview:'Preview sharing',care:'Care records',careHead:'A source beside every record.',ownerJournal:'Owner journal',ownerHint:'Entries you add. Private by default.',clinical:'Veterinarian records',clinicalEmpty:'No veterinarian-issued records yet.',clinicalHint:'Clinical records appear here only when supplied through the verified issuer source.',weight:'Weight note',weightValue:'8.4 kg · fictional example',vaccine:'Vaccination note',vaccineValue:'Owner entry · fictional example',add:'Add an owner entry',share:'Share preview',shareHead:'Only what you choose.',shareHint:'Check the information before opening the system share sheet.',included:'Included in this preview',identity:'Name, species & breed',photo:'Pet portrait',excluded:'Kept private',excludedHint:'Owner notes, care history and identification details are excluded.',continue:'Continue to share',cancel:'Back to passport',noSend:'Preview only. Nothing has been shared.',recovery:'Care records unavailable',recoveryHint:'Your pet identity is still available. Retry to load care records; an error does not mean no records exist.',retry:'Retry care records',errorLabel:'Could not load care records'},
 ar:{title:'جواز الحيوان',name:'ميسو',kind:'كلب · شيبا إينو',sample:'حيوان افتراضي للعرض',owner:'أضافها المالك',private:'خاص بك',detail:'تفاصيل الهوية',sex:'الجنس',dob:'تاريخ الميلاد',missing:'لم يُضف',edit:'تعديل بيانات الحيوان',journal:'سجل الرعاية',journalHint:'إدخالات المالك منفصلة عن السجلات البيطرية.',records:'عرض سجلات الرعاية',legal:'سجل شخصي للحيوان · ليس وثيقة سفر',preview:'معاينة المشاركة',care:'سجلات الرعاية',careHead:'مصدر واضح لكل سجل.',ownerJournal:'سجل المالك',ownerHint:'إدخالات تضيفها أنت. خاصة بك افتراضياً.',clinical:'السجلات البيطرية',clinicalEmpty:'لا توجد سجلات صادرة عن طبيب بيطري بعد.',clinicalHint:'تظهر هنا السجلات الواردة من المصدر البيطري المعتمد فقط.',weight:'تسجيل الوزن',weightValue:'٨٫٤ كغ · مثال افتراضي',vaccine:'ملاحظة تطعيم',vaccineValue:'إدخال المالك · مثال افتراضي',add:'إضافة سجل من المالك',share:'معاينة المشاركة',shareHead:'فقط ما تختار مشاركته.',shareHint:'راجع المعلومات قبل فتح نافذة المشاركة.',included:'المعلومات الظاهرة في المعاينة',identity:'الاسم والنوع والسلالة',photo:'صورة الحيوان',excluded:'تبقى خاصة بك',excludedHint:'تُستبعد ملاحظات المالك وسجل الرعاية وبيانات التعريف.',continue:'متابعة المشاركة',cancel:'العودة إلى الجواز',noSend:'معاينة فقط. لم تتم مشاركة أي شيء.',recovery:'تعذّر تحميل سجلات الرعاية',recoveryHint:'هوية حيوانك ما زالت متاحة. أعد المحاولة لتحميل السجلات؛ تعذّر التحميل لا يعني عدم وجودها.',retry:'إعادة تحميل السجلات',errorLabel:'تعذّر تحميل سجلات الرعاية'}
};
const screens=[];
function makeScreen(locale,type,x,y,theme='light',width=390){const rtl=locale==='ar',s=labels[locale],c=theme==='dark'?dark:light,w=width-40;const root=frame(board,`R2 / ${type} / ${locale} / ${theme}`,width,844,c.bg,34);at(root,x,y);root.clipsContent=true;const a=rtl?'RIGHT':'LEFT';at(text(root,'9:41',15,50,c.ink,'Medium'),24,12);const navigation=rtl?navRTL:navLTR;const ni=instance(navigation.node,root);at(ni,20,48);ni.resize(w,44);ni.setProperties({[navigation.key]:type==='identity'?s.title:type==='care'?s.care:type==='share'?s.share:s.title});for(const t of ni.findAllWithCriteria({types:['TEXT']}))t.fills=paint(c.ink);
const home=remember(figma.createRectangle());root.appendChild(home);home.name='Bottom safe-area indicator';home.resize(128,5);home.cornerRadius=3;home.fills=paint(c.ink);at(home,(width-128)/2,823);
const content=column(root,'Scrollable content',w,12);at(content,20,108);
function tx(p,str,size=17,style='Regular',color=c.ink,ww=w){return text(p,str,size,ww,color,style,a);}
function rule(p,ww=w){return line(p,ww,c.border);}
function action(str,yy=744){const n=instance(button,root);n.resize(w,52);at(n,20,yy);n.setProperties({[buttonKey]:str});return n;}
function avatar(parent){const n=instance(portrait,parent);return n;}
function identityHeader(parent,compact=false){const cover=column(parent,'Identity folio',w,8,c.warm,16);cover.cornerRadius=22;const ww=w-32;const brand=row(cover,'Folio masthead',ww,8);brand.primaryAxisAlignItems='SPACE_BETWEEN';const b=text(brand,'PURE PETS',14,90,c.ink,'Bold');const sample=text(brand,s.sample,14,ww-100,c.muted,'Medium',rtl?'LEFT':'RIGHT');if(rtl){brand.insertChild(0,sample);}const pair=row(cover,'Portrait and pet identity',ww,16);const av=avatar(pair);if(compact)av.rescale(0.7);const iw=ww-(compact?100:136);const info=column(pair,'Pet identity',iw,4);text(info,s.name,compact?30:36,iw,c.ink,'Bold',a);text(info,s.kind,17,iw,c.muted,'Regular',a);if(!compact)text(info,s.owner,15,iw,c.accent,'SemiBold',a);if(rtl)pair.insertChild(0,info);if(!compact){text(cover,s.legal,14,ww,c.muted,'Regular',a);}return cover;}
if(type==='identity'){
 identityHeader(content);
 const heading=row(content,'Identity heading',w,8);heading.primaryAxisAlignItems='SPACE_BETWEEN';text(heading,s.detail,22,w-122,c.ink,'Bold',a);text(heading,s.private,15,114,c.muted,'Medium',rtl?'LEFT':'RIGHT');if(rtl){const f=heading.children[0];heading.appendChild(f);}
 const facts=row(content,'Identity facts',w,12);for(const label of (rtl?[s.dob,s.sex]:[s.sex,s.dob])){const fact=column(facts,'Identity field',Math.floor((w-12)/2),2,c.surface,12);fact.cornerRadius=12;text(fact,label,15,fact.width-24,c.muted,'Regular',a);text(fact,s.missing,19,fact.width-24,c.ink,'SemiBold',a);}
 const edit=tx(content,s.edit,17,'SemiBold',c.accent);edit.name='Action / edit existing pet details';
 rule(content);
 const care=column(content,'Care summary',w,3);tx(care,s.journal,22,'Bold');tx(care,s.journalHint,16,'Regular',c.muted);tx(care,s.records+(rtl?'  ‹':'  ›'),17,'SemiBold',c.accent);
 action(s.preview);
}else if(type==='care'){
 tx(content,s.careHead,28,'Bold');
 const owner=column(content,'Owner source lane',w,8,c.surface,16);owner.cornerRadius=22;const ww=w-32;tx(owner,s.ownerJournal,22,'Bold',c.ink,ww);tx(owner,s.ownerHint,16,'Regular',c.muted,ww);
 for(const data of [[s.weight,s.weightValue],[s.vaccine,s.vaccineValue]]){rule(owner,ww);const item=column(owner,'Owner-reported record',ww,2);tx(item,data[0],19,'SemiBold',c.ink,ww);tx(item,data[1],16,'Regular',c.muted,ww);tx(item,s.owner,15,'Medium',c.accent,ww);}
 const clin=column(content,'Clinical source · empty',w,5,c.warm,16);clin.cornerRadius=18;tx(clin,s.clinical,22,'Bold',c.ink,w-32);tx(clin,s.clinicalEmpty,17,'SemiBold',c.ink,w-32);tx(clin,s.clinicalHint,16,'Regular',c.muted,w-32);
 action(s.add);
}else if(type==='share'){
 tx(content,s.shareHead,28,'Bold');tx(content,s.shareHint,17,'Regular',c.muted);
 identityHeader(content,true);
 tx(content,s.included,20,'Bold');
 for(const value of [s.identity,s.photo]){const ir=row(content,'Included field',w,8);text(ir,rtl?'مشمول':'Included',16,80,c.accent,'SemiBold',rtl?'LEFT':'RIGHT');text(ir,value,17,w-88,c.ink,'Regular',a);if(!rtl){ir.insertChild(0,ir.children[1]);}}
 const exclude=column(content,'Private data excluded',w,4,c.warm,16);exclude.cornerRadius=18;tx(exclude,s.excluded,19,'Bold',c.ink,w-32);tx(exclude,s.excludedHint,16,'Regular',c.muted,w-32);
 tx(content,s.noSend,15,'Medium',c.muted);
 action(s.continue);
}else{
 identityHeader(content,true);const error=column(content,'Independent care loading error',w,12,c.surface,20);error.cornerRadius=22;tx(error,s.recovery,26,'Bold',c.ink,w-40);tx(error,s.recoveryHint,18,'Regular',c.muted,w-40);tx(error,s.cancel,18,'SemiBold',c.accent,w-40);action(s.retry);
}
screens.push({id:root.id,type,locale,theme,width,height:844,contentBottom:content.y+content.height,actionTop:744});return root;}
const xs=[44,488,932,1376];
makeScreen('ar','identity',xs[0],184);makeScreen('ar','care',xs[1],184);makeScreen('ar','share',xs[2],184);makeScreen('ar','identity',xs[3],184,'dark');
makeScreen('en','identity',xs[0],1064);makeScreen('en','care',xs[1],1064);makeScreen('en','share',xs[2],1064);makeScreen('ar','recovery',xs[3],1064);
const notes=text(components,'Design proposal only. Share/export is conditional on implementation review. Sample vector remains a placeholder; no Figma AI credits used. Beiruti · source-backed PP palette · 20pt margins · 52pt actions · 34pt bottom clearance.',17,680,light.muted);at(notes,980,24);
return {rootNodeId:board.id,createdNodeIds:ids,screenNodes:screens,baselinePreserved:original.id,componentIds:[button.id,portrait.id,navLTR.node.id,navRTL.node.id],fontFamily:'Beiruti',productionChanges:false};
