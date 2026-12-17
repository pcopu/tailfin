/* Run the actual offline sealed startup path against byte-explicit local fixture tiles. */
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,readFileSync,writeFileSync,openSync,closeSync,ftruncateSync,symlinkSync,linkSync,existsSync,readdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';
import {alpineAncillaryFixture} from './alpine-ancillary-fixture.mjs';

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
const denseSource=readFileSync('native/Sources/TailfinMetal/TerrainPackedDEMMetal.swift','utf8')
  .split('static let alpineVertexOnly=')[1].split('static let sampling=')[0];
const denseHost=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const demSampler=read('src/world/terrain/terrain-dem-sampler.ts');
assert.match(denseSource,/#define PACKED_FT\n/);
assert.match(denseSource,/if\(w<=0.f\) return coarse;/);
assert.match(denseHost,/lead=alpineDenseHeight\(h,[^]*?#endif\n[^]*?float coast=smoothstep\(-1.f,1.f,h\)/);
assert.match(denseHost,/encoder.setVertexTexture\(band.value,index:21\+i\)/);
assert.match(denseHost,/let stagedDense:[^]*?AlpineDenseTexture.stage\([^]*?await rollingCascade.admit\([^]*?self.alpineDense=stagedDense/);
assert.match(denseSource,/clamp\(uv,pad,1.f-pad\)\*\(n-1.f\)\+\.5f\)\/n,level\(0\)\).r/);
assert.match(demSampler,/return uv.mul\(\(size - 1\) \/ size\).add\(0.5 \/ size\);/);
const denseWeights=[...denseSource.matchAll(/=alpineDenseWeight\([abc],([.\d]+)f,([.\d]+)f,([.\d]+)f\)/g)]
  .map(a=>a.slice(1).map(Number));
const sourceWeights=[...demSampler.matchAll(/(?:baseEdge|edgeDist) = mix\([^,]+, [^,]+, float\(([.\d]+)\)\);\s*const (?:inBase|featherMask) = smoothstep\(float\(([.\d]+)\), float\(([.\d]+)\)/g)]
  .map(a=>a.slice(1).map(Number));
assert.deepEqual(denseWeights,[sourceWeights[2],sourceWeights[0],sourceWeights[1]]);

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
 ';return {coordinates:(origin,x,z)=>worldToGeo(createGlobalGeoTransform(...origin),x,z),anchor:createGlobalGeoTransform};')();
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
const levelConstants=globals.split('\n').filter(line=>/^export const (FAR_ZOOM|MID_ZOOM|MID_COLOR_ZOOM|DETAIL_DEM_ZOOM) /.test(line))
 .join('\n').replaceAll('export const','const');
const imageryZoom=strip(globals.match(/export const imageryZoom = [^]*?;/)[0].replace('export const','const'));
const chooseSourceLayout=new Function('anchor','altitude',settingLines+'\n'+levelConstants+'\n'+imageryZoom+'\n'+
 strip(layout.slice(layout.indexOf('const CLOSE ='))).replaceAll('export ','')+
 ';return tileLayout(anchor,detailProfile(altitude));');
function sourceFiles(name,kind,zoom,world,center,width){
 const axis=(v,bias)=>[v-width/2,v+width/2].map(p=>(bias+p*world.normPerMeter)*2**zoom*256-0.5);
 const [[x0,x1],[z0,z1]]=[axis(center[0],world.normX0),axis(center[1],world.normY0)];
 const result=[];
 for(let z=Math.floor(Math.floor(z0)/256);z<=Math.floor(Math.ceil(z1)/256);z++)
   for(let x=Math.floor(Math.floor(x0)/256);x<=Math.floor(Math.ceil(x1)/256);x++)
     result.push([name,kind,zoom,x+'-'+z+'.rgb'].join('/'));
 return result;
}
function supplyCase(){
 const call=(...opts)=>JSON.parse(execFileSync(check,['--plan-alpine-source',...opts],{encoding:'utf8',timeout:50000}));
 const plain=call(),local=join(root,'source-inventory'),tileBytes=256*256*3;
 const world=geo.anchor(...anchor),layout=chooseSourceLayout(world,initial.targetAltitudeMeters);
 const zooms=[[layout.far,layout.far],[layout.mid,layout.midColor],[layout.detail,layout.detailColor]];
 const counts=[[100,100],[110,420],[81,289]];
 assert.equal(plain.boundsOnly,true);assert.equal(plain.verifiedContent,false);assert.equal(plain.provider,false);
 assert.equal(plain.inventoryComplete,false);assert.equal(plain.byteCount,216268800);
 assert.equal(plain.ordinaryLayerLimit,24);
 const layers=['elevation','imagery'];
 for(const [i,band] of plain.bands.entries()){
   const name=dirs[i];assert.equal(band.name,name);assert.deepEqual(band.center,centers[i]);assert.equal(band.span,span[i]);
   mkdirSync(join(local,name),{recursive:true});
   const manifest=revision=>({latitude:anchor[0],longitude:anchor[1],spacing:span[i]/256,cascadeGrid:257,
     baseDEM:zooms[i][0],baseColor:zooms[i][1],revision});
   writeFileSync(join(local,name,'surface.json'),JSON.stringify(manifest('size-only-test')));
   for(const [j,kind] of layers.entries()){
     const zoom=zooms[i][j],layer=band[kind];
     assert.equal(layer.zoom,zoom);assert.equal(layer.required.length,counts[i][j]);
     assert.equal(layer.withinOrdinaryPairedLimit,false);assert.equal(layer.missing.length,0);
     assert.deepEqual(layer.required,sourceFiles(name,kind,zoom,world,centers[i],span[i]));
   }
 }
 const empty=call(local);
 assert.equal(empty.boundsOnly,false);assert.equal(empty.inventoryComplete,false);
 assert(empty.bands.every((b,i)=>b.manifestMatches&&layers.every((k,j)=>b[k].missing.length===counts[i][j])));
 for(const b of plain.bands) for(const kind of layers){
   mkdirSync(join(local,b.name,kind,String(b[kind].zoom)),{recursive:true});
   // File size only. Sparse zeros are not provider imagery or verified data.
   for(const relative of b[kind].required){const fd=openSync(join(local,relative),'wx');ftruncateSync(fd,tileBytes);closeSync(fd);}
 }
 const complete=call(local);
 assert.equal(complete.inventoryComplete,true);assert.equal(complete.verifiedContent,false);assert.equal(complete.rendered,false);
 const [invalid,linked,target]=plain.bands[1].imagery.required.slice(0,3).map(p=>join(local,p));
 writeFileSync(invalid,'x');rmSync(linked);symlinkSync(target,linked);
 const broken=call(local);
 assert.equal(broken.inventoryComplete,false);assert.equal(broken.bands[1].imagery.invalid.length,2);
 const changed=join(local,'detail','surface.json');
 writeFileSync(changed,JSON.stringify({latitude:anchor[0],longitude:anchor[1],spacing:span[2]/256,cascadeGrid:257,
   baseDEM:zooms[2][0],baseColor:zooms[2][1],revision:'different-source'}));
 rmSync(invalid);rmSync(linked);
 for(const path of [invalid,linked]){const fd=openSync(path,'wx');ftruncateSync(fd,tileBytes);closeSync(fd);}
 assert.equal(call(local).inventoryComplete,false);
 if(process.env.TAILFIN_CHECK_ALPINE_OVERLAP_WIDE==='1'||process.env.TAILFIN_CHECK_ALPINE_OVERLAP==='1'||process.env.TAILFIN_CHECK_ALPINE_AERIAL==='1'||process.env.TAILFIN_CHECK_EXACT_LOCAL==='1'||process.env.TAILFIN_CHECK_ALPINE_DENSE==='1'||process.env.TAILFIN_CHECK_ALPINE_COLOR==='1'||process.env.TAILFIN_CHECK_ALPINE_MOVING==='1'||process.env.TAILFIN_CHECK_ALPINE_MOVING_DENSE==='1'||process.env.TAILFIN_CHECK_ALPINE_MOVING_PHOTO==='1'||process.env.TAILFIN_CHECK_ALPINE_LAND==='1'||process.env.TAILFIN_CHECK_ALPINE_SURFACE==='1'||process.env.TAILFIN_CHECK_ALPINE_WATER_CLOUDS==='1'||process.env.TAILFIN_CHECK_ALPINE_NIGHT==='1'||process.env.TAILFIN_CHECK_ALPINE_ANCILLARY==='1'||process.env.TAILFIN_CHECK_ALPINE_NIGHT_WATER==='1'||process.env.TAILFIN_CHECK_ALPINE_UNMAPPED_NIGHT==='1'){
   writeFileSync(changed,JSON.stringify({latitude:anchor[0],longitude:anchor[1],spacing:span[2]/256,cascadeGrid:257,
     baseDEM:zooms[2][0],baseColor:zooms[2][1],revision:'size-only-test'}));
   const refused=()=>{
     const r=spawnSync(check,['--check-alpine-source-intake',local],{encoding:'utf8',timeout:50000});
     assert.equal(r.status,1);assert.equal(r.stdout,'');assert.match(r.stderr,/highest-tier local DEM\/RGB files/);
   };
   const heightValues=[500,725,1100],paint=[[32,58,95],[112,148,165],[191,210,239]];
   for(const [i,b] of plain.bands.entries())for(const kind of layers){
     // One author-created uniform tile per band/layer; hard links are ordinary
     // local files and keep the fixture compact without involving a provider.
     const file=join(root,i+'-'+kind+'-uniform.rgb'),h=heightValues[i];
     const signal=kind==='imagery'?paint[i]:[128+Math.floor(h/256),h%256,0];
     const data=Buffer.alloc(tileBytes);
     for(let j=0;j<tileBytes;j+=3)data.set(signal,j);
     writeFileSync(file,data);
     for(const relative of b[kind].required){
        const name=join(local,relative);rmSync(name);linkSync(file,name);
     }
   }
   const proof=JSON.parse(execFileSync(check,['--check-alpine-source-intake',local],{encoding:'utf8',timeout:170000}));
   assert.equal(proof.rendered,false);assert.equal(proof.provider,false);assert.equal(proof.verifiedProvenance,false);
   assert.equal(proof.hasSealedSource,true);assert.equal(proof.keptMissingRoute,true);assert.equal(proof.altitude,7000);
   assert.deepEqual(proof.levels,zooms.map(([dem,photo],i)=>({dem,photo,grid:257,span:span[i],
     firstHeight:heightValues[i],firstColor:[...paint[i],255]})));
   const legacy=spawnSync(check,['--check-alpine-entry',local],{encoding:'utf8',timeout:50000});
   assert.equal(legacy.status,1);assert.equal(legacy.stdout,'');
   if(process.env.TAILFIN_CHECK_ALPINE_AERIAL==='1'){
     const aerial=JSON.parse(execFileSync(check,['--check-alpine-aerial',local],{encoding:'utf8',timeout:120000}));
     assert.deepEqual(aerial,{rendered:false,provider:false,phase:true,rebased:true,cases:128,admitted:1,
       staleOrIncompleteRefused:3});
     const shader=read('src/world/terrain/terrain-shader.ts');
     assert.match(shader,/resolved.assign\(mix\(resolved, water, waterMask\)\);[^]*?return applyAerialPerspective\(resolved, wp\);/);
     assert.match(denseHost,/if liveTerrainAerial,actualHDR,sourceAlpineLand \{[^]*?AlpineDenseRelief.matchesAerial/);
     assert.match(denseHost,/TerrainAerialMetal.bind\(encoder,sky:sharedHarborAerial \?\? cameraAerialSky\(\)\)/);
     console.log(JSON.stringify({alpineAerial:aerial}));
   }
   if(process.env.TAILFIN_CHECK_ALPINE_WATER_CLOUDS==='1'){
     const cliProof=JSON.parse(execFileSync(check,['--check-alpine-water-clouds'],{encoding:'utf8',timeout:10000}));
     assert.deepEqual(cliProof,{rendered:false,provider:false,cases:160,active:[0,12,59,90]});
     const metal=readFileSync('native/Sources/TailfinMetal/CloudScenePipeline.swift','utf8');
     const shader=readFileSync('native/Sources/TailfinMetal/AlpineMappedSurfaceMetal.swift','utf8');
     const original=read('src/world/terrain/ocean-shader.ts');
     assert.match(original,/sampleReflection\(position, envRay, sky\)/);
     assert.match(shader,/enabled && mapped && wetVisible && cloudy && sun.isFinite/);
     assert.match(denseHost,/if\(alpineWet.z>.001f\)[^]*?waterCloudReflection\(s.world,water.ray,water.sky,liveWaterCloud/);
     assert.match(denseHost,/!alpineWaterClouds \|\| alpineReflection\) \? cloudSurface:nil/);
     assert.match(denseHost,/aligned\(admitted.nearField,.near\),aligned\(admitted.nearLight,.near\)/);
     assert.match(denseHost,/aligned\(admitted.farField,.far\),aligned\(admitted.farLight,.far\)/);
     assert.match(denseHost,/waterReflection:\([^\n]*\|\| alpineReflection\) && layers.ocean/);
     assert.match(metal,/try note\(\.bake\)[^]*?if sceneNeedsCurrentCaches[^]*?renderScene\(buffer.pass\(clear:sky\),light,baked\)/);
     console.log(JSON.stringify({alpineWaterCloudGates:cliProof,sameCommandSceneBinding:true}));
   }
   if(process.env.TAILFIN_CHECK_ALPINE_OVERLAP_WIDE==='1'||process.env.TAILFIN_CHECK_ALPINE_OVERLAP==='1'||process.env.TAILFIN_CHECK_ALPINE_SURFACE==='1'||process.env.TAILFIN_CHECK_ALPINE_NIGHT==='1'||process.env.TAILFIN_CHECK_ALPINE_ANCILLARY==='1'||process.env.TAILFIN_CHECK_ALPINE_NIGHT_WATER==='1'||process.env.TAILFIN_CHECK_ALPINE_UNMAPPED_NIGHT==='1'){
     const op=read('src/world/streaming/surface-map.ts'),tileSource=read('src/world/streaming/surface-tiles.ts');
     const msl=readFileSync('native/Sources/TailfinMetal/AlpineMappedSurfaceMetal.swift','utf8');
     const classifier=readFileSync('native/Sources/TailfinMetal/CaptureAncillaryMetal.swift','utf8');
     const upstreamTerrain=read('src/world/terrain/terrain-shader.ts');
     const ocean=read('src/world/terrain/ocean-shader.ts');
     const ref=new Function('lat','lon','focus',strip(cut(tileSource,'export function surfaceProjection','const TILE_TEMPLATE'))
        .replaceAll('export function','function')+`
       const SURFACE_GRID=3;
       const isValidTileY=(y,z)=>y>=0&&y<2**z,wrapTileX=(x,z)=>(x%2**z+2**z)%2**z,isPolarLatitude=x=>Math.abs(x)>85.05;
       function createGlobalGeoTransform(lat,lon){
         const r=lat*(Math.PI/180);
         return {normX0:(lon+180)/360,normY0:(1-Math.log(Math.tan(r)+1/Math.cos(r))/Math.PI)*.5,
                 normPerMeter:1/(40075016.68557849*Math.cos(r))};
       }
       const p=surfaceProjection(lat,lon),center=[Math.floor(p.originX+focus[0]*p.tileScale),Math.floor(p.originY+focus[1]*p.tileScale)];
       return {p,center,slots:surfaceTiles(p.zoom,...center,1/p.tileScale).map(({key,layer})=>
         {const [z,x,y]=key.split('/');return {key:z+'/'+x+'-'+y+'.rgba',layer};})};
     `);
     const focusText=cut(terrain,'    const lead = Math.min','    // Keep all geographic data').trim();
     const focus=new Function('input','camX','camZ','acX','acZ','dir','camLookX','camLookZ',
         'let focusX,focusZ;'+focusText+';return [focusX,focusZ];');
     const pose=JSON.parse(execFileSync(check,['--plan-alpine-surface'],{encoding:'utf8'}));
     const fx=-Math.sin(spec.spawn.yaw),fz=-Math.cos(spec.spawn.yaw);
     const f=focus({aircraftPos:{y:7000}},0,0,spec.spawn.x,spec.spawn.z,{x:fx,z:fz},fx,fz);
     f.forEach((v,i)=>assert(Math.abs(v-pose.focus[i])<1e-10));
     const r=ref(...anchor,f);
     assert.deepEqual(pose.center,r.center);assert.deepEqual(pose.slots,r.slots);
     assert.equal(pose.zoom,r.p.zoom);assert(Math.abs(pose.scale-r.p.tileScale)<1e-17);
     assert.match(ocean,/position.xz.add\(u.uOceanOffset\)/);
     assert.match(denseHost,/oceanColor\(site\+p.cloudOrigin.xy,authored.x/);
     assert.match(op,/const st = xz.mul\(scale\).add\(bounds.xy\)/);
     assert.match(op,/Math.abs\(px - cx - 0.5\) < 0.55 && Math.abs\(py - cy - 0.5\) < 0.55/);
     assert.match(op,/smoothstep\(float\(0.96\), float\(1.47\), max\(edge.x, edge.y\)\)/);
     assert.match(op,/const bank = max\(float\(0\), value.a.mul\(255\).sub\(SHORE_OFFSET\)\)/);
     assert.match(msl,/map.transform.w<.5f \|\| any\(abs\(cell\)>1.f\)/);
     assert.match(msl,/gradient2d\(dx,dy\)/);
     assert.match(msl,/smoothstep\(\.96f,1\.47f,max\(edge.x,edge.y\)\)/);
     assert.match(upstreamTerrain,/mapped.water[^]*?marine.oneMinus\(\)[^]*?0.67[^]*?0.92/);
     assert.match(classifier,/surveyed=mapped.r\*\(1.f-marine\)\*smoothstep\(\.67f,\.92f,slope\)/);
     for (const tag of ['inputs.farMask>.999f && mapped.a>.001f','level(1.8f)','level(5.05f)',
         'alpineWet.x,raw,ref,nearRef,survey','surface.shelf.active(renderBasis.source(focus)','texture.arrayLength==mapped.shelf.files.count']) {
       assert(denseHost.includes(tag));
     }
     const dir=join(root,'surface'),index=join(dir,'alpine-surface.json');mkdirSync(dir);
     writeFileSync(join(dir,'source-revision'),'size-only-test\n');
     const maskInputs=[];
     for(const [i,s] of pose.slots.entries()){
       const bytes=Buffer.alloc(1024*1024*4),wet=i%3===0;
       for(let j=0;j<bytes.length;j+=4){bytes[j]=wet?255:0;bytes[j+2]=i===3?120:0;bytes[j+3]=wet?64:16;}
       const filename=join(dir,s.key);mkdirSync(join(dir,String(pose.zoom)),{recursive:true});writeFileSync(filename,bytes);
       maskInputs.push({tile:s.key,sha256:createHash('sha256').update(bytes).digest('hex')});
     }
     maskInputs.sort((a,b)=>Buffer.compare(Buffer.from(a.tile),Buffer.from(b.tile)));
     const receipt={version:1,upstream:PIN,revision:'size-only-test',inputs:maskInputs};
     const write=(r=receipt)=>writeFileSync(index,JSON.stringify(r));
     const run=()=>spawnSync(check,['--check-alpine-surface',local,dir],{encoding:'utf8',timeout:120000});
     write();
     const pass=run();assert.equal(pass.status,0,pass.stderr);
     assert.deepEqual(JSON.parse(pass.stdout),{rendered:false,provider:false,bytes:37_748_736,tiles:9,wetTiles:3,
       admittedOptions:1,covered:true,edgeRefused:true,rebase:true,heldSmallCrossing:true});
     if(process.env.TAILFIN_CHECK_ALPINE_OVERLAP_WIDE==='1') {
       const planWide=JSON.parse(execFileSync(check,['--plan-alpine-surface','overlap-wide'],{encoding:'utf8',timeout:15_000}));
       const planned=new Set();
       const stockSlots=center=>{
         const world=center.map((c,i)=>(c+.5-[r.p.originX,r.p.originY][i])/r.p.tileScale);
         return ref(...anchor,world).slots;
       };
       for(const dx of [-1,0,1])for(const dy of [-1,0,1])
         for(const slot of stockSlots([pose.center[0]+dx,pose.center[1]+dy]))planned.add(slot.key);
       const initial=new Set(maskInputs.map(x=>x.tile)),optional=[...planned].filter(k=>!initial.has(k)).sort();
       assert.equal(planned.size,25);assert.equal(optional.length,16);
       assert.deepEqual(planWide.slots,pose.slots);assert.deepEqual(planWide.optionalOverlapKeys,optional);
       const supply=join(root,'wide-raw'),sparse=join(root,'wide-sparse'),whole=join(root,'wide-whole'),failed=join(root,'wide-unpublished');
       mkdirSync(join(supply,String(pose.zoom)),{recursive:true});
       writeFileSync(join(supply,'source-revision'),receipt.revision+'\n');
       for(const name of initial)linkSync(join(dir,name),join(supply,name));
       const backing=join(dir,maskInputs[0].tile);
       for(const name of optional.slice(0,-1))linkSync(backing,join(supply,name));
       const ignored=stockSlots([pose.center[0]+4,pose.center[1]])[0].key;
       assert(!planned.has(ignored));
       symlinkSync(join(root,'unknown-unrequested'),join(supply,ignored));
       const runWide=out=>spawnSync(check,['--prepare-alpine-ancillary',local,supply,out,'surface-overlap-wide'],
         {encoding:'utf8',timeout:120_000});
       const verify=(out,want)=>{
         const run=runWide(out);assert.equal(run.status,0,run.stderr);
         const proof=JSON.parse(run.stdout),shelf=JSON.parse(readFileSync(join(out,'alpine-surface.json'),'utf8'));
         assert.equal(proof.rendered,false);assert.equal(proof.provider,false);assert.equal(proof.verifiedProvenance,false);
         assert.equal(proof.tiles,want.size);assert.equal(proof.totalBytes,want.size*1024*1024*4);
         assert.equal(shelf.retainKnownOverlap,true);assert.equal(shelf.revision,receipt.revision);
         const all=[...want].sort();
         assert.deepEqual(shelf.inputs.map(x=>x.tile),all);
         assert.deepEqual(proof.values,shelf.inputs.map(x=>({file:x.tile,sha256:x.sha256})));
         assert(!existsSync(join(out,ignored)));
         return shelf;
       };
       const want=new Set(planned);
       const missing=optional.at(-1);want.delete(missing);
       const sparseProof=verify(sparse,want);
       const missingPath=join(supply,missing);
       symlinkSync(join(root,'never-created'),missingPath);
       const deny=runWide(failed);
       assert.equal(deny.status,1,deny.stderr);assert.equal(deny.stdout,'');assert(!existsSync(failed));
       assert(!readdirSync(root).some(n=>n.startsWith('.tailfin-alpine-ancillary-')));
       rmSync(missingPath);linkSync(backing,missingPath);
       const completeProof=verify(whole,planned);
       assert.deepEqual(completeProof.inputs.filter(x=>want.has(x.tile)),sparseProof.inputs);
       const verifySlots=JSON.parse(execFileSync(check,['--check-alpine-surface-overlap',local,whole],
         {encoding:'utf8',timeout:120_000}));
       assert(verifySlots.rebased&&verifySlots.retainsKnownOverlap);
       let sampled=0;
       for(const row of verifySlots.rows) {
         const expected=Array(9).fill(null);
         for(const slot of stockSlots(row.center))if(planned.has(slot.key))expected[slot.layer]=slot.key;
         assert.deepEqual(row.keys,expected);sampled+=expected.filter(Boolean).length;
       }
       assert.equal(sampled,66);
       console.log(JSON.stringify({alpineOverlapWide:{initial:9,optional:16,sparsePacked:sparseProof.inputs.length,
         fullyPacked:completeProof.inputs.length,bytes:104857600,opaqueSyntheticSlotsChecked:90,
         exactKnownReads:sampled,optionalLinkRefused:true,unrequestedIgnored:true,rendered:false,provider:false}}));
     }
     if(process.env.TAILFIN_CHECK_ALPINE_OVERLAP==='1') {
       const next=join(root,'source-overlap');
       const make=JSON.parse(execFileSync(check,['--prepare-alpine-ancillary',local,dir,next,'surface-overlap'],
         {encoding:'utf8',timeout:120000}));
       assert.equal(make.kind,'surface-overlap');assert.equal(make.totalBytes,37_748_736);
       assert.deepEqual(JSON.parse(readFileSync(join(next,'alpine-surface.json'),'utf8')),
         {...receipt,retainKnownOverlap:true});
       const probe=shelf=>JSON.parse(execFileSync(check,['--check-alpine-surface-overlap',local,shelf],
          {encoding:'utf8',timeout:120000}));
       const partial=probe(next),strict=probe(dir);
       assert(partial.rebased&&strict.rebased);assert(partial.retainsKnownOverlap&&!strict.retainsKnownOverlap);
       const sourceUpdate=strip(cut(op,'  function update(x: number, z: number) {','  function sample('));
       const sourceWindows=new Function('projection','surfaceTiles','held','focuses',sourceUpdate+`
         let cx=NaN,cy=NaN,queue=[];
         const SURFACE_GRID=3,STRIDE=4,bounds={value:{set(){}}},expected=new Map(),loaded=new Map(),
           water=new Set(),developed=new Set(),data={fill(){}},atlas={addLayerUpdate(){}};
         const worker={postMessage(tiles){queue=tiles;}};
         return focuses.map(focus=>{
           queue=[];update(...focus);
           for(const tile of queue) {
             if(expected.get(tile.layer)===tile.key && held.has(tile.key))loaded.set(tile.layer,tile.key);
           }
           return {center:[cx,cy],keys:Array.from({length:9},(_,i)=>loaded.get(i)??null)};
         });
       `)(r.p,(zoom,cx,cy)=>{
         assert.equal(zoom,pose.zoom);
         const f=[(cx+.5-r.p.originX)/r.p.tileScale,(cy+.5-r.p.originY)/r.p.tileScale];
         return ref(...anchor,f).slots;
       },new Set(maskInputs.map(x=>x.tile)),partial.rows.map(x=>x.focus));
       assert.deepEqual(partial.rows.map(({center,keys})=>({center,keys})),sourceWindows);
       const known=x=>x.keys.filter(k=>k!==null).length;
       assert.deepEqual(partial.rows.map(known),[9,9,6,4,2,0,0,0,2,9]);
       assert.deepEqual(strict.rows.map(known),[9,9,0,0,0,0,0,0,0,9]);
       assert.match(msl,/if\(slice<0\) return float4\(0.f\)/);
       assert.match(denseHost,/alpineSurfaceCell=surface.shelf.retainedCenter\(/);
       console.log(JSON.stringify({alpineOverlap:{windows:partial.rows.length,known:partial.rows.map(known),
         ordinary:strict.rows.map(known),rebased:partial.rebased,rendered:false,provider:false}}));
     }
     if(process.env.TAILFIN_CHECK_ALPINE_NIGHT==='1'||process.env.TAILFIN_CHECK_ALPINE_ANCILLARY==='1'||process.env.TAILFIN_CHECK_ALPINE_NIGHT_WATER==='1'||process.env.TAILFIN_CHECK_ALPINE_UNMAPPED_NIGHT==='1'){
       const source=read('src/world/terrain/night-lights.ts');
       const ref=new Function('lat','lon',strip(cut(source,'export function nightLightWindow','/** VIIRS')).replace('export ','')+`
         const GRID=3,createGlobalGeoTransform=(lat,lon)=>{
           const r=lat*(Math.PI/180);
           return {normX0:(lon+180)/360,normY0:(1-Math.log(Math.tan(r)+1/Math.cos(r))/Math.PI)*.5,
               normPerMeter:1/(40075016.68557849*Math.cos(r))};
         };return nightLightWindow(lat,lon);
       `)(...anchor);
       const night=JSON.parse(execFileSync(check,['--plan-alpine-night'],{encoding:'utf8',timeout:10000}));
       assert.deepEqual([night.zoom,night.left,night.top],[ref.zoom,ref.left,ref.top]);
       assert(Math.abs(night.scale-ref.uvScale)<1e-17);night.origin.forEach((v,i)=>assert(Math.abs(v-[ref.u,ref.v][i])<1e-12));
       const expected=[];
       for(const y of [1,0,2])for(const x of [1,0,2])expected.push({file:ref.zoom+'/'+(ref.left+x)+'-'+(ref.top+y)+'.alpha',x,y});
       assert.deepEqual(night.slots,expected);
       const nd=join(root,'night'),nm=join(nd,'alpine-night.json');
       mkdirSync(join(nd,String(night.zoom)),{recursive:true});writeFileSync(join(nd,'source-revision'),'size-only-test\n');
       const vals=night.slots.map((_,i)=>(i+1)*25),inputs=night.slots.map(({file},i)=>{
         const raw=Buffer.alloc(65536,vals[i]);writeFileSync(join(nd,file),raw);
         return {file,sha256:createHash('sha256').update(raw).digest('hex')};
       }).sort((a,b)=>Buffer.compare(Buffer.from(a.file),Buffer.from(b.file)));
       const plan={version:1,revision:'size-only-test',upstream:PIN,inputs};
       writeFileSync(nm,JSON.stringify(plan));
       const run=()=>spawnSync(check,['--check-alpine-night',local,dir,nd],{encoding:'utf8',timeout:100000});
       const a=run();assert.equal(a.status,0,a.stderr);
       const report=JSON.parse(a.stdout);
       assert.deepEqual(report,{rendered:false,provider:false,tiles:9,bytes:589824,centers:vals,
         lit:[-1,-.125,-.05,0,.0249],alignedAfterRebase:true});
       const detached=process.env.TAILFIN_CHECK_ALPINE_UNMAPPED_NIGHT==='1';
       const runDetached=(folder=nd)=>spawnSync(check,['--check-alpine-unmapped-night',local,folder],
         {encoding:'utf8',timeout:100000});
       if(detached) {
         const r=runDetached();assert.equal(r.status,0,r.stderr);
         assert.deepEqual(JSON.parse(r.stdout),{rendered:false,provider:false,options:64,enabled:3,
           solarChecks:128,visibleCases:32,supportChecks:7200,admittedSupports:9,mosaic:report});
         const missing=runDetached(join(root,'no-night-assets'));
         assert.equal(missing.status,1);assert.equal(missing.stdout,'');
       }
       let refused=0,detachedRefusals=0;
       const reject=()=>{
         const r=run();assert.equal(r.status,1,r.stderr);assert.equal(r.stdout,'');refused++;
         if(detached) {
           const s=runDetached();assert.equal(s.status,1,s.stderr);assert.equal(s.stdout,'');detachedRefusals++;
         }
       };
       writeFileSync(nm,JSON.stringify({...plan,revision:'not-this-scene'}));reject();
       writeFileSync(nm,JSON.stringify(plan));
       const last=join(nd,inputs.at(-1).file);rmSync(last);reject();
       writeFileSync(last,Buffer.alloc(65536));reject();rmSync(last);symlinkSync(nm,last);reject();
       if(process.env.TAILFIN_CHECK_ALPINE_ANCILLARY==='1') {
         alpineAncillaryFixture({check,terrain:local,root,rawSurface:dir,surfacePins:maskInputs,nightPlan:night,pin:PIN,
           revision:'size-only-test'});
       }
       const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
       const archive=readFileSync('native/Sources/TailfinMetal/AlpineNightLights.swift','utf8');
       assert(!archive.includes('https://')&&!archive.includes('.load('));
       assert.match(host,/\(mappedPair \|\| alphaPair\) && alpineNightView.w>.5f && p.sun.y<.025f/);
       assert.match(host,/AlpineNightMetal.activeGroundAtlas\(requested:alpineUnmappedNight,solar:Double\(sun.y\),\s*land:visible.terrain,shore:alpineWetPass && alpineNightWater,mapReady:alpineMap != nil\)/);
       if(detached) assert.equal(detachedRefusals,4);
       assert.match(host,/guard nightFrame==nil,let gpu=device,t.device === gpu,t.pixelFormat == .r8Unorm/);
       if(process.env.TAILFIN_CHECK_ALPINE_NIGHT_WATER==='1'){
         const water=JSON.parse(execFileSync(check,['--check-alpine-night-water'],{encoding:'utf8',timeout:10000}));
         assert.deepEqual(water,{rendered:false,provider:false,cases:320,admitted:8});
         const inferred=JSON.parse(execFileSync(check,['--check-alpine-night-water','inferred-coverage'],
           {encoding:'utf8',timeout:10000}));
         assert.deepEqual(inferred,{rendered:false,provider:false,claimsSurveyed:false,choices:128,
           mapped:4,inferred:1,refused:59});
         console.log(JSON.stringify({inferredAlpineShore:inferred}));
         assert(host.includes('waterColor+=alpineNightWater(site,view,p.sun.y,uv,rings.mid.z,inputs.midMask'));
         assert(host.includes('if nasaNight || alpineNightLights != nil {view.enableNASACredits'));
         console.log(JSON.stringify({alpineShoreGates:water}));
       }
       console.log(JSON.stringify({alpineNight:report,pinnedOriginalMosaicSlots:expected.length,refused,detachedRefusals}));
     }
     let refusals=0;
     const refuse=()=>{const r=run();assert.equal(r.status,1,r.stderr);assert.equal(r.stdout,'');refusals++;};
     write({...receipt,revision:'wrong-revision'});refuse();
     write({...receipt,inputs:maskInputs.slice(1)});refuse();
     write({...receipt,inputs:[...maskInputs.slice(0,-1),{tile:maskInputs.at(-1).tile,sha256:'0'.repeat(64)}]});refuse();
     write();
     const absent=join(dir,maskInputs.at(-1).tile),bytes=readFileSync(absent);rmSync(absent);refuse();
     writeFileSync(absent,bytes.fill(0,3,4));
     const tampered=structuredClone(receipt);tampered.inputs.at(-1).sha256=createHash('sha256').update(bytes).digest('hex');
     write(tampered);refuse();
     rmSync(absent);symlinkSync(index,absent);write();refuse();
     console.log(JSON.stringify({alpineSurface:JSON.parse(pass.stdout),maskRefusals:refusals,pinnedOriginalSlots:r.slots.length}));
   }
   if(process.env.TAILFIN_CHECK_ALPINE_DENSE==='1'||process.env.TAILFIN_CHECK_ALPINE_LAND==='1'){
     const encoded=x=>{const b=Buffer.alloc(8);b.writeDoubleBE(x);return b.toString('hex');};
     assert.deepEqual([world.normX0,world.normY0,world.normPerMeter].map(encoded),
       ['3fe0b596de8ca11c','3fd69e99bd4082c5','3e637d93fa633594']);
     const source=read('src/world/streaming/dem-stitcher.ts');
     const js=strip(cut(source,'function samplePixel','export function hasWater')).replaceAll('export function','function');
     const sampler=new Function('const TILE_PX=256,HEIGHT_LUT_MIN=-450,HEIGHT_LUT_MAX=9200;'+
      'const mixCPU=(a,b,t)=>a+(b-a)*t,clampCPU=(x,a,b)=>Math.max(a,Math.min(b,x));'+
      'const worldToTileFrac=(g,x,z,zoom)=>({tx:(g.normX0+x*g.normPerMeter)*2**zoom,ty:(g.normY0+z*g.normPerMeter)*2**zoom});'+
      'const isPolarLatitude=()=>false,isValidTileY=(y,z)=>y>=0&&y<2**z;'+
      'const fallbackGeoElevation=()=>{throw Error("fixture lost complete coverage")};'+js+';return createDemGridSampler;')();
     const fixtures=[];
     for(let i=0;i<3;i++){
       const data=Buffer.alloc(tileBytes),grid=new Float32Array(256**2);
       for(let j=0;j<grid.length;j++){
         const x=j%256,z=Math.floor(j/256);
         const value=x<3&&z<20?-520*256:x>250&&z>230?9300*256:
           (300+i*200+((x*71+z*23)%2300))*256+((x*11+z*17)%256);
         const encoded=value+32768*256;
         data[j*3]=encoded>>16;data[j*3+1]=(encoded>>8)&255;data[j*3+2]=encoded&255;
         grid[j]=value/256;
       }
       writeFileSync(join(root,i+'-elevation-uniform.rgb'),data);
       fixtures.push(grid);
     }
     const dir=join(root,'dense-dem-only');
     const prepare=(source,out)=>spawnSync(check,['--prepare-alpine-dense-dem',source,out],{encoding:'utf8',timeout:220000});
     const result=prepare(local,dir);assert.equal(result.status,0,result.stderr);
     const manifest=JSON.parse(result.stdout),hash=bytes=>createHash('sha256').update(bytes).digest('hex');
     assert.equal(manifest.hasColor,false);assert.equal(manifest.rendered,false);assert.equal(manifest.provider,false);
     assert.equal(readFileSync(join(dir,'source-revision'),'utf8'),'size-only-test\n');
     const expectedNames=['source-revision'],details=[];
     let count=0,maxDelta=0,changedFloats=0,cappedLow=0,cappedHigh=0;
     for(let i=0;i<3;i++){
       const b=manifest.bands[i],n=[1024,1024,1536][i],zoom=zooms[i][0],d=span[i]/2,[x,z]=centers[i];
       const native=readFileSync(join(dir,b.file)),ref=new Float32Array(n*n);
       const allowed=new Set(plain.bands[i].elevation.required);
       sampler({peekDemCached:(w,x,y)=>allowed.has([dirs[i],'elevation',w,x+'-'+y+'.rgb'].join('/'))?fixtures[i]:null},
         world,{minX:x-d,minZ:z-d,maxX:x+d,maxZ:z+d},n,[zoom])(ref,0,n);
       assert.deepEqual([b.size,b.zoom,b.count,b.bytes],[n,zoom,n*n,n*n*4]);
       assert.equal(native.length,n*n*4);assert.equal(b.sha256,hash(native));
       for(let j=0;j<ref.length;j++){
         const value=native.readFloatLE(j*4),delta=Math.abs(value-ref[j]);maxDelta=Math.max(maxDelta,delta);
         if(delta>0)changedFloats++;
         if(value===-450)cappedLow++;if(value===9200)cappedHigh++;
       }
       const bits=Buffer.alloc(ref.length*4);
       for(let j=0;j<ref.length;j++)bits.writeFloatLE(ref[j],j*4);
       assert.equal(b.sha256,hash(bits),JSON.stringify({band:dirs[i],maxDelta,changedFloats}));
       count+=n*n;expectedNames.push(b.file);details.push(n);
     }
     assert.deepEqual(readdirSync(dir).sort(),expectedNames.sort());
     assert(cappedLow>0&&cappedHigh>0);
     const readDense=archive=>spawnSync(check,['--check-alpine-dense-relief',local,archive],{encoding:'utf8',timeout:150000});
     const loaded=readDense(dir);assert.equal(loaded.status,0,loaded.stderr);
     const drawInput=JSON.parse(loaded.stdout);
     assert.equal(drawInput.rendered,false);assert.equal(drawInput.provider,false);assert.equal(drawInput.hasColor,false);
     assert.equal(drawInput.reused,true);assert.equal(drawInput.translatedPlacement,true);assert.equal(drawInput.refusedMissing,true);
     const half=x=>{const b=Buffer.alloc(4);b.writeFloatLE(x);const w=b.readUInt32LE();
       return ((w>>>16)&0x8000)|((((w>>>23)&255)-112)<<10)|((w>>>13)&1023);};
     for(let i=0;i<3;i++){
       const side=details[i],raw=readFileSync(join(dir,manifest.bands[i].file));
       const taps=[side+13,2*side+33,(side/2)*side+side/2];
       const words=taps.map(j=>{
         const v=raw.readFloatLE(j*4);
         assert(v>0&&v<=9200);
         return half(Math.floor(v*8+.5)/8);
       });
       assert.deepEqual(drawInput.bands[i],{tier:i,side,count:side*side,words});
     }
     const stale=join(root,'stale-archive');mkdirSync(stale);
     writeFileSync(join(stale,'source-revision'),'wrong-revision\n');
     const staleLoad=readDense(stale);assert.equal(staleLoad.status,1);assert.equal(staleLoad.stdout,'');
     const missingDense=join(dir,manifest.bands[0].file);
     const saved=readFileSync(missingDense);rmSync(missingDense);
     const incomplete=readDense(dir);assert.equal(incomplete.status,1);assert.equal(incomplete.stdout,'');
     writeFileSync(missingDense,saved);
     if(process.env.TAILFIN_CHECK_ALPINE_LAND==='1'){
       const original=read('src/world/terrain/terrain-shader.ts'),photoSource=read('src/world/terrain/terrain-imagery.ts');
       const sky=read('src/atmosphere/atmosphere-system.ts');
       const material=readFileSync('native/Sources/TailfinMetal/AlpineLandMaterialMetal.swift','utf8');
       const image=readFileSync('native/Sources/TailfinMetal/AlpinePhotoShader.swift','utf8');
       const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
       assert.match(original,/const hC = dem\.x\.toVar\(\);[^]*?const nx = dem\.y;[^]*?const nz = dem\.z;[^]*?sqrt\(max\(float\(1\.0\)\.sub\(nx\.mul\(nx\)\)\.sub\(nz\.mul\(nz\)\), float\(0\.02\)\)\)/);
       assert.match(material,/sqrt\(max\(1\.f-packed\.y\*packed\.y-packed\.z\*packed\.z,\.02f\)\)/);
       assert.match(photoSource,/max\(wDetail, max\(wMid, float\(0\.45\)\.mul\(inBaseColor\)\)\)/);
       assert.match(photoSource,/bRing\.gradX\.mul\(0\.65\)\.mul\(inBaseColor\), mRing\.gradX\.mul\(0\.82\), wMid/);
       assert.match(image,/f\.grad\*\.65f\*farMask,m\.grad\*\.82f,midMask\),d\.grad,nearMask\)\*strength,-\.26f,\.26f/);
       assert.match(original,/sampleCloudShadow\(xz, max\(hC, float\(0\)\)\),\s*float\(0\.24\),\s*float\(1\.0\),\s*\)/);
       assert.match(sky,/\.copy\(palette\.sunColor\)\s*\.multiplyScalar\(\s*THREE\.MathUtils\.smoothstep\(input\.sunElevation, -0\.5, 3\) \* currentStyle\.sunIntensityScale,/);
       assert.match(host,/biomeLand\(s\.world,authored\.x,inputs\.sharpened,macro,p\.eye\.xyz,p\.up\.xyz,p\.sun\.xyz,/);
       assert.match(host,/pixelFormat == \(sourceAlpineLand \? \.rgba16Float:\.r16Float\)/);
       const materialProof=JSON.parse(execFileSync(check,['--check-alpine-land-textures',local,dir],
          {encoding:'utf8',timeout:160000}));
       assert.equal(materialProof.rendered,false);assert.equal(materialProof.provider,false);
       assert.equal(materialProof.sameVertexHeightWords,count);
       assert(materialProof.nonzeroX>count/2);assert(materialProof.nonzeroZ>count/2);
       assert.equal(materialProof.completeInputsCases,1);
       console.log(JSON.stringify(materialProof));
     }
     console.log(JSON.stringify({rendered:false,provider:false,denseVertexWords:count,
       rebaseRetainsPackedInputs:drawInput.translatedPlacement,missingWindowKeepsPrior:drawInput.refusedMissing}));
     const duplicate=prepare(local,dir);assert.equal(duplicate.status,1);assert.equal(duplicate.stdout,'');
     assert.deepEqual(readdirSync(dir).sort(),expectedNames.sort());
     const missingDEM=join(local,plain.bands[1].elevation.required[11]);rmSync(missingDEM);
     const refusal=join(root,'refused-dense'),bad=prepare(local,refusal);
     assert.equal(bad.status,1);assert.equal(bad.stdout,'');assert(!existsSync(refusal));
     linkSync(join(root,'1-elevation-uniform.rgb'),missingDEM);
     console.log(JSON.stringify({rendered:false,provider:false,sourceDenseSamples:count,dimensions:details,
       changedFloats,maxDelta,cappedLow,cappedHigh,retainedExistingAndRefusedMissing:true}));
   }
   if(process.env.TAILFIN_CHECK_ALPINE_COLOR==='1'){
     const reference=read('src/world/terrain/terrain-imagery.ts');
     const ms=readFileSync('native/Sources/TailfinMetal/AlpinePhotoShader.swift','utf8');
     const main=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
     const degree=[...ms.matchAll(/smoothstep\((\d+)\.f,(\d+)\.f,distance\)/g)].map(a=>a.slice(1).map(Number));
     const stock=[...reference.matchAll(/smoothstep\(float\(([\d_]+)\.0\), float\(([\d_]+)\.0\), camDist\)/g)]
       .map(a=>a.slice(1).map(x=>Number(x.replaceAll('_','')))).reverse();
     assert.deepEqual(degree,stock);
     assert.match(reference,/sharpBlended.mul\(vec3\(1\.07, 1\.035, 1\.02\)\)/);
     assert.match(ms,/const float3 sharpened=mix\(mix\(farSharp,midSharp,midMask\),nearSharp,nearMask\);/);
     assert.match(ms,/photo\.sharpened\*float3\(1\.07f,1\.035f,1\.02f\)/);
     assert.match(ms,/return mix\(coarse,stock,photo\.farMask\);/);
     assert.match(main,/s\.coastal\.z<\.5f \? resolvedPhoto:lowLandPhoto;/);
     assert.match(main,/encoder\.setFragmentTexture\(band\.value,index:slot\)/);
     assert.match(main,/stagedPhoto:[^]*?source\.stageGPU\([^]*?await rollingCascade\.admit\([^]*?self\.alpinePhoto=stagedPhoto/);
     const recipe=JSON.parse(execFileSync(process.execPath,['native/scripts/prepare-alpine-color.mjs','--plan'],{encoding:'utf8'}));
     const atlas=join(root,'stock-photo-synthetic');
     mkdirSync(atlas);
     const stamp=join(atlas,'source-revision'),proofFile=join(atlas,'alpine-color-receipt.json');
     writeFileSync(stamp,'size-only-test\n');
     const rgb=[[204,51,119,255],[64,179,28,255],[12,106,214,255]];
     const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
     const input=hash('author-owned synthetic oriented source fixture');
     const outputs=[];
     for(let i=0;i<recipe.bands.length;i++){
       const band=recipe.bands[i],bytes=Buffer.alloc(band.bytes,Buffer.from(rgb[i]));
       const file=join(atlas,band.filename);
       writeFileSync(file,bytes);
       outputs.push({file:band.filename,bytes:bytes.length,sha256:hash(bytes),
         inputs:band.tiles.map(tile=>({tile,sha256:input}))});
     }
     const receipt={...recipe,revision:'size-only-test',browser:'Offline synthetic Canvas artifact fixture, no browser',composited:true,outputs};
     const save=()=>writeFileSync(proofFile,JSON.stringify(receipt));
     const inspect=()=>spawnSync(check,['--check-alpine-source-color',local,atlas],{encoding:'utf8',timeout:290000});
     save();
     const fine=inspect();assert.equal(fine.status,0,fine.stderr);
     const accepted=JSON.parse(fine.stdout);
     assert.equal(accepted.rendered,false);assert.equal(accepted.provider,false);
     assert.equal(accepted.translatedPlacement,true);assert.equal(accepted.retainedOnMissing,true);assert.equal(accepted.reused,true);
     assert.deepEqual(accepted.bands,outputs.map((b,i)=>({tier:i,name:b.file,bytes:b.bytes,corner:rgb[i]})));
     receipt.outputs[0].sha256='0'.repeat(64);save();
     const wrongDigest=inspect();assert.equal(wrongDigest.status,1);assert.equal(wrongDigest.stdout,'');
     receipt.outputs[0].sha256=hash(readFileSync(join(atlas,outputs[0].file)));
     receipt.outputs[1].inputs[0].sha256='1'.repeat(64);save();
     const crossBand=inspect();assert.equal(crossBand.status,1);assert.equal(crossBand.stdout,'');
     receipt.outputs[1].inputs[0].sha256=input;save();
     writeFileSync(stamp,'stale\n');
     const stale=inspect();assert.equal(stale.status,1);assert.equal(stale.stdout,'');
     console.log(JSON.stringify({rendered:false,provider:false,photoBytes:outputs.reduce((a,b)=>a+b.bytes,0),
       inputTiles:recipe.tiles.length,verifiedAlignedRebase:true,keptLastComplete:true,sourcePinsAndRefusals:3}));
   }
   if(process.env.TAILFIN_CHECK_ALPINE_MOVING==='1'||process.env.TAILFIN_CHECK_ALPINE_MOVING_DENSE==='1'||process.env.TAILFIN_CHECK_ALPINE_MOVING_PHOTO==='1'){
     const ref=new Function('geo','altitude','width',settingLines+'\n'+levelConstants+'\n'+imageryZoom+'\n'+snap+'\n'+
       strip(read('src/world/streaming/tile-layout.ts').split('const CLOSE =').slice(1).map(x=>'const CLOSE ='+x).join(''))
        .replaceAll('export ','')+'\nconst p=detailProfile(altitude,width);return {p,layout:tileLayout(geo,p),snapCoord};');
     const plan=JSON.parse(execFileSync(check,['--plan-alpine-moving-detail'],{encoding:'utf8'}));
     assert.equal(plan.rendered,false);assert.equal(plan.provider,false);assert.equal(plan.windows.length,7);
     assert.equal(plan.windows[2].imagery.length,529);
     for(const band of plan.windows) for(const filenames of [band.elevation,band.imagery]){
       const xy=filenames.map(p=>p.split('/').at(-1).replace('.rgb','').split('-'));
       const axes=[new Set(xy.map(p=>p[0])).size,new Set(xy.map(p=>p[1])).size];
       assert(axes.every(n=>n<=24));assert.equal(filenames.length,axes[0]*axes[1]);
     }
     const cases=[[7000,Infinity],[6500,Infinity],[4500,Infinity],[4500,3970],[4500,2120],[4500,1070],[4500,520]];
     const expectedColor=[],expectedHeight=[];
     for(let i=0;i<cases.length;i++){
       const [altitude,width]=cases[i],q=ref(world,altitude,width),profile=q.p,w=plan.windows[i];
       const step=Math.min(500,profile.recenter*.5);
       const fwd=[-Math.sin(spec.spawn.yaw),-Math.cos(spec.spawn.yaw)];
       const aim=width===Infinity?[spec.spawn.x+fwd[0]*profile.bias,spec.spawn.z+fwd[1]*profile.bias]:[-1320,4820];
       const center=aim.map(x=>q.snapCoord(x,step));
       assert.deepEqual([w.span,w.center,w.snap,w.dem,w.rgb],[profile.window,center,step,q.layout.detail,q.layout.detailColor]);
       assert.deepEqual(w.elevation,sourceFiles('detail','elevation',w.dem,world,center,w.span));
       assert.deepEqual(w.imagery,sourceFiles('detail','imagery',w.rgb,world,center,w.span));
       const h=w.dem===zooms[2][0]?heightValues[2]:600+w.dem;
       const c=w.rgb===zooms[2][1]?paint[2]:[w.rgb,42,201];
       expectedHeight.push(h);expectedColor.push([...c,255]);
       for(const [layer,paths,signal] of [['height',w.elevation,[128+Math.floor(h/256),h%256,0]],['rgb',w.imagery,c]]){
         const bits=join(root,'moving-'+layer+'-'+signal.join('-')+'.rgb');
         if(!existsSync(bits))writeFileSync(bits,Buffer.alloc(tileBytes,Buffer.from(signal)));
         for(const name of paths){
           const target=join(local,name);
           if(!existsSync(target)){
             mkdirSync(join(target,'..'),{recursive:true});linkSync(bits,target);
           }
         }
       }
     }
     const inspect=(...extra)=>spawnSync(check,['--check-alpine-moving-detail',local,...extra],{encoding:'utf8',timeout:240000});
     const run=inspect();assert.equal(run.status,0,run.stderr);
     const kept=JSON.parse(run.stdout);
     assert.deepEqual(kept.spans,[28000,14000,9200,6650,3850,1860,920]);
     assert.deepEqual(kept.pairs,plan.windows.map(w=>[w.dem,w.rgb]));
     assert.deepEqual(kept.firstColors,expectedColor);assert.deepEqual(kept.firstHeights,expectedHeight);
     assert.deepEqual(kept.firstCenter,plan.windows[1].center);
     assert(kept.coarseUnchanged&&kept.fixedControl&&!kept.previousHeld&&!kept.rendered&&!kept.provider);
     const earlier=new Set(plan.windows.slice(0,-1).flatMap(w=>w.imagery));
     const file=join(local,plan.windows.at(-1).imagery.find(p=>!earlier.has(p)));
     const sample=readFileSync(file);rmSync(file);
     const blocked=inspect('expect-missing-macro');assert.equal(blocked.status,0,blocked.stderr);
     const refused=JSON.parse(blocked.stdout);assert(refused.previousHeld&&refused.coarseUnchanged&&refused.fixedControl);
     assert.deepEqual(refused.spans,kept.spans.slice(0,-1));writeFileSync(file,sample);
     if(process.env.TAILFIN_CHECK_ALPINE_MOVING_DENSE==='1'){
       const stock=read('src/world/streaming/dem-stitcher.ts');
       const js=strip(cut(stock,'function samplePixel','export function hasWater')).replaceAll('export function','function');
       const sampler=new Function('const TILE_PX=256,HEIGHT_LUT_MIN=-450,HEIGHT_LUT_MAX=9200;'+
         'const mixCPU=(a,b,t)=>a+(b-a)*t,clampCPU=(x,a,b)=>Math.max(a,Math.min(b,x));'+
         'const worldToTileFrac=(g,x,z,zoom)=>({tx:(g.normX0+x*g.normPerMeter)*2**zoom,ty:(g.normY0+z*g.normPerMeter)*2**zoom});'+
         'const isPolarLatitude=()=>false,isValidTileY=(y,z)=>y>=0&&y<2**z;'+
         'const fallbackGeoElevation=()=>{throw Error("missing full original DEM tile");};'+js+';return createDemGridSampler;')();
       const raster=new Float32Array(256*256),raw=Buffer.alloc(tileBytes);
       for(let j=0;j<raster.length;j++){
         const x=j%256,z=Math.floor(j/256),value=(600+((x*43+z*17)%1800))*256+(x*31+z*11)%256;
         const enc=value+32768*256;raw[j*3]=enc>>16;raw[j*3+1]=(enc>>8)&255;raw[j*3+2]=enc&255;
         raster[j]=value/256;
       }
       const shared=join(root,'dense-moving-gradient.rgb');
       writeFileSync(shared,raw);
       for(const name of new Set(plan.windows.flatMap(x=>x.elevation))){
         const path=join(local,name);rmSync(path);linkSync(shared,path);
       }
       const pending=join(root,'dense-moving-source');
       const output=spawnSync(check,['--prepare-alpine-moving-dense-dem',local,pending],{encoding:'utf8',timeout:320000});
       assert.equal(output.status,0,output.stderr);
       const rawSeal=JSON.parse(readFileSync(join(pending,'moving-detail-seal.json'),'utf8'));
       const emitted=JSON.parse(output.stdout),bands=emitted.bands;
       const sha=bytes=>createHash('sha256').update(bytes).digest('hex');
       assert(!emitted.rendered&&!emitted.provider&&!emitted.hasColor);
       assert.equal(bands.length,9);assert.equal(rawSeal.revision,'size-only-test');assert.equal(rawSeal.version,1);
       assert.deepEqual(rawSeal.planes,bands.map(b=>({file:b.file,sha256:b.sha256,bytes:b.bytes})));
       assert.deepEqual(readdirSync(pending).sort(),
        [...bands.map(b=>b.file),'moving-detail-seal.json','source-revision'].sort());
       let matched=0;
       for(const [i,w] of plan.windows.entries()){
         const b=bands[2+i],n=1536,out=new Float32Array(n*n),[x,z]=w.center,r=w.span/2;
         const allowed=new Set(w.elevation);
         sampler({peekDemCached:(m,x,y)=>allowed.has('detail/elevation/'+m+'/'+x+'-'+y+'.rgb')?raster:null},
            world,{minX:x-r,minZ:z-r,maxX:x+r,maxZ:z+r},n,[w.dem])(out,0,n);
         const received=readFileSync(join(pending,b.file));
         assert.equal(received.length,n*n*4);
         assert.equal(sha(received),b.sha256);
         assert.equal(sha(Buffer.from(out.buffer)),b.sha256,'span '+w.span);
         matched+=n*n;
       }
       const verify=(...more)=>spawnSync(check,['--check-alpine-moving-dense-relief',local,pending,...more],
           {encoding:'utf8',timeout:320000});
       const admitted=verify();assert.equal(admitted.status,0,admitted.stderr);
       assert.deepEqual(JSON.parse(admitted.stdout),{rendered:false,provider:false,spans:kept.spans,
         vertexWordCounts:Array(7).fill(1536*1536),verified:true,keptPriorOnCorrupt:false});
       const fail=join(pending,bands[3].file),bits=readFileSync(fail);
       bits[0]^=1;writeFileSync(fail,bits);
       const invalid=verify('expect-corrupt-first-detail');assert.equal(invalid.status,0,invalid.stderr);
       assert.deepEqual(JSON.parse(invalid.stdout),{rendered:false,provider:false,spans:[28000],
         vertexWordCounts:[1536*1536],verified:false,keptPriorOnCorrupt:true});
       const overwrite=spawnSync(check,['--prepare-alpine-moving-dense-dem',local,pending],{encoding:'utf8',timeout:50000});
       assert.equal(overwrite.status,1);assert.equal(overwrite.stdout,'');
       const startupDEM=new Set(plan.windows[0].elevation);
       const extraDEM=join(local,plan.windows[3].elevation.find(name=>!startupDEM.has(name)));
       rmSync(extraDEM);const refusedDir=join(root,'moving-dense-refused');
       const missing=spawnSync(check,['--prepare-alpine-moving-dense-dem',local,refusedDir],{encoding:'utf8',timeout:320000});
       assert.equal(missing.status,1);assert.equal(missing.stdout,'');assert(!existsSync(refusedDir));
       assert.equal(readdirSync(root).filter(name=>name.startsWith('.tailfin-alpine-dem-')).length,0);
       linkSync(shared,extraDEM);
       console.log(JSON.stringify({rendered:false,provider:false,movingDenseWords:matched,hashSealedWindows:9,
         corruptedNextWindowRetainedPrior:true,outputDirectoryNotReplaced:true,noPartialOutputOnMissing:true}));
     }
     if(process.env.TAILFIN_CHECK_ALPINE_MOVING_PHOTO==='1'){
       const script='native/scripts/prepare-alpine-color.mjs';
       const recipe=(...opts)=>JSON.parse(execFileSync(process.execPath,[script,...opts],{encoding:'utf8',timeout:30000}));
       const prepared=[recipe('--plan'),...kept.spans.slice(1).map(w=>recipe('--plan-detail',String(w)))];
       assert.deepEqual(prepared.slice(1).map(p=>p.tiles.length),[627,1040,654,790,822,786]);
       const folder=join(root,'moving-photo-fixtures');mkdirSync(folder);
       writeFileSync(join(folder,'source-revision'),'size-only-test\n');
       const hash=b=>createHash('sha256').update(b).digest('hex');
       const colors=[];
       let total=0;
       for(const [i,recipe] of prepared.entries()){
         assert.equal(recipe.rendered,false);assert.equal(recipe.provider,false);
         if(i)assert.equal(recipe.profileSpan,kept.spans[i]);
         const rgb=[19+i*21,76+i*11,176-i*19,255];
         const outputs=recipe.bands.map(band=>{
           const bytes=Buffer.alloc(band.bytes,Buffer.from(rgb)),file=band.filename;
           writeFileSync(join(folder,file),bytes);total+=bytes.length;
           return {file,bytes:bytes.length,sha256:hash(bytes),
             inputs:band.tiles.map(tile=>({tile,sha256:hash('authorized synthetic tile #'+tile)}))};
         });
         colors.push(rgb);
         const name=i?'alpine-color-'+recipe.profileSpan+'-receipt.json':'alpine-color-receipt.json';
         writeFileSync(join(folder,name),JSON.stringify({...recipe,revision:'size-only-test',
           browser:'Synthetic color input acceptance, no Canvas renderer',composited:true,outputs}));
       }
       assert.equal(total,553648128);
       const verify=(...extra)=>spawnSync(check,['--check-alpine-moving-source-color',local,folder,...extra],
          {encoding:'utf8',timeout:490000});
       const accepted=verify();assert.equal(accepted.status,0,accepted.stderr);
       assert.deepEqual(JSON.parse(accepted.stdout),{rendered:false,provider:false,spans:kept.spans,
         admittedBytes:total,colors,verified:true,heldOnMissing:false,rebase:true});
       // Refuse a bad revision with all nine correctly hashed texture files still present.
       const file=join(folder,'alpine-color-920-receipt.json'),exact=readFileSync(file,'utf8'),bad=JSON.parse(exact);
       bad.revision='stale-source';writeFileSync(file,JSON.stringify(bad));
       const refused=verify();assert.equal(refused.status,1);assert.equal(refused.stdout,'');
       writeFileSync(file,exact);
       const missing=join(folder,prepared[1].bands[0].filename);rmSync(missing);
       const held=verify('expect-missing-first-detail');assert.equal(held.status,0,held.stderr);
       assert.deepEqual(JSON.parse(held.stdout),{rendered:false,provider:false,spans:[28000],
         admittedBytes:150994944,colors:colors.slice(0,1),verified:false,heldOnMissing:true,rebase:true});
       console.log(JSON.stringify({rendered:false,provider:false,movingPhotoBytes:total,
         sourceSide:4096,windows:kept.spans,missingNextRetained:true,staleReceiptRejected:true}));
     }
     console.log(JSON.stringify({rendered:false,provider:false,stockDetailSpans:kept.spans,
        exactSourceZooms:kept.pairs,keptPriorOnMissing:true,fixedLegacyUnchanged:true,
        pairsRead:plan.windows.reduce((n,w)=>n+w.elevation.length+w.imagery.length,0)}));
   }
   const missing=join(local,plain.bands[2].imagery.required[5]);rmSync(missing);refused();
   console.log(JSON.stringify({rendered:false,provider:false,exactLocalWindows:3,
     loadedFiles:counts.flat().reduce((a,b)=>a+b,0),retainedRouteOnMissing:proof.keptMissingRoute,
     rejectsMissingSourceAndOrdinaryBudget:true}));
 }
 const invalidRoot=spawnSync(check,['--plan-alpine-source',join(local,'missing')],{encoding:'utf8'});
 assert.equal(invalidRoot.status,1);assert.equal(invalidRoot.stdout,'');
 return counts;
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
 const expectedGeo=geo.coordinates(anchor,spec.spawn.x,spec.spawn.z);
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
   maxOldMidDelta,maxOldDetailDelta,sourceInventory:supplyCase(),refusals:refused}));
}finally{rmSync(root,{recursive:true,force:true});}
