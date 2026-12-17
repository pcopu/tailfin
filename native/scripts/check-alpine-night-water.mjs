import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const src=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/terrain/night-lights.ts'],{encoding:'utf8'});
const r=readFileSync('native/scripts/water-reflection.mjs','utf8'),shim=r.slice(r.indexOf('class N {'),r.indexOf('const original=new Function'));
const body=src.slice(src.indexOf('  const { lights, xz, view, sunY, midMap'),src.lastIndexOf('\n}')).replaceAll(' as const','');
const exact=new Function(shim+`
for(const [key,i] of [['r',0],['g',1]])Object.defineProperty(N.prototype,key,{get(){return n(this.v[i]);}});
const float=n,vec2=v,vec3=v,smoothstep=smooth,max=(a,b)=>n(a).zip(b,Math.max),min=(a,b)=>n(a).zip(b,Math.min),vnoise2TSL=()=>n(.42);
return r=>{
 let i=0,j=0,k=0;const terrain={},alpha={};
 const xz=v(100,-222),e=[];
 const input={lights:{texture:alpha,bounds:v(.45,.57,.000003)},xz,view:v(...r.view),sunY:n(r.sun),
  midMap:terrain,midUV:v(.44,.52),midScale:n(1/64000),weight:n(r.mid),surface:{sample:(p,lod)=>{
     const a=r.map[k++];e.push([p.v,lod]);return {weight:n(a[0]),water:n(a[1]),lamps:n(a[0]*a[2])};
  }}};
 const texture=(t,uv)=>({level:()=>t===terrain?n(r.shore[i++]):v(0,0,0,r.light[j++])});
 const color=(()=>{`+body.replace('return vec3(1, 0.58, 0.28)','return (vec3(1, 0.58, 0.28)').replace('.mul(dusk);','.mul(dusk)).v;')+`})();return {color,e};
};
`)();
const sm=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t)};
let changed=0,identity=0,max=0,total=0;
for(const sy of [-.2,0,.0749,.075,.15,.44,.98])for(const sun of [-.23,-.11,-.04,0,.025,.1])for(let j=0;j<9;j++){
 const d=[.41,sy,.69],view=d.map(x=>x/Math.hypot(...d)),r={sun,view,mid:j/8,map:[0,1,2,3].map(i=>[j/8,(i+j)%4/3,(i+j)*.016]),
   shore:[0,1,2,3].map(i=>[0.03+(i+j)*.018,.05+(i+j)*.022,.07]),light:[.56,.25,.1,.31]};
 const a=exact(r),s=Math.max(view[1],.075);let coast=0;
 for(let k=0;k<4;k++){
   const h=[20,58,158,345][k],q=r.map[k],rgb=r.shore[k],dry=sm(.032,.14,rgb[0])*(1-sm(.02,.11,rgb[1]-rgb[0]));
   coast+=Math.max(dry*(1-q[0]*q[1]),q[0]*q[2]*2.8)*r.light[k]*[.43,.32,.18,.07][k];
   assert(Math.abs(a.e[k][0][0]-(100-h*view[0]/s))<1e-10);
   assert(Math.abs(a.e[k][0][1]-(-222-h*view[2]/s))<1e-10);assert.equal(a.e[k][1],1.6);
 }
 const b=[1,.58,.28].map(x=>x*Math.min(1,coast)*r.mid*(Math.max(0,Math.min(1,1-s))*.29+.018)*(.42*.42+.04)*(1-sm(-.11,.025,sun)));
 a.color.forEach((v,i)=>{const diff=Math.abs(b[i]-v);max=Math.max(max,diff);assert(diff<1e-13);});
 if(b.some(v=>v>1e-6))changed++;else identity++;
 total++;
}
console.log(JSON.stringify({syntheticNightWaterRows:total,changed,identity,max,rendered:false,provider:false}));
const shader=readFileSync('native/Sources/TailfinMetal/AlpineNightMetal.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const map=readFileSync('native/Sources/TailfinMetal/AlpineMappedSurfaceMetal.swift','utf8');
for(const key of ['20.f,58.f,158.f,345.f','.43f,.32f,.18f,.07f',
 'max(view.y,.075f)','mid.sample(nearTap,at,level(.5f))','alpha.sample(nearTap,uv,level(0.f))',
 'alpineMapSampleLevel(site+delta,map,masks,1.6f,unused)','mapped.g*2.8f','1.f-mapped.a*mapped.r',
 'smoothstep(-.11f,.025f,sunY)'])assert(shader.includes(key),key);
assert(host.includes('waterColor+=alpineNightWater(site,view,p.sun.y,uv,rings.mid.z,inputs.midMask'));
assert(host.indexOf('waterColor+=alpineNightWater(site')<host.indexOf('land=mix(land,waterColor,alpineWet.z)'));
assert(map.includes('return alpineMapAt(st,float2(0.f),float2(0.f),map,masks,max(0.f,lod),bank);'));
