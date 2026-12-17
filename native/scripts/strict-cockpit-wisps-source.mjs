import {beforeVerifiedStrictWetNight} from './strict-wet-night-source.mjs';
import {beforeVerifiedStrictLunarShafts} from './strict-lunar-shaft-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// Historical snapshot comparisons remove only the independently audited
// composite hunks. The strict-wisps probe validates the live source itself.
const parent='82227d7cdbf4b62064d851c94c7780df26b0e9f1',root='native/Sources/TailfinMetal/';
const hash=text=>createHash('sha256').update(text).digest('hex');
const seals={
 main:["let strictWispsVelocity:SIMD3<Double>?","28f8e355c947824201d5cd70e60d7bcc67206edab367fe97613547dde4bf90ab",[
  [9274,0,9274,5,"254c7ba7b76f11d5720c961a72161ec9854cb73611ce711f9ba2a350d8544c82"],
  [9296,0,9301,1,"4912e6e6d7919754735e35bb2b334f90a5d5daa45434bc749c5848b29213b4da"],
 ]],
 CloudScenePipeline:["var strictWispsForward:SIMD3<Float>?=nil","0fa34bf41a88dd3e390b47fb61e0982d35abbbfd9ffe7d3f2bb7728d581c1d9c",[
  [56,1,56,2,"1f3adf708170a358e7c63925493279d35061916244f11774dc1c4203cf18152f"],
  [158,1,159,1,"10c26ffbe787dfe33e1bf97d95e28be72405ae86fffd40c79971123a71c42b54"],
  [303,0,304,1,"77cdad399cc1d43908f507b22719cdb9f6da7ad73ae05e1f9b19da8e65eadf86"],
  [307,0,309,10,"585961ca5b2f9426f0fc0a5cff016ea1f809566b2d6b69df21b15cc6d751e596"],
  [330,1,342,2,"bf5a9612a05889aeb6c5a101c4636aff334f812b4a1972cf46dad77429e0261e"],
 ]],
 CloudRenderGraph:["var encodedStrictWisps=false","2d366a7ebcb18fe8c864be1378665da44607b0151dce50d811f8c71adb08c49f",[
  [46,1,46,1,"ace80a44779420f43af7f52c046590e8568784062a593a28a782fa0ae83bf302"],
  [56,1,56,1,"4bc1427d78c541a5be4096e6db47319ef9ce56c2c807eb0d94aa1910568dd1e9"],
  [94,0,94,8,"b3c47da3853d2855e54d86a94fcb1d34caee6228b1aa53197ef660bfd33d1bb4"],
  [103,1,111,1,"30fa9310ed510305bf3b69e028b3d069060b99d1369366a4246ad70d2b2a5fca"],
  [167,0,175,17,"93203fd050f1a1dc5cb3e48a126604fb11d46275779c93c88a89991eedf46669"],
  [176,1,201,1,"5c054f4d47006c2d02026e1891d2768064d847de45b05274c75cb3666f66aa21"],
 ]],
};
const parents=new Map();
export function beforeVerifiedStrictCockpitWisps(text,name){
 assert(Object.hasOwn(seals,name),'Unknown strict cockpit wisps snapshot');
 if(name==='main')text=beforeVerifiedStrictLunarShafts(text);
 if(name==='CloudScenePipeline')text=beforeVerifiedStrictWetNight(text,name);
 const [marker,parentHash,spans]=seals[name];
 if(!text.includes(marker))return text;
 let previous=parents.get(name);
 if(previous===undefined){
  previous=execFileSync('git',['show',parent+':'+root+name+'.swift'],{encoding:'utf8'});
  assert.equal(hash(previous),parentHash);
  parents.set(name,previous);
 }
 const now=text.split('\n'),old=previous.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  assert.equal(hash(now.slice(b,b+bc).join('\n')),seal,'Unexpected bytes in exact strict cockpit wisps '+name+' span');
  now.splice(b,bc,...old.slice(a,a+ac));
 }
 const baseline=now.join('\n');
 assert(baseline===previous,'Unexpected bytes outside exact strict cockpit wisps '+name+' spans');
 return baseline;
}
