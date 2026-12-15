import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,writeFileSync,rmSync} from 'node:fs';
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
function fixture(type,missing='',wrongUV=false){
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
 console.log('42 original in-flight model transitions and focus resets, both directions, complete named local GLB on both sides and six incompatible candidates rejected.');
}finally{rmSync(root,{recursive:true,force:true});}
