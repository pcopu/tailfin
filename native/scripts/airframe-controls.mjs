import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>readFileSync(new URL('../../'+p,import.meta.url),'utf8');
const strip=p=>stripTypeScriptTypes(read(p).replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
class Vector3 {
  fromArray([x,y,z]) {Object.assign(this,{x,y,z});return this;}
  normalize(){const n=Math.hypot(this.x,this.y,this.z);this.x/=n;this.y/=n;this.z/=n;return this;}
}
class MeshStandardMaterial {
  constructor(name){Object.assign(this,{name,emissiveIntensity:1});}
}
class Mesh {
  constructor(name){this.name=name;this.material=new MeshStandardMaterial(name);}
}
const THREE={Vector3,MeshStandardMaterial,Mesh,MathUtils:{clamp:(v,a,b)=>Math.max(a,Math.min(v,b))}};
const oracle=new Function('THREE','isMesh',[
  'src/config/cirrus-nodes.ts','src/aircraft/navigation-lights.ts','src/aircraft/models/a350/animation.ts','src/aircraft/models/sr22t/animation.ts',
].map(strip).join('\n')+';return {bindAirbusControls,bindCirrusControls};')(THREE,o=>o instanceof Mesh);
function node(name,hinge,group) {
  const object=group?{name}:new Mesh(name);
  return Object.assign(object,{userData:{hinge},rotation:{
    x:.06,y:-.02,z:.14,clone(){return {...this}},set(x,y,z){Object.assign(this,{x,y,z});}},
    quaternion:{setFromAxisAngle(axis,angle){const s=Math.sin(angle/2);this.result=[axis.x*s,axis.y*s,axis.z*s,Math.cos(angle/2)];}}});
}
const names=['Prop_Hub','Prop_BlurDisk','Aileron_L','Aileron_R','Elevator','Rudder','Flap_L','Flap_R','Yoke_L','Yoke_R','Throttle_Lever'];
const cirrus=names.map(n=>node(n,undefined,n!=='Prop_BlurDisk'));
const blade=node('Mat_PropBlade'),tail=node('NavLight_Tail'),port=node('NavLight_Port'),landing=node('LandingLight_L');
const rotor=node('Rotor_L',undefined,true);
const hinges=[
  ['JetFlapL1',[-2,.3,.4]],['JetFlapR1',[2,.3,.4]],['JetRollR3',[1,.2,.7]],['JetPitchL',[-1,.135,.63]],
  ['JetPitchR',[1,.135,.63]],['JetYaw',[0,1,.478]],
].map(([name,h])=>node(name,h,true));
const cirrusUpdate=oracle.bindCirrusControls({traverse:cb=>[...cirrus,blade,tail,port,landing].forEach(cb)});
const airbusUpdate=oracle.bindAirbusControls({traverse:cb=>[rotor,...hinges].forEach(cb)});
const actual=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--live-airframe-control-values'],
  {cwd:root,encoding:'utf8',maxBuffer:2*1024*1024}));
assert.equal(actual.length,240);
let max=0,count=0;
for(let i=0;i<240;i++){
  const input={dt:i%9===0?0:i%7===0?.04:1/60,elapsed:i*.017,rpm:(i*173)%3200,throttle:(i%27)/26,
    flapsActual:(i%7)/6,aileronDeflection:Math.sin(i*.25),elevatorDeflection:Math.cos(i*.414),
    rudderDeflection:Math.sin(i*.52),weather:['imc-storm','thunderstorm','sky-clear'][i%3],cameraMode:i%2?'wing':'cockpit'};
  cirrusUpdate(input);airbusUpdate(input);
  const original=[rotor.rotation.z,blade.material.opacity,cirrus[1].material.opacity,tail.material.emissiveIntensity,
    port.material.emissiveIntensity,landing.material.emissiveIntensity,
    ...cirrus.flatMap(n=>[n.rotation.x,n.rotation.y,n.rotation.z]),...hinges.flatMap(n=>n.quaternion.result)];
  assert.equal(actual[i].length,original.length);
  for(const [j,n] of original.entries()){
    const error=Math.abs(n-actual[i][j]);max=Math.max(max,error);count++;
    assert(error<1e-10,`frame ${i} value ${j}: Swift ${actual[i][j]} original ${n}`);
  }
}
console.log('240 actual upstream rig frames, '+count+' rotations/opacity/light factors versus Swift; max difference '+max+'.');
