const assert=require('node:assert/strict'),fs=require('node:fs');
const {execFileSync}=require('node:child_process'),{tmpdir}=require('node:os'),{join}=require('node:path');
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/sr22t/cockpit-surface-materials.ts'],{encoding:'utf8'});
const all=fs.readFileSync('native/scripts/cirrus-carbon.cjs','utf8');
const env=all.slice(all.indexOf('const env=')+11,all.indexOf('\nconst oracle=')).trim().replace(/^`|`;?$/g,'');
const src=source.slice(source.indexOf('function buildNappaLeatherFields'),source.indexOf('function createHullLeatherMaterial'));
const rot=(v,k)=>((v<<k)|(v>>>(32-k)))>>>0;
const seed=(n,...p)=>p.map(x=>(0xdeadbeef+4*n+13+x)>>>0);
function finale([a,b,c]){
 for(const [i,j,k] of [[2,1,14],[0,2,11],[1,0,25],[2,1,16],[0,2,4],[1,0,14],[2,1,24]]){
   const v=[a,b,c],y=v[j];
   v[i]=((v[i]^y)-rot(y,k))>>>0;[a,b,c]=v;
 }
 return c;
}
function noise(p) {
 const k=p.map(Math.floor),f=p.map((x,i)=>x-k[i]),w=f.map(t=>6*t**5-15*t**4+10*t**3);
 let s=0;
 for(const z of [0,1])for(const y of [0,1])for(const x of [0,1]){
  const off=[x,y,z],hash=finale(seed(3,...k.map((v,i)=>v+off[i])))&15;
  const u=hash<8?0:1,v=hash<4?1:hash===12||hash===14?0:2;
  const vv=(f[u]-off[u])*(hash&1?-1:1)+(f[v]-off[v])*(hash&2?-1:1);
  s+=vv*w.reduce((a,b,i)=>a*(off[i]?b:1-b),1);
 }
 return s*.982;
}
function worley(p){
 const k=p.map(Math.floor),f=p.map((a,i)=>a-k[i]);
 let best=Infinity;
 for(let z=-1;z<=1;z++)for(let y=-1;y<=1;y++)for(let x=-1;x<=1;x++){
  const off=[x,y,z];
  const h=seed(4,...k.map((a,i)=>a+off[i]));
  for(const [i,j,t,l] of [[0,2,4,1],[1,0,6,2],[2,1,8,0],[0,2,16,1],[1,0,19,2],[2,1,4,0]]){
   h[i]=((h[i]-h[j])^rot(h[j],t))>>>0;
   h[j]=(h[j]+h[l])>>>0;
  }
  const cell=[0,1,2].map((i)=>off[i]+finale([h[0]+i,h[1],h[2]])/4294967295-f[i]);
  best=Math.min(best,Math.hypot(...cell));
 }
 return best;
}
const original=new Function('o','perlin','distance',env+`
const mx_noise_float=x=>n(perlin(x.v)),mx_worley_noise_float=x=>n(distance(x.v));
N.prototype.oneMinus=function(){return n(1).sub(this)};
N.prototype.negate=function(){return this.mul(-1)};
`+require("node:module").stripTypeScriptTypes(src)+`
const p=n(o.slice(0,3)),fp=n(o[3]);
const a=buildNappaLeatherFields(p,fp),b=buildAlcantaraSuedeFields(p,fp),c=buildLoopCarpetFields(p,fp);
return [a,b,c].flatMap(f=>[...f.baseColor.v,...f.sheen.v,f.height.v,f.roughness?.v??0.97]);
`);
const temp=fs.mkdtempSync(join(tmpdir(),'tailfin-leather-'));
try {
 const entry=join(temp,'main.swift'),exe=join(temp,'leather');
 fs.writeFileSync(entry,`
import Foundation
for i in 0..<240 {
  let x=Double(i),p=SIMD3(sin(x*0.7)*0.5,Double(i%91)/150-0.35,cos(x*0.31)*0.4)
  let fp=Double(i%29)/6000
  let a=CirrusLeather.nappa(at:p,footprint:fp),b=CirrusLeather.suede(at:p,footprint:fp),c=CirrusLeather.carpet(at:p,footprint:fp)
  let parts=[p.x,p.y,p.z,fp]+[a,b,c].flatMap{ f in [f.color.x,f.color.y,f.color.z,f.sheen.x,f.sheen.y,f.sheen.z,f.height,f.rough] }
  print(parts.map {String($0)}.joined(separator:" "))
}
let p=SIMD3<Double>(0.04,-0.32,-0.13)
for role in [AircraftCockpitRole.interior,.trim,.hull,.carbon] {
  let outside=CirrusLeather.procedural(role:role,at:p,normalY:1,footprint:0.001,vertexAO:0.72,validAtlas:true,u:0.8,v:0.1)
  let atlas=CirrusLeather.procedural(role:role,at:p,normalY:1,footprint:0.001,vertexAO:0.72,validAtlas:true,u:0.2,v:0.8)
  print(role.rawValue,outside?.rough ?? -1,outside?.relief ?? -1,atlas == nil)
}
`);
 execFileSync('swiftc',['native/Sources/TailfinCore/CirrusProceduralCabin.swift','native/Sources/TailfinCore/CirrusCabinSheen.swift','native/Sources/TailfinCore/CirrusLeather.swift',entry,'-o',exe]);
 const lines=execFileSync(exe,{encoding:'utf8'}).trim().split('\n');
 const rows=lines.slice(0,240).map(s=>s.split(' ').map(Number));
 for(const row of rows)original(row,noise,worley).forEach((v,i)=>assert(Math.abs(v-row[i+4])<1e-11,v+' vs '+row[i+4]));
 assert.equal(lines[240],'interior 0.97 0.0012 true');assert(lines[241].endsWith(' 0.0006 true'));
 assert(lines[242].endsWith(' 0.0006 false'));assert.equal(lines[243],'carbon -1 -1 true');
 console.log(rows.length+' executed original MaterialX-based leather/carpet field cases, including scaled negative coordinates, AA and source-valid atlas bypass.');
}finally{fs.rmSync(temp,{recursive:true,force:true});}
