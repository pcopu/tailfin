const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const crop=(s,a,b)=>s.slice(s.indexOf(a),b?s.indexOf(b):undefined);
const strip=s=>stripTypeScriptTypes(s,{mode:'strip'}).replaceAll('export ','');
const source=[
 crop(read('config/liveries.catalog.ts'),'export const LIVERIES','export type LiveryId'),
 read('config/brand.ts'),crop(read('aircraft/felix-signature.ts'),'export const FY_WING'),
 crop(read('aircraft/finish.ts'),'export function tailLetters'),
 crop(read('aircraft/markings.ts'),'export function emblem','export function sponsor'),
 crop(read('aircraft/models/a350/paint.ts'),'const ICE','function paintWing'),
].join('\n');
const original=new Function(strip(source)+`
 const CREATOR={airline:{text:'FELIX YANG'}},TAILFIN_MARKS={airline:{text:'TAILFIN'}};
 const lettering=(c,s,x,y,w,h,i,r=false)=>c.lettering(s,[x,y,w,h,r?1:0],i);
 const fillGlyph=(c,p)=>c.glyph(p);const sponsor=()=>{};return paintBody;
 `)();
const fit=new Function(strip(read('aircraft/lettering.ts'))+';return fitLettering')();
const binary='native/.build/debug/TailfinMetal';
const cli=(...args)=>JSON.parse(execFileSync(binary,args));
let total=0;
for(const livery of ['midnight','glacier','meridian'])for(const text of ['-','TAILFIN','FELIX YANG','SKY SPAN','航線']){
 const ops=[];let path=[];
 const ink=s=>s.startsWith('#')?Number.parseInt(s.slice(1),16):0x213144;
 const add=(kind,args=[],i=0,text)=>ops.push(text===undefined?{kind,args,ink:i}:{kind,args,ink:i,text});
 const ctx={
  save(){add('save')},restore(){add('restore')},translate(...v){add('translate',v)},scale(...v){add('scale',v)},
  transform(...v){add('transform',v)},beginPath(){path=[]},rect(...v){path=v},clip(){add('clipRect',path)},
  moveTo(...v){path.push(['begin',v])},lineTo(...v){path.push(['to',v])},bezierCurveTo(...v){path.push(['curve',v])},
  fillRect(...v){add('fillRect',v,ink(this.fillStyle))},roundRect(...v){path={r:v}},
  fill(){for(const [k,v] of path)add(k,v);add('fill',[],ink(this.fillStyle))},
  stroke(){if(path.r)add('roundRect',[...path.r,this.lineWidth],ink(this.strokeStyle));
   else {for(const [k,v] of path)add(k,v);add('stroke',this.strokeStyle[0]==='#'?[this.lineWidth]:[this.lineWidth,.21],ink(this.strokeStyle));}},
  lettering(text,args,paint){add('lettering',args,ink(paint),text)},
  glyph(text){add('glyph',[],ink(this.fillStyle),text)},
 };
 original(ctx,{livery,airline:{visible:text!=='-',text},github:{visible:false},x:{visible:false}},'A350-1000','N350FX');
 const observed=cli('--check-airliner-body-recipe',livery,text);assert.deepEqual(observed,ops);total+=ops.length;
}
const letters=cli('--check-airliner-fin-recipe','midnight','Sky Span').filter(x=>x.kind==='lettering');
assert.equal(letters.length,2);assert(letters.every(x=>x.text==='SS'&&x.args[3]===3.95*.76));
for(let i=1;i<=32;i++){
 const a=[i*2,i*3,65+i,9+i/3,(i+20)*2,3+i*.5];
 const expected=fit({actualBoundingBoxLeft:a[0],actualBoundingBoxRight:a[1],actualBoundingBoxAscent:a[2],actualBoundingBoxDescent:a[3],width:a[4]},a[5],1.166,true);
 assert.deepEqual(cli('--check-paint-lettering',...a.map(String)),expected);
}
console.log(total+' exact original A350 fuselage operations; custom fin initials and 32 original ink-fit metric fixtures');
