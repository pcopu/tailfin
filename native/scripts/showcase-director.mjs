import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,linkSync,openSync,closeSync,ftruncateSync,truncateSync,rmSync} from 'node:fs';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const profile=read('scripts/record-showcase/profiles.mjs');
const source=profile.slice(profile.indexOf('export const SCENE_PRESETS'),profile.indexOf('export function buildPlan'))+
 profile.slice(profile.indexOf('export function compilePlanTracks'));
const {preset,compile}=new Function(source.replaceAll('export ','')+';return {preset:SCENE_PRESETS.tailfin,compile:compilePlanTracks};')();
const browser=read('scripts/record-showcase/browser-recorder.mjs');
const original=browser.slice(browser.indexOf('export async function applyFrameDirector('));
const apply=new Function('serializeArg',original.replace('export ','')+';return applyFrameDirector;')(JSON.stringify);
const exe='native/.build/debug/TailfinMetal',dir=mkdtempSync(join(tmpdir(),'tailfin-stock-director-'));
const plan=join(dir,'tailfin.json');writeFileSync(plan,JSON.stringify(preset));
try {
 const captures=[];
 for (const [fps,frames] of [[24,360],[60,900],[120,1800]]){
  const tracks=compile(preset,fps);
  const result=JSON.parse(execFileSync(exe,['--showcase-director-plan',plan,String(fps)],{maxBuffer:4*1024*1024}));
  assert.equal(result.length,frames);
  let shot=1,weather='golden-cumulus',location='jungfrau-swiss-alps',coverage=.51,heading=[12,318],elapsed=12/fps;
  for(let f=0;f<frames;f++){
   const order=[],browser={
    async eval(code){
     const op=code.match(/call\(['"]([^'"]+)['"]/)[1];order.push(op);
     const args=JSON.parse('['+code.slice(code.indexOf(',')+1,-1)+']');
     if(op==='setShot')shot=args[0];
     if(op==='overfly'){location=args[0];shot=args[1];}
     if(op==='setWeather')weather=args[0];
     if(op==='setCloudCoverage')coverage=Math.max(.05,Math.min(.95,args[0]));
     if(op==='setTimeOfDay')heading=args;
    }, async send(){throw Error('Stock fixture has no pointer tracks');}};
   await apply(browser,{frame:f,...tracks,centerX:0,centerY:0});
   const cues=tracks.instantByFrame.get(f)??[],cut=f===0||cues.some(c=>c.shot!==undefined||c.spanMeters!==undefined||['overfly','teleportToLocation','setRegion','setAircraft','reset'].includes(c.call));
   const span=cut?(cues.find(c=>c.spanMeters!==undefined)?.spanMeters??24000):undefined;
   elapsed+=(cut?8/60:0)+1/fps;
   const row=result[f];assert.deepEqual(row.actions,order);assert.equal(row.shot,shot);assert.equal(row.weather,weather);
   assert.equal(row.location,location);assert.equal(row.coverage,coverage);assert.deepEqual(row.heading,heading);
   assert.equal(row.cut,cut);assert.equal(row.span,span);assert.equal(row.warmup,cut?8:0);assert.equal(row.sample,f);
   assert(Math.abs(row.elapsed-elapsed)<1e-10);
   if(fps===24&&cut)captures.push(row);
  }
 }
 const atlas=join(dir,'catalog.json');
 execFileSync(process.execPath,['native/scripts/export-local-atlas.mjs','en',atlas]);
 const catalog=JSON.parse(readFileSync(atlas)),center=[0,0];
 let last,lastMask;
 const mask=join(dir,'synthetic-mask.rgba'),rgba=Buffer.alloc(1024*1024*4);
 for(let i=3;i<rgba.length;i+=4)rgba[i]=16;
 writeFileSync(mask,rgba);
 function sparse(file,bytes){const fd=openSync(file,'wx');try{ftruncateSync(fd,bytes);}finally{closeSync(fd);}}
 for(const cut of captures){
  const place=catalog.destinations.find(d=>d.id===cut.location);
  const {lat,lon}=cut.location==='lofoten-islands'?place.launch:place;
  const archive=join(dir,'stock','cut-'+cut.index);mkdirSync(archive,{recursive:true});
  const pack=JSON.parse(execFileSync(exe,['--plan-capture-archive',String(lat),String(lon),String(cut.span),'0','0','0','0','0','0']));
  writeFileSync(join(archive,'capture.json'),JSON.stringify({far:center,mid:center,focus:center,cityFocus:center}));
  const assets=JSON.parse(execFileSync(exe,['--plan-capture-ancillary',String(lat),String(lon),'0','0','0','0','12000','.4']));
  const aux=join(archive,'ancillary');mkdirSync(aux);
  writeFileSync(join(aux,'surface-index.json'),JSON.stringify({transportation:Object.fromEntries(assets.surface.map(x=>[x.key,0]))}));
  for(const slot of assets.surface){
   const [z,x,y]=slot.key.split('/'),folder=join(aux,'surface',z,x);
   mkdirSync(folder,{recursive:true});lastMask=join(folder,y+'.rgba');linkSync(mask,lastMask);
  }
  mkdirSync(join(archive,'atlases'));
  for(const [i,name] of pack.files.entries()){
   const n=[2048,1024,4096,1024,4096,1536][i];last=join(archive,'atlases',name);sparse(last,n*n*4);
  }
  for(const [layer,tiles] of [['elevation',pack.elevation],['imagery',pack.imagery]])for(const [z,x,y] of tiles){
   const parent=join(archive,'tiles',layer,String(z));mkdirSync(parent,{recursive:true});sparse(join(parent,x+'-'+y+'.rgb'),256*256*3);
  }
 }
 writeFileSync(join(dir,'stock','ancillary-index.json'),'{"version":1}');
 const cmd=['--showcase-director-preflight',plan,atlas,'24',join(dir,'stock')];
 const prepared=JSON.parse(execFileSync(exe,cmd,{maxBuffer:2*1024*1024}));
 assert.equal(prepared.poses.length,360);assert.equal(prepared.poses.at(-1).time,15);
 assert.equal(Object.keys(prepared.verifiedAncillary).length,6);
 assert(Object.values(prepared.verifiedAncillary).every(r=>r[0]===9&&r[1]===0&&r[2]===0));
 const phase=JSON.parse(execFileSync(exe,[...cmd,'--director-cloud-phase','original-browser'],{maxBuffer:2*1024*1024}));
 const bumpOptions=['--director-geometric-bump','original-browser','--video-raster','original-ultra',
   '--director-cloud-phase','original-browser'];
 const {plannedPackedGeometricBump,...geometricControl}=JSON.parse(execFileSync(exe,[...cmd,...bumpOptions],{maxBuffer:2*1024*1024}));
 assert.equal(plannedPackedGeometricBump,true);assert.deepEqual(geometricControl,phase);
 assert.equal(phase.preparedCloudFrames,360);
 const mappedMoonPlan=join(dir,'mapped-moon.json');
 writeFileSync(mappedMoonPlan,JSON.stringify({...preset,cues:[...preset.cues,
   {at:12.4,call:'setTimeOfDay',args:[-12,120]},
   {at:12.4,call:'setWeather',args:['golden-cumulus']},
   {at:12.4,call:'setCloudCoverage',args:[.6]}]}));
 const lastCut=captures.at(-1),moonPlace=catalog.destinations.find(d=>d.id===lastCut.location).launch;
 const nightPlan=JSON.parse(execFileSync(exe,['--plan-capture-ancillary',String(moonPlace.lat),String(moonPlace.lon),
   '0','0','0','0','12000',String(Math.sin(-12*Math.PI/180))]));
 assert.equal(nightPlan.night.length,9);
 let lastNight;
 for(const tile of nightPlan.night){
   const [z,x,y]=tile.key.split('/'),folder=join(dir,'stock','cut-'+lastCut.index,'ancillary','night',z,x);
   mkdirSync(folder,{recursive:true});lastNight=join(folder,y+'.alpha');
   writeFileSync(lastNight,Buffer.alloc(256*256,tile.layer+1),{flag:'wx'});
 }
 const mappedMoonCmd=[cmd[0],mappedMoonPlan,...cmd.slice(2),'--director-cloud-phase','original-browser',
   '--video-raster','original-ultra','--director-cloud-shadow','original-browser'];
 const mappedMoon=JSON.parse(execFileSync(exe,mappedMoonCmd,{maxBuffer:2*1024*1024}));
 assert.equal(mappedMoon.plannedLunarCloudKey,true);assert.equal(mappedMoon.plannedMappedLunarReflection,true);
 assert.deepEqual(mappedMoon.verifiedAncillary,{...prepared.verifiedAncillary,[lastCut.index]:[9,0,9]});
 assert.equal(mappedMoon.poses.length,prepared.poses.length);
 const originalNight=readFileSync(lastNight);
 try {
   truncateSync(lastNight,256*256-1);
   assert.throws(()=>execFileSync(exe,mappedMoonCmd,{stdio:'pipe'}),'incomplete lunar ancillary archive must refuse');
 } finally {writeFileSync(lastNight,originalNight);}
 // The same indexed capture cut must hold its mosaic through dusk or dawn.
 // The default retains the previous strict per-frame behavior.
 const spectralOptions=['--director-spectral-water','original-browser','--video-raster','original-ultra',
   '--director-cloud-phase','original-browser'];
 const {plannedPackedSpectralWater,...spectralControl}=JSON.parse(execFileSync(exe,[...cmd,...spectralOptions],{maxBuffer:2*1024*1024}));
 assert.equal(plannedPackedSpectralWater,true);assert.deepEqual(spectralControl,phase);
 const nightSwitch=['--director-night-lights','original-browser'];
 const nightPhase=['--director-cloud-phase','original-browser','--video-raster','original-ultra'];
 const originalNightOptions=[...nightPhase,...nightSwitch];
 const daylightOnly=JSON.parse(execFileSync(exe,[...cmd,...originalNightOptions],{maxBuffer:2*1024*1024}));
 assert.deepEqual(daylightOnly.plannedMappedNightCuts,[]);
 assert.deepEqual(daylightOnly.verifiedAncillary,prepared.verifiedAncillary);
 const crossing=join(dir,'mapped-night-crossing.json');
 for (const [start,end] of [[20,-12],[-12,20]]) {
   const cues=preset.cues.map(c=>c.at===12.4&&c.call==='setTimeOfDay'?{...c,args:[start,120]}:c);
   writeFileSync(crossing,JSON.stringify({...preset,cues:[...cues,{at:13,call:'setTimeOfDay',args:[end,120]}]}));
   const args=[cmd[0],crossing,...cmd.slice(2)];
   assert.throws(()=>execFileSync(exe,[...args,'--director-cloud-phase','original-browser'],{stdio:'pipe'}));
   const planned=JSON.parse(execFileSync(exe,[...args,...originalNightOptions],{maxBuffer:2*1024*1024}));
   assert.deepEqual(planned.plannedMappedNightCuts,[lastCut.index]);
   assert.deepEqual(planned.verifiedAncillary,{...prepared.verifiedAncillary,[lastCut.index]:[9,0,9]});
   assert.equal(planned.poses.length,prepared.poses.length);
 }
 try {
   truncateSync(lastNight,256*256-1);
   assert.throws(()=>execFileSync(exe,[cmd[0],crossing,...cmd.slice(2),...originalNightOptions],{stdio:'pipe'}));
 } finally {writeFileSync(lastNight,originalNight);}
 const mapMoonPhase=JSON.parse(execFileSync(exe,['--showcase-cloud-phase-plan',mappedMoonPlan,atlas,'24'],
   {maxBuffer:2*1024*1024})).frames.at(-1).conditions;
 assert.deepEqual(mapMoonPhase.sun,[-12,120]);assert.equal(mapMoonPhase.weather,'golden-cumulus');
 assert.equal(mapMoonPhase.coverage,.6);
 const {preparedCloudFrames,poses:inCloudPoses,...sameTake}=phase;
 const {poses:dryPoses,...sameCoverage}=prepared;
 assert.deepEqual(sameTake,sameCoverage,'Atmosphere must leave terrain, raster and ancillary admission unchanged');
 const waveform=JSON.parse(execFileSync(exe,['--showcase-cloud-phase-plan',plan,atlas,'24'],
   {maxBuffer:2*1024*1024})).frames;
 const sourceTracks=compile(preset,24);
 let altered=false,imcPictures=0,changedPictures=0;
 for(const [index,frame] of inCloudPoses.entries()){
   const old=dryPoses[index];
   const cues=sourceTracks.instantByFrame.get(index)??[];
   if(cues.some(c=>['overfly','teleportToLocation','setRegion','reset'].includes(c.call)))altered=false;
   const {originalBodyCloud,...controls}=frame.controls;
   const {position,heading,controls:_,...schedule}=frame;
   const {position:dryPosition,heading:dryHeading,controls:dryControls,...drySchedule}=old;
   assert.deepEqual(schedule,drySchedule);
   assert.deepEqual(controls,dryControls);
   const weather=waveform[index].conditions.weather;
   assert(originalBodyCloud>=0&&originalBodyCloud<=1);
   if(weather==='imc-storm'){assert.equal(originalBodyCloud,.96);imcPictures++;}
   if(weather==='sky-clear'||weather==='golden-cumulus')assert.equal(originalBodyCloud,0);
   if(originalBodyCloud>0)altered=true;
   if(!altered){assert.deepEqual(position,dryPosition);assert.equal(heading,dryHeading);}
   else if(position.some((v,k)=>v!==dryPosition[k]))changedPictures++;
 }
 assert(imcPictures>0&&changedPictures>0,'Cloud control must change actual covered flight during stock IMC');
 // The real browser frame bridge clips the unscaled input, then multiplies.
 // The fixed-wing integrator independently bounds the resulting motion step.
 const viewport=read('src/engine/three/ThreeWebGPUViewport.tsx');
 const bridge=viewport.match(/const safeDt =\s*([^;]+);/)[1];
 const scaled=new Function('dtSeconds','timeScale','return '+bridge.replace('viewportControls.state.timeScale','timeScale'));
 const atmosphere=read('src/simulation/flight-atmosphere.ts');
 const timeBody=atmosphere.match(/export function flightTimeStep\(seconds: number\) \{([^}]+)\}/)[1];
 const snapBody=atmosphere.match(/export function snapTargetAltitudeM\(meters: number\): number \{([^}]+)\}/)[1];
 const evaluate=(name,body)=>new Function(name,'const clamp=(a,b,c)=>Math.min(c,Math.max(b,a)),ALTITUDE_MIN_M=4000,ALTITUDE_MAX_M=12000,ALTITUDE_STEP_M=1000;'+body);
 const motion=evaluate('seconds',timeBody),snap=evaluate('meters',snapBody);
 const originalFlight=read('src/simulation/fixed-wing.ts');
 const flapsMath=originalFlight.match(/flapsActual = (damp\(flapsActual, flapsTarget, [0-9.]+, dt\));/)[1];
 const moveFlaps=new Function('flapsActual','flapsTarget','dt','const damp=(a,b,r,t)=>a+(b-a)*(1-Math.exp(-r*t));return '+flapsMath);
 const cockpit=read('src/camera/camera-rig.ts');
 const lookBody=cockpit.match(/function setCockpitLook\(yawDeg: number, pitchDeg: number\): void \{([^}]+)\}/)[1];
 const look=new Function('yawDeg','pitchDeg','const clamp=(a,b,c)=>Math.min(c,Math.max(b,a)),DEG_TO_RAD=Math.PI/180; let cockpitYawRad,cockpitTargetYawRad,cockpitPitchRad,cockpitTargetPitchRad;'+lookBody+'return {yaw:cockpitYawRad,pitch:cockpitPitchRad,zoom:1};');
 const authored={...preset,cues:[
   {at:0,call:'setAutopilot',args:[false],timeScale:.5},
   {at:0,call:'setFlaps',args:[.75]},
   ...preset.cues,
   {at:0,call:'setTargetAltitude',args:[7260]},
   {at:.85,call:'setFlaps',args:[.55]},
   {at:2.8,call:'setCockpitLook',args:[-200,100],timeScale:7},
   {at:2.8,shot:2},
   {at:3,call:'setCockpitLook',args:[24,-11]},
   {at:3.5,timeScale:1.375},
   {at:5.4,call:'setAutopilot',args:[true]},
   {at:6.2,timeScale:.25},
   {at:7.4,call:'setTargetAltitude',args:[11300],timeScale:1},
   {at:8.5,call:'setFlaps',args:[1]},
   {at:10.25,call:'setCockpitLook',args:[25,-18]},
   {at:11,call:'setAutopilot',args:[false]},
   {at:12.4,timeScale:1.5},
   {at:12.5,call:'setTargetAltitude',args:[8970]},
 ]};
 const authoredPath=join(dir,'controls.json');writeFileSync(authoredPath,JSON.stringify(authored));
 let final;
 for(const fps of [15,24,60,120]){
  const result=JSON.parse(execFileSync(exe,['--showcase-director-plan',authoredPath,String(fps)],{maxBuffer:4*1024*1024}));
  const tracks=compile(authored,fps);
  let tempo=1,elapsed=12/fps,shot=1,autopilot=true,flaps=0,actualFlaps=0,altitude=12000;
  let camera={yaw:0,pitch:0,zoom:1};
  const expected=[],cameraCut=mode=>{
   if(shot!==mode){shot=mode;camera=mode===2?look(0,-4.5):{yaw:0,pitch:0,zoom:1};}
  };
  for(const [frame,row] of result.entries()){
   const order=[];
   await apply({async eval(code){
     const scale=code.match(/setTimeScale\(([^)]+)\)$/);
     if(scale){tempo=Number(scale[1]);order.push('setTimeScale');return;}
     const [_,op]=code.match(/call\(['"]([^'"]+)['"]/);
     const args=JSON.parse('['+code.slice(code.indexOf(',')+1,-1)+']');
     order.push(op);
     switch(op){
       case 'setShot':cameraCut(args[0]);break;
       case 'setRegion':flaps=actualFlaps=0;altitude=snap(catalog.destinations.find(d=>d.id==='jungfrau-swiss-alps').recommendedAltM);break;
       case 'overfly':cameraCut(args[1]);flaps=actualFlaps=0;altitude=snap(catalog.destinations.find(d=>d.id===args[0]).recommendedAltM);
         camera={yaw:.315,pitch:.525,zoom:1};break;
       case 'setAutopilot':autopilot=args[0];break;
       case 'setTargetAltitude':altitude=snap(args[0]);break;
       case 'setFlaps':flaps=args[0];break;
       case 'setCockpitLook':cameraCut(2);camera=look(...args);break;
     }
   },async send(){throw Error('No pointer cues in this fixture');}},{frame,...tracks,centerX:0,centerY:0});
   const cut=captures.some(c=>Math.round(c.index/24*fps)===frame);
   // Rounding different frame rates uses the source cues rather than a rounded prior clock.
   const cues=tracks.instantByFrame.get(frame)??[];
   const actualCut=frame===0||cues.some(c=>c.shot!==undefined||c.spanMeters!==undefined||['overfly','teleportToLocation','setRegion','setAircraft','reset'].includes(c.call));
   if(fps===24)assert.equal(actualCut,cut);
   assert.equal(row.cut,actualCut);
   assert(Math.abs(row.warmupStart-elapsed)<1e-11);
   const warm=scaled(1/60,tempo),dt=scaled(1/fps,tempo);
   for(let i=0;i<(actualCut?8:0);i++){elapsed+=warm;actualFlaps=moveFlaps(actualFlaps,flaps,motion(warm));}
   elapsed+=dt;actualFlaps=moveFlaps(actualFlaps,flaps,motion(dt));
   assert.deepEqual(row.actions,order);assert.equal(row.shot,shot);assert.equal(row.timeScale,tempo);
   assert.equal(row.warmupDt,warm);assert.equal(row.dt,dt);assert.equal(row.sample,frame);
   assert(Math.abs(row.elapsed-elapsed)<1e-11);
   expected.push({autopilot,flaps,actualFlaps,selectedAltitude:altitude,simulationTime:elapsed,camera});
  }
  if(fps===24)final=expected;
 }
 const flow=JSON.parse(execFileSync(exe,['--showcase-director-preflight',authoredPath,atlas,'24',join(dir,'stock')],{maxBuffer:4*1024*1024}));
 let compared=0;
 for(const [i,p] of flow.poses.entries()){
  const want=final[i];
  assert.equal(p.time,(i+1)/24);assert.equal(p.controls.autopilot,want.autopilot);
  for(const k of ['flaps','actualFlaps','selectedAltitude','simulationTime'])assert(Math.abs(p.controls[k]-want[k])<1e-10,k+' @ '+i);
  // Browser-derived framed Flyby offsets are validated by the separate
  // original landmark framing probe; compare direct look and ordinary shots here.
  if(i<captures.at(-1).index)for(const k of ['yaw','pitch','zoom'])assert(Math.abs(p.camera[k]-want.camera[k])<1e-10,k+' @ '+i);
  compared++;
 }
 assert(flow.poses.at(-1).controls.simulationTime>flow.poses.at(-1).time);
 assert.equal(compared,360);
 assert.notEqual(flow.poses[120].position[2],prepared.poses[120].position[2]);
 const excessive=join(dir,'excessive.json');writeFileSync(excessive,JSON.stringify({cues:[{at:0,timeScale:1e6}],duration:1}));
 assert.throws(()=>execFileSync(exe,['--showcase-director-plan',excessive,'24'],{stdio:'pipe'}));
 console.log('Pinned manual clock at 15/24/60/120 fps, plus 360 fixed output timestamps, flap integrations, autopilot, altitude and absolute cockpit poses admitted across six synthetic cuts.');
 requireNothing();
 function requireNothing(){
  // A missing surface layer genuinely fails the stock writer preflight.
  rmSync(lastMask);assert.throws(()=>execFileSync(exe,cmd,{stdio:'pipe'}));
  linkSync(mask,lastMask);
 }
 assert.deepEqual(captures.map(x=>x.location),['jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','jungfrau-swiss-alps','lofoten-islands']);
 truncateSync(last,7);
 assert.throws(()=>execFileSync(exe,cmd,{stdio:'pipe'}));
 assert.throws(()=>execFileSync(exe,[...cmd,...bumpOptions],{stdio:'pipe'}),'covered bump must reject damaged tier');
 console.log('3060 stock director frames at 24/60/120 fps matched original action order, conditions, cuts, and output clock; six mapped synthetic cuts including a -12° cloudy lunar key; incomplete daylight and lunar archives refused');
} finally{rmSync(dir,{recursive:true,force:true});}
