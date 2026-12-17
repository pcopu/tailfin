import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutStrictRawDepth} from './strict-raw-depth-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=fileURLToPath(new URL('../',import.meta.url));
const source=(name)=>readFileSync(join(native,'Sources','TailfinMetal',name+'.swift'),'utf8');
const host=source('main'),helper=source('StrictOfflineSkyBackdrop');
const old=(file)=>execFileSync('git',['show','0bcbcfe4cf4d2e2ff47eb8735ba07198a8219a96:'+file],{encoding:'utf8'});
assert.equal(source('FlightDaylightSkyMetal'),old('native/Sources/TailfinMetal/FlightDaylightSkyMetal.swift'));
assert.equal(withoutStrictRawDepth(withoutVerifiedSurveyProjection(source('CloudScenePipeline'),'reader')),old('native/Sources/TailfinMetal/CloudScenePipeline.swift'));
const guard=host.slice(host.indexOf('            func encodeStrictBackdrop()->Bool'),host.indexOf('            encoder.setDepthStencilState(skyDepth)'));
for(const required of ['offlineRenderer == .strictHDR','originalCloudField != nil','surface.heights === samples','blend==nil',
 'visible.terrain','input.acceptsFramingWindow','surfaceViewAnchor==input.anchor','strictRenderCloudChart==input.anchor',
 'terrainClipmap==nil','terrainCascade==nil','oldSurface==nil','sceneryFineTerrain==nil','sceneryOuter==nil',
 '!localOcean','uniform.surface.z==0','surface.snapshot.mixedLevels==nil','surface.snapshot.buildings.isEmpty',
 'surface.color.pixelFormat == .rgba8Unorm_srgb','surface.color.width==surface.snapshot.mesh.count',
 'surface.color.height==surface.snapshot.mesh.count','surface.heights.device === color.device',
 'surface.heights.length==surface.snapshot.mesh.heights.count*MemoryLayout<Float>.stride',
 'surface.snapshot.mesh.heights.max()','coverage=StrictOfflineSkyBackdrop.Coverage','coverage=nil',
 'try backdrop.encode(encoder,camera:frame.camera,sky:frame.radiance'])assert(guard.includes(required),required);
const meshPath='native/Sources/TailfinCore/GroundMesh.swift';
const ground=readFileSync(join(native,'Sources','TailfinCore','GroundMesh.swift'),'utf8');
assert.equal(ground,old(meshPath));
assert.match(ground,/for j in 0\.\.<count \{\s*for i in 0\.\.<count \{[\s\S]+?guard let value = sample\(world\), value\.isFinite[^}]+\}[\s\S]+?heights\.append\(height\)/);
const previous=old('native/Sources/TailfinMetal/main.swift');
const extract=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b,s.indexOf(a)));
const withoutDryMips=s=>s.replace(/STRICT_DRY_AERIAL_ARGS\s*#ifdef TAILFIN_STRICT_DRY_PHOTO\s*,texture2d<float> strictDryPhoto \[\[texture\(29\)\]\]\s*#endif\s*\) \{/,'STRICT_DRY_AERIAL_ARGS) {')
 .replace(/        #ifdef TAILFIN_STRICT_DRY_PHOTO\n        const TerrainImageTaps dryTap=terrainAtlasTaps[^\n]+\n        #else\n(        const TerrainImageTaps dryTap=terrainTaps[^\n]+\n)        #endif\n/,'$1');
assert.equal(withoutDryMips(extract(withoutVerifiedSurveyProjection(host),'    static func shader(useOriginalClouds:','    private var strictSkyBackdrop')),
             extract(previous,'    static func shader(useOriginalClouds:','    private var strictSkyBackdrop'));
assert.match(helper,/mesh\.heights\.count==n\*n,rgbaCount==n\*n\*4/);
assert.match(helper,/guard grid==drawGrid,/);
assert.match(helper,/let inset=Double\(grid\.z\)\+edgeError/);
assert.match(helper,/eye\.y>peak\+1,cap\.isFinite,inside\(SIMD2\(eye\.x,eye\.z\)\),eye\.y<cap/);
assert.match(helper,/let inverseMismatch=max\(1,invX,invY\)\*gram\/\(1-gram\)/);
assert.match(helper,/for dy in \[low,high\] \{for dx in \[d\.x-ex,d\.x\+ex\] \{for dz in \[d\.z-ez,d\.z\+ez\] \{/);
assert.match(helper,/return camera\.eye\.y>max\(planetCeiling,pairCeiling\) \|\|\s*coverage\?\.clears/);
const q=Math.fround,eps=2**-23,add=(a,b)=>a.map((x,i)=>x+b[i]),scale=(v,d)=>v.map(x=>x*d);
const dot=(a,b)=>a.reduce((n,k,i)=>n+k*b[i],0),max=Math.max;
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const box=(x=-11000,z=-11000,spacing=22000/256)=>[q(x),q(z),q(spacing),257];
function camera(y,x,z,pitch=50,heading=0,bank=0,fov=32) {
 const rad=Math.PI/180,p=pitch*rad,h=heading*rad,b=bank*rad;
 const f=[Math.cos(p)*Math.sin(h),Math.sin(p),-Math.cos(p)*Math.cos(h)];
 const rr=[Math.cos(h),0,Math.sin(h)],uu=cross(rr,f);
 return {eye:[x,y,z].map(q),f:f.map(q),r:add(scale(rr,Math.cos(b)),scale(uu,Math.sin(b))).map(q),
  u:add(scale(uu,Math.cos(b)),scale(rr,-Math.sin(b))).map(q),
  lens:[1300/2000/Math.tan(fov*rad/2),1/Math.tan(fov*rad/2)].map(q)};
}
function candidate(c,g,peak=1300,planet=10000){
 const [x,z,spacing,n]=g,span=spacing*(n-1);
 const inset=spacing+(Math.abs(x)+Math.abs(z)+span+1)*64*eps;
 const inside=(a,b)=>a>x+inset&&a<x+span-inset&&b>z+inset&&b<z+span-inset;
 const [ex,ey,ez]=c.eye,cap=max(planet,peak)+1;
 if(!(planet>0&&Number.isFinite(peak)&&ey>peak+1&&ey<cap&&inside(ex,ez)))return false;
 const [lx,ly]=c.lens,r=scale(c.r,1/lx),u=scale(c.u,1/ly),f=c.f;
 const gError=max(...[c.r,c.u,c.f].map((v,i)=>[c.r,c.u,c.f].reduce((n,w,j)=>n+Math.abs(dot(v,w)-(i===j)),0)));
 if(!(gError<=1e-5))return false;
 const stress=max(1,1/lx,1/ly)*gError/(1-gError);
 const e=f.map((value,i)=>(Math.abs(value)+Math.abs(r[i])+Math.abs(u[i])+1)*64*eps+
   (Math.abs(value)+Math.abs(c.r[i])+Math.abs(c.u[i]))*stress);
 for(const h of [-1,1])for(const v of [-1,1]){
   const d=add(add(f,scale(r,h)),scale(u,v));
   if(!(d[1]>e[1]))return false;
   for(const dy of [d[1]-e[1],d[1]+e[1]])for(const dx of [d[0]-e[0],d[0]+e[0]])for(const dz of [d[2]-e[2],d[2]+e[2]]){
    const t=(cap-ey)/dy;
    if(!inside(ex+t*dx,ez+t*dz)) return false;
   }
 }
 return true;
}
const at=(c,d,cap)=>[c.eye[0]+(cap-c.eye[1])*d[0]/d[1],c.eye[2]+(cap-c.eye[1])*d[2]/d[1]];
const a=camera(6000,0,0),cornerOutside=camera(6000,0,-5600),grid=box();
assert(candidate(a,grid));
assert(!candidate(cornerOutside,grid));
const middle=at(cornerOutside,cornerOutside.f,10001);
assert(middle[1]>-11000); // center alone is a false proof
assert(at(cornerOutside,add(cornerOutside.f,scale(cornerOutside.u,-1/cornerOutside.lens[1])),10001)[1]<-11000);
for(const c of [camera(6000,10990,0),camera(6000,11000,0),camera(6000,11001,0),
                camera(6000,0,0,16),camera(6000,0,0,-50),camera(6000,0,0,0),camera(1300,0,0),camera(5999,0,0,50,0,0,119)]){
 assert(!candidate(c,grid));
}
assert(!candidate(a,box(-2250,-2250,4500/256)));
assert(!candidate(a,grid,6500));
assert(!candidate(a,grid,NaN));
let groups=0, admitted=0,rejected=0,independentRays=0;
const sample=[-1,-.8,-.57,-.31,0,.17,.38,.62,.79,1];
const independent=(c,x,y)=>{
 // Exact inverse of the Float32 terrain's B^T, by cofactors; independent
 // of the certificate's approximate B*t and Gram interval arithmetic.
 const b=cross(c.u,c.f),e=cross(c.f,c.r),n=cross(c.r,c.u),det=dot(c.r,b);
 return scale(add(add(scale(b,x/c.lens[0]),scale(e,y/c.lens[1])),n),1/det);
};
for(const y of [2100,4550,6000,8900])for(const pitch of [-44,0,15,16,23,39,50,65,76])
for(const heading of [0,63,141,219,307])for(const bank of [-19,0,25])for(const [x,z] of [[0,0],[4200,0],[-7600,1200],[0,-5600],[10800,10],[11200,0]])
for(const fov of [27,32,49,68]){
 const c=camera(y,x,z,pitch,heading,bank,fov);
 groups++;
 if(!candidate(c,grid)){rejected++;continue;}
 admitted++;
 for(const nx of sample)for(const ny of sample){
  const d=independent(c,nx,ny);assert(d[1]>0);
  const p=at(c,d,10001);
  assert(p.every(x=>x>-11000+grid[2]&&x<11000-grid[2]));
  independentRays++;
 }
}
assert.equal(groups,12960);
assert(admitted>200&&rejected>1000);
console.log(JSON.stringify({syntheticFrusta:groups,admitted,rejected,independentRays,unprovedCornerAndCenterCounterexample:true,rendered:false}));
