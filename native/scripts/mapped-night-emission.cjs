const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=execFileSync('git',['show',pin+':src/world/terrain/night-lights.ts'],{encoding:'utf8'});
const blend=src.slice(src.indexOf('export function nightEmission'),src.indexOf('export function nightWaterReflection'));
const run=new Function('o',`
 class V {
  constructor(v){this.v=v}
  combine(w,f){const a=this.v,b=w instanceof V?w.v:w;return new V(Array.isArray(a)?a.map((v,i)=>f(v,Array.isArray(b)?b[i]:b)):
     Array.isArray(b)?b.map(v=>f(a,v)):f(a,b));}
  add(x){return this.combine(x,(a,b)=>a+b)} sub(x){return this.combine(x,(a,b)=>a-b)} mul(x){return this.combine(x,(a,b)=>a*b)}
  oneMinus(){return this.combine(0,a=>1-a)} toConst(){return this}
  get x(){return float(this.v[0])} get y(){return float(this.v[1])}
  get xy(){return vec2(this.v[0],this.v[1])} get z(){return float(this.v[2])}
 }
 const float=v=>new V(v),vec2=(...v)=>new V(v.map(x=>x instanceof V?x.v:x)),vec3=vec2;
 const abs=x=>x.combine(0,Math.abs),max=(a,b)=>a.combine(b,Math.max);
 const smoothstep=(a,b,x)=>{const t=Math.min(1,Math.max(0,(x.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t));};
 const mix=(a,b,t)=>a.add(b.sub(a).mul(t)),lamps=(_p,_f,spacing)=>float(spacing===40?o.streetKernel:o.windowKernel);
 const vnoise2TSL=p=>float(p.x.v===.00185?o.district:o.white);
 const texture=()=>({level:()=>({a:float(o.radiance)})});
 `+stripTypeScriptTypes(blend,{mode:'strip'}).replace('export ','')+`
 return nightEmission({
  lights:{bounds:vec3(0,0,1)},xz:vec2(1,0),footprint:float(1),luma:float(o.luma),
  chroma:float(o.chroma),slope:float(o.slope),sunY:float(o.sun),gradient:vec2(o.gradient,0),
  surface:{sample:()=>({lamps:float(o.network)})},
  mapped:{lamps:float(o.road),bridge:float(o.bridge),weight:float(o.weight)}
 }).v;`);
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-mapped-night']));
for(const {inputs,values} of rows)assert(run(inputs).every((x,i)=>Math.abs(x-values[i])<2e-13),JSON.stringify(inputs));
assert(rows.some(r=>r.inputs.sun<0&&r.values.some(x=>x>0.1)));
assert(rows.filter(r=>r.inputs.sun>=0.025).every(r=>r.values.every(x=>x===0)));
console.log(rows.length+' original mapped night emission algebra cases, including full dusk cutoff and map/bridge gradient transitions');
