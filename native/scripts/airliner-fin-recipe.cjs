const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const crop=(text,start,end)=>text.slice(text.indexOf(start),end?text.indexOf(end):undefined);
const source=[
 crop(read('config/liveries.catalog.ts'),'export const LIVERIES','export type LiveryId'),
 crop(read('config/brand.ts'),'export const TAILFIN_SYMBOL'),
 crop(read('aircraft/felix-signature.ts'),'export function fillGlyph','// Lettering drawn'),
 crop(read('aircraft/markings.ts'),'export function emblem','export function title'),
 crop(read('aircraft/paint-patterns.ts'),'export function airlinerFin'),
].join('\n').replaceAll('export ','');
const fin=new Function('Path2D',stripTypeScriptTypes(source,{mode:'strip'})+
 ';const CREATOR={airline:{text:"FELIX YANG"}},TAILFIN_MARKS={airline:{text:"TAILFIN"}};return airlinerFin;')(class {constructor(path){this.path=path}});
function paths(path) {
 const tokens=path.match(/[A-Z]|[-+]?(?:\d+\.?\d*|\.\d+)/g),paths=[];
 let mode,x,y,p=[];
 for(let i=0;i<tokens.length;){
  const token=tokens[i];
  if(/[A-Z]/.test(token)){mode=token;i++;if(mode==='Z'){paths.push(p);p=[];}continue;}
  if(mode==='M'||mode==='L'){x=+tokens[i++];y=+tokens[i++];mode='L';}
  else if(mode==='H')x=+tokens[i++];else if(mode==='V')y=+tokens[i++];else throw Error('Unsupported glyph');
  p.push(x,y);
 }
 assert.equal(p.length,0);
 return paths;
}
let count=0;
for(const livery of ['midnight','glacier','meridian'])for(const text of ['-','TAILFIN','FELIX YANG']){
 const ops=[];let path=[];
 const add=(kind,args=[],ink=0)=>ops.push({kind,args,ink});
 const color=s=>Number.parseInt(s.slice(1),16);
 const ctx={
  fillStyle:null,save(){add('save')},restore(){add('restore')},translate(...v){add('translate',v)},scale(...v){add('scale',v)},
  transform(...v){add('transform',v)},beginPath(){path=[]},rect(...v){path=v},clip(){add('clipRect',path)},
  createLinearGradient(...v){return {v,colors:[],addColorStop(t,c){this.colors.push([t,c])}}},
  moveTo(...v){path.push(['begin',v])},lineTo(...v){path.push(['to',v])},bezierCurveTo(...v){path.push(['curve',v])},
  fillRect(...v){const p=this.fillStyle;if(typeof p==='string')add('fillRect',v,color(p));
   else add('gradient',[...v,...p.v,color(p.colors[1][1])],color(p.colors[0][1]));},
  fill(out,rule){if(out){assert.equal(rule,'evenodd');for(const p of paths(out.path))add('polygon',p,color(this.fillStyle))}
   else {for(const [k,v] of path)add(k,v);add('fill',[],color(this.fillStyle));}},
 };
 fin(ctx,{livery,airline:{visible:text!=='-',text}});
 const observed=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-airliner-fin-recipe',livery,text]));
 assert.deepEqual(observed,ops);count+=observed.length;
}
const custom=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-airliner-fin-recipe','midnight','NEW AIRLINE']));
assert.deepEqual(custom.filter(x=>x.kind==='lettering').map(x=>x.text),['NA','NA']);
console.log(count+' exact original tail paint commands and vector badge segments; custom lettering retains the original initials');
