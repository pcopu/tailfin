const {readFileSync}=require("node:fs");
const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/world/terrain/'+p+'.ts'],{encoding:'utf8'});
const src=read('terrain-shader'),geo=read('terrain-geometry');
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b));
assert(src.indexOf('resolved.assign(mix(resolved, water, waterMask))')<src.indexOf('shadeThermalBasin(\n'));
assert(src.indexOf('shadeThermalBasin(\n')<src.indexOf('return applyAerialPerspective(resolved, wp)'));
const native=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const receiver=readFileSync('native/Sources/TailfinMetal/PackedThermalBasinMetal.swift','utf8');
assert.match(native,/#ifndef TAILFIN_DIRECTOR_PACKED_THERMAL\s+const float2 basin=/);
assert.match(native,/TERRAIN_AERIAL\(PACKED_THERMAL_SHADING\(shadedMappedWater \? mix\(land,mappedWaterColor,waterClass.z\):land\),s\)/);
assert.match(receiver,/thermalBasin\(local,photo,resolved,view,light,footprint,elapsed,u.thermal.z\)/);
assert.match(receiver,/u.sky.xyz\*\.41f\+u.sun.xyz\*max\(sunY,0.f\)\*transmission/);

const basin=execFileSync('git',['show',pin+':src/world/landmarks/hydrothermal.ts'],{encoding:'utf8'});
const code=cut(geo,'export const hash21TSL','export function createClipmapGeometry')+basin.slice(basin.indexOf('function vapour'));
const shim=`
 const unpack=x=>x instanceof N?x.v:x;
 class N {
  constructor(v){this.v=Array.isArray(v)?v.map(unpack):v}
  get x(){return float(this.v[0])} get y(){return float(this.v[1])} get z(){return float(this.v[2])}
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

 const length=x=>float(Math.hypot(...x.v));
 const u={uWindStrength:float(o.wind),uElapsed:float(o.elapsed),uSkyColor:vec3(...o.sky),
 uSunColor:vec3(...o.sun),uSunDir:vec3(0,o.sunY,0)};
 `;
const oracle=new Function('o',shim+stripTypeScriptTypes(code,{mode:'strip'}).replaceAll('export ','')+
 'return (Math.hypot(...o.local)<280?shadeThermalBasin(u,vec2(...o.local),vec3(...o.photo),vec3(...o.lit),vec3(...o.view),float(o.transmission),float(o.footprint)):vec3(...o.lit)).v');
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-thermal-basin']));
for(const o of rows) assert(oracle(o).every((e,i)=>Math.abs(o.result[i]-e)<2e-10),JSON.stringify(o));
const changed=rows.filter(o=>o.result.some((v,i)=>v!==o.lit[i]));
assert(changed.some(o=>o.local[0]===0));
assert(changed.some(o=>o.local[0]===114));
assert(rows.some(o=>o.local[0]===280));
assert(rows.filter(o=>o.footprint>=17||Math.hypot(...o.local)>=280).every(o=>o.result.every((v,i)=>v===o.lit[i])));
console.log(rows.length+' pinned Midway Basin cases; '+changed.length+' active spring, microbial mat or vapor outputs; radius and footprint exclusions exact');
