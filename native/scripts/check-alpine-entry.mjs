/* Run the actual offline sealed startup path against byte-explicit local fixture tiles. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,writeFileSync,readFileSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';

const PIN='522c6550e0181cd64bef41434d4a724f6037a105',root=mkdtempSync(join(tmpdir(),'tailfin-alpine-entry-'));
const read=path=>execFileSync('git',['show',PIN+':'+path],{encoding:'utf8'});
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i+a.length);assert(i>=0&&j>i);return s.slice(i,j);};
const globals=read('src/world/world-constants.ts'),regions=read('src/config/regions.catalog.ts'),
      options=read('src/config/constants.ts'),catalog=read('src/config/fleet.catalog.ts'),
      snippets=read('src/world/streaming/atlas-streamer.ts'),layout=read('src/world/streaming/tile-layout.ts'),
      pump=read('src/world/streaming/cascade-pump.ts'),clock=read('src/app/scene-director.ts'),
      driver=read('src/simulation/flight-dynamics.ts'),geom=read('src/world/geo-math.ts'),
      boot=read('src/app/create-flight.ts'),actor=read('src/app/flight-actors.ts'),
      fixedWing=read('src/simulation/fixed-wing.ts'),cascadeState=read('src/world/streaming/cascade-state.ts'),
      buffers=read('src/world/streaming/atlas-buffers.ts'),lateral=read('src/simulation/lateral-control.ts'),
      atmosphere=read('src/atmosphere/atmosphere-system.ts'),rig=read('src/atmosphere/atmosphere-rig.ts'),
      uniforms=read('src/atmosphere/atmosphere-uniforms.ts'),presets=read('src/config/weather.presets.ts'),
      terrain=read('src/world/terrain-world.ts');
const initial=new Function("DEFAULT_AIRCRAFT",strip(cut(options,"export const DEFAULT_FLIGHT_SETTINGS","\nexport {"))
 .replace('export const','const')+';return DEFAULT_FLIGHT_SETTINGS;')(
  catalog.match(/DEFAULT_AIRCRAFT: AircraftId = '([^']+)'/)[1]);
const spec=new Function(strip(cut(regions,'export const REGION_SPAWNS','\nexport const SCENIC_TOUR_WAYPOINTS'))
 .replaceAll('export const','const')+';return {spawn:REGION_SPAWNS[\'swiss-alps\'],route:GRAND_TOUR_WAYPOINTS};')();
const settingLines=globals.split('\n').filter(s=>/^export const (?:DEFAULT_ORIGIN_|FAR_(?:WINDOW|FORWARD|SNAP)|MID_(?:WINDOW|FORWARD|SNAP)|DETAIL_(?:WINDOW|ALTITUDE|CLOSE_ALTITUDE|COLOR_ZOOM|FORWARD_BIAS|RECENTER|SNAP))/.test(s))
 .join('\n').replaceAll('export const','const');
const profile=strip(cut(layout,'const CLOSE =','export function tileLayout')).replaceAll('export ','');
const snap=strip(cut(pump,'export function snapCoord','function overlapsTile')).replace('export ','');
const {centers,span,anchor}=new Function('spawn','initial',settingLines+'\n'+profile+'\n'+snap+`
 const initAcX=spawn.x,initAcZ=spawn.z,lastFwdX=-Math.sin(spawn.yaw),lastFwdZ=-Math.cos(spawn.yaw);
 const profile=detailProfile(initial.targetAltitudeMeters);
 const make=(bias,step)=>[snapCoord(initAcX+lastFwdX*bias,step),snapCoord(initAcZ+lastFwdZ*bias,step)];
 return {centers:[make(FAR_FORWARD_BIAS_M,FAR_SNAP_METERS),make(MID_FORWARD_BIAS_M,MID_SNAP_METERS),make(profile.bias,DETAIL_SNAP_METERS)],
         span:[FAR_WINDOW_METERS,MID_WINDOW_METERS,profile.window],anchor:[DEFAULT_ORIGIN_LAT,DEFAULT_ORIGIN_LON]};
`)(spec.spawn,initial);
assert.match(snippets,/initAcX \+ lastFwdX \* MID_FORWARD_BIAS_M/);
assert.match(clock,/terrain\.setGlobalOrigin\(46\.58, 7\.98, 'Swiss Alps'\);[^]*?atmosphere\.resetWeatherOrigin\(flightDynamics\.aircraftPosition, 46\.58, 7\.98\);\s*settleWeather\(\)/);
const [bootStep,bootTime]=boot.match(/\n  stepSimulation\((1 \/ 60), (0)\);/).slice(1);
assert.match(boot,/await Promise\.all\(\[aircraftReady, terrainReadyPromise\]\)[^]*?stepSimulation\(1 \/ 60, 0\)[^]*?renderPipeline\.render\(\)/);
assert.match(boot,/const point = session\.step\(dt, elapsed\);[^]*?atmosphere\.update\(/);
assert.match(actor,/const \{ x, y, z \} = flightDynamics\.getMotion\(\);[^]*?inCloud: cloudDensity\(x, y, z, elapsed\)/);
assert.match(fixedWing,/pose\.x -= Math\.sin\(travelYaw\) \* engine\.speedMps \* dt;\s*pose\.z -= Math\.cos\(travelYaw\) \* engine\.speedMps \* dt;/);
assert.match(lateral,/this\.trackYawRad = wrapAngleRad\(this\.trackYawRad - turn\);\s*return this\.trackYawRad \+ turn \* 0\.5;/);
const sourceHeight=new Function('const OPEN_OCEAN_BED_Y=-4500; const mixCPU=(a,b,t)=>a+(b-a)*t;'+
 'const sampleGlobalDemFromCache=()=>null;'+strip(
 cut(buffers,'export function sampleDemGridBilinear','/** Fast bounded-stride')+
 cut(cascadeState,'export function sampleElevationFromCascades','export function sampleMaxElevationFromCascades'))
 .replaceAll('export function','function')+';return sampleElevationFromCascades;')();
const presetTable=new Function(strip(cut(presets,'export const SKY_CLEAR_STYLE','export function isSkyClearWeather'))
 .replaceAll('export const','const')+";return {...WEATHER_STYLES,'sky-clear':SKY_CLEAR_STYLE};")();
const sourceBlend=new Function(strip(cut(rig,'export function blendWeatherStyleInPlace','\n}').replace('export ','')+'\n}')+
 ';return blendWeatherStyleInPlace;')();
const dtSource=atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const growSource=cut(atmosphere,'    const highCovTurretLift =','    blendWeatherStyleInPlace(');
const eyeSource=cut(atmosphere,'    if (cloudsActive) {\n      const rawLocalInCloud',
 '    uniforms.uLocalInCloud.value = localInCloudSmooth;');
const sceneCloudResponse=new Function('rows','styles','blend',`
 const THREE={MathUtils:{smoothstep(x,a,b){const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);}}};
 let lastWeather="";let localInCloudSmooth=0,currentStyle;
 return rows.map(c=>{
  const weatherKey=c.weather,cloudsActive=c.active,input={dt:c.seconds,cloudCoverage:c.coverage,elapsed:0};
  const targetStyle=styles[weatherKey],isImcStorm=weatherKey==="imc-storm";
  if(lastWeather!==weatherKey){lastWeather=weatherKey;currentStyle={...targetStyle};localInCloudSmooth=isImcStorm?0.96:0;}
  ${dtSource}
  ${growSource}
  blend(currentStyle,targetStyle,targetStyle.cloudTop+highCovTurretLift,dt);
  const _camPos={x:0,y:0,z:0},sampleCloudDensityCPU=()=>c.measured;
  ${eyeSource}
  return [currentStyle.cloudTop,localInCloudSmooth];
 });
`);
const opticalBlock=cut(terrain,'    const dir = input.cameraDirection;','    if (refreshLights');
const streamBlock=cut(snippets,'    const farFocusX = acX + viewDirX * FAR_FORWARD_BIAS_M;',
 '    if (\n      warpedThisFrame ||');
const sourceFocus=new Function('row',settingLines+'\n'+profile+'\n'+snap+`
 const [acX,acZ]=row.aircraft,[x,z]=row.forward;
 const input={cameraDirection:{x,z}},altitude=row.altitude;
 const aim=row.aim&&{x:row.aim[0],z:row.aim[1],width:row.frameWidth};
 let profile=detailProfile(altitude,aim?.width);
 ${opticalBlock}
 const viewDirX=camLookX,viewDirZ=camLookZ;
 ${streamBlock}
 const centers=[[farFocusX,farFocusZ],[midFocusX,midFocusZ],[detailFocusX,detailFocusZ]];
 const snaps=[FAR_SNAP_METERS,MID_SNAP_METERS,step];
 return {centers,snaps,snapped:centers.map((p,i)=>p.map(v=>snapCoord(v,snaps[i]))),
   look:[camLookX,camLookZ],detailSpan:profile.window};
`);
const imcShortcut=Number(uniforms.match(/if \(imcCore > 0\.85\) return ([\d.]+);/)[1]);
const landmark=(driver.match(/\{ x: (-?\d+), z: (-?\d+), elevation: (\d+), fov: (\d+) \}/)??[]).slice(1).map(Number);
assert.equal(landmark.length,4);
const geoConstants='const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;';
const geo=new Function(geoConstants+strip(cut(geom,'export function clampCPU','export interface ArchipelagoMasks')+
 cut(geom,'export function wrapLongitudeDeg','export function evaluatePolarElevation')).replaceAll('export function ','function ')+
 ';return (origin,x,z)=>worldToGeo(createGlobalGeoTransform(...origin),x,z);')();
const camera=read('src/camera/camera-rig.ts');
const fov=Number((camera.match(/if \(cameraMode === 'chase'\) \{\s*targetFov = (\d+)/)??[])[1]);
const base=(camera.match(/const baseLen = Math\.hypot\((-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\)/)??[]).slice(1).map(Number);
const lead=(camera.match(/\.set\(([-\d.]+) - overhead \* [\d.]+, ([-\d.]+), ([-\d.]+) \+ overhead \* [\d.]+\)/)??[]).slice(1).map(Number);
assert.equal(base.length,3);assert.equal(lead.length,3);
const rotate=(v,y)=>[v[0]*Math.cos(y)+v[2]*Math.sin(y),v[1],-v[0]*Math.sin(y)+v[2]*Math.cos(y)];
const add=(a,b)=>a.map((x,i)=>x+b[i]);
const check='native/.build/debug/TailfinMetal',args=['--check-alpine-entry',root],dirs=['far','mid','detail'];
function ring(name,index,{lat=anchor[0],lon=anchor[1],revision='alpine-entry-source-test',size=span[index],height=1000}={}){
 const dir=join(root,name);mkdirSync(dir,{recursive:true});
 const count=index===0?257:129;
 writeFileSync(join(dir,'surface.json'),JSON.stringify({latitude:lat,longitude:lon,spacing:size/(count-1),
   baseDEM:0,baseColor:0,cascadeGrid:count,revision}));
 for(const [layer,rgb] of [['elevation',[128+Math.floor(height/256),height%256,0]],['imagery',[110,117,123]]]){
   const path=join(dir,layer,'0');mkdirSync(path,{recursive:true});
   const bytes=Buffer.alloc(256*256*3);
   for(let i=0;i<bytes.length;i+=3)bytes.set(rgb,i);
   writeFileSync(join(path,'0-0.rgb'),bytes);
 }
}
let refused=0;
function fail(){
 const r=spawnSync(check,args,{encoding:'utf8',timeout:50000});assert.equal(r.status,1);assert.equal(r.stdout,'');refused++;
}
try {
 dirs.forEach((name,i)=>ring(name,i,{height:500+250*i}));
 const passed=JSON.parse(execFileSync(check,args,{encoding:'utf8',timeout:90000}));
 assert.equal(passed.rendered,false);assert.equal(passed.provider,false);
 assert.equal(passed.airframe,initial.aircraft);assert.equal(passed.weather,initial.weather);
 assert.equal(passed.autopilot,initial.autopilot);assert.equal(passed.selected,initial.targetAltitudeMeters);
 assert.equal(passed.fov,fov);assert.equal(passed.yaw,spec.spawn.yaw);assert.equal(passed.coverage,initial.cloudCoverage);
 assert.equal(passed.destination,'jungfrau-swiss-alps');
 assert.deepEqual(passed.routeNames,spec.route.map(w=>w.name));assert.equal(passed.waypoint,spec.route[0].name);
 assert.deepEqual(passed.centers,centers);assert.deepEqual(passed.spans,span);
 assert.deepEqual(passed.landmark,[landmark[0],landmark[2],landmark[1],landmark[3]]);
 assert.deepEqual(passed.sun,[initial.sunElevation,initial.sunAzimuth]);
 assert.deepEqual(passed.position,[spec.spawn.x,initial.targetAltitudeMeters,spec.spawn.z]);
 const expectedGeo=geo(anchor,spec.spawn.x,spec.spawn.z);
 assert(Math.abs(passed.geographic[0]-expectedGeo.lat)<1e-10&&Math.abs(passed.geographic[1]-expectedGeo.lon)<1e-10);
 const eye=add(passed.position,rotate([-base[0],base[1],base[2]],spec.spawn.yaw));
 const target=add(passed.position,rotate(lead,spec.spawn.yaw));
 assert(eye.every((v,i)=>Math.abs(v-passed.eye[i])<1e-9));
 assert(target.every((v,i)=>Math.abs(v-passed.target[i])<1e-9));
 assert(passed.hero.every((x,i)=>Math.abs(x-[spec.spawn.x,spec.spawn.z][i])<1e-7));
 assert(passed.initialWind.every(x=>Math.abs(x)<1e-7));
 assert(Math.abs(passed.resetWind[0]-12)<1e-7&&Math.abs(passed.resetWind[1]+8.4)<1e-7);
 assert.equal(passed.resetSamples.length,6);
 passed.resetSamples.forEach(([x,z],i)=>assert(Math.abs(x-2*(i+1))<1e-7&&Math.abs(z+1.4*(i+1))<1e-7));
 const frame=passed.firstFrame;
 assert.equal(frame.seconds,new Function('return '+bootStep)());assert.equal(frame.elapsed,Number(bootTime));
 assert.equal(frame.waypoint,spec.route[0].name);assert.equal(frame.blockedAhead,true);
 assert(frame.density>=0&&frame.density<=1);
 const dt=frame.seconds;
 assert(Math.hypot(frame.position[0]-passed.position[0],frame.position[2]-passed.position[2])>1);
 // Position uses the per-step middle heading, not the final reported velocity heading.
 const [vx,vy,vz]=frame.velocity,endYaw=Math.atan2(-vx,-vz);
 const moveYaw=(spec.spawn.yaw+endYaw)/2,speed=Math.hypot(vx,vz);
 const delta=[-Math.sin(moveYaw)*speed*dt,vy*dt,-Math.cos(moveYaw)*speed*dt];
 assert(frame.position.every((v,i)=>Math.abs(v-(passed.position[i]+delta[i]))<1e-9));
 assert(Math.abs(frame.wind[0]-20*dt)<1e-7&&Math.abs(frame.wind[1]+14*dt)<1e-7);
 const tiers=dirs.map((name,i)=>{
   const width=i===0?257:129,half=span[i]/2,[x,z]=centers[i];
   return {ready:true,demSize:width,demHeights:new Float32Array(width**2).fill(500+250*i),
     activeRect:{minX:x-half,maxX:x+half,minZ:z-half,maxZ:z+half}};
 });
 const grounded=(x,z)=>sourceHeight(tiers[2],tiers[1],tiers[0],null,null,{detailDem:0},x,z);
 const expected=frame.probes.map(([x,z])=>grounded(x,z));
 assert.deepEqual(expected,[1000,750,500,null]);
 assert.deepEqual(frame.physicalHeights,expected);
 const display=passed.display;
 const bloomSource=boot.match(/bloom\(cloudTex,\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)\)/).slice(1).map(Number);
 assert.match(boot,/renderer\.toneMapping = THREE\.ACESFilmicToneMapping/);
 assert.match(boot,/renderOutput\(\s*vec4\(cloudTex\.rgb\.add\(bloomPass\.rgb\), 1\)/);
 assert.deepEqual([display.bloomStrength,display.bloomRadius,display.bloomThreshold],bloomSource);
 assert.deepEqual(display.options,Array.from({length:128},(_,i)=>
   !(i&1) ? !(i&2) : (i&124)===124));
 assert.deepEqual(display.rejectedSources,[false,false,false,false]);
 assert.deepEqual(display.defaultStages,['scene','bake','depth','raw','resolve','composite','display']);
 assert.deepEqual(display.bloomStages,[...display.defaultStages.slice(0,-1),'bloom','display']);
 assert.deepEqual(display.mips,Array.from({length:5},(_,i)=>[2000,1300].map(x=>Math.floor(x/2**(i+1)))));
 assert.deepEqual(passed.cloudOptions,Array.from({length:128},(_,i)=>
   (!(i&4)||!!(i&1))&&(!(i&3)||(i&120)===120)));
 assert(passed.refusesMissingEye);
 const cloudRows=passed.cameraCloudRows, sourceCloud=sceneCloudResponse(cloudRows,presetTable,sourceBlend);
 assert.equal(cloudRows.length,9);
 assert.equal(cloudRows[4].measured,imcShortcut);assert.equal(cloudRows[4].bodyAlpha,0);
 assert.equal(cloudRows[5].filtered,0);assert(cloudRows[6].filtered>0&&cloudRows[6].filtered<imcShortcut);
 cloudRows.forEach((row,i)=>{
   assert(Math.abs(row.cloudTop-sourceCloud[i][0])<1e-10);
   assert(Math.abs(row.filtered-sourceCloud[i][1])<1e-11);
   assert.equal(row.bound,row.filtered);assert.equal(row.control,row.bodyAlpha);
 });
 assert(Math.abs(frame.ground-grounded(frame.position[0],frame.position[2]))<1e-7);
 const focus=passed.streamFocus;
 assert.equal(focus.length,9);
 let maxOldMidDelta=0,maxOldDetailDelta=0;
 for(const row of focus){
   assert.deepEqual(row.aircraft,[frame.position[0],frame.position[2]]);
   const expected=sourceFocus(row);
   assert.deepEqual(row.snaps,expected.snaps);
   // The pinned snap preserves signed zero in JS; Swift JSON transports zero.
   assert.deepEqual(row.snapped,expected.snapped.map(p=>p.map(v=>v===0?0:v)));
   const keys=['look','centers'];
   for(const k of keys) assert(row[k].flat().every((v,i)=>Math.abs(v-expected[k].flat()[i])<1e-8));
   assert.equal(row.detailSpan,expected.detailSpan);
   const oldProfile=sourceFocus({aircraft:[passed.position[0],passed.position[2]],altitude:passed.selected,forward:[0,-1]});
   // Original native path used an unnormalized direction and no survey aim on the fixed bands.
   const oldMid=[0,1].map(i=>passed.position[i*2]+row.forward[i]*9000);
   const oldDetailBias=Math.hypot(...oldProfile.centers[2].map((v,i)=>v-oldProfile.centers[0][i]));
   const oldDetail=[0,1].map(i=>passed.position[i*2]+row.forward[i]*oldDetailBias);
   maxOldMidDelta=Math.max(maxOldMidDelta,Math.hypot(...row.centers[1].map((v,i)=>v-oldMid[i])));
   maxOldDetailDelta=Math.max(maxOldDetailDelta,Math.hypot(...row.centers[2].map((v,i)=>v-oldDetail[i])));
 }
 assert(maxOldMidDelta>2800&&maxOldDetailDelta>5000);
 assert.equal(focus.find(r=>r.caseID==='down').look.every(v=>v===0),true);
 assert.equal(focus.find(r=>r.caseID==='macro').detailSpan,920);
 rmSync(join(root,'detail','imagery','0','0-0.rgb'));fail();
 ring('detail',2,{size:13900});fail();
 ring('detail',2,{lon:anchor[1]+.016});fail();
 ring('detail',2,{revision:'different-source'});fail();
 console.log(JSON.stringify({rendered:false,provider:false,authorOwnedFlatFixture:true,centers,span,
   sourceWaypoint:passed.waypoint,sourceResetWind:passed.resetWind,
   openingSeconds:frame.seconds,openingElapsed:frame.elapsed,openingDensity:frame.density,
   openingWind:frame.wind,physicalHeights:frame.physicalHeights,blockedAhead:frame.blockedAhead,
   colorChoices:display.options.length,colorSourceRefusals:display.rejectedSources.length,bloomMips:display.mips,
   cameraChoices:passed.cloudOptions.length,cloudCues:cloudRows.length,imcSensor:cloudRows[4].bound,
   imcVisualAlpha:cloudRows[4].bodyAlpha,focusPoses:focus.length,
   maxOldMidDelta,maxOldDetailDelta,refusals:refused}));
}finally{rmSync(root,{recursive:true,force:true});}
