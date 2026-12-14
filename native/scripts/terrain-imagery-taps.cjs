const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=execFileSync('git',['show',pin+':src/world/terrain/terrain-imagery.ts'],{encoding:'utf8'});
const cut=src.slice(src.indexOf('function sampleColorRing('),src.indexOf('export function sampleTerrainImagery'));
const run=new Function('o',`
 class N{
  constructor(v){this.v=v}
  get x(){return new N(this.v[0])}get y(){return new N(this.v[1])}
  op(b,f){const u=b instanceof N?b.v:b;return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(u)?u[i]:u)):f(this.v,u));}
  add(b){return this.op(b,(x,y)=>x+y)}sub(b){return this.op(b,(x,y)=>x-y)}mul(b){return this.op(b,(x,y)=>x*y)}div(b){return this.op(b,(x,y)=>x/y)}
  toVar(){return this}
 }
 const dFdx=()=>new N(o.dx),dFdy=()=>new N(o.dy),vec2=(...args)=>new N(args.length===1?[args[0],args[0]]:args.map(x=>x instanceof N?x.v:x));
 const max=(a,b)=>a.op(b,Math.max),abs=(a)=>a.op(0,Math.abs),float=(x)=>new N(x);
 const clamp=(x,a,b)=>x.op(a,Math.max).op(b,Math.min),dot=(a,b)=>new N(a.v.reduce((s,v,i)=>s+v*b.v[i],0));
 const taps=[];
 const texture=(_,uv)=>({grad:(dx,dy)=>{taps.push({uv:uv.v,dx:dx.v,dy:dy.v});const [x,y]=uv.v;
 const pixel=o.control===0?[.5+.45*Math.sin(x*42),.4+.36*Math.cos(y*31),.4+.36*Math.sin((x+y)*28)]:
   new Array(3).fill(((x===o.uv[0]&&y===o.uv[1])===(o.control>0))?.95:.012);
 return {rgb:new N(pixel)};}});
 `+stripTypeScriptTypes(cut,{mode:'strip'})+
 ';const r=sampleColorRing(null,new N(o.uv),o.side,new N([.2126,.7152,.0722]));return {taps,result:{center:r.center.v,detail:r.detail.v,grad:[r.gradX.v,r.gradZ.v]}}');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-terrain-imagery-taps']));
for(const row of rows){
 const e=run(row);
 const close=(a,b)=>a.every((x,i)=>Math.abs(x-b[i])<1e-12);
 assert.equal(e.taps.length,5);
 for(const [i,tap] of e.taps.entries()){
  assert(close(row.sampled[i],tap.uv));assert(close(row.footprint.gx,tap.dx));assert(close(row.footprint.gy,tap.dy));
 }
 assert(close(row.result.center,e.result.center));assert(close(row.result.grad,e.result.grad));
 assert(Math.abs(row.result.detail-e.result.detail)<1e-12);
}
assert(rows.some(r=>r.result.detail===-.16));assert(rows.some(r=>r.result.detail===.24));
console.log(rows.length+' original five-tap positions, shared gradients, luma contrast and saturation clamps');
