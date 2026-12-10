const p=await figma.getNodeByIdAsync('9:2');
if(!p||p.type!=='PAGE')throw new Error('Selected page unavailable');
await figma.setCurrentPageAsync(p);
const board=await figma.getNodeByIdAsync('16:2');
if(!board||board.type!=='FRAME'||board.parent?.id!==p.id)throw new Error('R2 board unavailable');
const texts=board.findAllWithCriteria({types:['TEXT']});
const edits={
 '16:100':'هذه معلومات المشاركة.',
 '16:251':'This is what you’ll share.',
 '16:90':'تظهر هنا السجلات الصادرة عن طبيبك البيطري عند توفرها.',
 '16:241':'Records appear here when received from your veterinarian.',
 '16:128':'معاينة فقط. لم تتم المشاركة. هذا السجل ليس وثيقة سفر.',
 '16:279':'Preview only. Nothing shared. This is not a travel document.'
};
const hitTargets=['16:58','16:63','16:166','16:171','16:209','16:214','16:308'];
const found=new Map(texts.map(n=>[n.id,n]));
for(const id of [...Object.keys(edits),...hitTargets])if(!found.has(id))throw new Error('Missing correction target '+id);
await Promise.all(['Regular','Medium','SemiBold','Bold'].map(style=>figma.loadFontAsync({family:'Beiruti',style})));
const mutated=[];
for(const [id,str] of Object.entries(edits)){const n=found.get(id);n.characters=str;mutated.push(id);}
for(const id of hitTargets){const n=found.get(id);n.textAutoResize='NONE';n.resize(n.width,44);n.textAlignVertical='CENTER';mutated.push(id);}
const darkOwner=found.get('16:154');
if(!darkOwner||darkOwner.characters!=='أضافها المالك')throw new Error('Dark owner label unresolved');
darkOwner.fills=[{type:'SOLID',color:{r:194/255,g:180/255,b:185/255}}];mutated.push(darkOwner.id);
const screens=board.children.filter(n=>n.type==='FRAME'&&n.name.startsWith('R2 /'));
return {mutatedNodeIds:mutated,contentBounds:screens.map(s=>{const c=s.children.find(n=>n.type==='FRAME'&&n.name==='Scrollable content');return {id:s.id,name:s.name,contentBottom:c?c.y+c.height:null,actionTop:744};}),sourceChanged:false};
