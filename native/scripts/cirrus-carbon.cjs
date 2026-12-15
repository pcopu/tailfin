const assert=require('node:assert/strict'),fs=require('node:fs');
const {execFileSync}=require('node:child_process'),{tmpdir}=require('node:os'),{join}=require('node:path');
const s=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/sr22t/cockpit-surface-materials.ts'],{encoding:'utf8'});
const raw=s.slice(s.indexOf('  const p = metricLocalPosition',s.indexOf('function createCarbonTwillMaterial')),s.indexOf('  const mat =',s.indexOf('function createCarbonTwillMaterial')));
const tails=s.slice(s.indexOf('  mat.colorNode =',s.indexOf('function createCarbonTwillMaterial')),s.indexOf('  mat.normalNode',s.indexOf('function createCarbonTwillMaterial')));
const env=`
class N{
  constructor(x){this.v=x}
  op(y,f){let a=this.v,b=n(y).v;return n(Array.isArray(a)?a.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):Array.isArray(b)?b.map(x=>f(a,x)):f(a,b))}
  add(y){return this.op(y,(a,b)=>a+b)} sub(y){return this.op(y,(a,b)=>a-b)}
  mul(y){return this.op(y,(a,b)=>a*b)} div(y){return this.op(y,(a,b)=>a/b)}
  greaterThan(y){return this.op(y,(a,b)=>a>b)} lessThan(y){return this.op(y,(a,b)=>a<b)}
  greaterThanEqual(y){return this.op(y,(a,b)=>a>=b)} and(y){return this.op(y,(a,b)=>a&&b)}
  get x(){return n(this.v[0])} get y(){return n(this.v[1])} get z(){return n(this.v[2])}
}
const n=x=>x instanceof N?x:new N(x),float=n,vec2=(x,y=x)=>n([n(x).v,n(y).v]);
const abs=x=>n(x).op(0,Math.abs),floor=x=>n(x).op(0,Math.floor),fract=x=>n(x).op(0,a=>a-Math.floor(a));
const max=(x,a)=>n(x).op(a,Math.max),min=(x,a)=>n(x).op(a,Math.min),clamp=(x,a,b)=>min(max(x,a),b),sin=x=>n(x).op(0,Math.sin);
const length=x=>n(Math.hypot(...x.v)),mod=(x,y)=>n(x).op(y,(a,b)=>a-Math.floor(a/b)*b);
const select=(c,x,y)=>c.v?x:y,mix=(x,y,t)=>n(x).add(n(y).sub(x).mul(t));
const smoothstep=(a,b,x)=>{const t=clamp(n(x).sub(a).div(n(b).sub(a)),0,1).v;return n(t*t*(3-2*t));};
const color=h=>n([16,8,0].map(s=>{const t=((h>>s)&255)/255;return t<.04045?t*.0773993808:(t*.9478672986+.0521327014)**2.4}));
const aaFade=(p,f)=>n(1).sub(smoothstep(p*.3,p*.8,f)),fwidth=()=>n([o[6],0,0]),metricLocalPosition=()=>n(o.slice(0,3)),
 normalLocal=n(o.slice(3,6)),options={},mat={};
`;
const oracle=new Function('o',env+raw+tails+'return [...mat.colorNode.v,mat.roughnessNode.v,weaveHeight.mul(twillAA).v,panelAo.mul(o[7]).v];');
const temp=fs.mkdtempSync(join(tmpdir(),'tailfin-carbon-'));
try{
const entry=join(temp,'main.swift'),tool=join(temp,'carbon');
fs.writeFileSync(entry,`
import Foundation
for k in 0..<360 {
   let i=Double(k),p=SIMD3(sin(i*0.77)*0.4,Double(k%81)/180-0.06,cos(i*0.31)*0.36)
   let n=SIMD3(cos(i*0.34),sin(i*1.13),cos(i*0.57))
   let fp=Double(k%14)/4000,ao=Double(k%9)/8
   let r=CirrusProceduralCabin.carbon(metric:p,normal:n,footprint:fp,vertexAO:ao)
   print(p.x,p.y,p.z,n.x,n.y,n.z,fp,ao,r.color.x,r.color.y,r.color.z,r.roughness,r.height,r.ao)
}
`);
execFileSync('swiftc',['native/Sources/TailfinCore/CirrusProceduralCabin.swift',entry,'-o',tool]);
const rows=execFileSync(tool,{encoding:'utf8'}).trim().split('\n').map(s=>s.split(' ').map(Number));
for(const a of rows)oracle(a).forEach((x,i)=>assert(Math.abs(x-a[8+i])<1e-12,x+' vs '+a[8+i]));
assert(rows.some(x=>x[12]>.4)&&rows.some(x=>x[12]===0)&&rows.some(x=>x[13]<.3));
assert.match(s,/metalness: 0.14,\s*clearcoat: 0.37,\s*clearcoatRoughness: 0.29,\s*envMapIntensity: 0.9/);
console.log(rows.length+' executed pinned carbon cases, including all projected planes, subpixel weave fade and recessed bezel AO.');
}finally{fs.rmSync(temp,{recursive:true,force:true});}
