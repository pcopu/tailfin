const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const fs=require('node:fs'),{tmpdir}=require('node:os'),{join}=require('node:path');
const original=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/aircraft/models/sr22t/cockpit-surface-materials.ts'],{encoding:'utf8'});
const params=original.match(/atlasSheen = select\(isTanQuilt, color\((0x[0-9a-f]+)\).mul\(([^)]+)\), color\((0x[0-9a-f]+)\).mul\(([^)]+)\)\)/).slice(1).map(Number);
assert.match(original,/vb = float\(1.0\).sub\(uvCoord.y\)/);
assert.match(original,/uvCoord.x.lessThan\(0.5\).and\(vb.lessThan\(0.5\)\)/);
const stitch=original.match(/const isStitchStrip = uvCoord.x\s*\.greaterThanEqual\(([^)]+)\)\s*\.and\(vb.greaterThanEqual\(([^)]+)\)\)\s*\.and\(vb.lessThan\(([^)]+)\)\)/).slice(1).map(Number);
const rough=+original.match(/sheenRoughnessNode = mix\(procSheenRough, float\(([^)]+)\)/)[1];
const temp=fs.mkdtempSync(join(tmpdir(),'tailfin-aircraft-sheen-'));
try {
const entry=join(temp,'main.swift'),tool=join(temp,'source');
fs.writeFileSync(entry,`
let inputs=[0.0,0.2,0.49999,0.5,0.50001,0.57,0.57001,0.9,1.0]
for u in inputs { for v in inputs {
  guard let x=CirrusCabinSheen.mappedAtlas(u:u,v:v) else {print(u,v);continue}
  let nv=u,nl=v,nh=min(1,u+0.3),ao=0.68
  let r=CirrusCabinSheen.evaluate(color:x.color,roughness:x.roughness,nv:nv,nl:nl,nh:nh,
     direct:SIMD3(0.7,0.8,0.9),indirect:SIMD3(0.32,0.45,0.28),ao:ao)
  print(u,v,x.roughness,x.color.x,x.color.y,x.color.z,r.direct.x,r.direct.y,r.direct.z,
     r.indirect.x,r.indirect.y,r.indirect.z,r.directRetained,r.indirectRetained)
}}
`);
execFileSync('swiftc',['native/Sources/TailfinCore/CirrusCabinSheen.swift',entry,'-o',tool]);
const rows=execFileSync(tool,{encoding:'utf8'}).trim().split('\n').map(s=>s.split(' ').map(Number));
const ch=(v)=>{const t=v/255;return t<.04045?t*.0773993808:(t*.9478672986+.0521327014)**2.4;};
const sat=n=>Math.min(1,Math.max(0,n));
const ibl=(n,r)=>sat(Math.exp((-1.9362+1.0678*r+.4573*r*r-.8469/(r+.1))*n+(-.6014+.5538*r-.4670*r*r-.1255/(r+.1))));
let inspected=0;
for(const row of rows) {
 const [u,v,...got]=row,b=1-v,q=u<.5 && b<.5,z=u>=stitch[0]&&b>=stitch[1]&&b<stitch[2];
 if(!q&&!z){assert.equal(got.length,0);continue}
 const index=q?0:2, rgb=params[index],color=[16,8,0].map(k=>ch((rgb>>k)&255)*params[index+1]);
 const nh=Math.min(1,u+.3),inv=1/(rough*rough);
 const charlie=(2+inv)*Math.max(1-nh*nh,1/128)**(inv*.5)/(2*Math.PI);
 const visibility=sat(1/(4*(u+v-u*v))), av=ibl(u,rough),al=ibl(v,rough);
 const peak=Math.max(...color),D=[.7,.8,.9],E=[.32,.45,.28];
 const want=[rough,...color,...color.map((c,j)=>D[j]*c*v*charlie*visibility),...color.map((c,j)=>E[j]*c*av*.68),1-peak*Math.max(av,al),1-peak*av];
 assert.equal(got.length,want.length);got.forEach((x,i)=>assert(Math.abs(x-want[i])<1e-13));inspected++;
}
assert(rows.length===81&&inspected>12);
console.log(rows.length+' original Cirrus atlas admissions, '+inspected+' supported sheen responses; procedural/hull regions deliberately not substituted.');
}finally{fs.rmSync(temp,{recursive:true,force:true});}
