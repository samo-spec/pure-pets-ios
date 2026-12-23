import {relativeLuminance,contrastRatio} from "./image-metrics.mjs";

// Find narrow tinted surfaces with repeated foreground strokes between two
// matching runs. This is a conservative review cue. It cannot read a glyph,
// infer font weight, or establish that unmeasured labels meet WCAG.
const close = (p,i,r,g,b) => Math.abs(p[i]-r)<=5 && Math.abs(p[i+1]-g)<=5 &&
  Math.abs(p[i+2]-b)<=5 && p[i+3]===255;
const hex = rgb => "#"+rgb.map(x=>x.toString(16).padStart(2,"0")).join("").toUpperCase();

function evaluateBand(image, a, b) {
  const {pixels:p,width:w}=image;
  const x=Math.max(a.x,b.x), end=Math.min(a.right,b.right), h=b.y-a.y, width=end-x;
  if(width<25 || width<h*1.7 || width>h*12) return null;
  const [r,g,blue]=a.rgb;
  let textRows=0, solid=0, maxGroups=0, maxInk=0, inkRows=0, count=0;
  const sample=[];
  for(let y=a.y+1;y<b.y;y++){
    let runs=0, ink=0, pending=0;
    for(let k=x;k<end;k++){
      const i=(y*w+k)*4;
      if(close(p,i,r,g,blue)){solid++;pending=0;continue;}
      if(p[i+3]!==255) continue;
      const d=Math.max(Math.abs(p[i]-r),Math.abs(p[i+1]-g),Math.abs(p[i+2]-blue));
      if(d<50){pending=0;continue;}
      count++;
      if(++pending===2)runs++;
      ink++;
      sample.push([d,i]);
    }
    if(ink>2)inkRows++;
    if(runs>=4) textRows++;
    maxGroups=Math.max(maxGroups,runs);
    maxInk=Math.max(maxInk,ink);
  }
  const area=(h-1)*width;
  if(textRows<2 || maxGroups<4 || inkRows<5 || maxInk<width*.12 || count<Math.max(20,area*.04)
      || solid<area*.32 || solid>area*.95 || count>area*.55) return null;
  // A high percentile rejects isolated sensor/compression noise and antialiased edges.
  sample.sort((u,v)=>v[0]-u[0]);
  const i=sample[Math.floor(count*.005)][1];
  const ink=[p[i],p[i+1],p[i+2]];
  const ratio=contrastRatio(relativeLuminance(r,g,blue),relativeLuminance(ink[0],ink[1],ink[2]));
  return {x,y:a.y,width,height:h+1,background:hex(a.rgb),foreground:hex(ink),ratio:Number(ratio.toFixed(3)),requiresReview:ratio<4.5};
}

export function measureTintedLabels(image){
  const {width:w,height:h,pixels:p}=image, bands=[], active=[];
  const maxHeight=Math.min(100,Math.ceil(h*.09));
  let remaining=6_000_000;
  for(let y=0;y<h;y++){
    while(active.length && active[0].y<y-maxHeight)active.shift();
    for(let x=0;x<w-24;){
      const i=(y*w+x)*4,r=p[i],g=p[i+1],b=p[i+2];
      const hi=Math.max(r,g,b),lo=Math.min(r,g,b),tone=hi-lo;
      if(p[i+3]!==255 || tone<8 || tone>65 || (lo<182 && hi>82)){x++;continue;}
      let right=x+1;
      while(right<w && close(p,(y*w+right)*4,r,g,b))right++;
      const width=right-x;
      if(width>=25 && width<=600){
        const run={x,right,y,rgb:[r,g,b]};
        for(let k=active.length-1;k>=0;k--){
          const a=active[k], dy=y-a.y;
          if(Math.abs(a.x-x)>width*.22 || Math.abs(a.right-right)>width*.22 ||
             !close(p,(a.y*w+a.x)*4,r,g,b))continue;
          if(dy<7)break; // A repeated strip of solid color has no room for a label.
          if(bands.some(t=>Math.max(t.x,x)<Math.min(right,t.x+t.width) && t.y+t.height>a.y)) break;
          // Test only the nearest matching strip. Pairing it with every prior row
          // would rescan large, nearly uniform surfaces quadratically.
          const span=Math.min(a.right,right)-Math.max(a.x,x);
          if(span<25 || span<dy*1.7 || span>dy*12)break;
          remaining-=span*dy;
          if(remaining<0) return {bands,scanComplete:false};
          const result=evaluateBand(image,a,run);
          if(result) bands.push(result);
          break;
        }
        active.push(run);
        if(bands.length>=64 || active.length>3000) return {bands,scanComplete:false};
      }
      x=right;
    }
  }
  return {bands,scanComplete:true};
}
