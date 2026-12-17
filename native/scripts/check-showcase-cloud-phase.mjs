import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {readFileSync,mkdtempSync,mkdirSync,rmSync,writeFileSync,openSync,ftruncateSync,closeSync,linkSync,writeSync,readdirSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';
import {pathToFileURL} from 'node:url';
const {loadUpstream}=await import(new URL('native/scripts/export-local-atlas.mjs',pathToFileURL(process.cwd()+'/')));
const {runtime}=loadUpstream('en');
const upstreamLookup=new Map(runtime.GLOBAL_LANDMARKS.map(place=>[place.id,place]));

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const atmosphere=read('src/atmosphere/atmosphere-system.ts'),scene=read('src/app/scene-director.ts');
const uniforms=read('src/atmosphere/atmosphere-uniforms.ts'),world=read('src/world/world-constants.ts');
const presets=read('src/config/weather.presets.ts');
const profiles=read('scripts/record-showcase/profiles.mjs');
const regionSource=read('src/navigation/region-presets.ts');
const regions=new Function(regionSource.match(/export const REGION_TO_LANDMARK_ID[^=]+=(\s*\{[^}]+\});/)[1].replace(/^\s*/, 'return '))();
assert.match(regionSource,/const lm = findLandmarkById\(REGION_TO_LANDMARK_ID\[region\]\);[^]*?lat: lm\.lat,\s+lon: lm\.lon,/);
assert.match(scene,/teleportToLocation\(buildRegionTeleportInput\(region\)\)/);
const rawLongitude=scene.match(/const wrappedLon = ([^;]+);/)[1];
const wrapLongitude=new Function('loc','return '+rawLongitude);
assert.match(scene,/const headingDeg = \(loc\.headingDeg \?\? 335\) % 360;/);
assert.match(scene,/loc\.recommendedAltM !== undefined\s*\? snapTargetAltitudeM\(loc\.recommendedAltM\)\s*:\s*state\.currentTargetAltM/);

const recorder=read('scripts/record-showcase.mjs');
const lock=read('scripts/record-showcase/flight-capture.mjs');
const viewport=read('src/engine/three/ThreeWebGPUViewport.tsx');
const takeWarmups=Number(lock.match(/lockFlight\(cdp, spanMeters, warmup = (\d+)\)/)[1]);
const takeStep=1/Number(lock.match(/stepFrame\(1\/(\d+)\)/)[1]);
assert.match(recorder,/const picture = await captureFlightFrame\(cdp, proof, fps/);
assert.match(lock,/if \(\$\{fps > 0\}\) await s\.stepFrame\(\$\{fps > 0 \? 1 \/ fps : 0\}\)/);
const step=viewport.match(/const safeDt =\s*([^;]+);/)[1];
const scaleDt=new Function('dtSeconds','scale','return '+step.replace('viewportControls.state.timeScale','scale'));
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);assert(i>=0&&j>i);return s.slice(i,j);};
const launchSource=cut(atmosphere,'  const resetWeatherOrigin =','  const createVolumetricCloudCompositeNode');
const move=uniforms.match(/export function moveWeatherFrame\([^]*?\n\}/)[0].replace('export ','');
const windStep=cut(atmosphere,'    const stepWindX =','    cloudHistory.advect(');
const rig=read('src/atmosphere/atmosphere-rig.ts');
const blendStyle=rig.slice(rig.indexOf('export function blendWeatherStyleInPlace'));
const bodyStyle=cut(atmosphere,'    const targetStyle = resolveWeatherStyle(weatherKey);','    curWindSpeedX =');
const actors=read('src/app/flight-actors.ts'),compose=read('src/app/create-flight.ts');
assert.match(actors,/const \{ x, y, z \} = flightDynamics\.getMotion\(\);[^]*?inCloud: cloudDensity\(x, y, z, elapsed\),/);
assert.match(compose,/const point = session\.step\(dt, elapsed\);[^]*?atmosphere\.update\(\{/);
const stepClamp=atmosphere.match(/const dt = Math.min\(Math.max\(input.dt, 0\), 0.1\);/)[0];
const settle=cut(scene,'  const settleWeather =','  const teleportToLocation =');
const sourceShot=cut(scene,'  const setShot =','  const settleWeather =');
const solarChange=cut(atmosphere,'    if (\n      Math.abs(lastSunEl','    const discreteJump =');
const lightingCues=cut(scene,'  const setTimeOfDay =','  const setAutopilot =');
const solarLimits=presets.split(String.fromCharCode(10)).filter(line=>/^export const SOLAR_(?:MIN|MAX)_DEG /.test(line)).join(String.fromCharCode(10));
assert.match(scene,/setAtlasWeather: \(atlasWeather\) => syncParams\(\{ atlasWeather \}\),/);
const resetSource=cut(scene,'  const reset =','  const toggleAudioMute =');
const defaults=read('src/config/constants.ts');
const sourceModes=defaults.match(/export const CAMERA_MODE_BY_SHOT[^=]+=(\s*\{[^}]+\});/)[0];
const defaultSource=cut(defaults,'export const DEFAULT_FLIGHT_SETTINGS:','export {');
const spawnSource=read('src/config/regions.catalog.ts');
const spawnCatalog=cut(spawnSource,'export const REGION_SPAWNS:','export const GRAND_TOUR_WAYPOINTS:');
const flightDynamicsSource=read('src/simulation/flight-dynamics.ts');
assert.match(flightDynamicsSource,/reset: \(\) => \{\s*model\.setTargetAltitude\(initialTargetAltM\);\s*setRegion\(initialRegion\);\s*setAutopilot\(initialAutopilot\);\s*setCameraMode\(initialCameraMode\);/);
const auto=cut(scene,'    const automatic =','    emitNavState();');
assert.match(scene,/if \(automatic\) settleWeather\(\);\s*else stepSimulation\(0, state\.lastElapsed\);/);
assert.match(scene,/const setTimeOfDay =[^]*?atlasWeather: false,/);
assert.match(scene,/const setCloudCoverage =[^]*?atlasWeather: false,/);
const preprocess=s=>strip(s,{mode:'strip'}).replaceAll('export ','');
const styles=new Function(preprocess(cut(presets,'export const SKY_CLEAR_STYLE:','export function isSkyClearWeather'))+
 'return WEATHER_STYLES;')();
const constants=['EARTH_CIRCUMFERENCE_M','METERS_PER_LAT_DEG','DEFAULT_ORIGIN_LAT','DEFAULT_ORIGIN_LON']
 .map(key=>world.split('\n').find(line=>line.startsWith('export const '+key)).replace('export ','')).join('\n');
const spans=uniforms.split('\n').filter(line=>/^export const (?:INV_)?WEATHER_WORLD_SPAN /.test(line))
 .map(line=>line.replace('export ','')).join('\n');
const compile=new Function(profiles.slice(profiles.indexOf('export function compilePlanTracks')).replace('export ','')+
 'return compilePlanTracks;')();
const wire=read('scripts/record-showcase/browser-recorder.mjs');
const apply=new Function('serializeArg',wire.slice(wire.indexOf('export async function applyFrameDirector(')).replace('export ','')+
 'return applyFrameDirector;')(JSON.stringify);
const makeSource=new Function('styles','atlasConditions',`
${constants}
${spans}
${strip(move)}
const vector=()=>({x:0,y:0,set(x,y){this.x=x;this.y=y;},copy(a){this.set(a.x,a.y);}});
const uniforms={uWindOffset:{value:vector()},uHeroClearPos:{value:vector()}},heroClearAnchorXZ=vector();
let historyCuts=0;
const precipitation={reset(){}},lightning={reset(){}},resetTemporalHistory=()=>{historyCuts++;};
const THREE={MathUtils:{degToRad:x=>x*(Math.PI/180),clamp:(x,a,b)=>Math.min(b,Math.max(a,x)),
  smoothstep:(x,a,b)=>{const t=Math.min(1,Math.max(0,(x-a)/(b-a)));return t*t*(3-2*t);}}}; let localInCloudSmooth=1;
const state={lastElapsed:0,currentRegion:null,currentTargetAltM:7000},camera={};
const flightDynamics={aircraftPosition:{x:0,z:0},aircraftVelocity:null,aircraftQuaternion:null};
const params={atlasWeather:true,weather:'golden-cumulus',cloudCoverage:0.51,sunElevation:12,sunAzimuth:318};
const syncParams=patch=>Object.assign(params,patch);
const stepSimulation=(dt)=>update({dt});
let n=0,hasOrigin=false,inCue=false;
const recordedCues=[];
const DEFAULT_AIRCRAFT='sr22t';
${preprocess(defaultSource)}
${preprocess(spawnCatalog)}
const deps={resetSession(){}},terrain={setAltitudeMeters(){},setGlobalOrigin(){}},audio={clearThunder(){}};
const emitNavState=()=>{};let navRequestSeq=0;
const resolveInitialLocationMeta=()=>({activeLocationId:'jungfrau-swiss-alps',locationLabel:'Jungfrau',locationTag:'LSZS'});
flightDynamics.setTargetAltitude=()=>{};flightDynamics.setCameraMode=()=>{};
flightDynamics.reset=()=>Object.assign(flightDynamics.aircraftPosition,REGION_SPAWNS[DEFAULT_FLIGHT_SETTINGS.region]);
let lastWeather='golden-cumulus',lastSunEl=12,lastSunAz=318;
const supportsCamera=()=>true; // Both pinned flight models supply cockpit and wing mounts.
${preprocess(sourceModes)}
const currentStyle={...styles[lastWeather]},resolveWeatherStyle=weather=>styles[weather];
${preprocess(blendStyle)}
function update(input) {
    if(input.dt>0) n++;
    const weatherKey=params.weather;
    input.cloudCoverage=params.cloudCoverage;
    input.sunElevation=params.sunElevation;input.sunAzimuth=params.sunAzimuth;
    ${solarChange}
    if(weatherKey!==lastWeather){lastWeather=weatherKey;Object.assign(currentStyle,resolveWeatherStyle(weatherKey));}
    ${stepClamp}
    ${bodyStyle}
    const curWindSpeedX=currentStyle.windSpeedX,curWindSpeedZ=currentStyle.windSpeedZ;
    ${windStep}
    if(inCue&&dt>0)recordedCues.push({kind:'settle',seconds:dt,
        sample:hasOrigin?phase():undefined,conditions:conditionSnapshot()});
}
const conditionSnapshot=()=>({weather:params.weather,coverage:params.cloudCoverage,
                             sun:[params.sunElevation,params.sunAzimuth]});
const phase=()=>({wind:[uniforms.uWindOffset.value.x*WEATHER_WORLD_SPAN,uniforms.uWindOffset.value.y*WEATHER_WORLD_SPAN],
                  hero:[heroClearAnchorXZ.x,heroClearAnchorXZ.y],cloudTop:currentStyle.cloudTop});
const atmosphere={update,resetTemporalHistory};
${strip(launchSource)}
const markGeographic=(...args)=>{
  resetWeatherOrigin(...args);hasOrigin=true;recordedCues.push({kind:'geographicReset'});
};
Object.assign(atmosphere,{resetWeatherOrigin:markGeographic});

${strip(sourceShot)}
${strip(settle)}
${strip(resetSource)}
${preprocess(solarLimits)}
${strip(lightingCues)}
return {
    call(op,args,destination){
        const prev=n,priorCuts=historyCuts,cueStart=recordedCues.length,hadOrigin=hasOrigin;
        inCue=true;
        switch(op){
        case 'overfly':
            Object.assign(flightDynamics.aircraftPosition,{x:0,z:0});
            markGeographic(flightDynamics.aircraftPosition,destination.lat,destination.lon);
            const loc={...destination,frameDestination:true};
            ${auto}
            if(automatic)settleWeather();else stepSimulation(0);
            break;
        case 'setRegion':case 'teleportToLocation':
            Object.assign(flightDynamics.aircraftPosition,{x:0,z:0});
            markGeographic(flightDynamics.aircraftPosition,destination.lat,destination.lon);stepSimulation(0);break;
        case 'reset':reset();break;
        case 'setShot':setShot(args[0]);break;
        case 'setWeather':setWeather(args[0]);break;
        case 'setAtlasWeather':syncParams({atlasWeather:args[0]});break;
        case 'setTimeOfDay':setTimeOfDay(...args);break;
        case 'setCloudCoverage':setCloudCoverage(...args);break;
        }
        inCue=false;
        return {ticks:n-prev,invalidates:historyCuts>priorCuts,hadOrigin,cameraCues:recordedCues.slice(cueStart)};
    },
    conditions(){return conditionSnapshot();},
    probe(){return {phase:phase(),cloudTop:currentStyle.cloudTop};},
    tick(dt){update({dt});return phase();}
};
`);
const dir=mkdtempSync(join(tmpdir(),'tailfin-showcase-cloud-phase-'));
const cli=process.env.TAILFIN_PHASE_CLI ?? 'native/.build/debug/TailfinMetal';
try {
 const atlas=join(dir,'atlas.json'),file=join(dir,'plan.json');
 execFileSync(process.execPath,['native/scripts/export-local-atlas.mjs','en',atlas]);
 const catalog=JSON.parse(readFileSync(atlas)),lookup=new Map(catalog.destinations.map(d=>[d.id,d]));
 const arg=(plan,fps)=>['--showcase-cloud-phase-plan',plan,atlas,String(fps)];
 const make=(data)=>{writeFileSync(file,JSON.stringify(data));return file};
 const authored={duration:3,initialShot:1,cues:[
  {at:0,call:'overfly',args:['lofoten-islands',7],spanMeters:13200},
  {at:0,call:'setWeather',args:['golden-cumulus']},
  {at:0,call:'setTimeOfDay',args:[14,238]},
  {at:.5,call:'setWeather',args:['overcast-rain'],timeScale:8},
  {at:1,call:'overfly',args:['yellowstone-spring',7],spanMeters:3450,timeScale:.75},
  {at:1.3,call:'setCloudCoverage',args:[.8]},
  {at:1.5,call:'setWeather',args:['thunderstorm']},
  {at:2,call:'overfly',args:['new-york-manhattan',7],spanMeters:10600},
  {at:2,call:'setWeather',args:['imc-storm']},
  {at:2,call:'setWeather',args:['imc-storm']},
  {at:2.5,shot:4}
 ]};
 const stock=new Function(profiles.slice(profiles.indexOf('export const SCENE_PRESETS'),profiles.indexOf('export function buildPlan')).replace('export ','')+';return SCENE_PRESETS.tailfin;')();
 const pacific={duration:1,initialShot:1,cues:[
     {at:0,call:'setRegion',args:['open-ocean'],spanMeters:14000},
     {at:.4,call:'setWeather',args:['overcast-rain']},
     {at:.8,call:'setRegion',args:['norwegian-fjords'],spanMeters:14000}
 ]};
 const coordinates={duration:1,initialShot:1,cues:[
   {at:0,call:'teleportToLocation',args:[{lat:35.6255,lon:180,label:'Synthetic date-line coordinate'}],spanMeters:14000},
   {at:.2,call:'setWeather',args:['golden-cumulus']},
   {at:.5,call:'teleportToLocation',args:[{lat:-25.0684,lon:179.75,label:'Synthetic second cut',headingDeg:-65,recommendedAltM:8200}]}
 ]};
 const resetCase={duration:1,initialShot:2,cues:[
   {at:0,call:'setRegion',args:['norwegian-fjords']},
   {at:0,call:'setWeather',args:['thunderstorm']},
   {at:0,call:'setTimeOfDay',args:[-8,170]},
   {at:0,call:'setCloudCoverage',args:[.87]},
   {at:0,call:'setTargetAltitude',args:[9000]},
   {at:0,call:'setAutopilot',args:[false]},
   {at:0,call:'setFlaps',args:[.4]},
   {at:.5,call:'reset',spanMeters:14000},
   {at:.8,call:'setRegion',args:['open-ocean']}
 ]};
 const automatic={duration:1.5,initialShot:1,cues:[
   {at:0,call:'overfly',args:['lofoten-islands',7]},
   {at:.2,call:'setAtlasWeather',args:[false]},
   {at:.4,call:'overfly',args:['paris-seine',6]},
   {at:.6,call:'setTimeOfDay',args:[-8,-130]},
   {at:.7,call:'setCloudCoverage',args:[.8]},
   {at:.8,call:'setAtlasWeather',args:[true]},
   {at:1,call:'overfly',args:['bora-bora',7]},
   {at:1.2,call:'setWeather',args:['overcast-rain']}
 ]};
 const cloudColumn={duration:2,initialShot:1,cues:[
   {at:0,call:'setRegion',args:['open-ocean']},
   {at:0,call:'setCloudCoverage',args:[.95]},
   {at:.4,call:'setWeather',args:['imc-storm'],timeScale:8},
   {at:.75,call:'setWeather',args:['golden-cumulus'],timeScale:1},
   {at:1.05,call:'reset'},
   {at:1.4,call:'setCloudCoverage',args:[.55]}
 ]};
 const solarCues={duration:1.5,initialShot:1,cues:[
   {at:0,call:'setRegion',args:['open-ocean']},
   {at:0,call:'setTimeOfDay',args:[12.5,320]}, // +0.5°/+2°: keep
   {at:.2,call:'setTimeOfDay',args:[13.5,322]}, // exactly +1°: reset
   {at:.4,call:'setTimeOfDay',args:[13.5,324]}, // exactly +2°: keep
   {at:.6,shot:1}, // same eye, reset history once
   {at:.8,call:'setTimeOfDay',args:[13.5,359]},
   {at:1,call:'setTimeOfDay',args:[13.5,1]}, // original wrapped comparison
   {at:1.2,call:'setTimeOfDay',args:[13,2]},
   {at:1.2,call:'setTimeOfDay',args:[14,2]}, // two calls, exactly one reset on this draw
   {at:1.2,call:'setTimeOfDay',args:[13.5,1]} // net angle returns to prior value
 ]};
 const unknownStart={duration:.5,initialShot:1,cues:[
   {at:0,call:'setWeather',args:['golden-cumulus']},
   {at:0,call:'setRegion',args:['open-ocean']},
   {at:.2,call:'setWeather',args:['overcast-rain']}
 ]};
 const cases=[...['lofoten','yellowstone','manhattan'].map(x=>JSON.parse(read('examples/'+x+'.json'))),
              authored,stock,pacific,coordinates,resetCase,automatic,cloudColumn,solarCues,unknownStart];
 let frames=0,warmups=0,max=0,auto=0,manual=0,reset=0,stockReset=0,cloudTop=0,probes=0;
 let renderedTopInputs=0,maxTopInput=0,verifiedSolarAndShot=0,cameraEvents=0,unbound=0;
 const check=(got,want)=>{
   for(const k of ['wind','hero'])for(let i=0;i<2;i++){
     const e=Math.abs(got[k][i]-want[k][i]);max=Math.max(max,e);assert(e<1e-8,k+' delta '+e);
   }
   const e=Math.abs(got.cloudTop-want.cloudTop);maxTopInput=Math.max(maxTopInput,e);renderedTopInputs++;
   assert(e<2e-10,'source encoded cloud-column top');
 };
 const probe=(got,want)=>{
   check(got.phase,want.phase);
   cloudTop=Math.max(cloudTop,Math.abs(got.cloudTop-want.cloudTop));probes++;
   assert(Math.abs(got.cloudTop-want.cloudTop)<2e-10,'pre-physics cloud column drift');
 };
 for(const plan of cases)for(const fps of [24,60,120]){
   const actual=JSON.parse(execFileSync(cli,arg(make(plan),fps),{maxBuffer:4*1024*1024}));
   const source=makeSource(styles,runtime.atlasConditions),tracks=compile(plan,fps);
   assert.equal(actual.rendered,false);
   assert.equal(actual.frames.length,tracks.totalFrames);
   let scale=1;
   for(const [index,got] of actual.frames.entries()){
     const counters={automaticSettles:0,manualSettles:0,reset:false},expectedCues=[];
     const cdp={async eval(s){
       const timeScale=s.match(/\.setTimeScale\(([^)]+)\)/);
       if(timeScale){scale=Number(timeScale[1]);return;}
       const op=s.match(/call\(['"]([^'"]+)['"]/)[1],split=s.indexOf(',');
       const args=split===-1?[]:JSON.parse('['+s.slice(split+1,-1)+']');
       if(op==='setTimeScale')scale=args[0];
       let d;
       if(op==='overfly'){d=runtime.overflight(upstreamLookup.get(args[0]),args[1]);counters.reset=true;}
       if(op==='setRegion'){d=lookup.get(regions[args[0]]);counters.reset=true;}
       if(op==='teleportToLocation'){d={...args[0],lon:wrapLongitude(args[0])};counters.reset=true;}
       const {ticks:n,invalidates,hadOrigin,cameraCues}=source.call(op,args,d);
       expectedCues.push(...cameraCues);
       if(invalidates&&(op==='setShot'||op==='setTimeOfDay'))counters.explicitHistoryReset=true;
       if(op==='overfly'&&n){assert.equal(n,6);counters.automaticSettles++;}
       if(op==='setWeather'&&n){assert.equal(n,6);if(hadOrigin)counters.manualSettles++;}
       if(op==='reset'){assert.equal(n,6);counters.reset=true;counters.resetSettles=1;stockReset++;}
     },async send(){}};
     await apply(cdp,{frame:index,...tracks,centerX:0,centerY:0});
     const cut=index===0||(tracks.instantByFrame.get(index)??[]).some(c=>c.shot!==undefined||c.spanMeters!==undefined||
        ['overfly','teleportToLocation','setRegion','setAircraft','reset'].includes(c.call));
     assert.equal(got.warmup.length,cut?takeWarmups:0);
     assert.equal(got.beforeWarmup.length,got.warmup.length);
     for(const [i,w] of got.warmup.entries()){
       probe(got.beforeWarmup[i],source.probe());
       check(w,source.tick(scaleDt(takeStep,scale)));warmups++;
     }
     probe(got.beforePicture,source.probe());
     check(got.picture,source.tick(scaleDt(1/fps,scale)));frames++;
     assert.deepEqual(got.conditions,source.conditions(),'source weather, light and coverage at picture '+index);
     assert.equal(got.cameraCues.length,expectedCues.length);
     for(const [i,g] of got.cameraCues.entries()){
       const {sample,...base}=g,{sample:want,...rest}=expectedCues[i];
       assert.deepEqual(base,Object.fromEntries(Object.entries(rest).filter(([,v])=>v!==undefined)));
       assert.equal(!!sample,!!want);
       if(sample)check(sample,want);else if(g.kind==='settle')unbound++;
       cameraEvents++;
     }
     assert.equal(got.explicitHistoryReset,counters.explicitHistoryReset);
     if(plan===solarCues&&got.explicitHistoryReset)verifiedSolarAndShot++;
     for(const [k,v] of Object.entries(counters))assert.equal(got[k],v,k+' at '+index);
     auto+=counters.automaticSettles;manual+=counters.manualSettles;reset+=Number(counters.reset);
   }
 }
 assert.equal(auto,18);assert(manual>12);assert(reset>12);assert.equal(stockReset,6);assert.equal(verifiedSolarAndShot,15);assert.equal(unbound,18);assert(cameraEvents>400);assert.equal(probes,frames+warmups);
 // Real native archive admission on a synthetic original open-ocean cut.
 // No provider texture or elevation is requested or claimed.
 const ocean=lookup.get(regions['open-ocean']),archive=join(dir,'ocean');
 const center=[0,0],span=14000;
 function sparse(path,bytes){const fd=openSync(path,'wx');try{ftruncateSync(fd,bytes);}finally{closeSync(fd);}}
 function makeArchive(root,lat,lon,sceneSpan=span,focus=center) {
  const cutDir=join(root,'cut-0');
  const tiles=JSON.parse(execFileSync(cli,['--plan-capture-archive',String(lat),String(lon),
     String(sceneSpan),'0','0','0','0',...focus.map(String)]));
  mkdirSync(join(cutDir,'atlases'),{recursive:true});
  writeFileSync(join(cutDir,'capture.json'),JSON.stringify({far:center,mid:center,focus}));
  let last;
  for(const [i,name] of tiles.files.entries()){
    const n=[2048,1024,4096,1024,4096,1536][i];last=join(cutDir,'atlases',name);sparse(last,n*n*4);
  }
  for(const [layer,values] of [['elevation',tiles.elevation],['imagery',tiles.imagery]])for(const [z,x,y] of values){
    const parent=join(cutDir,'tiles',layer,String(z));
    mkdirSync(parent,{recursive:true});sparse(join(parent,x+'-'+y+'.rgb'),256*256*3);
  }
  return last;
 }
 const last=makeArchive(archive,ocean.lat,ocean.lon);
 const named=make({...pacific,cues:[pacific.cues[0]]});
 const preflight=['--showcase-director-preflight',named,atlas,'24',archive];
 const control=JSON.parse(execFileSync(cli,preflight)),result=JSON.parse(execFileSync(cli,[...preflight,'--director-cloud-phase','original-browser']));
 assert.equal(control.destination,regions['open-ocean']);
 assert.equal(control.weather,'golden-cumulus','Source region command is not an automatic Atlas arrival');
 assert.equal(result.preparedCloudFrames,24);
 assert.deepEqual(result.verifiedTiles,control.verifiedTiles);assert.deepEqual(result.subject,control.subject);
 assert.equal(result.poses.length,control.poses.length);
 assert(result.poses.every(p=>p.controls.originalBodyCloud>=0&&p.controls.originalBodyCloud<=1));
 assert(control.poses.every(p=>p.controls.originalBodyCloud===undefined));
 const cameraPreflight=[...preflight,'--director-cloud-phase','original-browser','--director-camera-cloud','original-browser'];
 const camera=JSON.parse(execFileSync(cli,cameraPreflight));
 assert.equal(camera.cameraStartupAdmitted,true);
 const {plannedExteriorPrecipitation,...exteriorControl}=JSON.parse(execFileSync(cli,[...cameraPreflight,
   '--video-raster','original-ultra','--director-exterior-precipitation','original-browser']));
 assert.equal(plannedExteriorPrecipitation,true);assert.deepEqual(exteriorControl,camera);
 assert.notEqual(spawnSync(cli,[...preflight,'--video-raster','original-ultra','--director-cloud-phase','original-browser',
   '--director-exterior-precipitation','original-browser']).status,0);
 assert.equal(control.cameraStartupAdmitted,undefined);
 assert.equal(result.cameraStartupAdmitted,undefined);
 const displayOptions=['--video-raster','original-ultra','--director-display','original-browser'];
 const display=JSON.parse(execFileSync(cli,[...cameraPreflight,...displayOptions]));
 assert.equal(display.plannedDisplayTransform,'original-browser');
 assert.equal(camera.plannedDisplayTransform,undefined);
 const {plannedDisplayTransform,...unchanged}=display;
 assert.deepEqual(unchanged,camera);
 assert.notEqual(spawnSync(cli,[...cameraPreflight,...displayOptions.slice(2)]).status,0);
 assert.notEqual(spawnSync(cli,[...preflight,...displayOptions]).status,0);
 const bloomOptions=['--director-bloom','original-browser'];
 const bloom=JSON.parse(execFileSync(cli,[...cameraPreflight,...displayOptions,...bloomOptions]));
 assert.equal(bloom.plannedSourceBloom,true);assert.equal(display.plannedSourceBloom,undefined);
 const {plannedSourceBloom,...displayControl}=bloom;
 assert.deepEqual(displayControl,display);
 assert.notEqual(spawnSync(cli,[...cameraPreflight,...bloomOptions]).status,0);
 const skyOptions=['--director-sky','original-browser'];
 const skyPreflight=[...preflight,...skyOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 const sky=JSON.parse(execFileSync(cli,skyPreflight));
 assert.equal(sky.plannedSourceSky,true);assert.equal(sky.cameraStartupAdmitted,undefined);
 const {plannedSourceSky,...phaseControl}=sky;
 assert.deepEqual(phaseControl,result);
 const combined=JSON.parse(execFileSync(cli,[...cameraPreflight,...displayOptions,...skyOptions,...bloomOptions]));
 assert.equal(combined.plannedSourceSky,true);assert.equal(combined.plannedSourceBloom,true);
 assert.equal(combined.plannedDisplayTransform,'original-browser');
 assert.notEqual(spawnSync(cli,[...preflight,...skyOptions]).status,0);
 assert.notEqual(spawnSync(cli,[...skyPreflight,'--renderer','experimental-hdr']).status,0);
 const aerialOptions=['--director-terrain-aerial','original-browser'];
 const aerialPreflight=[...preflight,...aerialOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 const aerial=JSON.parse(execFileSync(cli,aerialPreflight));
 assert.equal(aerial.plannedTerrainAerial,true);
 assert.equal(aerial.plannedSourceSky,undefined);assert.equal(aerial.cameraStartupAdmitted,undefined);
 const {plannedTerrainAerial,...aerialControl}=aerial;
 assert.deepEqual(aerialControl,result);
 const entire=JSON.parse(execFileSync(cli,[...cameraPreflight,...displayOptions,...skyOptions,...bloomOptions,...aerialOptions]));
 assert.equal(entire.plannedTerrainAerial,true);assert.equal(entire.plannedSourceSky,true);
 assert.equal(entire.plannedSourceBloom,true);assert.equal(entire.plannedDisplayTransform,'original-browser');
 assert.notEqual(spawnSync(cli,[...preflight,...aerialOptions]).status,0);
 const terrainSunOptions=['--director-terrain-sun','original-browser'];
 const sunPreflight=[...preflight,...terrainSunOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 const packedSun=JSON.parse(execFileSync(cli,sunPreflight));
 assert.equal(packedSun.plannedPackedTerrainSun,true);
 assert.equal(packedSun.plannedTerrainAerial,undefined);assert.equal(packedSun.cameraStartupAdmitted,undefined);
 const {plannedPackedTerrainSun,...sunControl}=packedSun;
 assert.deepEqual(sunControl,result);
 const bumpOptions=['--director-geometric-bump','original-browser'];
 const bumpPreflight=[...preflight,...bumpOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 const bumped=JSON.parse(execFileSync(cli,bumpPreflight));
 const {plannedPackedGeometricBump,...bumpControl}=bumped;
 assert.equal(plannedPackedGeometricBump,true);assert.deepEqual(bumpControl,result);
 assert.notEqual(spawnSync(cli,[...preflight,...bumpOptions]).status,0);
 const fullyScenic=JSON.parse(execFileSync(cli,[...cameraPreflight,...displayOptions,...skyOptions,...bloomOptions,...aerialOptions,...terrainSunOptions,
   '--director-land-climate','original-browser','--director-ground-light','original-browser',
   '--director-cloud-shadow','original-browser',...bumpOptions]));
 assert.equal(fullyScenic.plannedPackedTerrainSun,true);assert.equal(fullyScenic.plannedTerrainAerial,true);
 assert.equal(fullyScenic.plannedSourceSky,true);assert.equal(fullyScenic.plannedSourceBloom,true);
 assert.equal(fullyScenic.plannedDisplayTransform,'original-browser');assert.equal(fullyScenic.cameraStartupAdmitted,true);
 assert.equal(fullyScenic.plannedGeographicLandClimate,true);assert.equal(fullyScenic.plannedGroundIlluminant,true);
 assert.equal(fullyScenic.plannedLunarCloudKey,true);assert.equal(fullyScenic.plannedPackedGeometricBump,true);
 assert.notEqual(spawnSync(cli,[...preflight,...terrainSunOptions]).status,0);
 const groundOptions=['--director-ground-light','original-browser'];
 const groundPreflight=[...preflight,...groundOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 const ground=JSON.parse(execFileSync(cli,groundPreflight));
 assert.equal(ground.plannedGroundIlluminant,true);
 assert.equal(ground.plannedPackedTerrainSun,undefined);assert.equal(ground.cameraStartupAdmitted,undefined);
 const {plannedGroundIlluminant,...groundControl}=ground;
 assert.deepEqual(groundControl,result);
 assert.notEqual(spawnSync(cli,[...preflight,...groundOptions]).status,0);
 const cloudShadowOpts=['--director-cloud-shadow','original-daylight','--video-raster','original-ultra',
                        '--director-cloud-phase','original-browser'];
 const cloudShadowPreflight=[...preflight,...cloudShadowOpts];
 const cloudShadow=JSON.parse(execFileSync(cli,cloudShadowPreflight));
 assert.equal(cloudShadow.plannedDaylightCloudShadow,true);
 const {plannedDaylightCloudShadow,...shadowControl}=cloudShadow;
 assert.deepEqual(shadowControl,result);
 assert.notEqual(spawnSync(cli,[...preflight,...cloudShadowOpts.slice(0,4)]).status,0);
 const startup=make({...pacific,cues:[pacific.cues[0],{at:0,call:'setWeather',args:['golden-cumulus']}]});
 const unknown=spawnSync(cli,cameraPreflight,{encoding:'utf8'});
 assert.notEqual(unknown.status,0);assert.match(unknown.stderr,/needs an admitted previous camera/);
 const unknownDisplay=spawnSync(cli,[...cameraPreflight,...displayOptions],{encoding:'utf8'});
 assert.notEqual(unknownDisplay.status,0);assert.match(unknownDisplay.stderr,/needs an admitted previous camera/);
 assert.equal(JSON.parse(execFileSync(cli,skyPreflight)).plannedSourceSky,true);
 assert.equal(JSON.parse(execFileSync(cli,aerialPreflight)).plannedTerrainAerial,true);
 assert.equal(JSON.parse(execFileSync(cli,sunPreflight)).plannedPackedTerrainSun,true);
 assert.notEqual(spawnSync(cli,[...preflight,'--director-camera-cloud','original-browser']).status,0);
 // This consumes real indexed synthetic PBFs through the actual native
 // covered take, not a virtual building count or a rendered claim.
 const cityOption=['--director-city-aerial','original-browser'];
 const cityBaseOptions=[...aerialOptions,'--video-raster','original-ultra','--director-cloud-phase','original-browser'];
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...cityOption]).status,0);
 const publicCity={lat:40.76,lon:-73.98,label:'Synthetic urban fixture',recommendedAltM:4000,headingDeg:24};
 const cityRecipe={duration:1,initialShot:1,cues:[
   {at:0,call:'teleportToLocation',args:[publicCity],spanMeters:span},
   {at:0,call:'setWeather',args:['sky-clear']},{at:0,call:'setTimeOfDay',args:[23,140]}
 ]};
 const cityPlan=make(cityRecipe);
 const cityRoot=join(dir,'city-haze'),cityCut=join(cityRoot,'cut-0'),cityAux=join(cityCut,'ancillary');
 const fineCityDEM=makeArchive(cityRoot,publicCity.lat,publicCity.lon);
 const n=1536;
 const cityFocus=[770.25,764.625].map(x=>(x/(n-1)-.5)*span);
 const cityMetadata=join(cityCut,'capture.json');
 writeFileSync(cityMetadata,JSON.stringify({far:center,mid:center,focus:center,cityFocus}));
 const slots=[764*n+770,764*n+771,765*n+770,765*n+771],values=[391.25,0,-46,190.5];
 const samples=new Float32Array(n*n);
 const changed=Buffer.alloc(4),cityFile=openSync(fineCityDEM,'r+');
 try {for(const [i,slot] of slots.entries()){samples[slot]=values[i];changed.writeFloatLE(values[i]);writeSync(cityFile,changed,0,4,slot*4);}}
 finally {closeSync(cityFile);}
 const stitcher=read('src/world/streaming/dem-stitcher.ts');
 const stitchMath=stitcher.slice(stitcher.indexOf('export function sweepShelfForward'),stitcher.indexOf('export function packDemGridToHalfFloat'));
 const buffers=read('src/world/streaming/atlas-buffers.ts');
 const gridSample=buffers.slice(buffers.indexOf('export function sampleDemGridBilinear'),buffers.indexOf('/** Fast bounded-stride'));
 const math=read('src/world/geo-math.ts'),mix=math.slice(math.indexOf('export function mixCPU'),math.indexOf('export function hash21CPU'));
 const shadowSource=read('src/world/city/city-shadows.ts');
 assert.match(shadowSource,/origin.value.set\(snap\(p.x\), snap\(elevation\), snap\(p.y\)\)/);
 const originalCity=read('src/world/city/city.ts');
 assert(originalCity.includes('Math.max(0, elevation(p.x, p.y))'));
 const selector=read('src/world/streaming/cascade-state.ts');
 assert.match(selector,/detailSlot.activeRect,[\s\S]*?0.04,[\s\S]*?midSlot.activeRect,[\s\S]*?0.03,[\s\S]*?farSlot.activeRect,[\s\S]*?0.0,/);
 const originalFocus=new Function('h','n','span','point',
   'const OPEN_OCEAN_BED_Y=-46;'+strip(stitchMath+gridSample+mix,{mode:'strip'}).replaceAll('export ','')+
   'const scratch=new Float32Array(h.length);sweepShelfForward(h,scratch,n,span,0,n);sweepShelfBackward(h,scratch,n,span,0,n);'+
   'return Math.max(0,sampleDemGridBilinear(h,n,{minX:-span/2,maxX:span/2,minZ:-span/2,maxZ:span/2},...point,0.04));');
 const expectedFocusElevation=originalFocus(samples,n,span,cityFocus);
 assert(expectedFocusElevation>1 && expectedFocusElevation<200,expectedFocusElevation);
 writeFileSync(join(cityRoot,'ancillary-index.json'),'{"version":1}');
 mkdirSync(cityAux,{recursive:true});
 const ancillaryArgs=['--plan-capture-ancillary',String(publicCity.lat),String(publicCity.lon),
    '0','0',...cityFocus.map(String),'4000',String(Math.sin(23*Math.PI/180))];
 const sites=JSON.parse(execFileSync(cli,ancillaryArgs));
 assert(sites.city.length>0);
 writeFileSync(join(cityAux,'surface-index.json'),JSON.stringify({transportation:Object.fromEntries(sites.surface.map(t=>[t.key,69]))}));
 const syntheticMask=join(cityRoot,'opaque-synthetic-mask.rgba'),rgba=Buffer.alloc(1024*1024*4);
 for(let i=3;i<rgba.length;i+=4)rgba[i]=16;
 writeFileSync(syntheticMask,rgba);
 for(const t of sites.surface){
   const dst=join(cityAux,'surface',t.key+'.rgba');mkdirSync(dirname(dst),{recursive:true});linkSync(syntheticMask,dst);
 }
 const concat=(...parts)=>Buffer.concat(parts.map(x=>Buffer.isBuffer(x)?x:Buffer.from(x)));
 const varint=n=>{const a=[];while(n>=128){a.push(128+n%128);n=Math.floor(n/128);}a.push(n);return Buffer.from(a);};
 const field=(n,b)=>{b=Buffer.from(b);return concat(varint(n*8+2),varint(b.length),b);};
 const number=(n,b)=>concat(varint(n*8),varint(b));
 const ring=concat(...[9,64,64,26,128,0,0,128,127,0,15].map(varint));
 const feature=concat(number(3,3),field(2,[0,0]),field(4,ring));
 const building=field(3,concat(field(1,'building'),number(5,256),number(15,2),field(2,feature),
                                field(3,'render_height'),field(4,field(1,'60'))));
 const empty=concat([26,10,10,8],'building');
 let syntheticBuilding;
 for(const [index,t] of sites.city.entries()){
   const dst=join(cityAux,'city',t.key+'.pbf');mkdirSync(dirname(dst),{recursive:true});
   writeFileSync(dst,index===0?building:empty);
   if(index===0)syntheticBuilding=dst;
 }
 const counts=JSON.parse(execFileSync(cli,[...ancillaryArgs,cityAux]));
 assert(counts[3]>0 && counts[3]%3===0);
 // Independent captured-site anchor. This is clear land, separate from
 // the four near-coast values used for the solar survey-focus test.
 const cityTile=sites.city[0],site=cityTile.origin.map(x=>Math.fround(Math.fround(x)+Math.fround(cityTile.meters*.25)));
 const ij=site.map(x=>Math.floor((x/span+.5)*(n-1)));
 const footingCells=[ij[1]*n+ij[0],ij[1]*n+ij[0]+1,(ij[1]+1)*n+ij[0],(ij[1]+1)*n+ij[0]+1];
 const footingFile=openSync(fineCityDEM,'r+');
 changed.writeFloatLE(275);
 try {for(const index of footingCells)writeSync(footingFile,changed,0,4,index*4);}
 finally {closeSync(footingFile);}
 const cityArgs=['--showcase-director-preflight',cityPlan,atlas,'24',cityRoot,...cityBaseOptions];
 const cityControl=JSON.parse(execFileSync(cli,cityArgs));
 const priority=['--director-city-priority','original-browser'];
 const {plannedCityPriority,...rankControl}=JSON.parse(execFileSync(cli,[...cityArgs,...priority]));
 assert.deepEqual(rankControl,cityControl);
 assert.deepEqual(plannedCityPriority,{0:{vertices:counts[3],indexedVertices:20,tiles:1,truncatedTiles:0,firstHeight:60,lastHeight:60}});
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...priority]).status,0);
 const wetGate=['--director-harbor-wet-gate','original-browser'];
 const mirrorLight=['--director-harbor-irradiance','original-browser'];
 const mirrorInputs=[...cityArgs,...wetGate,'--director-ground-light','original-browser','--director-city-irradiance','original-browser'];
 const mirrorPhoto=['--director-harbor-photo','original-browser'];
 const mirrorSolar=['--director-harbor-solar','original-browser'];
 const mirrorAerial=['--director-harbor-aerial','original-browser'];
 const mirrorCloud=['--director-harbor-cloud-shadow','original-browser'];
 const volumeKey=['--director-cloud-shadow','original-browser'];
 const mirrorSurvey=['--director-city-shadow-focus','original-browser','--director-city-shadow-cadence','original-browser'];
 const photoInputs=[...mirrorInputs,...mirrorLight,'--director-city-curvature','original-browser',
   '--director-city-roof-photo','original-browser','--director-city-street-reflection','original-browser'];
 assert.notEqual(spawnSync(cli,[...mirrorInputs,...mirrorLight]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey,...mirrorSolar]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...cityOption,...mirrorAerial]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey,...mirrorSolar,...volumeKey,...mirrorCloud]).status,0);
 const {plannedHarborWetTiles:dryWet,...dryControl}=JSON.parse(execFileSync(cli,[...cityArgs,...wetGate]));
 assert.deepEqual(dryControl,cityControl);assert.deepEqual(dryWet,{0:0});
 rgba[4]=255;rgba[4*107]=127;rgba[4*107+1]=255;
 writeFileSync(syntheticMask,rgba);
 assert.deepEqual(JSON.parse(execFileSync(cli,[...cityArgs,...wetGate])).plannedHarborWetTiles,{0:0});
 rgba[4*107]=128;writeFileSync(syntheticMask,rgba);
 const {plannedHarborWetTiles,...wetControl}=JSON.parse(execFileSync(cli,[...cityArgs,...wetGate]));
 assert.deepEqual(wetControl,cityControl);assert.deepEqual(plannedHarborWetTiles,{0:sites.surface.length});
 const beforeMirrorLight=JSON.parse(execFileSync(cli,mirrorInputs));
 const {plannedHarborIrradianceVertices,...sameMirror}=JSON.parse(execFileSync(cli,[...mirrorInputs,...mirrorLight]));
 assert.deepEqual(sameMirror,beforeMirrorLight);assert.deepEqual(plannedHarborIrradianceVertices,{0:counts[3]});
 const photoControl=JSON.parse(execFileSync(cli,photoInputs));
 const {plannedHarborPhotoVertices,...samePhoto}=JSON.parse(execFileSync(cli,[...photoInputs,...mirrorPhoto]));
 assert.deepEqual(samePhoto,photoControl);assert.deepEqual(plannedHarborPhotoVertices,{0:counts[3]});
 const solarControl=JSON.parse(execFileSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey]));
 const {plannedHarborSolarVertices,...sameSolar}=JSON.parse(execFileSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey,...mirrorSolar]));
 assert.deepEqual(sameSolar,solarControl);assert.deepEqual(plannedHarborSolarVertices,{0:counts[3]});
 const mirrorCloudControl=[...photoInputs,...mirrorPhoto,...mirrorSurvey,...mirrorSolar,...volumeKey];
 const {plannedHarborCloudVertices,...sameHarborCloud}=JSON.parse(execFileSync(cli,[...mirrorCloudControl,...mirrorCloud]));
 assert.deepEqual(sameHarborCloud,JSON.parse(execFileSync(cli,mirrorCloudControl)));
 assert.deepEqual(plannedHarborCloudVertices,{0:counts[3]});
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey,...mirrorSolar,...mirrorCloud]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSurvey,...volumeKey,...mirrorCloud]).status,0);
 const mirrorHazeControl=[...photoInputs,...mirrorPhoto,...cityOption];
 const {plannedHarborAerialVertices,...sameHarborHaze}=JSON.parse(execFileSync(cli,[...mirrorHazeControl,...mirrorAerial]));
 assert.deepEqual(sameHarborHaze,JSON.parse(execFileSync(cli,mirrorHazeControl)));
 assert.deepEqual(plannedHarborAerialVertices,{0:counts[3]});
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorAerial]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...cityOption,...mirrorAerial]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorPhoto,...mirrorSolar]).status,0);
 assert.notEqual(spawnSync(cli,[...photoInputs,...mirrorSurvey,...mirrorSolar]).status,0);
 assert.notEqual(spawnSync(cli,[...mirrorInputs,...mirrorLight,...mirrorPhoto]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...wetGate,...mirrorLight]).status,0);
 rgba[4]=0;rgba[4*107]=0;rgba[4*107+1]=0;writeFileSync(syntheticMask,rgba);
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...wetGate]).status,0);
 const {plannedCityAerialVertices,...cityResult}=JSON.parse(execFileSync(cli,[...cityArgs,...cityOption]));
 assert.deepEqual(cityResult,cityControl);
 assert.deepEqual(plannedCityAerialVertices,{0:counts[3]});
 const light=['--director-ground-light','original-browser'],cityLight=['--director-city-irradiance','original-browser'];
 const lightControl=JSON.parse(execFileSync(cli,[...cityArgs,...light]));
 const {plannedCityIrradianceVertices,...sameLight}=JSON.parse(execFileSync(cli,[...cityArgs,...light,...cityLight]));
 assert.deepEqual(sameLight,lightControl);assert.deepEqual(plannedCityIrradianceVertices,{0:counts[3]});
 assert.notEqual(spawnSync(cli,[...cityArgs,...cityLight]).status,0);
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...light,...cityLight]).status,0);
 const roof=['--director-city-roof-photo','original-browser'];
 const {plannedCityRoofVertices,...withoutRoof}=JSON.parse(execFileSync(cli,[...cityArgs,...roof]));
 assert.deepEqual(withoutRoof,cityControl);assert.deepEqual(plannedCityRoofVertices,{0:counts[3]});
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...roof]).status,0);
 const curvature=['--director-city-curvature','original-browser'];
 const {plannedCityCurvatureVertices,...curvedControl}=JSON.parse(execFileSync(cli,[...cityArgs,...curvature]));
 assert.deepEqual(curvedControl,cityControl);
 assert.deepEqual(plannedCityCurvatureVertices,{0:counts[3]});
 const street=['--director-city-street-reflection','original-browser'];
 const beforeStreet=JSON.parse(execFileSync(cli,[...cityArgs,...curvature,...roof,...light,...cityLight]));
 const {plannedCityStreetVertices,...sameStreet}=JSON.parse(execFileSync(cli,[...cityArgs,...curvature,...roof,...light,...cityLight,...street]));
 assert.deepEqual(sameStreet,beforeStreet);assert.deepEqual(plannedCityStreetVertices,{0:counts[3]});
 assert.notEqual(spawnSync(cli,[...cityArgs,...curvature,...light,...cityLight,...street]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...roof,...light,...cityLight,...street]).status,0);
 const denseItem=tag=>field(2,concat(number(3,3),field(2,[0,tag]),field(4,ring)));
 const denseTile=field(3,concat(field(1,'building'),number(5,256),number(15,2),field(3,'render_height'),
   field(4,field(1,'60')),field(4,field(1,'210')),...Array.from({length:1100},()=>denseItem(0)),denseItem(1)));
 writeFileSync(syntheticBuilding,denseTile);
 const denseArgs=[...cityArgs,...curvature];
 const denseControl=JSON.parse(execFileSync(cli,denseArgs));
 const {plannedCityPriority:densePriority,plannedCityCurvatureVertices:rankedCurved,...denseSame}=JSON.parse(execFileSync(cli,[...denseArgs,...priority]));
 const {plannedCityCurvatureVertices:priorCurved,...oldDense}=denseControl;
 assert.deepEqual(oldDense,denseSame);
 assert.deepEqual(priorCurved,{0:33030});assert.deepEqual(rankedCurved,{0:33000});
 assert.deepEqual(densePriority,{0:{vertices:33000,indexedVertices:22000,tiles:1,truncatedTiles:1,firstHeight:210,lastHeight:60}});
 writeFileSync(syntheticBuilding,building);
 const roofPlant=['--director-city-roof-plant','original-browser'];
 const plantBase=[...cityArgs,...priority,'--director-city-ground','original-browser','--director-city-shrink','original-browser'];
 const plantFeature=(r,tag)=>field(2,concat(number(1,1),number(3,3),field(2,[0,tag]),field(4,r)));
 const roofTile=(features)=>field(3,concat(field(1,'building'),number(5,256),number(15,2),field(3,'render_height'),
   field(4,field(1,'60')),field(4,field(1,'210')),...features));
 const smallRing=concat(...[9,64,64,26,2,0,0,2,1,0,15].map(varint));
 writeFileSync(syntheticBuilding,roofTile([plantFeature(ring,0)]));
 const roofBase=JSON.parse(execFileSync(cli,plantBase));
 assert.equal(roofBase.plannedPackedCityGround[0].vertices,30);
 const planted=JSON.parse(execFileSync(cli,[...plantBase,...curvature,...roofPlant]));
 const plantedProof=planted.plannedCityRoofPlant[0];
 assert.equal(plantedProof.candidates,1);assert.equal(plantedProof.roofs,1);assert.equal(plantedProof.vertices,120);
 const originalSeed=(Math.imul(1,0x9e3779b1)>>>0)/0x100000000;
 assert(Math.abs(plantedProof.restYRange[0]-59.76)<1e-5 && Math.abs(plantedProof.restYRange[1]-(62.4+originalSeed*2.4))<1e-5);
 assert.deepEqual(planted.plannedCityCurvatureVertices,{0:150});
 assert.equal(planted.plannedPackedCityGround[0].vertices,150);
 assert.notEqual(spawnSync(cli,[...cityArgs,...priority,...roofPlant]).status,0);
 writeFileSync(syntheticBuilding,roofTile([...Array(42).fill(plantFeature(smallRing,1)),plantFeature(ring,0)]));
 const noSlot=JSON.parse(execFileSync(cli,[...plantBase,...roofPlant]));
 assert.deepEqual(noSlot.plannedCityRoofPlant[0],{candidates:42,roofs:0,vertices:0,restYRange:[]});
 assert.equal(noSlot.plannedCityPriority[0].vertices,1290);
 writeFileSync(syntheticBuilding,building);
 const landmarks=['--director-city-manhattan','original-browser'];
 assert.notEqual(spawnSync(cli,[...cityArgs,...landmarks]).status,0);
 const mapSide=16384,west=-73.985671,latitude=40.748421;
 const Lx=(west+180)/360,Ly=(1-Math.asinh(Math.tan(latitude*Math.PI/180))/Math.PI)*.5;
 const tileX=Math.floor(Lx*mapSide),tileY=Math.floor(Ly*mapSide),empireKey='14/'+tileX+'/'+tileY;
 const scaleAtTile=40_075_016.68557849*Math.cos(Math.atan(Math.sinh(Math.PI*(1-2*tileY/mapSide))));
 const extent=4096,metres=sites.city.find(t=>t.key===empireKey).meters;
 const px=Math.round((Lx-tileX/mapSide)*scaleAtTile/metres*extent),pz=Math.round((Ly-tileY/mapSide)*scaleAtTile/metres*extent);
 assert(px>20&&px<extent-20&&pz>20&&pz<extent-20);
 const under=concat(...[9,2*(px-12),2*(pz-12),26,48,0,0,48,47,0,15].map(varint));
 const overlapping=field(3,concat(field(1,'building'),number(5,extent),number(15,2),
     field(2,concat(number(3,3),field(2,[0,0]),field(4,under))),field(3,'render_height'),field(4,field(1,'60'))));
 for(const item of sites.city)writeFileSync(join(cityAux,'city',item.key+'.pbf'),item.key===empireKey?overlapping:empty);
 const noModels=JSON.parse(execFileSync(cli,[...plantBase,...curvature]));
 assert.deepEqual(noModels.plannedCityCurvatureVertices,{0:30});assert.equal(noModels.plannedCityManhattan,undefined);
 const authoredManhattan=JSON.parse(execFileSync(cli,[...plantBase,...curvature,...landmarks]));
 assert.deepEqual(authoredManhattan.plannedCityManhattan[0].verticesBySite,{empire:10668,oneWorld:564});
 assert.equal(authoredManhattan.plannedCityManhattan[0].excludedFootprints,1);
 assert.equal(authoredManhattan.plannedCityPriority[0].indexedVertices,0);
 assert.deepEqual(authoredManhattan.plannedCityCurvatureVertices,{0:11232});
 assert.equal(authoredManhattan.plannedPackedCityGround[0].vertices,11232);
 const brooklyn=['--director-city-brooklyn','original-browser'];
 assert.notEqual(spawnSync(cli,[...cityArgs,...brooklyn]).status,0);
 const bridge=JSON.parse(execFileSync(cli,[...plantBase,...curvature,...brooklyn]));
 const brooklynProof=bridge.plannedCoveredBrooklyn[0];
 assert.deepEqual([brooklynProof.vertices,brooklynProof.seaLevelVertices,brooklynProof.beacons],[50544,48672,1872]);
 assert.equal(brooklynProof.restYRange[0],-5);
 assert(Math.abs(brooklynProof.restYRange[1]-82.4)<1e-4);
 assert.deepEqual(bridge.plannedCityCurvatureVertices,{0:50574});
 const bridgeFamily=['--director-city-bridges','original-browser'];
 assert.notEqual(spawnSync(cli,[...cityArgs,...bridgeFamily]).status,0);
 const bothBridge=JSON.parse(execFileSync(cli,[...plantBase,...curvature,...brooklyn,...bridgeFamily]));
 const {plannedCoveredBridges,...sameBridge}=bothBridge;
 assert.deepEqual(plannedCoveredBridges,{0:{brooklyn:brooklynProof}});
 assert.deepEqual(sameBridge,bridge);
 assert.deepEqual(noModels.plannedCityCurvatureVertices,{0:30});
 const customTower=['--director-city-manhattan-material','original-browser'];
 const exactTower=[...plantBase,...curvature,...landmarks,'--director-ground-light','original-browser',
   '--director-city-irradiance','original-browser','--director-city-roof-photo','original-browser','--director-city-street-reflection','original-browser'];
 const authoredTintControl=JSON.parse(execFileSync(cli,exactTower));
 const {plannedCityManhattanMaterials,...unchangedTint}=JSON.parse(execFileSync(cli,[...exactTower,...customTower]));
 assert.deepEqual(plannedCityManhattanMaterials,{0:11232});
 assert.deepEqual(unchangedTint,authoredTintControl);
 assert.notEqual(spawnSync(cli,[...plantBase,...curvature,...landmarks,...customTower]).status,0);
 const landmarkArgument=exactTower.indexOf(landmarks[0]);
 assert(landmarkArgument>=0);
 const noLandmark=[...exactTower.slice(0,landmarkArgument),...exactTower.slice(landmarkArgument+2)];
 assert.notEqual(spawnSync(cli,[...noLandmark,...customTower]).status,0);
 writeFileSync(join(cityAux,'city',empireKey+'.pbf'),empty);
 writeFileSync(syntheticBuilding,building);
 const curvedHaze=JSON.parse(execFileSync(cli,[...cityArgs,...cityOption,...curvature]));
 assert.deepEqual(curvedHaze.plannedCityAerialVertices,curvedHaze.plannedCityCurvatureVertices);
 const shadowFocus=['--director-city-shadow-focus','original-browser'];
 const {plannedCityShadowFocus,...beforeFocus}=JSON.parse(execFileSync(cli,[...cityArgs,...shadowFocus]));
 assert.deepEqual(beforeFocus,cityControl);
 const exact=plannedCityShadowFocus[0];
 assert.equal(exact[0],cityFocus[0]);assert.equal(exact[2],cityFocus[1]);
 assert(Math.abs(exact[1]-expectedFocusElevation)<1e-10);
 const focusedCurvature=JSON.parse(execFileSync(cli,[...cityArgs,...curvature,...shadowFocus]));
 assert.deepEqual(focusedCurvature.plannedCityShadowFocus,plannedCityShadowFocus);
 assert.deepEqual(focusedCurvature.plannedCityCurvatureVertices,plannedCityCurvatureVertices);
 const cityGround=['--director-city-ground','original-browser'];
 const {plannedPackedCityGround,...beforeGround}=JSON.parse(execFileSync(cli,[...cityArgs,...cityGround]));
 assert.deepEqual(beforeGround,cityControl);
 assert.equal(plannedPackedCityGround[0].vertices,counts[3]);
 assert.equal(plannedPackedCityGround[0].changedVertices,counts[3]);
 assert(plannedPackedCityGround[0].groundRange.every(x=>Math.abs(x-275)<.002));
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...cityGround]).status,0);
 const shadowCadence=['--director-city-shadow-cadence','original-browser'];
 const {plannedCityShadowCadence,...oldCadence}=JSON.parse(execFileSync(cli,[...cityArgs,...curvature,...shadowFocus,...shadowCadence]));
 assert.equal(plannedCityShadowCadence,true);assert.deepEqual(oldCadence,focusedCurvature);
 assert.notEqual(spawnSync(cli,[...cityArgs,...shadowCadence]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...curvature,...shadowCadence]).status,0);
 function linkedCityCut(from,to) {
   mkdirSync(to,{recursive:true});
   for(const ent of readdirSync(from,{withFileTypes:true})) {
     const a=join(from,ent.name),b=join(to,ent.name);
     if(ent.isDirectory())linkedCityCut(a,b);else{assert(ent.isFile());linkSync(a,b);}
   }
 }
 linkedCityCut(cityCut,join(cityRoot,'cut-12'));
 // The single-cut checks below still read cityPlan, so do not overwrite it.
 const secondPlan=join(dir,'city-multicut.json');
 const secondArgs=cue=>{
   writeFileSync(secondPlan,JSON.stringify({...cityRecipe,duration:2,cues:[...cityRecipe.cues,cue]}));
   return ['--showcase-director-preflight',secondPlan,atlas,'24',cityRoot,...cityBaseOptions,...curvature,...shadowFocus];
 };
 const same=secondArgs({at:.5,shot:2,spanMeters:span});
 assert.equal(JSON.parse(execFileSync(cli,same)).poses.length,48);
 const unsettled=spawnSync(cli,[...same,...shadowCadence],{encoding:'utf8'});
 assert.equal(unsettled.status,1);assert.match(unsettled.stderr,/geographic reset/);assert.equal(unsettled.stdout,'');
 const relocated=secondArgs({at:.5,call:'teleportToLocation',args:[publicCity],spanMeters:span});
 const validCadence=JSON.parse(execFileSync(cli,[...relocated,...shadowCadence]));
 assert.equal(validCadence.poses.length,48);assert.equal(validCadence.plannedCityShadowCadence,true);
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...shadowFocus]).status,0);
 writeFileSync(syntheticBuilding,empty);
 const outer=join(cityAux,'city',sites.city.at(-1).key+'.pbf');
 assert.notEqual(outer,syntheticBuilding);
 writeFileSync(outer,building);
 const beforeShrink=JSON.parse(execFileSync(cli,cityArgs));
 const shrink=['--director-city-shrink','original-browser'];
 const {plannedShrunkCityVertices,plannedCityRestY,...noShrink}=JSON.parse(execFileSync(cli,[...cityArgs,...shrink]));
 assert.deepEqual(noShrink,beforeShrink);
 assert.deepEqual(plannedShrunkCityVertices,{0:counts[3]});
 assert.deepEqual(plannedCityRestY,{0:[-13,60]});
 writeFileSync(outer,empty);
 assert.notEqual(spawnSync(cli,[...cityArgs,...shrink]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...shadowFocus]).status,0);
 console.log(`Exact locked city solar-atlas focus on 4 full-detail coastline taps: original elevation ${expectedFocusElevation.toFixed(6)} m, matching native plan; original control unchanged.`);
 assert.notEqual(spawnSync(cli,[...cityArgs,...cityOption]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...light,...cityLight]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...roof]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...curvature,...roof,...light,...cityLight,...street]).status,0);
 assert.notEqual(spawnSync(cli,[...cityArgs,...curvature]).status,0);
 assert.notEqual(spawnSync(cli,[...preflight,...cityBaseOptions,...curvature]).status,0);
 assert.equal(startup,named);

 const limit=make({...pacific,cues:[pacific.cues[0],{at:0,call:'setTimeOfDay',args:[-4,238]}]});
 assert.equal(limit,named);
 assert.equal(JSON.parse(execFileSync(cli,cloudShadowPreflight)).plannedDaylightCloudShadow,true);
 const night=make({...pacific,cues:[pacific.cues[0],{at:0,call:'setTimeOfDay',args:[-4.25,238]}]});
 assert.equal(night,named);
 const deniedShadow=spawnSync(cli,cloudShadowPreflight,{encoding:'utf8'});
 assert.notEqual(deniedShadow.status,0);assert.match(deniedShadow.stderr,/sun elevation at or above -4/);
 const normalNight=JSON.parse(execFileSync(cli,[...preflight,'--director-cloud-phase','original-browser']));
 assert.deepEqual(normalNight.sun,[-4.25,238]);
 const lunarOptions=['--director-cloud-shadow','original-browser',...cloudShadowOpts.slice(2)];
 const lunar=JSON.parse(execFileSync(cli,[...preflight,...lunarOptions]));
 assert.equal(lunar.plannedLunarCloudKey,true);assert.equal(lunar.plannedDaylightCloudShadow,undefined);
 const {plannedLunarCloudKey,...lunarControl}=lunar;assert.deepEqual(lunarControl,normalNight);
 assert.notEqual(spawnSync(cli,[...preflight,...lunarOptions.slice(0,4)]).status,0);
 // Genuine stock Yellowstone pose and thermal site's bounds; all tiles
 // themselves are explicit synthetic test inputs, never a rendered claim.
 const basin=JSON.parse(readFileSync('examples/yellowstone.json'));
 const {lat:basinLat,lon:basinLon,target}=lookup.get('yellowstone-spring').launch;
 const basinSpan=basin.cues.find(c=>c.call==='overfly').spanMeters;
 const basinFile=make(basin),basinArchive=join(dir,'basin'),offBasinArchive=join(dir,'off-basin');
 makeArchive(basinArchive,basinLat,basinLon,basinSpan,[target.x,target.z]);
 makeArchive(offBasinArchive,basinLat,basinLon,basinSpan,[target.x+2200,target.z]);
 const thermalFlag=['--director-thermal-basin','original-browser'];
 const thermalPrerequisites=[...lunarOptions,...terrainSunOptions,...groundOptions];
 const basinArgs=['--showcase-director-preflight',basinFile,atlas,'24',basinArchive,...thermalPrerequisites];
 const basinControl=JSON.parse(execFileSync(cli,basinArgs));
 const {plannedThermalBasinCuts,...thermalControl}=JSON.parse(execFileSync(cli,[...basinArgs,...thermalFlag]));
 assert.equal(thermalControl.destination,'yellowstone-spring');
 assert.deepEqual(plannedThermalBasinCuts,[0]);
 assert.deepEqual(thermalControl,basinControl);
 assert.notEqual(spawnSync(cli,['--showcase-director-preflight',basinFile,atlas,'24',offBasinArchive,
    ...thermalPrerequisites,...thermalFlag]).status,0);
 assert.notEqual(spawnSync(cli,[...preflight,...thermalPrerequisites,...thermalFlag]).status,0);
 // The opt-in does not silently invent blackout tiles on an unmapped export.
 assert.notEqual(spawnSync(cli,[...preflight,'--director-spectral-water','original-browser',
    '--video-raster','original-ultra','--director-cloud-phase','original-browser']).status,0);
 assert.notEqual(spawnSync(cli,[...preflight,'--director-night-lights','original-browser',
    '--video-raster','original-ultra','--director-cloud-phase','original-browser']).status,0);

 const poseFile=make({duration:1,initialShot:1,cues:[
    {at:0,call:'setTargetAltitude',args:[8450]},
    {at:0,call:'teleportToLocation',args:[{label:'Public fixture',lat:ocean.lat,lon:ocean.lon}],spanMeters:span}
 ]});
 const directArgs=['--showcase-director-preflight',poseFile,atlas,'24',archive,'--director-cloud-phase','original-browser'];
 const direct=JSON.parse(execFileSync(cli,directArgs));
 assert.equal(direct.destination,'coordinate');assert.equal(direct.preparedCloudFrames,24);
 assert.equal(direct.poses[0].controls.selectedAltitude,8000);
 // The first published pose follows eight fixed warmups and one stock
 // weather/turbulence step. Validate its circular bearing, not a frozen spawn.
 const bearing=(got,expected)=>assert(Math.abs((got-expected+540)%360-180)<0.025,
   `warm first-frame bearing ${got} not near requested ${expected}`);
 bearing(direct.poses[0].heading,335);
 assert(Math.abs(direct.poses[0].position[1]-8000)<1);
 const explicit=make({duration:1,initialShot:1,cues:[
    {at:0,call:'teleportToLocation',
     args:[{label:'Public fixture',lat:ocean.lat,lon:ocean.lon,headingDeg:-65,recommendedAltM:9260}],spanMeters:span}
 ]});
 const pose=JSON.parse(execFileSync(cli,['--showcase-director-preflight',explicit,atlas,'24',archive])).poses[0];
 assert.equal(pose.controls.selectedAltitude,9000);
 bearing(pose.heading,295);
 assert(Math.abs(pose.position[1]-9000)<1);
 const after=make({duration:1,initialShot:1,cues:[
    {at:0,call:'teleportToLocation',args:[{label:'Public fixture',lat:ocean.lat,lon:ocean.lon}],spanMeters:span},
    {at:0,call:'setTargetAltitude',args:[8450]}
 ]});
 const post=JSON.parse(execFileSync(cli,['--showcase-director-preflight',after,atlas,'24',archive])).poses[0];
 assert.equal(post.controls.selectedAltitude,8000);
 assert(Math.abs(post.position[1]-7000)<7,'Later altitude cue must not change the earlier native spawn');
 const bodyPlan=make({duration:1,initialShot:1,cues:[
    pacific.cues[0],{at:0,call:'setWeather',args:['imc-storm']},
    {at:.5,call:'setWeather',args:['sky-clear']}
 ]});
 const imcArgs=['--showcase-director-preflight',bodyPlan,atlas,'24',archive];
 const dry=JSON.parse(execFileSync(cli,imcArgs));
 const wet=JSON.parse(execFileSync(cli,[...imcArgs,'--director-cloud-phase','original-browser']));
 assert.deepEqual(wet.poses.map(p=>p.controls.originalBodyCloud),[...Array(12).fill(.96),...Array(12).fill(0)]);
 assert(dry.poses.every(p=>p.controls.originalBodyCloud===undefined));
 assert.notDeepEqual(wet.poses[0].position,dry.poses[0].position,'Body sample must drive first precomputed native flight step');
 rmSync(last);assert.notEqual(spawnSync(cli,preflight).status,0);assert.notEqual(spawnSync(cli,directArgs).status,0);
 const resetPlan=make({duration:1,initialShot:2,cues:[
   ...resetCase.cues.filter(c=>c.at===0&&c.call!=='setRegion'),
   {at:0,call:'setAircraft',args:['a350-1000']},
   {at:0,call:'reset',spanMeters:span}
 ]});
 const alpineArchive=join(dir,'alpine'),alpineLast=makeArchive(alpineArchive,46.58,7.98);
 const resetArgs=['--showcase-director-preflight',resetPlan,atlas,'24',alpineArchive,'--director-cloud-phase','original-browser'];
 const alpine=JSON.parse(execFileSync(cli,resetArgs)),p=alpine.poses[0];
 assert.equal(alpine.destination,'jungfrau-swiss-alps');assert.equal(alpine.aircraft,'a350-1000');
 assert.equal(alpine.weather,'golden-cumulus');assert.deepEqual(alpine.sun,[12,318]);
 assert.deepEqual(alpine.subject,[-1320,4158,4820,42]);assert.equal(alpine.shot,1);
 assert.equal(alpine.preparedCloudFrames,24);
 assert.equal(p.controls.selectedAltitude,7000);assert.equal(p.controls.flaps,0);assert.equal(p.controls.actualFlaps,0);
 assert.equal(p.controls.autopilot,true);
 assert(Math.hypot(p.position[0]-4200,p.position[2]-1800)<60&&p.position[2]<1800);
 assert(Math.abs(p.position[1]-7000)<1,'Reset returns to the safe selected regional altitude');
 rmSync(alpineLast);assert.notEqual(spawnSync(cli,resetArgs).status,0);
 const bora=lookup.get('bora-bora').launch;
 const automaticPlan=make({duration:1,initialShot:1,cues:[
   {at:0,call:'overfly',args:['bora-bora',7],spanMeters:span}
 ]});
 const boraArchive=join(dir,'automatic-bora'),boraLast=makeArchive(boraArchive,bora.lat,bora.lon);
 const autoArgs=['--showcase-director-preflight',automaticPlan,atlas,'24',boraArchive];
 const legacy=JSON.parse(execFileSync(cli,autoArgs)),bound=JSON.parse(execFileSync(cli,[...autoArgs,'--director-cloud-phase','original-browser']));
 assert.equal(legacy.weather,'golden-cumulus');assert.deepEqual(legacy.sun,[12,318]);
 assert.equal(bound.weather,'clear-alpine');assert.deepEqual(bound.sun,[34,225]);assert.equal(bound.preparedCloudFrames,24);
 assert.deepEqual(bound.subject,legacy.subject);assert.deepEqual(bound.verifiedTiles,legacy.verifiedTiles);
 const landClimateArgs=['--director-land-climate','original-browser','--video-raster','original-ultra'];
 const landClimate=JSON.parse(execFileSync(cli,[...autoArgs,'--director-cloud-phase','original-browser',...landClimateArgs]));
 assert.equal(landClimate.plannedGeographicLandClimate,true);
 const {plannedGeographicLandClimate,...landControl}=landClimate;
 assert.deepEqual(landControl,bound);
 assert.notEqual(spawnSync(cli,[...autoArgs,...landClimateArgs]).status,0);
 assert.notDeepEqual(bound.poses[0].position,legacy.poses[0].position,'Bound weather reaches the flight solver too');
 rmSync(boraLast);assert.notEqual(spawnSync(cli,[...autoArgs,'--director-cloud-phase','original-browser']).status,0);
 const autoPlan=make(automatic);
 assert.notEqual(spawnSync(cli,['--showcase-director-plan',autoPlan,'24']).status,0,'Legacy cannot silently ignore new authored controls');
 const bad=[
  {duration:1,initialShot:1,cues:[{at:0,call:'reset'},{at:0,call:'setRegion',args:['open-ocean']}]},

  {duration:2,initialShot:1,cues:[{at:0,call:'setRegion',args:['unknown-region'],spanMeters:12000}]},
  {...authored,cues:authored.cues.filter(c=>c.at!==0)},
  {...authored,cues:[authored.cues[0],{at:0,call:'overfly',args:['yellowstone-spring',7]},...authored.cues.slice(1)]},
  {...coordinates,cues:[coordinates.cues[0],{at:0,call:'setRegion',args:['swiss-alps']},...coordinates.cues.slice(1)]}
 ];
 for(const p of bad){const r=spawnSync(cli,arg(make(p),60));assert.notEqual(r.status,0);assert.equal(r.stdout.length,0);}
 console.log(`${frames} picture and ${warmups} fixed warmup weather ticks vs pinned browser; ${reset} geographic resets, ${auto}/${manual} automatic/manual settles, 5 refusals; max delta ${max} m. ${probes} pre-flight cloud column samples, max top delta ${cloudTop} m. ${renderedTopInputs} source column-height and phase comparisons including predicted draw inputs, maximum top delta ${maxTopInput} m. 15 independent solar/same-shot history invalidations. ${cameraEvents} pre-draw camera events, including ${unbound} unbound pre-origin settles intentionally not sampled. Portable only, not GPU evidence.`);
} finally {rmSync(dir,{recursive:true,force:true});}
