import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/atmosphere/cloud-volume.ts'],{encoding:'utf8'});
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const msl=readFileSync('native/Sources/TailfinMetal/CloudWaterReflectionMetal.swift','utf8');
const shim=cut(readFileSync('native/scripts/water-reflection.mjs','utf8'),'class N {','const original=new Function');
const code=strip(cut(source,'  const offset = u.uWindOffset','  const layerSample =')+
                cut(source,'  const cascadeWeight =','  const sunlight =')+
                cut(source,'  const reflection =','\n  return {\n    update'));
const original=new Function(shim+`
const float=n,vec2=v,vec3=v,vec4=v,smoothstep=smooth,sqrt=x=>n(x).zip(0,Math.sqrt),exp=x=>n(x).zip(0,Math.exp);
const max=(a,b)=>n(a).zip(b,Math.max),pow=(a,b)=>n(a).zip(b,Math.pow),Fn=f=>(...a)=>f(a);
const Loop=(count,f)=>{for(let i=0;i<count;i++)f({i:n(i)});},If=(x,f)=>{if(x.v[0])f()};
const EARTH_CURVATURE_FACTOR=.5/6371000,WEATHER_WORLD_SPAN=64000;
return row=>{
  const seen=[];
  let a=0,b=0;
  const u={uWindOffset:n(row.wind).div(WEATHER_WORLD_SPAN),uCameraPos:n(row.camera),uCloudsEnabled:n(row.enabled?1:0),
   uCloudBase:n(row.base),uCloudTop:n(row.top),uCloudBaseAmbient:n(row.tint).div(.55),uGroundBounceColor:v(0,0,0),
   uLightColor:n(row.lightColor),uLightDir:n(row.light),uCloudDensityMult:n(row.density),uCloudSigma:n(row.sigma)};
  const far={uvw:p=>v((p.v[0]-row.placement[0])/row.span+.5,(p.v[2]-row.placement[1])/row.span+.5,0)};
  const sampleField=(p,blend)=>{seen.push([p.v,blend.v[0]]);return v(0,0,0,row.fields[a++]);};
  const sampleLight=()=>n(row.lights[b++]);
`+code+`
  return {sky:reflection(n(row.origin),n(row.ray),n(row.clear)).v,seen};
};
`)();
for(const token of ['.5f/6371000.f','u.camera.w<=.5f || rd.y<=.01f','float(i)*.227f+.105f',
   '11500.f*11500.f,18600.f*18600.f','.33f,.49f','9000.f,88000.f','-97.f*extinction','light.b*.64f+.36f',
   'dot(light.rga,float3(.5f,.34f,.16f))','clear*trans+cloud'])assert(msl.includes(token),token);
assert.match(host,/const float3 alpineReflectance=waterCloudReflection\(s.world,water.ray,water.sky,liveWaterCloud/);
const sm=(a,b,x)=>{const z=Math.max(0,Math.min(1,(x-a)/(b-a)));return z*z*(3-2*z);};
const dot=(a,b)=>a.reduce((v,x,i)=>v+x*b[i],0),mix=(a,b,t)=>a+(b-a)*t;
function translated(r){
 if(!r.enabled||r.ray[1]<=.01)return {sky:r.clear,seen:[]};
 const [x,y,z]=r.origin,[rx,ry,rz]=r.ray,k=.5/6371000,
   dx=x-r.camera[0],dz=z-r.camera[2],start=[x+r.wind[0],y+(dx*dx+dz*dz)*k,z+r.wind[1]],
   b=ry+(dx*rx+dz*rz)*2*k,a4=(rx*rx+rz*rz)*4*k;
 const sun=r.lightColor.map(x=>x*(Math.max(0,dot(r.ray,r.light))**6*1.7+.37));
 let trans=1;const cloud=[0,0,0],seen=[];
 for(let i=0;i<3;i++){
   const target=mix(r.base,r.top,i*.227+.105),dh=Math.max(0,target-start[1]);
   const dist=2*dh/Math.max(.02,b+Math.sqrt(b*b+a4*dh));
   const p=[start[0]+rx*dist,target,start[2]+rz*dist];
   const nx=p[0]-r.camera[0]-r.wind[0],nz=p[2]-r.camera[2]-r.wind[1];
   seen.push([p,sm(11500**2,18600**2,nx*nx+nz*nz)]);
   const far=Math.max(Math.abs((p[0]-r.placement[0])/r.span),Math.abs((p[2]-r.placement[1])/r.span));
   const fade=(1-sm(.33,.49,far))*(1-sm(9000,88000,dist));
   const alpha=1-Math.exp(-97*r.fields[i]*r.density*r.sigma*fade*sm(0,80,dh));
   const light=r.lights[i],sunlight=dot([light[0],light[1],light[3]],[.5,.34,.16]);
   for(let c=0;c<3;c++) cloud[c]+=(r.tint[c]*(light[2]*.64+.36)+sun[c]*sunlight)*trans*alpha;
   trans*=1-alpha;
 }
 return {sky:r.clear.map((v,i)=>v*trans+cloud[i]),seen};
}
let max=0,pairs=0,changed=0,identity=0;
for(let i=0;i<128;i++) for(const enabled of [false,true]){
 const y=(i%32)*.024-.04,r=[Math.sin(i*.27),y,Math.cos(i*.27)],ray=r.map(x=>x/Math.hypot(...r));
 const row={enabled,ray,wind:[1800+i*12,-2830],camera:[1959,7000,-4535],
  origin:[(i%16-8)*620,509+i*.41,(i>>4)*430-6100],base:1540,top:4100,density:.78,sigma:.088,
  fields:[.28,.37+(i%5)*.09,.72],lights:[[.4,.6,.33,.24],[.24,.19,.51,.7],[.39,.58,.8,.41]],
  tint:[.12,.13,.17],lightColor:[.9,.46,.27],light:[.57,.34,-.75],clear:[.16,.27,.43],
  span:249600,placement:[1900,-4500]};
 const a=original(row),b=translated(row);
 assert.equal(a.seen.length,b.seen.length);
 for(const [k,v] of [...a.sky,...a.seen.flat(2)].entries()) {
    const d=Math.abs(v-[...b.sky,...b.seen.flat(2)][k]);max=Math.max(d,max);
    assert(d<1e-9);
 }
 if(!enabled||ray[1]<=.01){assert.deepEqual(a.sky,row.clear);identity++;}
 else if(a.sky.some((v,i)=>Math.abs(v-row.clear[i])>.0001))changed++;
 pairs++;
}
assert(changed>=80&&identity>=128);
console.log(JSON.stringify({rows:pairs,flatClearIdentity:identity,visibleCloudColors:changed,maxDifference:max,rendered:false,provider:false}));
