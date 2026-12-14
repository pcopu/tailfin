const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/terrain/'+p+'.ts'],{encoding:'utf8'});
const src=read('terrain-shader'),geo=read('terrain-geometry');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b));


const {mkdtempSync,writeFileSync,rmSync}=require('node:fs'),{tmpdir}=require('node:os'),{join}=require('node:path');
const original=read('terrain-dem-sampler');
const code=cut(geo,'export const hash21TSL','export function createClipmapGeometry')+
 cut(original,'    const uvBaseRaw =','    const wMid = computeMidWeightTSL(xz);');
const shim=`
 const unpack=x=>x instanceof N?x.v:x;
 class N {
  constructor(v){this.v=Array.isArray(v)?v.map(unpack):v}
  get x(){return float(this.v[0])} get y(){return float(this.v[1])} get z(){return float(this.v[2])}
  toVar(){return new N(this.v)}
  get xz(){return vec2(this.v[0],this.v[2])}
  get r(){return this.x} get g(){return this.y} get b(){return this.z}
  op(y,f){const a=this.v,b=unpack(y);if(Array.isArray(a))return new N(a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)));if(Array.isArray(b))return new N(b.map(x=>f(a,x)));return float(f(a,b));}
  add(b){return this.op(b,(a,b)=>a+b)} sub(b){return this.op(b,(a,b)=>a-b)}
  mul(b){return this.op(b,(a,b)=>a*b)} div(b){return this.op(b,(a,b)=>a/b)}
  oneMinus(){return this.op(0,a=>1-a)} negate(){return this.op(0,a=>-a)}
  toVar(){return new N(this.v)} assign(x){this.v=unpack(x)} addAssign(x){this.assign(this.add(x))}
  mulAssign(x){this.assign(this.mul(x))}
 }
 const Fn=f=>(...a)=>f(a),float=x=>new N(unpack(x)),vec2=(...a)=>new N(a),vec3=(...a)=>new N(a);
 const dot=(a,b)=>float(a.v.reduce((n,x,i)=>n+x*b.v[i],0));
 const floor=x=>x.op(0,Math.floor),fract=x=>x.op(0,a=>a-Math.floor(a));
 const abs=x=>x.op(0,Math.abs),sin=x=>x.op(0,Math.sin);
 const mix=(a,b,t)=>a.add(b.sub(a).mul(t)),pow=(a,b)=>a.op(b,Math.pow),max=(a,b)=>a.op(b,Math.max),min=(a,b)=>a.op(b,Math.min);
 const clamp=(x,a,b)=>min(max(x,a),b);
 const smoothstep=(a,b,v)=>{const t=clamp(v.sub(a).div(b.sub(a)),float(0),float(1));return t.mul(t).mul(float(3).sub(t.mul(2)))};
 const color=s=>new N([1,3,5].map(i=>{const x=parseInt(s.slice(i,i+2),16)/255;return x<=.04045?x/12.92:Math.pow((x+.055)/1.055,2.4)}));


 const length=x=>float(Math.hypot(...x.v)),vec4=(...a)=>new N(a);
 const OPEN_OCEAN_BED_Y=-46,BASE_DEM_SIZE=1024;
 const [x,y,px,py,q,valid]=o;
 const xz=vec2(px,py),uBaseBounds={xy:vec2(px-x*220000,py-y*220000),z:float(1/220000),w:float(valid)};
 const baseDemTex={},demUv=()=>vec2(0,0);
 const texture=(_,uv)=>({level:()=>vec4(uv.x.v===.25&&uv.y.v===.25?40:
    uv.x.v===.75&&uv.y.v===.25?33:uv.x.v===.25&&uv.y.v===.75?q:uv.x.v===.75&&uv.y.v===.75?55:115,0,0,0)});
 `;
const oracle=new Function('o',shim+stripTypeScriptTypes(code,{mode:'strip'}).replaceAll('export ','')+';return farSample.x.v;');
const dir=mkdtempSync(join(tmpdir(),'tailfin-skirt-'));
try {
 const good=join(dir,'valid.f32'),short=join(dir,'short.f32'),bad=join(dir,'nan.f32');
 const data=Buffer.alloc(1024*1024*4);
 data.writeFloatLE(-20,0);data.writeFloatLE(115,4);
 writeFileSync(good,data);writeFileSync(short,data.subarray(1));
 data.writeFloatLE(NaN,data.length-4);writeFileSync(bad,data);
 const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-outer-skirt',good,short,bad]));
 for(const row of rows)assert(Math.abs(oracle(row)-row[6])<2e-8,JSON.stringify(row));
 assert(rows.some(r=>r[6]===115));
 assert(rows.filter(r=>r[5]===0).every(r=>r[6]===-46));
 assert(rows.some(r=>r[0]===1.9&&r[4]>4&&r[5]===1&&r[6]===14));
 console.log(rows.length+' pinned synthetic shelf/shore/overlap cases matched; exact supplied grid admitted, short/NaN grids refused');
}finally{rmSync(dir,{force:true,recursive:true});}
