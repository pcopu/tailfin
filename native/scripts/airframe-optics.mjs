import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync,spawnSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const src=p=>types(get(p).replace(/^import [^]*?;\s*$/gm,'')).replaceAll('export ','');
class Material {constructor(m){Object.assign(this,{name:m.name||'',emissiveIntensity:m.extensions?.KHR_materials_emissive_strength?.emissiveStrength??1,opacity:1});}}
class Mesh {constructor(n,m){this.name=n;this.material=m;this.rotation={x:0,y:0,z:0,clone(){return {...this}},set(x,y,z){Object.assign(this,{x,y,z});}};}}
const three={Mesh,MeshStandardMaterial:Material,MathUtils:{clamp:(v,a,b)=>Math.max(a,Math.min(v,b))}};
const bind=new Function('THREE','isMesh',[
  'src/config/cirrus-nodes.ts','src/aircraft/navigation-lights.ts','src/aircraft/models/sr22t/animation.ts',
].map(src).join('\n')+';return bindCirrusControls;')(three,o=>o instanceof Mesh);
const actualMaterials=[
 {name:'Mat_PropBlade',alphaMode:'BLEND'},{name:'Mat_PropBlur',alphaMode:'BLEND',pbrMetallicRoughness:{baseColorTexture:{index:0}}},
 {name:'Mat_NavWhite',emissiveFactor:[.5,.25,.125],extensions:{KHR_materials_emissive_strength:{emissiveStrength:0}}},
 {name:'Mat_NavGreen',emissiveFactor:[0,.5,0],emissiveTexture:{index:0},extensions:{KHR_materials_emissive_strength:{emissiveStrength:2.5}}},
 {name:'Mat_LandingBeam',emissiveFactor:[1,.5,0],extensions:{KHR_materials_emissive_strength:{emissiveStrength:.25}}},
 {name:'Generic',emissiveFactor:[.25,.25,.25]},
];
const entries=[['Prop_Hub',0],['Prop_BlurDisk',1],['NavLight_Tail',2],['NavLight_Stbd',3],['LandingLight_L',4],['Panel',5],['LandingLight_R',5]];
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg==','base64');
const root=mkdtempSync(join(tmpdir(),'tailfin-optics-')),file=join(root,'plane.glb');
function fixture(change=()=>{}){
 const geometry=Buffer.alloc(96);
 [0,0,0,1,0,0,0,1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1].forEach((v,i)=>geometry.writeFloatLE(v,i*4));
 const bin=Buffer.concat([geometry,png,Buffer.alloc((4-png.length%4)%4)]);
 const d={asset:{version:'2.0'},scene:0,scenes:[{nodes:entries.map((_,i)=>i)}],
  nodes:entries.map(([name],mesh)=>({name,mesh})),meshes:entries.map(([,material])=>({primitives:[{material,attributes:{POSITION:0,NORMAL:1,TEXCOORD_0:2}}]})),
  materials:structuredClone(actualMaterials),buffers:[{byteLength:bin.length}],
  bufferViews:[{buffer:0,byteOffset:0,byteLength:36},{buffer:0,byteOffset:36,byteLength:36},
               {buffer:0,byteOffset:72,byteLength:24},{buffer:0,byteOffset:96,byteLength:png.length}],
  images:[{bufferView:3,mimeType:'image/png'}],textures:[{source:0}],extensionsRequired:['KHR_materials_emissive_strength'],
  accessors:[{bufferView:0,componentType:5126,count:3,type:'VEC3'},{bufferView:1,componentType:5126,count:3,type:'VEC3'},
    {bufferView:2,componentType:5126,count:3,type:'VEC2'}]};
 change(d);
 let s=JSON.stringify(d);while(s.length%4)s+=' ';
 const h=Buffer.alloc(20),b=Buffer.alloc(8);
 h.writeUInt32LE(0x46546c67,0);h.writeUInt32LE(2,4);h.writeUInt32LE(28+s.length+bin.length,8);
 h.writeUInt32LE(s.length,12);h.writeUInt32LE(0x4e4f534a,16);
 b.writeUInt32LE(bin.length,0);b.writeUInt32LE(0x004e4942,4);
 writeFileSync(file,Buffer.concat([h,Buffer.from(s),b,bin]));
}
const shell='native/.build/debug/TailfinMetal',inspect=['--inspect-airframe-optics',file];
try {
 fixture();
 const entriesActual=JSON.parse(execFileSync(shell,[...inspect,'--experimental']));
 assert.deepEqual(entriesActual.map(v=>[v.prop,v.lamp,v.propImage,v.emissiveImage]),[
   [1,0,false,false],[2,0,true,false],[0,1,false,false],[0,2,false,true],[0,3,false,false],[0,3,false,false],[0,3,false,false]]);
 const originalMaterials=actualMaterials.map(x=>new Material(x)),meshes=entries.map(([n,id])=>new Mesh(n,originalMaterials[id]));
 const original=bind({traverse:cb=>meshes.forEach(cb)});
 const results=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--airframe-optics-effect-values',file]));
 assert.equal(results.length,96);
 for(const [i,row] of results.entries()){
   original({dt:1/60,elapsed:i*.019,rpm:i*167%3100,throttle:.54,flapsActual:(i%7)/6,aileronDeflection:0,elevatorDeflection:0,
     rudderDeflection:0,weather:['sky-clear','imc-storm','overcast-rain','thunderstorm'][i%4],cameraMode:i%2?'wing':'cockpit'});
   row.forEach(([a,lamp],j)=>{
     const m=meshes[j].material;
     assert(Math.abs(a-m.opacity)<1e-6);assert(Math.abs(lamp-m.emissiveIntensity)<1e-6);
   });
 }
 assert.notEqual(spawnSync(shell,inspect).status,0);
 fixture(d=>{d.extensionsRequired=[];d.materials.slice(0,2).forEach(m=>m.alphaMode='OPAQUE');});
 assert(JSON.parse(execFileSync(shell,inspect)).every(v=>v.lamp===0&&v.prop===0&&v.emission.every(x=>x===0)));
 for(const key of ['node','material']){
   fixture(d=>{
     d.materials[5].alphaMode='BLEND';
     if(key==='node'){d.nodes[5].name='Canopy_Glass';d.nodes[6].name='Canopy_Glass';}
     else d.materials[5].name='Mat_CanopyGlass';
   });
   assert.deepEqual(JSON.parse(execFileSync(shell,[...inspect,'--experimental'])).map(v=>v.canopy),
                    [false,false,false,false,false,true,true]);
 }
 fixture(d=>d.materials[5].name='Mat_CockpitBacklight');
 assert.deepEqual(JSON.parse(execFileSync(shell,[...inspect,'--experimental'])).map(v=>v.backlight),
                  [false,false,false,false,false,true,true]);
 for(const key of ['node','material']){
   fixture(d=>{if(key==='node')d.nodes[5].name='MFD_PFD_Screen';else d.materials[5].name='Mat_CockpitScreenPFD';});
   assert.equal(JSON.parse(execFileSync(shell,[...inspect,'--experimental']))[5].pfd,true);
   fixture(d=>{d.nodes[5].name='MFD_PFD_Screen';delete d.meshes[5].primitives[0].attributes.TEXCOORD_0;});
   assert.equal(JSON.parse(execFileSync(shell,[...inspect,'--experimental']))[5].pfd,false);
 }
 for(const key of ['node','material']){
   fixture(d=>{if(key==='node')d.nodes[5].name='MFD_Nav_Screen';else d.materials[5].name='Mat_CockpitScreenMFD';});
   assert.equal(JSON.parse(execFileSync(shell,[...inspect,'--experimental']))[5].mfd,true);
 }
 fixture(d=>d.materials[5].name='Readout');
 assert.deepEqual(JSON.parse(execFileSync(shell,[...inspect,'--experimental'])).map(v=>v.airbusReadout),
                  [false,false,false,false,false,true,true]);
 fixture(d=>d.materials[5].name='Panes');
 assert.deepEqual(JSON.parse(execFileSync(shell,[...inspect,'--experimental'])).map(v=>v.airbusPanes),
                  [false,false,false,false,false,true,true]);
 for(const change of [
   d=>d.materials[5].alphaMode='BLEND',
   d=>delete d.meshes[3].primitives[0].attributes.TEXCOORD_0,
   d=>d.materials[4].emissiveFactor=[-1,0,0],
   d=>d.materials[4].extensions.KHR_materials_emissive_strength.emissiveStrength=1000,
   d=>d.images[0].uri='elsewhere.png',
   d=>d.extensionsRequired.push('UNKNOWN_EXTENSION')
 ]){
   fixture(change);assert.notEqual(spawnSync(shell,[...inspect,'--experimental']).status,0);
 }
 console.log('Aircraft optics: 96 pinned frames / 1,344 surface opacity/emissive values, both prop surfaces, shared-material lighting and six malformed/unsupported fixture refusals.');
 const dataQuery=(...args)=>JSON.parse(execFileSync(shell,['--inspect-airframe-data-maps',file,...args]));
 const addMaps=d=>{
   const mat=d.materials[5];mat.name='Mat_FuselagePaint';
   mat.normalTexture={index:0,scale:.41};
   mat.occlusionTexture={index:0,strength:.71};
   mat.pbrMetallicRoughness={baseColorTexture:{index:0},metallicRoughnessTexture:{index:0},roughnessFactor:.24,metallicFactor:.63};
 };
 fixture(addMaps);
 const slots=dataQuery('0.6','standard');
 assert.equal(slots[5].color,slots[5].maps.normal);
 assert.equal(slots[5].maps.normal,slots[5].maps.arm);
 assert.equal(slots[5].maps.normal,slots[5].maps.ao);
 const eps=(a,b)=>Math.abs(a-b)<1e-6;
 slots[5].factors.forEach((v,i)=>assert(eps(v,[.41,.71,.24,.63][i])));
 const pinned=get('src/aircraft/models/sr22t/materials.ts');
 const update=get('src/aircraft/models/sr22t/assemble.ts');
 const read=n=>+pinned.match(n)[1];
 const wet=+update.match(/mat.roughness = THREE.MathUtils.lerp\(1, ([.0-9]+), rainWetness\)/)[1];
 const expected=[read(/mat.normalScale.set\(([.0-9]+)/),read(/mat.aoMapIntensity = ([.0-9]+)/),1+(wet-1)*.6,1];
 dataQuery('0.6','cirrus')[5].factors.forEach((v,i)=>assert(eps(v,expected[i])));
 fixture(d=>{
   addMaps(d);
   d.samplers=[{magFilter:9728,minFilter:9728,wrapS:33071,wrapT:33071}];
   d.textures.push({source:0,sampler:0},{source:0},{source:0});
   d.materials[5].normalTexture.index=1;
   d.materials[5].occlusionTexture.index=2;
   d.materials[5].pbrMetallicRoughness.metallicRoughnessTexture.index=3;
 });
 const separate=dataQuery('0.6','standard')[5];
 assert.equal(new Set([separate.color,separate.maps.normal,separate.maps.arm,separate.maps.ao]).size,4);
 for(const change of [
  d=>d.materials[5].normalTexture.texCoord=1,
  d=>d.materials[5].normalTexture.extensions={KHR_texture_transform:{}},
  d=>d.materials[5].normalTexture.scale=99,
  d=>d.materials[5].occlusionTexture.strength=-.03,
  d=>d.materials[5].pbrMetallicRoughness.roughnessFactor=1.2,
  d=>delete d.meshes[5].primitives[0].attributes.TEXCOORD_0,
  d=>d.images[0].uri='outside.png',
  d=>d.materials[5].pbrMetallicRoughness.metallicRoughnessTexture.index=99
 ]){
   fixture(d=>{addMaps(d);change(d);});
   assert.notEqual(spawnSync(shell,['--inspect-airframe-data-maps',file,'0.6','cirrus']).status,0);
 }
 console.log('One actual embedded GLB exercises shared color/normal/ARM/AO ownership, exact source fuselage factors, and eight auxiliary-map refusals.');
 function cabinFixture(d,name,parent) {
   const mat=d.materials[5];
   mat.name=name;mat.normalTexture={index:1};mat.occlusionTexture={index:2};
   mat.pbrMetallicRoughness={baseColorTexture:{index:0},metallicRoughnessTexture:{index:2}};
   d.images=[{...d.images[0],name:'cockpit_color'},{...d.images[0],name:'cockpit_normal'},{...d.images[0],name:'cockpit_arm'}];
   d.textures=[{source:0},{source:1},{source:2}];
   d.nodes[5].name=parent==='Fuselage_Body' ? 'SeatPadding':'Seat';
   d.nodes[5].scale=[2,3,0.5];
   if(parent) {
     d.scenes[0].nodes=d.scenes[0].nodes.filter(x=>x!==5);
     d.scenes[0].nodes.push(d.nodes.length);
     d.nodes.push({name:parent,scale:[1.25,2,3],children:[5]});
   }
 }
 for(const [material,parent,role,atlas] of [
 ['Mat_CockpitLeather','Fuselage_Body','hull',false],['Mat_CockpitLeather','Cockpit_Interior','interior',true],
 ['Mat_CockpitLeather',null,'trim',true],['Mat_CockpitPanel',null,'carbon',false],['Mat_CockpitMetal',null,'metal',false]
 ]){
   fixture(d=>cabinFixture(d,material,parent));
   const index=parent ? 6:5;
   const selected=dataQuery('0','cirrus')[index];
   assert.deepEqual(selected.cockpit,{role,metricScale:parent?[2.5,6,1.5]:[2,3,.5],atlas,vertexAO:false});
   assert.deepEqual(selected.metric,[0,0,0,1]);
   if(role==='metal') {
     assert.deepEqual(selected.tangent.map(x=>x+0),[0,1,0,1]);
     fixture(d=>{cabinFixture(d,material,parent);d.nodes[5].rotation=[0,0,Math.SQRT1_2,Math.SQRT1_2];});
     const rotated=dataQuery('0','cirrus')[index].tangent;
     assert(Math.abs(rotated[0]+1)<1e-6 && Math.abs(rotated[1])<1e-6 && rotated[3]===1);
     fixture(d=>{cabinFixture(d,material,parent);d.nodes[5].scale=[2,-3,.5];});
     assert.deepEqual(dataQuery('0','cirrus')[index].tangent.map(x=>x+0),[0,-1,0,-1]);
     fixture(d=>{cabinFixture(d,material,parent);d.meshes[5].primitives[0].attributes.TANGENT=1;});
     assert.notEqual(spawnSync(shell,['--inspect-airframe-data-maps',file,'0','cirrus']).status,0,'VEC3 cannot masquerade as authored VEC4 tangent');
   }
   if(parent==='Cockpit_Interior') {
     fixture(d=>{cabinFixture(d,material,parent);d.images[2].name='not_the_cockpit_arm';});
     assert.equal(dataQuery('0','cirrus')[index].cockpit.atlas,false);
   }
 }
 const a350=src('src/aircraft/models/a350/assemble.ts');
 const originalRoles=[...a350.match(/group === deck[\s\S]*?\[([^\]]+)\]\.includes\(mesh.material.name\)/)[1].matchAll(/'([^']+)'/g)].map(r=>r[1]);
 assert.deepEqual(originalRoles,['Seat','Leather','Glare','Grip','Panel']);
 for(const [name,coating] of [...originalRoles.map((n,i)=>[n,Math.min(i+1,3)]),['PanelLike',0]]) {
   fixture(d=>{
     d.materials[5].name=name;
     d.scenes[0].nodes=[7,8,6];
     d.nodes.push({name:'Airframe',children:[0]},{name:'FlightDeck',children:[5]});
   });
   const a=dataQuery('0','standard');
   assert.deepEqual(a.map(v=>v.airbusGroup),[1,2,0]);
   assert.deepEqual(a.map(v=>v.airbusCoating),[0,coating,0]);
 }
 for(const [name,code] of [['Plate',1],['Backlit',2],['Lamps',3],['Glass',4],['Skylight',5],['FakeGlass',0]]) {
   function special(mapped=false,uv=true,blend=false) {
     fixture(d=>{
       d.materials[5]={name,alphaMode:blend?'BLEND':'OPAQUE',...(mapped?{pbrMetallicRoughness:{baseColorTexture:{index:0}}}:{})};
       d.scenes[0].nodes=[7,8,6];
       d.nodes.push({name:'Airframe',children:[0]},{name:'FlightDeck',children:[5]});
       if(blend) d.meshes[6].primitives[0].material=4;
       if(!uv) delete d.meshes[5].primitives[0].attributes.TEXCOORD_0;
     });
     return dataQuery('0','standard');
   }
   const a=special(false,true,code===4 || code===5);
   assert.equal(a[1].airbusSpecial,code);
   assert.equal(a[1].airbusCarrier,code===1);
   assert.equal(a[1].airbusBlend,code===4 || code===5);
   assert.equal(a[2].airbusSpecial,0,'A matching name outside the original roots is not enough.');
   if(code===1) {
     assert.equal(special(true)[1].airbusCarrier,false,'Retain an authored embedded Plate map.');
     assert.equal(special(false,false)[1].airbusCarrier,false,'No Plate fallback without actual UV0.');
   }
 }
 const lampObjects=[];
 class PointLight {constructor(color,intensity,distance){Object.assign(this,{color,intensity,distance,position:{set(){}}});lampObjects.push(this)}}
 const a350Assemble=new Function('THREE','createAirbusDisplays','airlinerRig',a350+';return assemble;')(
   {...three,PointLight,MathUtils:{smoothstep(x,a,b){const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t)}}},
   ()=>({update(){},screen:null,readout:null}),()=>null);
 const sourceMats={};
 const part=names=>({visible:true,add(){},traverse(cb){names.forEach(name=>{
   const material=new Material({name});material.color={set(){}};material.emissive={set(hex){this.hex=hex}};sourceMats[name]=material;
   cb(new Mesh('',material));
 })}});
 const body=part(['Glass','Beacon','Skin','Wing']),deck=part(['Panes','Readout','Lamps','Backlit','Skylight']);
 const rootModel={getObjectByName:name=>name==='Airframe'?body:deck},params={cameraMode:'cockpit',sunElevation:0};
 const upstream=await a350Assemble({bag:{track:v=>v},params,card:{},loadModel:async()=>({scene:rootModel})});
 assert.deepEqual(lampObjects.map(l=>[l.color,l.distance]),[[0xabcff7,2.3],[0xffcb98,2.6]]);
 const rows=JSON.parse(execFileSync(shell,['--inspect-airbus-cabin']));
 for(const [i,row] of rows.entries()) {
   params.cameraMode='cockpit';params.sunElevation=i-40;upstream.update({},0,0,0);
   assert.equal(deck.visible,true);assert.equal(body.visible,false);
   assert(Math.abs(lampObjects[0].intensity-row[0])<1e-7 && Math.abs(lampObjects[1].intensity-row[1])<1e-7);
   assert(Math.abs(sourceMats.Lamps.emissiveIntensity-row[8])<1e-7);
   params.cameraMode='chase';upstream.update({},0,0,0);
   assert.equal(deck.visible,false);assert.equal(body.visible,true);
   assert(Math.abs(sourceMats.Glass.emissiveIntensity-row[9])<1e-7);
   const wet=i/80,t=[0.104999,0.105,1.28,1.384999,1.385001,i*.073][i%6];
   upstream.update({},0,t,wet);
   assert(Math.abs(sourceMats.Beacon.emissiveIntensity-row[24])<1e-7);
   assert(Math.abs(row[25]-.02)<1e-7);
   assert(Math.abs(sourceMats.Skin.roughness-row[26])<1e-7);
   assert(Math.abs(sourceMats.Wing.roughness-row[27])<1e-7);
   assert.deepEqual(row.slice(2,8),[0,1,0,0,0,1]);
   const rgb=['Backlit','Lamps','Glass','Skylight'].flatMap(role=>{
     const hex=sourceMats[role].emissive.hex??0;
     return [16,8,0].map(shift=>{const v=((hex>>shift)&255)/255;return v<.04045?v/12.92:((v+.055)/1.055)**2.4;});
   });
   rgb.forEach((x,n)=>assert(Math.abs(x-row[n+10])<2e-7,[n,x,row[n+10]].join(" ")));

 }
 assert.equal(rows.length,81);
 console.log('A350 nested Airframe/FlightDeck, all original deck coatings, same material outside its deck and unsupported names verified through actual local GLB import.');
 console.log('Five original SR22T cockpit roles, nested metric scale, three atlas slots, hull and misnamed-map rejection on actual GLB data.');
 fixture(d=>{
   d.nodes[5].name='Canopy_Glass';d.materials[5].name='Mat_CanopyGlass';
   d.nodes[6].name='CustomGlass'; // shared material, different authored node order
 });
 const order=dataQuery('0','cirrus').map(x=>x.cirrusLayer);
 assert.deepEqual(order,[0,11,0,0,0,12,0]);
 const authored=get('src/aircraft/models/sr22t/materials.ts');
 assert.match(authored,/AIRCRAFT_NODES.Canopy_Glass\) \{\s*obj.renderOrder = 12/);
 assert.match(authored,/AIRCRAFT_NODES.Prop_BlurDisk\) \{\s*obj.renderOrder = 11/);
 console.log('Actual GLB: authored canopy-after-blur transparency order; shared glass material does not acquire its node priority.');
}finally{rmSync(root,{recursive:true,force:true});}
