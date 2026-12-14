const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const source=read('aircraft/models/a350/paint.ts'),palette=read('config/liveries.catalog.ts');
const wing=source.slice(source.indexOf('function paintWing'),source.indexOf('export function airlinerRig'));
const schemes=palette.slice(palette.indexOf('export const LIVERIES'),palette.indexOf('export type LiveryId'));
const original=new Function(stripTypeScriptTypes(schemes.replace('export ','')+'\n'+wing,{mode:'strip'})+';return paintWing')();
let count=0;
for(const scheme of ['cobalt','midnight','glacier','meridian']){
 const ops=[];let path;
 const ctx={
  fillStyle:'',strokeStyle:'',lineWidth:1,
  fillRect(...v){add('fillRect',this.fillStyle,v)},
  strokeRect(...v){add('strokeRect',this.strokeStyle,[...v,this.lineWidth])},
  beginPath(){path=[]},
  roundRect(...v){path={kind:'roundRect',v}},
  arc(x,y,r,a,b){assert.equal(a,0);assert.equal(b,2*Math.PI);path={kind:'circle',v:[x,y,r]}},
  moveTo(x,y){path.push(x,y)},lineTo(x,y){path.push(x,y)},
  fill(){add('polygon',this.fillStyle,path)},
  stroke(){if(Array.isArray(path))add('line',this.strokeStyle,[...path,this.lineWidth]);
   else add(path.kind,this.strokeStyle,[...path.v,this.lineWidth]);}
 };
 function add(kind,paint,args){ops.push({kind,ink:Number.parseInt(paint.slice(1),16),args})}
 original(ctx,{livery:scheme});
 const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-airliner-wing-recipe',scheme]));
 assert.deepEqual(rows,ops);count+=rows.length;
}
console.log(count+' pinned original Canvas wing commands, all scheme colors and coordinates exact; native raster/UI not executed');
