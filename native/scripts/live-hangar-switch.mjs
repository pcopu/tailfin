import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,writeFileSync,readFileSync,symlinkSync,rmSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes as strip} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':src/'+p+'.ts'],{encoding:'utf8'});
const noImports=text=>text.replace(/^import [^]*?;\s*$/gm,'');
const extract=(s,n)=>s.match(new RegExp('export function '+n+'\\([^]*?\\n}'))[0];
const math=read('engine/core/math'),defs=['clamp','damp','wrapAngleRad'].map(k=>extract(math,k)).join('\n');
const source=new Function('const METERS_TO_FEET=1/0.3048,CRUISE_ALTITUDE_METERS=12000,CRUISE_ALTITUDE_FT=Math.round(CRUISE_ALTITUDE_METERS*METERS_TO_FEET),CRUISE_ISA_OAT_C=-56;'+
 strip(noImports(defs+'\n'+['config/flight-profiles','config/regions.catalog','simulation/flight-atmosphere','simulation/lateral-control',
 'simulation/propulsion','simulation/fixed-wing','config/camera-profiles'].map(p=>noImports(read(p))).join('\n'))).replaceAll('export ','')+
 '; return {createFixedWingModel,LIGHT_CRUISE,HEAVY_CRUISE,LIGHT_CAMERA,HEAVY_CAMERA,resolveCamera};')();
const configs={
 light:[...read('config/cirrus-nodes').split('} as const;')[0].matchAll(/: '([^']+)'/g)].map(x=>x[1]),
 heavy:[...read('config/fleet.catalog').split('requiredNodes: [')[1].split(']')[0].matchAll(/'([^']+)'/g)].map(x=>x[1])
};
assert.equal(configs.light.length,21);assert.equal(configs.heavy.length,16);
function fixture(type,missing='',wrongUV=false,stamp=null){
 const nodes=configs[type].filter(x=>x!==missing).map(name=>{
   let node={name};
   if(name==='Pilot_Eye_Anchor')node.translation=type==='heavy'?[-.45,1.4,-32]:[.04,1.1,-.38];
   if(name.startsWith('Jet'))node.extras={hinge:[1,.1,0]};
   return node;
 }),materials=[],meshes=[];
 const attach=(name,material,{uv=true,child=false}={})=>{
   const i=nodes.findIndex(n=>n.name===name);
   if(i<0)return;
   if(child){
     nodes[i].children??=[];
     nodes[i].children.push(nodes.length);
     nodes.push({name:'Fixture_'+material,mesh:meshes.length});
   }else nodes[i].mesh=meshes.length;
   meshes.push({primitives:[{attributes:{POSITION:0,NORMAL:1,...(uv?{TEXCOORD_0:2}:{})},material:materials.length}]});
   materials.push({name:material});
 };
 if(type==='light'){
   attach('Fuselage_Body','Mat_FuselagePaint');attach('MFD_PFD_Screen','Mat_CockpitScreenPFD');
 }else{
   for(const m of ['Skin','Wing','Glass','Beacon'])attach('Airframe',m,{child:true});
   for(const m of ['Panes','Readout','Lamps'])attach('FlightDeck',m,{child:true,uv:m!=='Panes'||!wrongUV});
 }
 const child=new Set(nodes.flatMap(n=>n.children??[]));
 const raw=Buffer.alloc(96);
 [0,0,0,1,0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1].forEach((n,i)=>raw.writeFloatLE(n,i*4));
 const doc={asset:{version:'2.0'},scene:0,scenes:[{nodes:nodes.map((_,i)=>i).filter(i=>!child.has(i))}],nodes,materials,meshes,
  buffers:[{byteLength:raw.length}],bufferViews:[{buffer:0,byteOffset:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},
  {buffer:0,byteOffset:72,byteLength:24}],accessors:['VEC3','VEC3','VEC2'].map((type,bufferView)=>({type,bufferView,count:3,componentType:5126}))};
 if(stamp)doc.extras={tailfinLocalFinish:stamp};
 let json=Buffer.from(JSON.stringify(doc));json=Buffer.concat([json,Buffer.alloc((4-json.length%4)%4,32)]);
 const h=Buffer.alloc(20),b=Buffer.alloc(8);
 h.writeUInt32LE(0x46546c67);h.writeUInt32LE(2,4);h.writeUInt32LE(28+json.length+raw.length,8);
 h.writeUInt32LE(json.length,12);h.writeUInt32LE(0x4e4f534a,16);
 b.writeUInt32LE(raw.length);b.writeUInt32LE(0x004e4942,4);
 return Buffer.concat([h,json,b,raw]);
}
const root=mkdtempSync(join(tmpdir(),'tailfin-live-hangar-')),cirrus=join(root,'sr22t'),airbus=join(root,'a350-1000');
const cli='native/.build/debug/TailfinMetal',run=(from,to)=>spawnSync(cli,['--check-hangar-switch',root,from,to,'stock'],{encoding:'utf8'});
const close=(a,b,t=1e-9)=>assert(Math.abs(a-b)<=t,`${a} vs ${b}`);
try{
 mkdirSync(cirrus);mkdirSync(airbus);writeFileSync(join(cirrus,'stock.glb'),fixture('light'));writeFileSync(join(airbus,'stock.glb'),fixture('heavy'));
 for(const [from,to] of [['light','heavy'],['heavy','light']]){
   const r=run(from,to);assert.equal(r.status,0,r.stderr);
   const report=JSON.parse(r.stdout);
   assert.equal(report.profile,to);
   assert.equal(report.vertices,to==='heavy'?21:6);assert.equal(report.surfaces,to==='heavy'?7:2);
   (to==='heavy'?[-.45,1.4,-32]:[.04,1.1,-.38]).forEach((x,i)=>close(x,report.pilotEye[i]));
   assert.equal(report.timeline.length,21);
   for(const row of report.timeline){
     const b=row.before,a=row.after;
     const upstreamBefore={
       pose:{x:b.position[0],y:b.position[1],z:b.position[2],vx:b.velocity[0],vy:b.velocity[1],vz:b.velocity[2],yawRad:b.yaw,pitchRad:b.pitch,bankRightRad:b.bank},
       telemetry:{flaps:b.flaps,gLoad:b.load,rpm:b.rpm,weather:'golden-cumulus',inCloud:0,region:'swiss-alps',tourWaypointIndex:1},
       autopilot:b.autopilot,flapsTarget:b.targetFlaps,elevator:b.elevator,headingHoldRad:1.03,
       getAltitudeState(){return {selectedAltM:b.selected,msaFloorM:b.msa,effectiveTargetAltM:b.effective};}
     };
     const expected=source.createFixedWingModel(to==='heavy'?source.HEAVY_CRUISE:source.LIGHT_CRUISE,
       {sampleElevation:()=>row.ground},upstreamBefore);
     const p=expected.pose,v=expected.telemetry;
     [p.x,p.y,p.z].forEach((n,i)=>close(n,a.position[i]));[p.vx,p.vy,p.vz].forEach((n,i)=>close(n,a.velocity[i],1e-6));
     for(const [n,my] of [[p.yawRad,a.yaw],[p.pitchRad,a.pitch],[p.bankRightRad,a.bank],[v.rpm,a.rpm],[v.gLoad,a.load],
          [v.flaps,a.flaps],[expected.flapsTarget,a.targetFlaps],[v.throttle,a.throttle],[expected.elevator,a.elevator],
          [expected.aileron,a.aileron],[expected.rudder,a.rudder],[expected.getAltitudeState().selectedAltM,a.selected],
          [expected.getAltitudeState().msaFloorM,a.msa],[expected.getAltitudeState().effectiveTargetAltM,a.effective]])close(n,my);
     assert.equal(a.autopilot,expected.autopilot);
     const names=['chase','cockpit','wing','airToAir','valley','survey','formation'];
     const profile=to==='heavy'?source.HEAVY_CAMERA:source.LIGHT_CAMERA;
     assert.equal(names[row.newCamera-1],source.resolveCamera(profile,names[row.oldCamera-1]));
     close(row.newLook.pitch,row.newCamera===2 ? profile.cockpit.pitchDeg*Math.PI/180:0);
     close(row.newLook.yaw,0);close(row.newLook.zoom,1);
   }
 }
 for(const bad of [fixture('light'),fixture('heavy','FlightDeck'),fixture('heavy','Pilot_Eye_Anchor'),fixture('heavy','JetYaw'),fixture('heavy','',true),Buffer.alloc(40)]){
   writeFileSync(join(airbus,'stock.glb'),bad);assert.notEqual(run('light','heavy').status,0);
   assert.equal(run('heavy','light').status,0,'Opposite compatible local aircraft remains usable.');
 }
 writeFileSync(join(airbus,'stock.glb'),fixture('heavy'));
 const code=execFileSync('git',['show',pin+':docs/sharing.md'],{encoding:'utf8'}).split('\n').find(x=>x.startsWith('tf:'));
 const terrain=join(root,'surface'),from=[46.7,8.02],to=[67.98178,12.90236],zoom=7,count=2**zoom;
 const pair=(point,metres,includeImagery)=>{
   const [lat,lon]=point,tx=Math.floor((lon+180)/360*count),ty=Math.floor((1-Math.asinh(Math.tan(lat*Math.PI/180))/Math.PI)/2*count);
   for(const layer of includeImagery ? ['elevation','imagery']:['elevation']){
     const folder=join(terrain,layer,String(zoom));mkdirSync(folder,{recursive:true});
     const tile=Buffer.alloc(256*256*3);
     for(let i=0;i<tile.length;i+=3)tile.set(layer==='elevation'?[128+Math.floor(metres/256),metres%256,0]:[30,84,115],i);
     for(let dy=-1;dy<=1;dy++)for(let dx=-1;dx<=1;dx++)writeFileSync(join(folder,(tx+dx)+'-'+(ty+dy)+'.rgb'),tile);
   }
 };
 pair(from,1400,true);pair(to,260,false);
 writeFileSync(join(terrain,'surface.json'),JSON.stringify({latitude:from[0],longitude:from[1],spacing:450,baseDEM:zoom,baseColor:zoom}));
 const linked=(...more)=>JSON.parse(execFileSync(cli,['--check-cross-aircraft-atlas',root,terrain,from.join(','),code,'light',...more]));
 for(const incomplete of [linked(),linked('--cancelled')]){
   assert.equal(incomplete.target,undefined);assert(incomplete.unchanged&&incomplete.isolated);
 }
 pair(to,260,true);
 const admitted=linked();
 assert(admitted.unchanged&&admitted.isolated);assert.equal(admitted.target,'a350-1000');
 assert.equal(admitted.frame.frame.shotId,7);assert.equal(admitted.frame.frame.view.target.fov,32);
 assert.equal(admitted.frame.frame.weather,'golden-cumulus');assert.equal(admitted.frame.frame.view.target.z,5479);
 assert.equal(linked('--cancelled').target,undefined);
 writeFileSync(join(airbus,'stock.glb'),fixture('heavy','FlightDeck'));
 const invalid=linked();assert.equal(invalid.target,undefined);assert(invalid.unchanged&&invalid.isolated);
 writeFileSync(join(airbus,'stock.glb'),fixture('heavy'));
 const photoID='008F2DE0-310B-49C8-A6E7-F49C3D2E0BA3',album=join(root,'album'),entry=join(album,photoID);
 mkdirSync(entry,{recursive:true});
 const originalPNG=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=','base64');
 for(const name of ['original.png','thumbnail.png'])writeFileSync(join(entry,name),originalPNG);
 const photo={id:photoID,captured:1714500000123,width:1,height:1,version:1,
   frame:{lat:to[0]+.0000001,lon:to[1]-.0000001,altM:6438.321,headingDeg:182.107,aircraft:'heavy',
          weather:'golden-cumulus',daylight:'midday',shotId:7,orbit:{yaw:.14567891,pitch:.42361928,zoom:1.117652},
          conditions:{sunElevation:19.717124,sunAzimuth:241.956789,coverage:.511234,
                      subject:{latitude:68.018789,longitude:13.021345,fov:32.0123,elevation:261.134}}}};
 const manifest=join(entry,'photo.json'),bytes=JSON.stringify(photo);writeFileSync(manifest,bytes);
 const sourceRestore=read('navigation/flight-frame').slice(read('navigation/flight-frame').indexOf('export async function restoreFrame'));
 const originalRestore=new Function(strip(sourceRestore).replaceAll('export ','')+';return restoreFrame;')();
 const calls=[],originalInput={...photo.frame,aircraft:'a350-1000',view:photo.frame.orbit,
   sunElevation:photo.frame.conditions.sunElevation,sunAzimuth:photo.frame.conditions.sunAzimuth,cloudCoverage:photo.frame.conditions.coverage};
 let profile='sr22t';
 await originalRestore({
   getMetrics:()=>({aircraft:profile}),setAircraft:(arg)=>{profile=arg;calls.push(['aircraft',arg]);},
   setShot:arg=>calls.push(['shot',arg]),teleportToLocation:arg=>calls.push(['location',arg]),
   setCloudCoverage:arg=>calls.push(['coverage',arg]),setWeather:arg=>calls.push(['weather',arg]),
   setTimeOfDay:(a,b)=>calls.push(['sun',[a,b]])
 },originalInput);
 assert.deepEqual(calls.map(row=>row[0]),['aircraft','shot','location','coverage','weather','sun']);
 const revisit=(...more)=>JSON.parse(execFileSync(cli,['--check-album-regional-revisit',album,photoID,terrain,from.join(','),'light',root,...more]));
 const restored=revisit();
 assert(restored.unchanged&&restored.isolated);assert.equal(restored.aircraft,calls[0][1]);
 assert.equal(restored.shot,calls[1][1]);assert.deepEqual(restored.orbit,calls[2][1].view);
 assert.equal(restored.position[1],calls[2][1].recommendedAltM);close(restored.yaw,-calls[2][1].headingDeg*Math.PI/180);
 assert.equal(restored.weather,calls[4][1]);assert.equal(restored.conditions.coverage,calls[3][1]);
 assert.deepEqual([restored.conditions.sunElevation,restored.conditions.sunAzimuth],calls[5][1]);
 assert.deepEqual(restored.conditions.subject,photo.frame.conditions.subject);
 assert.equal(revisit('--cancelled').aircraft,undefined);
 writeFileSync(join(airbus,'stock.glb'),fixture('heavy','Pilot_Eye_Anchor'));
 const wrong=revisit();assert(wrong.unchanged&&wrong.isolated);assert.equal(wrong.aircraft,undefined);
 writeFileSync(join(airbus,'stock.glb'),fixture('heavy'));
 const far=structuredClone(photo);far.frame.conditions.subject.latitude=64;writeFileSync(manifest,JSON.stringify(far));
 const unframed=revisit();assert(unframed.unchanged&&unframed.isolated);assert.equal(unframed.aircraft,undefined);
 writeFileSync(manifest,bytes);
 assert.equal(revisit().orbit.yaw,photo.frame.orbit.yaw);
 // New v1 records pin the aircraft and prepared finish by identity. The
 // ordinary factory preference remains unset after an archive lookup.
 const finish={livery:'meridian',airline:{visible:true,text:'ALBUM FIXTURE'},
   github:{visible:false,text:'fixture'},x:{visible:false,text:'fixture'}};
 const stamp={aircraft:'a350-1000',source:pin,finish,bound:['Skin','Wing','Fin'],unbound:[]};
 const version=fixture('heavy','',false,stamp),digest=createHash('sha256').update(version).digest('hex');
 const variant=join(airbus,digest+'.glb');
 writeFileSync(variant,version);
 writeFileSync(join(airbus,digest+'.json'),JSON.stringify({schema:1,bytes:version.length,digest,...stamp}));
 const pinned=structuredClone(photo);pinned.frame.appearance={modelSHA256:digest};
 const pinnedBytes=JSON.stringify(pinned);writeFileSync(manifest,pinnedBytes);
 const presented=revisit();assert.equal(presented.reopenedModel,digest);
 assert.equal(presented.finish,'meridian');assert(presented.unchanged&&presented.isolated&&presented.confirmed);
 assert.equal(revisit('--cancelled').reopenedModel,undefined);
 const useSame=(...more)=>JSON.parse(execFileSync(cli,['--check-album-regional-revisit',album,photoID,terrain,from.join(','),'heavy',root,...more]));
 const active=useSame('--active-model',digest);assert.equal(active.aircraft,'a350-1000');
 assert.equal(active.reopenedModel,undefined);assert(active.unchanged&&active.isolated);
 assert.equal(useSame('--active-model','0'.repeat(64)).reopenedModel,digest);
 // A preliminary read cannot silently revisit a replaced file of the same ID.
 const oldGallery=join(root,'gallery-snapshot'),oldEntry=join(oldGallery,photoID);
 mkdirSync(oldEntry,{recursive:true});writeFileSync(join(oldEntry,'photo.json'),bytes);
 const stale=revisit('--gallery-snapshot',oldGallery);assert(!stale.confirmed&&!stale.aircraft&&stale.unchanged);
 writeFileSync(join(oldEntry,'photo.json'),pinnedBytes);
 assert(revisit('--gallery-snapshot',oldGallery).confirmed);
 rmSync(join(oldEntry,'photo.json'));symlinkSync(manifest,join(oldEntry,'photo.json'));
 assert(!revisit('--gallery-snapshot',oldGallery).confirmed);
 assert.equal(readFileSync(manifest,'utf8'),pinnedBytes);
 assert.deepEqual(readFileSync(join(entry,'original.png')),originalPNG);
 assert.deepEqual(readFileSync(join(entry,'thumbnail.png')),originalPNG);
 writeFileSync(variant,Buffer.concat([version.subarray(0,-1),Buffer.from([255])]));
 const substituted=revisit();assert(substituted.confirmed&&substituted.unchanged&&!substituted.aircraft);
 writeFileSync(variant,version);
 for(const appearance of [
   {modelSHA256:'0'.repeat(64)},{modelSHA256:digest,paintSHA256:'1'.repeat(64)},
   {modelSHA256:digest,sessionDraft:'BA8D965F-3650-4501-875D-7AE4377ADF75'}
 ]){
   writeFileSync(manifest,JSON.stringify({...pinned,frame:{...pinned.frame,appearance}}));
   const rejected=revisit();assert(rejected.confirmed&&rejected.isolated&&rejected.unchanged&&!rejected.aircraft);
 }
 for(const frame of [{...photo.frame,appearance:{modelSHA256:'../../stock.glb'}},
   {...photo.frame,appearance:{modelSHA256:digest,githubMarkSHA256:digest}},
   {...photo.frame,altM:1e30}]){
   writeFileSync(manifest,JSON.stringify({...pinned,frame}));
   const rejected=revisit();assert(!rejected.confirmed&&rejected.unchanged&&!rejected.aircraft);
 }
 writeFileSync(manifest,pinnedBytes);
 assert.equal(revisit().reopenedModel,digest);
 // The browser closes its album only after restoration is accepted.
 const browserAlbum=execFileSync('git',['show',pin+':src/ui/album/Album.tsx'],{encoding:'utf8'});
 assert.match(browserAlbum,/await revisitPhoto\(handle, current\);\s+close\(\);/);
 let closed=false;
 await assert.rejects(async()=>{
   await originalRestore({getMetrics:()=>({aircraft:'sr22t'}),setAircraft:async()=>{}},originalInput);
   closed=true;
 },/superseded/);
 assert.equal(closed,false);
 console.log('Album archive restores only the exact admitted finish, keeps the current scene on cancellation/unavailable or modified inputs, and refuses stale/symlink gallery records and unbounded altitude.');
 console.log('Original album restoration: exact unrounded saved pose/conditions across airframes/regions; missing look target, incompatible aircraft and cancellation isolate the old scene.');
 console.log('Pinned A350 Flyby verified with disjoint local DEM+imagery and compatible GLB; cancellation, missing imagery and wrong airframe keep old snapshot.');
 console.log('42 original in-flight model transitions and focus resets, both directions, complete named local GLB on both sides and six incompatible candidates rejected.');
}finally{rmSync(root,{recursive:true,force:true});}
