import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const text=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const src=text('src/world/terrain/terrain-dem-sampler.ts'), city=text('src/world/city/city-shadows.ts');
assert.match(city,/max\(dem.sampleTerrainDemTSL\(base\).x, float\(0\)\)/);
const fn=src.slice(src.indexOf('function demUv'),src.indexOf('export function createTerrainDemSamplers'))+
  src.slice(src.indexOf('  const computeMidWeightTSL'),src.indexOf('  const sampleTerrainSunTSL = Fn'));
const sizes=[1024,1024,1536],windows=[[-110000,-110000,220000],[-32000,-32000,64000],[-7000,-7000,14000]];
const cell=(tier,x,z)=>25+90*tier+x*.25+z*.125;
const word=v=>{const step=2**(Math.floor(Math.log2(v))-10);return Math.floor(v/step)*step};
const oracle=new Function('p','windows','sizes','cell','word',`
class N {
 constructor(v){this.v=v instanceof N?v.v:v}
 get x(){return new N(this.v[0])} get y(){return new N(this.v[1])} get z(){return new N(this.v[2])}
 get w(){return new N(this.v[3])} get xy(){return new N(this.v.slice(0,2))}
 op(b,f){b=new N(b).v;return new N(Array.isArray(this.v)?this.v.map((v,i)=>f(v,Array.isArray(b)?b[i]:b)):f(this.v,b))}
 add(x){return this.op(x,(a,b)=>a+b)} sub(x){return this.op(x,(a,b)=>a-b)}
 mul(x){return this.op(x,(a,b)=>a*b)} oneMinus(){return this.op(1,(a,b)=>b-a)}
}
const float=x=>new N(x),vec2=(x,y=x)=>new N([x,y].map(v=>new N(v).v)),vec4=(...x)=>new N(x.map(v=>new N(v).v));
const Fn=f=>args=>f(Array.isArray(args)?args:[args]),abs=x=>x.op(0,(a)=>Math.abs(a)),length=x=>new N(Math.hypot(...x.v));
const max=(a,b)=>a.op(b,Math.max),min=(a,b)=>a.op(b,Math.min),clamp=(x,a,b)=>max(a,min(x,b));
const smoothstep=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x.v-a.v)/(b.v-a.v)));return new N(t*t*(3-2*t));};
const mix=(a,b,t)=>a.add(b.sub(a).mul(t));
const [uBaseBounds,uMidBounds,uDetailBounds]=windows.map(w=>vec4(w[0],w[1],1/w[2],1));
const [BASE_DEM_SIZE,MID_DEM_SIZE,DETAIL_DEM_SIZE]=sizes;
const baseDemTex=0,midDemTex=1,detailDemTex=2,OPEN_OCEAN_BED_Y=-46;
const texture=(tier,uv)=>({level:()=>{
 const n=sizes[tier],s=uv.v.map(x=>x*n-.5),lo=s.map(x=>Math.max(0,Math.min(n-1,Math.floor(x))));
 const ix=Math.min(n-1,lo[0]+1),iz=Math.min(n-1,lo[1]+1);
 const mix1=(a,b,t)=>a+(b-a)*t,h=(x,z)=>word(cell(tier,x,z));
 return vec4(mix1(mix1(h(lo[0],lo[1]),h(ix,lo[1]),s[0]-lo[0]),mix1(h(lo[0],iz),h(ix,iz),s[0]-lo[0]),s[1]-lo[1]),0,0,1);
}});
const fbm3TSL=()=>float(0); // Outside-base receivers are explicitly not admitted here.
const xz=vec2(...p),c=abs(xz.sub(uBaseBounds.xy).mul(uBaseBounds.z).sub(.5)).mul(2);
if(mix(max(c.x,c.y),length(c),float(.65)).v>.76)return null;
`+strip(fn,{mode:'strip'})+'return Math.max(0,sampleTerrainDemTSL([xz]).x.v);');
const points=[];
for(const x of [-96000,-83300,-72000,-49000,-26100,-23411,-18900,-6450,-5500,-4999,-1150,0,3219,6700,8292,24700,28350,33111,67222,95870])
 for(const z of [-35200,-28901,-23180,-6428,-1219,0,3728,5894,15382,37250])points.push([x,z]);
const expected=points.map(p=>oracle(p,windows,sizes,cell,word));
assert(expected.some(x=>x===null));assert(new Set(expected.map(x=>x===null?null:Math.round(x))).size>30);
if(process.argv[2]==='--source-only'){
 console.log(`Pinned layered city grounding source: ${expected.filter(x=>x!==null).length} supported and ${expected.filter(x=>x===null).length} outside-base probes.`);
 process.exit(0);
}
const dir=mkdtempSync(join(tmpdir(),'tailfin-city-ground-'));
try{
 for(const [t,n] of sizes.entries()){
   const raw=new Float32Array(n*n);
   for(let z=0;z<n;z++)for(let x=0;x<n;x++)raw[z*n+x]=cell(t,x,z);
   writeFileSync(join(dir,t+'.f32'),Buffer.from(raw.buffer));
 }
 const native=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-city-packed-ground',dir],
   {input:JSON.stringify({windows,points}),encoding:'utf8'}));
 assert.equal(native.length,expected.length);
 let max=0,supported=0;
 for(const [i,n] of native.entries()){
   const e=expected[i];
   if(e===null){assert.equal(n,null);continue;}
   assert(Number.isFinite(n));supported++;max=Math.max(max,Math.abs(n-e));
 }
 assert(max<.002,max);
 console.log(`${supported} packed city anchor samples matched pinned Three.js math, max delta ${max} m; ${expected.length-supported} outside-base positions declined. Not GPU evidence.`);
}finally{rmSync(dir,{recursive:true,force:true});}
