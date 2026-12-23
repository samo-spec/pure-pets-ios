export function craftRequest(platform='android'){
 return {platform,sourceEvidenceIds:['sales-source'],target:'Sales ledger'};
}
export function craftFixture(platform='android'){
 const size=platform==='android'?48:44;
 const actions=[
  {id:'open-receipt',semanticKey:'receipt.open',primary:true,sourceEvidenceIds:['sales-source']},
  {id:'date',semanticKey:'filter.date',primary:false,sourceEvidenceIds:['sales-source']},
  {id:'logout',semanticKey:'session.signout',primary:false,sourceEvidenceIds:['sales-source']}
 ];
 const variants=[];
 for(const direction of ['rtl','ltr'])for(const theme of ['light','dark'])for(const fontScale of [1,2]){
  const x=direction==='rtl'?16:296;
  variants.push({id:[direction,theme,fontScale].join('-'),direction,theme,fontScale,
   viewport:{width:360,height:800},safeArea:{x:0,y:24,width:360,height:752},
   content:{x:16,y:220,width:328,height:480},
   controls:[
    {id:'receipt',actionId:'open-receipt',x:16,y:240,width:328,height:size},
    {id:'date',actionId:'date',x:16,y:150,width:144,height:size},
    {id:'logout',actionId:'logout',x,y:32,width:size,height:size}
   ],
   ledgerRows:[0,1].map(i=>{
    const y=240+i*94,stacked=fontScale===2;
    return {id:'row-'+i,layout:stacked?'stacked':'inline',frame:{x:16,y,width:328,height:84},
     amount:{x:stacked?20:direction==='rtl'?20:236,y:y+(stacked?42:12),width:100,height:28,baseline:y+(stacked?64:34),direction:'ltr'},
     identity:{x:stacked?20:direction==='rtl'?140:20,y:y+12,width:stacked?300:196,height:28,baseline:y+34}};
   }),
   data:[{id:'total',semanticKey:'receipt.total',sourceEvidenceIds:['sales-source']}],
   text:[{id:'amount',fontSize:20,lineHeight:26,foreground:theme==='dark'?'#FFFFFF':'#191919',background:theme==='dark'?'#191919':'#FFFFFF'}]
  });
 }
 return {screenType:'ledger',actions,variants,signature:{mechanism:'Expose receipt search and scope beside transaction data without changing authorization.',benefit:'Operators can identify a receipt before opening the complete record.',falsifier:'Measure repeated filter actions and time needed to find an existing receipt.',sourceEvidenceIds:['sales-source']}};
}
