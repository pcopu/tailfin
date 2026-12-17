import {beforeVerifiedStrictCockpitWisps} from './strict-cockpit-wisps-source.mjs';
import {beforeVerifiedStormWords} from './strict-cloud-storm-words-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// Historical tests still compare whole pre-storm bytes; their ordinary
// and controlled guards are not relaxed by the new strictly gated cue.
const files={
 host:["main.swift","private var strictCloudStormGlow=StrictCloudStormGlow()",[
  [4552,0,4552,1,"c8072dc8c0428090299a52bbefbd63313296b8a53b07b917d0faa0537ebcd0e4"],
  [4755,0,4756,1,"f24e86879c460a79bf7f5beb2d83d4daf97934a4c8aa5dfd63f67434f0f8f07a"],
  [5895,0,5897,1,"90d3c0d66cdf7644420bcf6ab4f2cb7f3eb418681b1c867ce3708529d08f8703"],
  [5908,0,5911,3,"df2911222d7587782e9ae4416dcf09bffc4571cc918ddbe5fcd84a6d32ff96e4"],
  [6503,1,6509,3,"38817467a3ca45b6824e86d25889c06fcf3aed6b7a0b30736f04cb6d138f915d"],
  [6557,0,6565,2,"9b0171edc7bd4ab1eaed8a31b543d07429cd86775a689f35b3cf7c08fcfa0a29"],
  [6562,1,6572,6,"f074c3e4becc3b2d442ce7f874dcec36497db27b42e34d09a7a872d1405f881c"],
  [7263,1,7278,3,"cd3287bfa134836d978077eb36bbfe08abed8a211332516aebb758320f26b9c7"],
  [9037,0,9054,1,"30836dbdb18103c1fc528736b3809092cd93bfda4c9868480fc0517cef5c6f94"],
  [9256,0,9274,11,"c49f351f5db84bf65905911fa027e1e68957db1fb0f187ec1fb44cdc28720711"],
  [9269,0,9298,1,"fa76257241805b74b119e11684dfe46bb7b141c88be97a71c7369027de0af47e"],
  [9435,1,9465,1,"84529cca9771b688836dcb67e0137a7316aa29c1bb3be911e0b0ce6aba15f59a"],
  [9442,1,9472,1,"5aabb9baa97d8f1c2b8e03e1ec57ef353d5b53988ed34c2459dc967b41db4235"],
  [9455,0,9485,5,"6aa9db837db060d17c9701ae75c879b44fcc14b979be40948b93962fc4547ba0"]
 ]],
 reader:["CloudScenePipeline.swift","var strictStormGlow:StrictCloudStormGlow.Binding?=nil",[
  [38,0,38,1,"22fed4d59d937097e6dfb73d477082fa5cce858c130a51a82ce6fb971b48d3c6"],
  [158,1,159,2,"35b3bcfbedec5a6f42d8df6261e47e50adc419d266130ddda3c7866875007670"],
  [306,0,308,16,"f844097c903991748bcbfdd677fcf07d6804da69fb7e7cd983a686a3d999eea2"],
  [329,1,347,1,"3ade1d3b484131bdd31660c78492760dcc680d4e490260931d18bbb75f0aa518"]
 ]],
};
const baselines=new Map();
export function withoutVerifiedStormCue(text,kind){
 assert(Object.hasOwn(files,kind),'Unknown cloud-storm snapshot path');
 const [name,marker,spans]=files[kind];
 if(!text.includes(marker))return text;
 text=beforeVerifiedStrictCockpitWisps(text,name.slice(0,-'.swift'.length));
 if(kind==='reader')text=beforeVerifiedStormWords(text,'CloudScenePipeline');
 let prior=baselines.get(kind);
 if(prior===undefined){
  prior=execFileSync('git',['show','fdd74a2ee7d1a937f39b046d91f0b425b46caf1b:native/Sources/TailfinMetal/'+name],{encoding:'utf8'});
  baselines.set(kind,prior);
 }
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  assert.equal(createHash('sha256').update(lines.slice(b,b+bc).join('\n')).digest('hex'),seal,'Unexpected bytes in exact storm '+kind+' span');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=lines.join('\n');
 assert(result===prior,'Unexpected bytes outside exact storm '+kind+' spans');
 return result;
}
