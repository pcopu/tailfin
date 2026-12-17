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
{

const rig=execFileSync('git',['show',pin+':src/atmosphere/atmosphere-rig.ts'],{encoding:'utf8'});
const celestial=execFileSync('git',['show',pin+':src/config/celestial.ts'],{encoding:'utf8'});
const moonRaw=celestial.match(/MOON_DIRECTION = new Vector3\(([^)]+)\)\.normalize\(\)/)[1].split(',').map(Number);
const moon=moonRaw.map(v=>v/Math.hypot(...moonRaw));
const direct=rig.match(/const moonlight = 1 - THREE\.MathUtils\.smoothstep\(input.sunElevation, -11, -4\)/)[0];
const colors=rig.match(/uLightColor\.value\.setRGB\(([^)]+)\)\.multiplyScalar\(moonlight\)/)[1].split(',').map(Number);
const originalLight=new Function('input','THREE',direct+';return moonlight');
let night=0,twilight=0,changed=0,largest=0,delta=0;
for (const angle of [-32,-18,-11,-8.5,-4.001,-4,-2.2,-0.05,0,12,61])for(let i=0;i<32;i++){
 const enabled=i%5!==0,heading=i*(2*Math.PI/32),az=(angle*11+i*7)*Math.PI/180;
 const yr=(i%8)*.077-.035,raw=[Math.cos(heading),yr,Math.sin(heading)],ray=raw.map(x=>x/Math.hypot(...raw));
 const w=originalLight({sunElevation:angle},{MathUtils:{smoothstep:(q,a,b)=>sm(a,b,q)}});
 const sun=[Math.cos(az)*Math.cos(angle*Math.PI/180),Math.sin(angle*Math.PI/180),Math.sin(az)*Math.cos(angle*Math.PI/180)];
 const row={enabled,ray,wind:[1800+i*12,-2830],camera:[1959,7000,-4535],
  origin:[(i%16-8)*620,509+i*.41,(i>>4)*430-6100],base:1540,top:4100,density:.78,sigma:.088,
  fields:[.28,.37+(i%5)*.09,.72],lights:[[.4,.6,.33,.24],[.24,.19,.51,.7],[.39,.58,.8,.41]],
  tint:[.011,.018,.029],lightColor:w>0?colors.map(x=>x*w):[.031,.022,.017],light:w>0?moon:sun,
  clear:[.008,.015,.025],span:249600,placement:[1900,-4500]};
 const a=original(row),b=translated(row);
 const difference=Math.max(...a.sky.map((x,j)=>Math.abs(x-row.clear[j])));
 largest=Math.max(largest,difference);delta=Math.max(delta,...a.sky.map((x,j)=>Math.abs(x-b.sky[j])));
 if(angle<0){
   if(w>0)night++;else twilight++;
   if(difference>.0001)changed++;
 }
}
assert(night===160&&twilight===96&&changed>120&&delta<1e-9);
console.log(JSON.stringify({nightRays:night,twilightRays:twilight,nightOrTwilightChanged:changed,syntheticMaxFromCleared:largest,delta}));

}

assert.match(host,/let alpineLunarClouds=alpineWaterClouds && sourceCloudVolumeKey/);
assert.match(host,/let alpineVolumeKey=alpineLunarClouds \? CloudVolumeKey.originalNight\(elevation:solarAngles.x\):nil/);
assert.match(host,/let sourceReceiver=livePairedWaterSun \|\| sourcePackedLunarCloudShadow \|\| alpineLunarClouds/);
assert.match(host,/if alpineLunarClouds,let admitted,admitted.volumeKey != alpineVolumeKey/);
assert.match(host,/let gpu=device,let admitted,admitted.volumeKey==alpineVolumeKey/);
assert.match(host,/let reflectedVolumeKey=[^\n]*?alpineLunarClouds && alpineReflection/);
assert.match(host,/lightDir:v\(reflectedVolumeKey\?\.direction \?\? light\)/);
assert.match(host,/pairedVolumeWater:[^]*?alpineLunarClouds && alpineReflection\)\) && layers.ocean/);
assert.match(host,/pairedVolumeSurface:[^]*?alpineLunarClouds\) && wantsCloudSurface/);
assert.match(host,/alpineWet.x,raw,ref,nearRef,survey,0.f,p.sun.xyz/);
assert.match(host,/packedMidTerrainSun\(site,p.sun.xyz,rings.mid,alpineMidDEM\)/);
const nativeSource=readFileSync('native/Sources/TailfinMetal/AlpineMappedSurfaceMetal.swift','utf8');
assert.match(nativeSource,/sun>=0 \|\| \(lunar && sun > -90\)/);
if(process.env.TAILFIN_CHECK_ALPINE_LUNAR_LINKED==='1') {
 const check=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
 const run=(...args)=>JSON.parse(execFileSync(check,['--check-alpine-water-clouds',...args],{encoding:'utf8',timeout:15000}));
 const solar=run(),lunar=run('lunar');
 assert.deepEqual(solar,{rendered:false,provider:false,cases:160,active:[0,12,59,90]});
 assert.deepEqual(lunar,{rendered:false,provider:false,cases:224,active:[-89.9,-18,-11,-4.001,-4,-.001,0,12,59,90],
   moonKey:[-89.9,-18,-11,-4.001]});
 console.log(JSON.stringify({linkedSolar:solar,linkedLunar:lunar}));
}

const ocean=execFileSync('git',['show',pin+':src/world/terrain/ocean-shader.ts'],{encoding:'utf8'});
assert.match(ocean,/const reflectedSky = sampleReflection\(position, envRay, sky\);\s*const environment = sampleHarbor\(reflectedSky, position, n, bank\);\s*const surface = mix\(body, environment, fresnel\).toVar\(\);/);
let positive=0,controls=0,peak=0;
for(let i=0;i<32;i++)for(const cloudy of [false,true])for(const fresnel of [.018,.13,.42]){
 const r=[Math.sin(i*.27),.03+(i%7)*.04,Math.cos(i*.27)],ray=r.map(x=>x/Math.hypot(...r));
 const row={enabled:cloudy,ray,wind:[2050,-1840],camera:[0,4000,0],
   origin:[(i%8-4)*390,510,((i>>3)-2)*430],base:1450,top:3530,density:.8,sigma:.091,
   fields:[.2,.4,.55],lights:[[.4,.6,.33,.24],[.24,.19,.51,.7],[.39,.58,.8,.41]],
   tint:[.12,.13,.17],lightColor:[.9,.46,.27],light:[.57,.34,-.75],clear:[.16,.27,.43],
   span:249600,placement:[0,0]};
 const env=original(row).sky, body=[.036,.081,.097];
 const got=body.map((x,k)=>mix(x,env[k],fresnel)), control=body.map((x,k)=>mix(x,row.clear[k],fresnel));
 const change=Math.max(...got.map((x,k)=>Math.abs(x-control[k])));
 peak=Math.max(peak,change);
 if(!cloudy){assert.deepEqual(got,control);controls++;}
 else if(change>1e-4){positive++;}
}
assert(positive>78 &&controls===96);
console.log(JSON.stringify({mapTrust:0,bank:0,harbor:false,syntheticWetReceivers:positive,clearControls:controls,maxLinearChannelDelta:peak,rendered:false}));


assert.match(nativeSource,/inferred && land && water && paired && cohesive && settled/);
assert.match(host,/if alpineWaterClouds && alpineMap==nil && alpineInferredWater && visible.terrain && layers.ocean/);
assert.match(host,/cohesive:AlpineDenseRelief.matchesAerial\(relief:relief,photo:photo,rings:rings,basis:renderBasis\),settled:blend==nil/);
assert.match(host,/mapped:alpineMap != nil \|\| inferredAlpineReflection/);
assert.match(host,/guard blend==nil,alpineMap != nil \|\| inferredAlpineReflection,pairAligned/);
assert.match(host,/if\(alpineWet.z>.001f\)/);
if(process.env.TAILFIN_CHECK_ALPINE_LUNAR_LINKED==='1') {
 const check=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
 const result=JSON.parse(execFileSync(check,['--check-alpine-water-clouds','inferred-coverage'],{encoding:'utf8',timeout:15000}));
 assert.deepEqual(result,{rendered:false,provider:false,options:64,admitted:1,unmappedHiddenControls:16});
 console.log(JSON.stringify({inferredCloudReceiver:result}));
}
