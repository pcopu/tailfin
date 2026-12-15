// Compares the actual Swift command-line replay to the browser implementation.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const read = name => readFileSync(new URL('../../' + name, import.meta.url), 'utf8');
// The acceptance runner has just built both configurations with its chosen
// worker count. A second implicit SwiftPM build can relink the full release
// executable, invalidate that worker limit and change the binary being tested.
const replay = (mode, args, options) => process.argv.includes('--prebuilt')
  ? execFileSync(fileURLToPath(new URL(`../.build/${mode}/TailfinReplay`, import.meta.url)), args, options)
  : execFileSync('swift', ['run', '-c', mode, '--package-path', 'native', 'TailfinReplay', ...args], options);
const run = (...args) => JSON.parse(replay('debug', args,
  {cwd:root,encoding:'utf8',maxBuffer:4*1024*1024}));
const extract = (s,n) => {
  const m = s.match(new RegExp('export function ' + n + '\\([^]*?\\n}'));
  assert(m, 'Missing original function ' + n);
  return m[0];
};
const strip = src => stripTypeScriptTypes(src,{mode:'strip'}).replaceAll('export ','');
const close = (rows, oracle, threshold) => {
  assert.equal(rows.length,oracle.length);
  let max=0;
  for (let i=0;i<rows.length;i++) {
    assert(Number.isFinite(rows[i]) && Number.isFinite(oracle[i]));
    max=Math.max(max,Math.abs(rows[i]-oracle[i]));
  }
  assert(max <= threshold,'Maximum absolute delta: ' + max);
  return max;
};

const atmosphere = read('src/simulation/flight-atmosphere.ts');
const math = read('src/engine/core/math.ts');
const functions = ['flightTimeStep','sampleTurbulence','computeClimbThrottleOffset','getWeatherTurbulenceScale'];
const env = new Function('const clamp=(x,a,b)=>Math.min(b,Math.max(a,x));const MAX_CLIMB_MPS=240,MAX_DESCENT_MPS=220;'
  + strip(functions.map(n=>extract(atmosphere,n)).join('\n')) + ';return {' + functions.join(',') + '}')();
const ids=['sky-clear','clear-alpine','golden-cumulus','overcast-rain','thunderstorm','imc-storm'];
const seconds=[-1,0,0.001,0.016,0.2,0.21,1,17,90], phases=[-3,0,0.25,3.14,1000];
const atm=[...seconds.map(env.flightTimeStep),...seconds.flatMap(t=>phases.map(p=>env.sampleTurbulence(t,p))),
  ...[-300,-220,-1,0,1,240,400].map(env.computeClimbThrottleOffset),...ids.map(env.getWeatherTurbulenceScale)];
console.log(atm.length+' atmosphere values, delta '+close(run(),atm,1e-14));

const lateral=read('src/simulation/lateral-control.ts').replace(/^import .*$/gm,'');
const defs=['clamp','damp','wrapAngleRad'].map(k=>extract(math,k)).join('\n');
const Controller=new Function('const DEG_TO_RAD=Math.PI/180,GRAVITY=9.80665;'
  +strip(defs+'\n'+lateral)+';return LateralControl')();
const c=new Controller();c.reset(3.12);
const rows=run('--lateral');assert.equal(rows.length,480);
const ref=[];
for(let i=0;i<480;i++){
  const track=c.step({dt:i%11===0?.033:1/60,speedMps:i<160?41:82,rollAxis:i<100?1:i<200?-1:0,
    rudderAxis:i%80<20?1:0,gustRad:.013,autopilotBankRad:i>=320?-.15:null,
    tuning:{rate:45,acceleration:96,bank:36,pedal:7,autopilot:21,ramp:.8,gain:3.4,lag:.3},
    response:i<240?'standard':'quick',autoLevel:i>=280,level:i===240});
  assert.equal(rows[i].length,7);
  ref.push(track,c.trackYawRad,c.yawRad,c.bankRightRad,c.rollRateRadS,c.aileron,c.rudder);
}
console.log(ref.length+' lateral readings, delta '+close(rows.flat(),ref,1e-13));

const style=read('src/config/weather.presets.ts');
const styles=new Function(strip(style.slice(style.indexOf('export interface SkyClearOptionSpec')))
  +';return {WEATHER_STYLES,TIME_OF_DAY_PRESETS}')();
const generated=run('--render-inputs');
for(const [k,v] of Object.entries(styles.WEATHER_STYLES))assert.deepEqual(generated.styles[k],Object.values(v));
for(const d of styles.TIME_OF_DAY_PRESETS)assert.deepEqual(generated.light[d.id],[d.sunElevation,d.sunAzimuth]);
console.log('124 weather and daylight values are exact.');
const noise=read('src/atmosphere/cloud-noise.ts');
const worley=new Function(strip(noise.slice(noise.indexOf('function mulberry32'),noise.indexOf('function samplePeriodicValue3D')))
  +';return {buildWorleyPoints3D,samplePeriodicWorley3DGrid}')();
const bits=[[8,1,0],[12,3,1234],[19,7,4294967295],[32,6,42]].flatMap(([size,p,seed])=>
  Array.from(new Uint32Array(worley.samplePeriodicWorley3DGrid(size,p,worley.buildWorleyPoints3D(p,seed)).buffer)));
assert.deepEqual(generated.noise,bits);
console.log(bits.length+' cloud noise voxels match bit for bit.');

// Instrument and terrain lookahead inputs match TailfinReplay's deterministic stream.
const names=['headingDegFromYaw','sampleIsaAtmosphere','writeFlightTelemetry','sampleSurroundingTerrainPeak'];
const isaConstants=atmosphere.slice(atmosphere.indexOf('export const GRAVITY'),atmosphere.indexOf('export type { AltitudeMode'));
const inst=new Function('const METERS_TO_FEET=1/0.3048,clamp=(x,a,b)=>Math.min(b,Math.max(a,x));'
  +strip(read("src/config/constants.ts").match(/export const CRUISE_ISA_OAT_C = [^;]+;/)[0]+isaConstants+names.map(n=>extract(atmosphere,n)).join('\n'))+';return {'+names.join(',')+'}')();
const observations=Array.from({length:96},(_,n)=>{
  const x=n*13,z=-n*7,y=n*250-250,ground=n%7*500,yaw=(n-48)/3,base=0.8+n/70;
  const d=inst.writeFlightTelemetry({}, {posX:x,posY:y,posZ:z,groundY:ground,speedMps:13+n*1.52,
    verticalSpeedMps:n-48,yawRad:yaw,pitchRad:(n-48)/160,bankRightRad:(48-n)/80,
    throttle:n/96,rpm:500+n*19,loadFactorBase:base,gLoadSmoothed:base+0.02,flapsActual:n%5/4});
  const peak=inst.sampleSurroundingTerrainPeak((x,z)=>100+0.07*x-0.11*z,
    ()=>n%2===0?n*5:NaN,x,z,-Math.sin(yaw),-Math.cos(yaw),Math.cos(yaw),-Math.sin(yaw));
  return [d.iasKt,d.tasKt,d.altFt,d.aglFt,d.vsiFpm,d.headingDeg,d.pitchDeg,d.rollDeg,d.throttle,
    d.rpm,d.aoaDeg,d.gLoad,d.flaps,Number(d.stall),d.oatC,d.baroInHg,peak];
}).flat();
console.log(observations.length+' instrumentation and lookahead values, delta '+close(run('--instruments'),observations,1e-10));

const file=read('src/world/streaming/atlas-buffers.ts');
const peakInDisk=new Function('const clampCPU=(x,a,b)=>Math.min(b,Math.max(a,x));'
  +strip(extract(file,'sampleDemGridMaxInDisk'))+';return sampleDemGridMaxInDisk')();
const elevation=new Float32Array(Array.from({length:129*129},(_,n)=>((n%129)*643+Math.floor(n/129)*577)%1931-200));
const rect={minX:-3200,maxX:3200,minZ:-3200,maxZ:3200};
const peaks=Array.from({length:160},(_,i)=>peakInDisk(elevation,129,rect,i*313%13000-6500,i*113%9800-4900,i*103%4120));
assert.deepEqual(run('--terrain-peak'),peaks);
console.log(peaks.length+' regional elevation-disk lookups match exactly including uncovered cases.');

// Execute the unmodified browser flight model and both original airframes.
const noImports=source=>source.replace(/^import [^]*?;\s*$/gm,'');
const originalFlight=new Function(
  'const METERS_TO_FEET=1/0.3048,CRUISE_ALTITUDE_METERS=12000,CRUISE_ALTITUDE_FT=Math.round(CRUISE_ALTITUDE_METERS*METERS_TO_FEET),CRUISE_ISA_OAT_C=-56;'
  +strip(defs+'\n'+['config/flight-profiles','config/regions.catalog','simulation/flight-atmosphere','simulation/lateral-control',
    'simulation/propulsion','simulation/fixed-wing'].map(p=>noImports(read('src/'+p+'.ts'))).join('\n'))
  +';return {createFixedWingModel,LIGHT_CRUISE,HEAVY_CRUISE}')();
const terrain=(x,z)=>2990+0.008*x-0.013*z;
const expectedFlight=[];
for (const profile of [originalFlight.LIGHT_CRUISE,originalFlight.HEAVY_CRUISE]) {
  const model=originalFlight.createFixedWingModel(profile,{sampleElevation:terrain,initialTargetAltM:5000,initialAutopilot:true});
  model.spawn({altM:5000,headingDeg:1.1*180/Math.PI,label:'Replay',exactAltitude:true});
  for (let i=0;i<720;i++) {
    if(i===170)model.setFlaps(1);
    if(i===460)model.setFlaps(0);
    if(i===332)model.setAutopilot(true);
    if(i===355)model.setTargetAltitude(6000);
    model.step({dt:i%53===0?0:i%31===0?0.12:1/60,elapsed:i/60,weather:i<360?'sky-clear':'thunderstorm',
      inCloud:i<360?0:0.8,rollAxis:i>=120&&i<200?0.3:0,rudderAxis:i>=235&&i<275?-0.5:0,
      throttleAxis:i>=200&&i<320?0.21:0,level:i===300,turnResponse:'standard',autoLevel:true});
    const p=model.pose,d=model.telemetry;
    expectedFlight.push(p.x,p.y,p.z,p.vx,p.vy,p.vz,p.yawRad,p.pitchRad,p.bankRightRad,model.elevator,
      d.gLoad,d.flaps,d.rpm,d.throttle,d.iasKt,model.getAltitudeState().effectiveTargetAltM);
  }
}
const observedFlight=run('--flight-parity');
console.log(expectedFlight.length+' integrated flight trajectory values, delta '+close(observedFlight,expectedFlight,1e-8));

const originalRegions=new Function(strip(noImports(read('src/config/regions.catalog.ts')))
  +';return {REAL_EARTH_REGIONS,REGION_SPAWNS}')();
const geo=['swiss-alps','norwegian-fjords','sf-bay'].map(id=>{
  const r=originalRegions.REAL_EARTH_REGIONS[id],s=originalRegions.REGION_SPAWNS[id];
  return [r.geoCenter.lat,r.geoCenter.lon,r.worldCenter.x,r.worldCenter.z,s.x,s.z,s.yaw];
});
assert.deepEqual(run('--regions'),geo);
console.log('21 regional anchor, origin and spawn values match exactly.');

const fullCloudSource=read('src/atmosphere/cloud-noise.ts');
const cloudOracle=new Function(`
class Storage { constructor(data) { this.data=data; } }
const THREE={DataTexture:Storage,Data3DTexture:Storage,MathUtils:{clamp:(x,a,b)=>Math.min(b,Math.max(a,x)),smoothstep(v,a,b) {
  const t=Math.min(1,Math.max(0,(v-a)/(b-a))); return t*t*(3-2*t);
}}};
const NOISE_3D_SIZE=96,DETAIL_3D_SIZE=64,WEATHER_TEX_SIZE=256;
`+strip(noImports(fullCloudSource))+';return {createCloudNoise3DTexture,createWeatherMapTexture,createCloudDetail3DTexture}')();
const base=cloudOracle.createCloudNoise3DTexture().data;
const map=cloudOracle.createWeatherMapTexture().bytes;
const detail=cloudOracle.createCloudDetail3DTexture().data;
const swiftCloud=replay('release',['--cloud-texture-bytes'],
  {cwd:root,maxBuffer:8*1024*1024});
assert.equal(swiftCloud.length,base.length+map.length+detail.length);
assert(swiftCloud.subarray(0,base.length).equals(Buffer.from(base)));
assert(swiftCloud.subarray(base.length,base.length+map.length).equals(Buffer.from(map)));
assert(swiftCloud.subarray(base.length+map.length).equals(Buffer.from(detail)));
console.log(base.length+' base-noise, '+map.length+' weather-map, '+detail.length+' curl-detail bytes match exactly.');

// Evaluate the actual upstream TSL graph on numbers instead of a GPU builder.
// The fake node never implements cloud math; it supplies its scalar/vector
// operations and the decoded repeat-linear UNORM sampler used by the graph.
class N {
  constructor(a){ this.v=a; }
  zip(y,f){const b=node(y).v;return new N(Array.from({length:Math.max(this.v.length,b.length)},(_,i)=>f(this.v[i%this.v.length],b[i%b.length])));}
  add(v){return this.zip(v,(x,y)=>x+y);}
  sub(v){return this.zip(v,(x,y)=>x-y);}
  mul(v){return this.zip(v,(x,y)=>x*y);}
  div(v){return this.zip(v,(x,y)=>x/y);}
  oneMinus(){return this.zip(1,(x,y)=>y-x);}
  toConst(){return this;}
}
for(const [name,i] of Object.entries({x:0,y:1,z:2,w:3,r:0,g:1,b:2,a:3}))Object.defineProperty(N.prototype,name,{get(){return node(this.v[i]);}});
Object.defineProperty(N.prototype,'xz',{get(){return new N([this.v[0],this.v[2]]);}});
Object.defineProperty(N.prototype,'gba',{get(){return new N(this.v.slice(1));}});
const node=v=>v instanceof N?v:new N([v]);
const vector=(...v)=>new N(v.flatMap(x=>node(x).v));
const unary=fn=>v=>new N(node(v).v.map(fn));
const mixNode=(a,b,t)=>node(a).add(node(b).sub(a).mul(t));
const clampNode=(x,a,b)=>node(x).zip(a,Math.max).zip(b,Math.min);
const smoothNode=(a,b,x)=>{const t=clampNode(node(x).sub(a).div(node(b).sub(a)),0,1);return t.mul(t).mul(node(3).sub(t.mul(2)));};
const dtNode=(a,b)=>node(node(a).mul(b).v.reduce((x,y)=>x+y,0));
const sampleTexture=(tex,p)=>{
  const coords=node(p).v.map(t=>{const q=(t-Math.floor(t))*tex.size-0.5,k=Math.floor(q);return [(k+tex.size)%tex.size,(k+tex.size+1)%tex.size,q-k];});
  const get=(x,y,z=0)=>new N(Array.from(tex.bytes.subarray(4*((z*tex.size+y)*tex.size+x),4*((z*tex.size+y)*tex.size+x)+4),v=>v/255));
  const [x,y,z]=coords, layer=k=>mixNode(mixNode(get(x[0],y[0],k),get(x[1],y[0],k),x[2]),mixNode(get(x[0],y[1],k),get(x[1],y[1],k),x[2]),y[2]);
  return z ? mixNode(layer(z[0]),layer(z[1]),z[2]) : layer(0);
};
const originalField=new Function('env',`const {N,node,vector,unary,mixNode,clampNode,smoothNode,dtNode,sampleTexture}=env;
const float=node, vec2=vector, vec3=vector, vec4=vector, Fn=f=>(...args)=>f(args),
  cos=unary(Math.cos),sin=unary(Math.sin),length=v=>node(Math.hypot(...node(v).v)),dot=dtNode,clamp=clampNode,
  max=(a,b)=>node(a).zip(b,Math.max),min=(a,b)=>node(a).zip(b,Math.min),
  mix=mixNode,pow=(a,b)=>node(a).zip(b,Math.pow),smoothstep=smoothNode,
  textureLevel=sampleTexture,texture3DLevel=sampleTexture;
const CLOUD_CLUSTER_SCALE=2.15,CLOUD_GOLDEN_INV=.6180339,CLOUD_ROT37_COS=.7986355,CLOUD_ROT37_SIN=.601815,
  CLOUD_ROT58_COS=.5299193,CLOUD_ROT58_SIN=-.8480481,INV_WEATHER_WORLD_SPAN=1/64000;
`+strip(noImports(read('src/atmosphere/cloud-density-shader.ts')))+';return createCloudField')
  ({N,node,vector,unary,mixNode,clampNode,smoothNode,dtNode,sampleTexture});
const fieldExpected=[];
for(const id of ids){
  const s=generated.styles[id];
  for(let i=0;i<48;i++){
    const field=originalField({uCloudBase:node(s[0]),uCloudTop:node(s[1]),uStormDarkening:node(s[7]),
      uOvercastMix:node(s[6]),uHeroClearance:node(s[15]),uImcCoreStrength:node(s[18]),
      uHeroClearPos:vector(1000,-700),uCloudCoverage:node(0.05+0.88*(i%13)/12),
      noise3DTexture:{bytes:base,size:96},weatherTexture:{bytes:map,size:256}});
    fieldExpected.push(...field(vector(i*1919-34100,1700+i*937%14900,i*(-1711)+27800)).v);
  }
}
const fieldActual=JSON.parse(replay('release',['--cloud-field'],{cwd:root,encoding:'utf8'}));
console.log(fieldExpected.length+' cloud field components, delta '+close(fieldActual,fieldExpected,1e-11));
const rankOracle=new Function('const THREE={DataTexture:class{constructor(a){this.data=a;}}};'
  +strip(noImports(read('src/atmosphere/cloud-sampling.ts')))+';return {createCloudSamplingTexture,setCloudSubpixel}')();
const shifts=Array.from({length:8},(_,i)=>{let pair;rankOracle.setCloudSubpixel({set:(x,y)=>pair=[x,y]},i);return pair;}).flat();
const [swiftRanks,swiftShifts]=run('--cloud-sampling');
assert.deepEqual(swiftRanks,Array.from(rankOracle.createCloudSamplingTexture().data));
assert.deepEqual(swiftShifts,shifts);
console.log(swiftRanks.length+' cloud blue-noise bytes and '+shifts.length+' subpixel offsets match exactly.');

N.prototype.lessThan=function(x){return this.zip(x,(a,b)=>a<b);};
N.prototype.greaterThan=function(x){return this.zip(x,(a,b)=>a>b);};
N.prototype.greaterThanEqual=function(x){return this.zip(x,(a,b)=>a>=b);};
N.prototype.and=function(x){return this.zip(x,(a,b)=>a&&b);};
N.prototype.or=function(x){return this.zip(x,(a,b)=>a||b);};
N.prototype.not=function(){return new N(this.v.map(x=>!x));};
N.prototype.select=function(a,b){return this.v[0]?a:b;};
const rays=read('src/atmosphere/cloud-raymarch-shader.ts');
const intersect=new Function('env',`const {node,vector,unary}=env,Fn=f=>(...args)=>f(args),float=node,vec2=vector,
  MAX_CLOUD_DIST=115000, EARTH_CURVATURE_FACTOR=.5/6371000,sqrt=unary(Math.sqrt),
  max=(a,b)=>node(a).zip(b,Math.max),min=(a,b)=>node(a).zip(b,Math.min);
`+strip(rays.slice(rays.indexOf('type Scalar ='),rays.indexOf('export function buildCloudRaymarchMaterial')))+';return intersectLayer')({node,vector,unary});
const intervals=[-40,100,2400,3200,6500,10000,15000].flatMap(y=>[-1,-.93,-.15,-.013,-.000001,0,.000001,.013,.15,.93,1]
  .flatMap(d=>intersect(node(y),node(d),node(2400),node(6500)).v));
console.log(intervals.length+' cloud-layer interval endpoints, delta '+close(run('--cloud-layer'),intervals,1e-9));

const cascadeExpected=[];
for(const [side,layers,spacing] of [[256,56,160],[208,32,1200]]){
  const span=side*spacing,baseAltitude=2100,height=6780;
  for(let i=0;i<91;i++){
    const snap=spacing*16,cx=Math.round((i*1021-52200)/snap)*snap,cz=Math.round((54200-i*2231)/snap)*snap;
    const start=[(i*11%side+.5)/side,(i*29%side+.5)/side,(i*5%layers+.5)/layers];
    const [x,y,z]=[(start[0]-.5)*span+cx,start[2]*height+baseAltitude,(start[1]-.5)*span+cz];
    const density=([x,y,z])=>(Math.sin(x*1.9+1.3)+Math.cos(y*4.8-1.1)+Math.sin(z*3.4+.7)+3)/6;
    const dir=[.61/span,-.63/span,(i/95-.47)/height];
    let sun=0,sky=0,distance=180,step=84;
    for(let j=0;j<18;j++){
      const t=distance+step*.5, uv=start.map((x,k)=>x+dir[k]*t);
      const edge=Math.max(Math.abs(uv[0]-.5),Math.abs(uv[1]-.5));
      const inside=1-smoothNode(.47,.5,node(edge)).v[0];
      sun+=density([uv[0],uv[1],uv[2]+t*t*(.5/6371000)/height])*step*inside;
      if(j<11)sky+=density([start[0],start[1],start[2]+t/height])*step;
      distance+=step;step*=1.262;
    }
    const tau=sun*.027,up=sky*.027;
    cascadeExpected.push(cx,cz,x,y,z,(x-cx)/span+.5,(z-cz)/span+.5,(y-baseAltitude)/height,
      Math.exp(-.66*tau),Math.exp(-.103*tau),Math.exp(-.076*up),Math.exp(-.022*tau));
  }
}
console.log(cascadeExpected.length+' cloud cascade geometry and light values, delta '+close(run('--cloud-cache-geometry'),cascadeExpected,1e-12));

N.prototype.toVar=function(){return new N(this.v.slice());};
N.prototype.addAssign=function(x){this.v=this.add(x).v;};
Object.defineProperty(N.prototype,'zxy',{get(){return new N([this.v[2],this.v[0],this.v[1]]);}});
Object.defineProperty(N.prototype,'yzx',{get(){return new N([this.v[1],this.v[2],this.v[0]]);}});
const scattering=read('src/atmosphere/cloud-scattering.ts');
const originalMoisture=new Function('env',`const {node,vector,dtNode,smoothNode,sampleTexture}=env;
const Fn=f=>(...x)=>f(x),float=node,vec3=vector,dot=dtNode,smoothstep=smoothNode,texture3DLevel=sampleTexture;
const If=(test,f)=>{if(test.v[0])f();};
`+strip(scattering.slice(scattering.indexOf('const rotate ='),scattering.indexOf('  const localLight ='))+';return moisture; }')
  +';return createCloudOptics')({node,vector,dtNode,smoothNode,sampleTexture});
const lods=[-1,0,5,16,23,30,76,95], expectedMoisture=[];
for(const id of ids){
  const s=generated.styles[id], m=originalMoisture({uOvercastMix:node(s[6]),uStormDarkening:node(s[7]),
    uCloudDensityMult:node(s[4]),detail3DTexture:{bytes:detail,size:64}});
  for(let i=0;i<128;i++){
    expectedMoisture.push(m(vector(i*127-4000,i*149%16000+500,3100-i*173),node(lods[i%8]),
      vector(i%41/40,0.45,i%57/56,0.7)).v[0]);
  }
}
const actualMoisture=JSON.parse(replay('release',['--cloud-moisture'],{cwd:root,encoding:'utf8'}));
console.log(expectedMoisture.length+' cloud moisture/detail values, delta '+close(actualMoisture,expectedMoisture,1e-12));

// Run the actual resolve graph with analytic fixture textures and controlled
// camera reconstruction. Projection validity and all color math stay upstream.
N.prototype.negate=function(){return this.mul(-1);};
N.prototype.assign=function(x){this.v=node(x).v.slice();return this;};
N.prototype.level=function(){return this;};
for(const [name,indices] of Object.entries({xy:[0,1],xyz:[0,1,2],rgb:[0,1,2]}))
  Object.defineProperty(N.prototype,name,{get(){return new N(indices.map(i=>this.v[i]));}});
const ts=read('src/atmosphere/cloud-resolve-shader.ts');
const resolveOracle=new Function('env',`
const {node,vector,unary,mixNode,clampNode,smoothNode,dtNode}=env;
const Fn=f=>(...x)=>f(x),float=node,vec2=vector,vec3=(...x)=>x.length===1&&node(x[0]).v.length===1?vector(x[0],x[0],x[0]):vector(...x),
  vec4=(...x)=>x.length===1&&node(x[0]).v.length===1?vector(x[0],x[0],x[0],x[0]):vector(...x),
  abs=unary(Math.abs),floor=unary(Math.floor),exp=unary(Math.exp),log2=unary(Math.log2),
  max=(a,b)=>node(a).zip(b,Math.max),min=(a,b)=>node(a).zip(b,Math.min),pow=(a,b)=>node(a).zip(b,Math.pow),
  length=v=>node(Math.hypot(...v.v)),normalize=v=>v.div(length(v)),dot=dtNode,clamp=clampNode,mix=mixNode,smoothstep=smoothNode;
const luminance=c=>dot(c,vec3(.2126,.7152,.0722)),If=(test,body)=>{if(test.v[0])body();};
const MAX_CLOUD_DIST=115000,isBackgroundDepth=d=>d.greaterThanEqual(MAX_CLOUD_DIST);
const getViewPosition=(_uv,depth)=>depth.v[0]===.5?vec3(0,0,-1):vec3(depth,0,0);
let screenUV;
`+strip(noImports(ts))+';return (uv,...args)=>{screenUV=uv;const material={};buildCloudResolveMaterial(material,...args);return material.fragmentNode;};')({node,vector,unary,mixNode,clampNode,smoothNode,dtNode});
let temporalExpected=[];
for(let i=0;i<160;i++){
  const uv=vector(.05+i*11%89/100,.07+i*17%84/100),depth=[18,42,720,4200,18000,115000][i%6];
  const texture=op=>({sample:p=>op(p.v[0],p.v[1])});
  const wave=(x,y)=>i*.07+x*9.1-y*4.3;
  const curr=texture((x,y)=>{const t=wave(x,y);return vector(.34+Math.sin(t)*.18,.52+Math.sin(t+.4)*.2,.46+Math.cos(t+.7)*.2,.55+Math.cos(t*.81)*.25);});
  const meta=texture((x,y)=>vector(6.2+1.4*Math.sin(wave(x,y)*.42),Math.log2(depth+1)+(i%5===0?Math.sin(x*103-y*83+i)*.75:.02),1,1));
  const prior=texture((x,y)=>vector(.52+x*.31,.31+y*.37,.48+.2*x*y,.29+.42*x));
  const project={mul:p=>{const distance=-p.v[2];return vector((i%8===1?1.05:-.4)+distance*.000083,.41-distance*.000038,0,i%13===0?-.7:1);}};
  temporalExpected.push(...resolveOracle(uv,null,{
    uResolveResolution:vector(131,91),uCloudResolution:vector(97,61),uCloudInvResolution:vector(1/97,1/61),
    uCloudSubpixel:vector(...shifts.slice(i%8*2,i%8*2+2)),uHistoryValid:node(i%4!==0?1:0),
    uMotionFactor:node(i%10/10),uCamProjInv:null,uCamWorld:{mul:p=>p},
    uCameraPos:vector(0,0,0),uWindAdvectStep:vector(0,0),uPrevViewProj:project,
    uLightningIntensity:node(i%7===0?.6:0),uStrobePulse:node(i%9===0?.9:0),uLocalInCloud:node(i%3/3),
  },curr,meta,prior,node(depth)).v);
}
console.log(temporalExpected.length+' resolved cloud RGBA components, delta '+close(run('--temporal-cloud'),temporalExpected,1e-11));

// Reuse the original normal ray loop itself, feeding deterministic field,
// moisture and lighting callbacks in place of Apple's pending texture passes.
N.prototype.lessThanEqual=function(x){return this.zip(x,(a,b)=>a<=b);};
N.prototype.mulAssign=function(x){this.v=this.mul(x).v;};
const rawCode=rays.slice(rays.indexOf('          const maxCoarseStep ='),rays.indexOf('          // The composite consumes'));
assert(rawCode.includes('Loop(MARCH_ITERS') && rawCode.includes('emptyRun'));
const originalMarch=new Function('env',`
const {node,vector,mixNode,clampNode,smoothNode,unary}=env;
const float=node,vec3=vector,exp=unary(Math.exp),mix=mixNode,clamp=clampNode,smoothstep=smoothNode,
  min=(a,b)=>node(a).zip(b,Math.min),max=(a,b)=>node(a).zip(b,Math.max);
const stop=Symbol('stop'),again=Symbol('continue'),Break=()=>{throw stop;},
  Continue=()=>{++refinements;throw again;};
const If=(cond,body)=>{const on=cond.v[0];if(on)body();return {Else:next=>{if(!on)next();}};};
const Loop=(n,body)=>{for(let i=0;i<n;i++){try{body();}catch(e){if(e===stop)break;if(e!==again)throw e;}}};
const MARCH_ITERS=132;
let refinements=0;
return i=>{
refinements=0;
const depth=200+i*3117%110000,start=Math.min(i*997%7000,depth),end=Math.min(3500+i*6577%111000,depth);
const sceneDist=node(depth),tStart=node(start),tEnd=node(end),marchSpan=node(end-start),pixelAngle=node(.00083);
const jitter=node(i%13/13),lightJitter=node(i%17/17),strideScale=node(i%19/19*.088+.956),skipScale=node(i%23/23*.19+.905);
const transmittance=node(1),hitWeightSum=node(0),hitDistSum=node(0),accumLight=vector(0,0,0);
const isSky=node(i%3===0),roY=node(0),rdWorld=vector(0,0,1),phase=node(0),
  directSun=vector(0,0,0),nearTint=vector(0,0,0),horizonTint=nearTint,aerosol=node(0);
const u={uCameraPos:nearTint,uCloudSigma:node(.83),uAerialExtinction:node(0)};
let samples=0,skips=0;
const volume={toWeather:p=>p,cascadeWeight:()=>node(0),sampleField:p=>{
  const field=vector(i%17===0?.07:.32+.31*Math.sin(p.z.v[0]*.007+i*.2),.33,.52,.52);
  samples++;if(field.r.v[0]<.268)skips++;
  return field;
}};
const moisture=p=>node(Math.sin(p.z.v[0]*.00093+i*.15)>.2?.128:0),lightningScatter=()=>nearTint;
const localLight=(p,_blend,lod,jitter,density)=>vector(.7+jitter.v[0]*.15,.44+lod.v[0]/4700,.3+density.v[0]*.65+p.z.v[0]/300000);
const cloudRadiance=(_u,_phase,light)=>light;
if(end-start>4&&depth>2.6){
`+strip(rawCode)+`
}
const trans=transmittance.v[0],alpha=1-trans,slab=Math.min(115000,Math.max(40000,start+(end-start)*.36))/1000;
const distance=hitWeightSum.v[0]>.002?slab+(Math.min(115000,Math.max(6,hitDistSum.v[0]/hitWeightSum.v[0]))/1000-slab)
  *smoothstep(.06,.45,node(alpha)).v[0]:slab;
return [...accumLight.v,trans,distance,Math.log2(depth+1),smoothstep(.003,.05,node(alpha)).v[0],1,samples,skips,refinements];
};`)({node,vector,mixNode,clampNode,smoothNode,unary});
const marchExpected=Array.from({length:144},(_,i)=>originalMarch(i)).flat();
console.log(marchExpected.length+' adaptive raw cloud values/counters, delta '+close(run('--cloud-march'),marchExpected,1e-10));

const densityGraph=read('src/atmosphere/cloud-density-shader.ts');
const radianceGraph=strip(densityGraph.slice(densityGraph.indexOf('export const evalHG'),densityGraph.indexOf('// Evaluate in the moving air mass')));
const localSource=scattering.slice(scattering.indexOf('  const localLight ='));
const lightingOracle=new Function('env',`
const {node,vector,mixNode,clampNode,smoothNode,unary}=env;
const Fn=f=>(...x)=>f(x),float=node,vec3=(...x)=>x.length===1&&node(x[0]).v.length===1?vector(x[0],x[0],x[0]):vector(...x),
  vec4=vector,exp=unary(Math.exp),pow=(a,b)=>node(a).zip(b,Math.pow),
  min=(a,b)=>node(a).zip(b,Math.min),max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,clamp=clampNode,smoothstep=smoothNode;
const If=(test,f)=>{if(test.v[0])f();};
`+radianceGraph+strip(`\nfunction createCloudOptics(u,volume) {
const moisture=(q,_lod,n)=>node(n.x.v[0]*.02+Math.sin(q.z.v[0]*.03)*.002);
`+localSource)+';return {createCloudOptics,cloudPhase,cloudRadiance};')({node,vector,mixNode,clampNode,smoothNode,unary});
const lightExpected=[];
for(let i=0;i<144;i++){
  const t=i/143,p=vector(i*51,5800,i*(-73)),sun=vector(.5,t-.7,-.4),direct=vector(1.05,.92,.76);
  const u={uLightDir:sun,uCloudDensityMult:node(.023),uCloudSigma:node(1.22),uStormDarkening:node(i%11/10),uSkyCover:node(.64),
    uCloudBaseAmbient:vector(.31,.35,.42),uCloudTopAmbient:vector(.72,.78,.85),uGroundBounceColor:vector(.33,.39,.27)};
  const volume={sampleLight:()=>vector(.41,.62,.77,.94),sampleField:q=>vector(.7+Math.sin(q.x.v[0]*.014)*.12,.53,.51,.61+Math.cos(q.y.v[0]*.007)*.27)};
  const phase=lightingOracle.cloudPhase(node(t*2-1));
  const f=vector(.63,i%17/16,i%23/22,.72),d=node(i%43/980);
  const lit=lightingOracle.createCloudOptics(u,volume).localLight(p,node(0),node(35),node(i%19/18),d,f);
  const result=lightingOracle.cloudRadiance(u,phase,lit,f,direct,d);
  lightExpected.push(...phase.v,...lit.v,...result.v);
}
console.log(lightExpected.length+' cloud phase, optical and radiance values, delta '+close(run('--cloud-light'),lightExpected,1e-12));

N.prototype.max=function(x){return this.zip(x,Math.max);};
const airOracle=new Function('env',`
const {node,vector,mixNode,clampNode,smoothNode,unary,dtNode}=env;
const Fn=f=>(...x)=>f(x),float=node,int=node,vec2=vector,vec3=(...x)=>x.length===1&&node(x[0]).v.length===1?vector(x[0],x[0],x[0]):vector(...x),
  vec4=vector,exp=unary(Math.exp),abs=unary(Math.abs),clamp=clampNode,pow=(a,b)=>node(a).zip(b,Math.pow),dot=dtNode,
  max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,smoothstep=smoothNode,
  fract=unary(a=>a-Math.floor(a)),length=v=>node(Math.hypot(...v.v)),normalize=v=>v.div(length(v)),
  textureLevel=(t,p)=>t.sample(p),isBackgroundDepth=d=>d.greaterThanEqual(115000),
  getViewPosition=(_uv,d)=>d.v[0]===.5?vec3(0,0,-1):vec3(d,0,0);
const If=(v,body)=>{if(v.v[0])body();};
const Loop=(span,fn)=>{for(let i=span.start.v[0];i<span.end.v[0];i++)fn({i:node(i)});};
const createApplyWindscreenRain=()=>x=>x,screenUV=vec2(.5,.5),MAX_CLOUD_DIST=115000,WEATHER_WORLD_SPAN=64000;
`+strip(noImports(read('src/atmosphere/cloud-shafts.ts')))+'\n'
   +strip(noImports(read('src/atmosphere/cloud-composite-shader.ts')))+';return {createCloudShafts,buildCloudCompositeNode};')
  ({node,vector,mixNode,clampNode,smoothNode,unary,dtNode});
const airExpected=[];
for(let i=0;i<144;i++){
  const camera=vector(i*17,1800,700),sun=vector(.48,i/143-.4,-.63),base=vector(.25,.31,.46),top=vector(.71,.78,.91);
  const u={uCameraPos:camera,uSunDir:sun,uSunColor:vector(1,.83,.64),uMidSkyColor:vector(.2,.35,.68),uHorizonColor:vector(.41,.57,.8),
    uCloudBaseAmbient:base,uCloudTopAmbient:top,uCloudBase:node(2400),uCloudTop:node(5800),uRainColumn:node(i%4===0?0:i/143),
    uAerialExtinction:node(.000013),uLightningIntensity:node(i%13/38),
    weatherTexture:{sample:p=>vector(.54+Math.sin(p.x.v[0]*9+p.y.v[0]*3)*.41,.42+Math.cos(p.x.v[0]*3-p.y.v[0]*7)*.24,0,0)}};
  const world={toWeather:q=>{const dx=q.x.v[0]-camera.x.v[0],dz=q.z.v[0]-camera.z.v[0];
      return q.add(vector(120,(dx*dx+dz*dz)*(.5/6371000),-36));},
    sunlight:p=>node(.51+Math.cos(p.x.v[0]*.004+p.z.v[0]*.002)*.33),
    cascadeWeight:()=>node(0),sampleField:q=>vector(0,0,0,.65+Math.sin(q.x.v[0]*.009-q.z.v[0]*.0023)*.28)};
  const air=airOracle.createCloudShafts(u,world)(vector(.38,i%19/81-.22,-.84),node(i%6*30),node(210+i*519%41000),node(i%17/17));
  const comp=airOracle.buildCloudCompositeNode({u:{...u,uCloudsEnabled:node(i%5!==0?1:0),uLightningIntensity:node(0),
    uLocalInCloud:node(0),uImcNearStart:node(0),uCamWorld:{mul:p=>p},uCamProjInv:null},
    lightning:{},windshield:{},resolvedCloudTex:{sample:()=>vector(-.01,.24,.39,.61)},
    sceneColorNode:vector(.25,.44,.68,1),sceneDepthNode:node([1,2,3,4,5,7,257,295,375,115000][i%10])});
  airExpected.push(...air.v,...comp.v);
}
console.log(airExpected.length+' shaft/rain and premultiplied composite values, delta '+close(run('--cloud-air'),airExpected,1e-12));

const nearCode=rays.slice(rays.indexOf('          If(imcCoreActive.greaterThan'),rays.indexOf('          const pixelAngle = abs'));
assert(nearCode.includes('Loop(IMC_STEPS') && nearCode.includes('fringeDists'));
const nearOracle=new Function('env',`
const {node,vector,mixNode,clampNode,smoothNode,unary,dtNode}=env;
const Fn=f=>(...x)=>f(x),float=node,vec3=vector,exp=unary(Math.exp),pow=(a,b)=>node(a).zip(b,Math.pow),
  min=(a,b)=>node(a).zip(b,Math.min),max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,clamp=clampNode,
  smoothstep=smoothNode,dot=dtNode,normalize=v=>v.div(Math.hypot(...v.v)),texture3DLevel=(t,p)=>t(p);
const If=(test,f)=>{const on=test.v[0];if(on)f();return {ElseIf:(alt,g)=>{if(!on&&alt.v[0])g();}};};
const Loop=(n,f)=>{for(let i=0;i<n;i++)f({i:node(i)});};
return i=>{
 const u={uCameraPos:vector(i*9,3600,700),uImcNearStart:node(i%14),uLocalInCloud:node(i%13/12),
   uCloudTopAmbient:vector(.68,.74,.87),uCloudBaseAmbient:vector(.32,.38,.49),uSunVisibility:node(.8),
   uPortWingPos:vector(i*9-4,3600,692),uStbdWingPos:vector(i*9+4,3601,692),uStrobePulse:node(i%5/6),uWingLights:node(i%3===0?1:0),
   noise3DTexture:p=>vector(.48+Math.sin(p.x.v[0]*4-p.z.v[0]*7)*.39,.57+Math.cos(p.z.v[0]*5+p.y.v[0]*3)*.4,.53,.65),
   detail3DTexture:p=>vector(.52+Math.cos(p.x.v[0]*4-p.z.v[0]*7)*.4,.44+Math.sin(p.z.v[0]*2+p.y.v[0]*5)*.35,.62,.54+Math.cos(p.z.v[0]*.8)*.38)};
 const volume={toWeather:p=>p.add(vector(413,1.9,-75))};
 const lightningScatter=p=>vector(.31,.43,.54).mul(.05+.04*Math.cos(p.z.v[0]*.1));
 const rdWorld=vector(.36,i/520-.16,-.82),directSun=vector(.62,.54,.45),sceneDist=node(i*79%260+2);
 const imcCoreActive=node([0,.07,.36,1][i%4]),jitter=node(i%19/18);
 const accumLight=vector(0,0,0),transmittance=node(1),hitDistSum=node(0),hitWeightSum=node(0);
`+strip(nearCode)+`
 return [...accumLight.v,transmittance.v[0],hitDistSum.v[0],hitWeightSum.v[0]];
};`)({node,vector,mixNode,clampNode,smoothNode,unary,dtNode});
const nearExpected=Array.from({length:144},(_,i)=>nearOracle(i)).flat();
console.log(nearExpected.length+' IMC and fringe volume components, delta '+close(run('--cloud-near'),nearExpected,1e-11));

for(const [name,indices] of Object.entries({gb:[1,2],ba:[2,3],xxy:[0,0,1],yzz:[1,2,2],zyx:[2,1,0]}))
  Object.defineProperty(N.prototype,name,{get(){return new N(indices.map(i=>this.v[i]));}});
const skySource=read('src/atmosphere/sky-shader.ts');
const skyOracle=new Function('env',`
const {node,vector,mixNode,clampNode,smoothNode,unary,dtNode,sampleTexture}=env;
const Fn=f=>(...x)=>f(x),float=node,vec2=vector,vec3=vector,exp=unary(Math.exp),sqrt=unary(Math.sqrt),
  floor=unary(Math.floor),fract=unary(x=>x-Math.floor(x)),pow=(a,b)=>node(a).zip(b,Math.pow),
  min=(a,b)=>node(a).zip(b,Math.min),max=(a,b)=>node(a).zip(b,Math.max),mix=mixNode,clamp=clampNode,
  smoothstep=smoothNode,dot=dtNode,length=v=>node(Math.hypot(...v.v)),normalize=v=>v.div(length(v));
const If=(test,f)=>{if(test.v[0])f();};
const textureLevel=(tex,p)=>tex(p),texture3DLevel=textureLevel,EARTH_RADIUS_M=6371000,WEATHER_WORLD_SPAN=64000;
const raw=normalize(vec3(-.53,.29,-.795)),MOON_DIRECTION={x:raw.x,y:raw.y,z:raw.z};
`+strip(skySource.slice(skySource.indexOf('export function createSkyRadianceEval')))
  +';return {createSkyRadianceEval,createAerialPerspectiveFn};')({node,vector,mixNode,clampNode,smoothNode,unary,dtNode,sampleTexture});
const skyExpected=[];
const normalized=a=>{const norm=Math.hypot(...a);return vector(...a.map(x=>x/norm));};
for(let i=0;i<192;i++){
  const sun=normalized([.51,i%33/32-.57,-.64]);
  const ray=i%13===0?sun:i%11===0?normalized([-.53,.29,-.795]):normalized([.6,i%23/22*1.5-.65,-.7]);
  const u={uCameraPos:vector(i*17,1800+i*911%12000,i*(-43)),uSunDir:sun,uSunColor:vector(1,.76,.45),
    uZenithColor:vector(.17,.37,.78),uMidSkyColor:vector(.31,.53,.79),uHorizonColor:vector(.57,.72,.84),uHorizonWarmColor:vector(.91,.61,.38),
    uCloudTopAmbient:vector(.56,.66,.82),uCloudBaseAmbient:vector(.25,.34,.47),uElapsed:node(i*1.27),uEarthHorizonDip:node(i%29/800),
    uSkyCover:node(i%11/12),uStormDarkening:node(i%7/8),uSunVisibility:node(i%19/18),uCirrusStrength:node(i%17/16),
    uAerialExtinction:node(.000013),uWindOffset:vector(i*73/64000,i*(-17)/64000),
    weatherTexture:p=>vector(.55+Math.sin(p.x.v[0]*17-p.y.v[0]*31)*.37,.47+Math.cos(p.y.v[0]*20)*.35,.63+Math.sin(p.x.v[0]*53)*.28,.59),
    detail3DTexture:p=>vector(.55+Math.cos(p.x.v[0]*17-p.z.v[0]*20)*.37,.47+Math.sin(p.y.v[0]*26)*.35,
      .57+Math.cos(p.x.v[0]*30)*.34,.59+Math.sin(p.z.v[0]*7)*.34)};
  const sky=skyOracle.createSkyRadianceEval(u)(ray,node(i%4!==1?1:0),node(i%5!==2?1:0));
  const aerial=skyOracle.createAerialPerspectiveFn(u)(vector(.32,.41,.52),vector(i*812-13000,i*717%3200,i*(-1021)+40000));
  skyExpected.push(...sky.v,...aerial.v);
}
console.log(skyExpected.length+' sky/cirrus/celestial and aerial perspective values, delta '+close(run('--sky-radiance'),skyExpected,1e-10));

const budgets=new Function(strip(noImports(read('src/engine/core/flight-quality.ts')))
  +';return {QUALITY_LEVELS,FLIGHT_BUDGETS,createFlightQuality};')();
const sizeSource=read('src/atmosphere/cloud-raymarch-pass.ts');
const res=new Function('const CLOUD_RT_SCALE=.74,MAX_CLOUD_RT_LONG_EDGE=1280,MAX_CLOUD_RESOLVE_EDGE=2304;'
  +strip(sizeSource.slice(sizeSource.indexOf('export function computeCappedCloudRTSize'),sizeSource.indexOf('interface NodeBuilderWithSharedContext')))
  +';return {computeCappedCloudRTSize,cloudResolveSize};')();
const allSizes=budgets.QUALITY_LEVELS.flatMap(level=>Array.from({length:96},(_,i)=>{
  const w=i*94%5500,h=i*77%7100,b=budgets.FLIGHT_BUDGETS[level].clouds;
  return [...res.computeCappedCloudRTSize(w,h,b),...res.cloudResolveSize(w,h,b.resolve)];
})).flat();
const qualityExpected=[];
let tick=-1;
const qc=budgets.createFlightQuality(s=>{if(s.measuredMs!==null)qualityExpected.push([tick,budgets.QUALITY_LEVELS.indexOf(s.level),s.measuredMs]);});
for(tick=0;tick<9700;tick++){
  if(tick===4800)qc.select('balanced');
  if(tick===5100)qc.select('auto');
  qc.observe(tick%128===0?240:tick<950?51:tick<2400?39:tick<6900?10:12);
}
const nativeQuality=run('--cloud-quality');
const initial={default:'balanced'};
for(const mode of ['auto',...budgets.QUALITY_LEVELS])
  budgets.createFlightQuality(s=>{initial[mode]=s.level;},mode);
assert.deepEqual(nativeQuality.initial,initial);
assert.deepEqual(nativeQuality.sizes,allSizes);
assert.deepEqual(nativeQuality.states,qualityExpected);
console.log(allSizes.length+' cloud size fields and '+qualityExpected.length+' automatic/manual quality publications match exactly.');

const primaryPalette=new Function(`
const DEG2RAD=Math.PI/180,EARTH_RADIUS_M=6371000;
const linear=c=>c<.04045 ? c*.0773993808 : Math.pow(c*.9478672986+.0521327014,2.4);
class Color {
  constructor(raw){const n=Number.parseInt(raw?.slice(1)??'ffffff',16);this.v=[n>>16,n>>8,n].map(x=>linear((x&255)/255));}
  copy(other){this.v=other.v.slice();return this;}
  lerp(other,t){this.v=this.v.map((x,i)=>x+(other.v[i]-x)*t);return this;}
  multiplyScalar(s){this.v=this.v.map(x=>x*s);return this;}
}
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x));
const THREE={Color,MathUtils:{clamp,lerp:(a,b,t)=>(1-t)*a+t*b,smoothstep:(x,a,b)=>{const t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t);}}};
`+strip(skySource.slice(skySource.indexOf('export interface SkyPalette'),skySource.indexOf('export function createSkyRadianceEval')))
  +';return {createSkyPalette,updateSkyPalette};')();
const palettes=[];
for(let i=0;i<192;i++){
  const p=primaryPalette.createSkyPalette();
  primaryPalette.updateSkyPalette(p,i*.48-13,i*1241%15300-200,i%23/22,i%19/18,.45+i/190,.52+i/230);
  for(const key of ['sunColor','zenithColor','midSkyColor','horizonColor','horizonWarmColor','cloudTopAmbient','cloudBaseAmbient','groundBounceColor']) {
    palettes.push(...p[key].v);
  }
  palettes.push(p.sunLightIntensity,p.hemiIntensity);
}
console.log(palettes.length+' linear-sRGB day/night and weather palette values, delta '+close(run('--sky-lighting'),palettes,1e-12));

const atmosphereExpected=[];
const scalarStep=(x,a,b)=>smoothNode(a,b,node(x)).v[0];
for(const id of ids){
  const s=generated.styles[id];
  for(let i=0;i<34;i++){
    const h=Math.max(0,i*923%19500-10),coverage=i%13/12,isLive=i%5!==0&&id!=='sky-clear'&&coverage>.005;
    const exposure=scalarStep(h,s[1]-1800,s[1]+300),occlusion=1-.95*exposure,cover=s[6]*occlusion;
    const palette=primaryPalette.createSkyPalette();
    primaryPalette.updateSkyPalette(palette,i-10,h,cover,s[7]*occlusion,s[16]+(1.03-s[16])*exposure,s[17]+(1-s[17])*exposure);
    atmosphereExpected.push(isLive?1:0,exposure,isLive?Math.min(.98,Math.max(.06,coverage*s[3]+s[2])):0,
      s[15]*(1-scalarStep(coverage,.62,.89)),s[8]+(1-s[8])*exposure,cover,isLive?s[18]:0,i%3===0?3.4:14.8,
      isLive&&i%7!==0?s[11]:0,isLive?s[4]:0,s[5],Math.sqrt(2*h/6371000),palette.sunLightIntensity,palette.hemiIntensity);
  }
}
console.log(atmosphereExpected.length+' native flight atmosphere inputs, delta '+close(run('--flight-atmosphere'),atmosphereExpected,1e-12));

const axesFromOriginal=new Function(strip(extract(read('src/simulation/flight-input.ts'),'readManualFlightAxes'))
  +';return readManualFlightAxes')();
const keysForWorkflow=['KeyA','ArrowLeft','KeyD','ArrowRight','KeyW','ArrowUp','ShiftLeft','ShiftRight','KeyS','ArrowDown','ControlLeft','ControlRight','KeyQ','KeyE','KeyL'];
const originalAxes=Array.from({length:1<<keysForWorkflow.length},(_,mask)=>{
  const a=axesFromOriginal(new Set(keysForWorkflow.filter((_,i)=>mask&(1<<i))));
  return [a.rollAxis,a.throttleAxis,a.rudderAxis,+a.level];
});
assert.deepEqual(run('--keyboard-workflow'),originalAxes);
console.log(originalAxes.length+' manual keyboard combinations match original browser input.');

const swissTour=originalFlight.createFixedWingModel(originalFlight.LIGHT_CRUISE,{
  sampleElevation:()=>2500,initialTargetAltM:5000,initialRegion:'swiss-alps',initialAutopilot:true,
});
const originalTour=[];
for(let i=0;i<24000;i++) {
  if(i===2400)swissTour.setAutopilot(false);
  if(i===2500)swissTour.setAutopilot(true);
  swissTour.step({dt:0.05,elapsed:i/20,weather:'sky-clear',inCloud:0,
    rollAxis:i>=2400&&i<2500?0.2:0,rudderAxis:0,throttleAxis:0,level:false,turnResponse:'standard',autoLevel:true});
  if(i%20===0) {
    const p=swissTour.pose;
    originalTour.push([p.x,p.y,p.z,swissTour.telemetry.tourWaypointIndex,+swissTour.autopilot]);
  }
}
const tour=run('--tour-workflow');
assert.equal(tour[0][3],0);
assert(new Set(tour.map(row=>row[3])).size>=4);
console.log('Swiss tour: '+tour.length+' trace rows; waypoints '+[...new Set(tour.map(row=>row[3]))].join(', ')+
    '; max observed difference '+close(tour.flat(),originalTour.flat(),1e-7));

const expectedDepartures=[];
for(const profile of [originalFlight.LIGHT_CRUISE,originalFlight.HEAVY_CRUISE]) {
  for(const region of ['swiss-alps','norwegian-fjords','sf-bay']) {
    for(const high of [false,true]) {
      const elevation=(x,z)=>(high?5820:2720)+0.01*x-0.008*z;
      const model=originalFlight.createFixedWingModel(profile,{sampleElevation:elevation,initialTargetAltM:5000,initialRegion:region});
      const p=model.pose;
      expectedDepartures.push(p.x,p.y,p.z,p.vx,p.vy,p.vz,model.getAltitudeState().effectiveTargetAltM,
                              (p.y-elevation(p.x,p.z))/0.3048);
    }
  }
}
console.log('12 regional departures on low/high terrain, delta '+close(run('--regional-departures').flat(),expectedDepartures,1e-8));

const sceneSizes=run('--retina-scene-sizing');
const hdrBudgets=[1296000,2332800,3800000,8294400];
for(let tier=0;tier<hdrBudgets.length;tier++) {
  const s=sceneSizes[tier];
  assert.deepEqual(s[0],[1000,650]);
  if(tier<2) {
    assert(s[1][0]<2000&&s[1][1]<1300);
    assert(Math.abs(s[1][0]*650-s[1][1]*1000)<1000);
  } else assert.deepEqual(s[1],[2000,1300]);
  assert.deepEqual(s[2],[s[1][1],s[1][0]]);
  assert.deepEqual(s.slice(3,6),[[1,1],null,null]);
  assert.deepEqual(s[7],[8192,1]);
  assert.deepEqual(s[8],[1,8192]);
  for(const size of s.filter(Boolean)) {
    assert(size.every(n=>Number.isInteger(n)&&n>=1&&n<=8192));
    assert(size[0]*size[1]<=hdrBudgets[tier]);
  }
}
console.log('36 staged HDR sizing cases passed; Retina targets '+sceneSizes.map(s=>s[1].join('x')).join(', '));
