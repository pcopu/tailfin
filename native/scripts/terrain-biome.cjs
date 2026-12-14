const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/terrain/'+p+'.ts'],{encoding:'utf8'});
const src=read('terrain-shader'),geo=read('terrain-geometry');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b));
const code=cut(geo,'export const hash21TSL','export function createClipmapGeometry')+
 cut(src,'    const nearGeoFade','    const flatWater')+
 'const inlandWaterMask=float(o.inland);'+cut(src,'    const rockMask','    const viewBumpN')+
 'const microShade=float(o.micro),span=float(o.bridge),dryDeck=float(o.dry);'+
 cut(src,'    const shoreWetMask','    const cloudTransmittance');
const shim=`
 const unpack=x=>x instanceof N?x.v:x;
 class N {
  constructor(v){this.v=Array.isArray(v)?v.map(unpack):v}
  get x(){return float(this.v[0])} get y(){return float(this.v[1])} get z(){return float(this.v[2])}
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
 const xz=new N(o.pos),camDist=float(o.distance),slopeUp=float(o.slope),hC=float(o.height),satAlbedo=new N(o.colors),
 lumaWeights=vec3(.2126,.7152,.0722),uRainWetness=float(o.rain);
 // Inputs not owned by this material (local imagery sharpening gradients).
 const satGradX=float(0),satGradZ=float(0);
 `;
const oracle=new Function('o',shim+stripTypeScriptTypes(code,{mode:'strip'}).replaceAll('export ','')+
 ';return {noise:[detailNoiseA,detailNoiseB,detailNoiseC,ridgeMacro,ridgeMed,ridgeFine,canopyA,canopyB].map(x=>x.v),result:{snow:snowMask.v,rock:rockMask.v,forest:forestMask.v,wet:wetness.v,roughness:finalRough.v,relief:reliefHeight.v,bump:bumpStrength.v,albedo:albedo.v}}');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-terrain-biome']));
for(const o of rows){
 const e=oracle(o);
 for(const [i,v] of Object.entries(o.noise))assert(Math.abs(v-e.noise[i])<2e-11,'noise '+i);
 for(const [k,v] of Object.entries(o.result)){
  const a=Array.isArray(v)?v:[v],b=Array.isArray(e.result[k])?e.result[k]:[e.result[k]];
  assert(a.every((x,i)=>Math.abs(x-b[i])<2e-10),'response '+k);
 }
}
assert(rows.some(r=>r.result.snow>.8));assert(rows.some(r=>r.result.wet>.7));
assert(rows.some(r=>r.result.rock>.8));assert(rows.some(r=>r.result.forest>.3));
console.log(rows.length+' exact pinned land material/noise cases including wet shore, forest, snow, cliff and supplied inland/deck conditions');
