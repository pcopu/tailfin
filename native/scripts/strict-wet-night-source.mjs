import {beforeExactDryOpening} from './strict-dry-opening-photo-snapshot-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

const parent='b19274c45e95fa2f8c78b67ee6c8ab18b921941e';
const root='native/Sources/TailfinMetal/';
const digest=text=>createHash('sha256').update(text).digest('hex');
const seals={
 main:["let strictWetNight:StrictWetNightCloudKey.Request?","b434cce2514b9345224d67b9bc010939c7b1bfc4d39125ccd4c8caf8adbbdcd7",[
  [9287,0,9287,9,"0000534e6e8124231aad038c0c5780e6e905bb7df11b807f92d18e3a4161e93c"],
  [9307,1,9316,1,"af9718b3408a38ebd35263d04e1bf47c91fa1a98a11eeba43606f9149c001d8a"],
 ]],
 CloudScenePipeline:["let wetSourceKey:CloudVolumeKey?","13fec93e1661e7b41267135440f54b298fc2fe8056fffc6a9a489a55adf2fae0",[
  [159,1,159,2,"9010e97b8b8856cea36f74e1a3ee0a467c1a59bf571d5e163e23adeda0b5d7c6"],
  [177,2,178,0,"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
  [181,0,180,18,"4f995cf30fb478cf2b57c862a30ea5505874517962722a14e7be867809d2c872"],
  [283,2,300,1,"18add310f63d6aee02420af8f3ffcea740efb57b582675005b78c1158632b512"],
  [338,0,354,3,"3c5ac7cbd66ea296a55333b679a2247eb6196dc8b6a3358573352041ca0d6db4"],
 ]],
 CloudNativeCaches:["func canStageStrictWetNight(","163720a5e63a24eeef4be8da78eaf34b4e8bc9a570e5545e55114f807294c594",[
  [40,0,40,26,"e7a3e51603cf1df386cd5c9cb9d29a01b66d262052cc3dcefcb8f5da83a6f36d"],
 ]],
};
// For historical assertions only. Live behavior is checked independently.
const known=new Map();
export function beforeVerifiedStrictWetNight(text,name){
 assert(Object.hasOwn(seals,name),'Unknown wet-night snapshot file');
 if(name==='main')text=beforeExactDryOpening(text,name);
 const [marker,parentSeal,spans]=seals[name];
 if(!text.includes(marker))return text;
 let prior=known.get(name);
 if(prior===undefined){
  prior=execFileSync('git',['show',parent+':'+root+name+'.swift'],{encoding:'utf8'});
  assert.equal(digest(prior),parentSeal);
  known.set(name,prior);
 }
 const rows=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  assert.equal(digest(rows.slice(b,b+bc).join('\n')),seal,'Unexpected bytes in strict wet-night '+name+' span');
  rows.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=rows.join('\n');
 assert(result===prior,'Unexpected bytes outside strict wet-night '+name+' spans');
 return result;
}
