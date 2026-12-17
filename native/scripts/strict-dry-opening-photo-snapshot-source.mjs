import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// This adapter is for historical byte/count assertions only. The actual
// opening gates, state transitions and uniforms are tested on the live files.
// Transitive historical consumers: cloud-storm-words, cockpit-wisps,
// dry-photo-footprint, exterior-rain-clock, local-sky-certificate,
// offline-solar-default, raw-resolve-camera, raw-slab-proxy,
// render-cloud-column, render-lunar-key, solar-cloud-history,
// survey-projection, wet-night-cloud-key (check-strict-*).
//
// Six independent failures also reproduce before the opening change:
// cloud-storm (missing pinned lightning pass), drawable-cloud-history
// (explicit pinned viewport), offline-quality (explicit pinned quality source),
// dry-cloud-shadow:24, dry-cloud-top:35, raw-scene-depth:20 (older assertions).
// This adapter does not make those prerequisites or existing checks pass.
const layouts={
 main:["8d0149ef7b77fecbc380c2c5ac5590d876eeb02f57ebcf893d0c95b128f6c9e5",[
  [3836,0,3836,4,"ea7c2daaa12e0d38d9a0037c51fa90a14b54db4633c03071e9a6a8ca9bd35ab9"],
  [3841,0,3845,1,"9c5710182dfba88695276c65b8bed756e52abb44de3b7f8b867803b3cf957102"],
  [4527,0,4532,2,"b4bfc9df5389701d9ff24195f4387158400bc5d4ac8909b9ffd1041de3b66bd6"],
  [5010,1,5017,1,"16507737c3196db055998590f8513f34e1d3e52fd7b53f2bfe4b5b265ec7dd42"],
  [5412,1,5419,1,"f7871c6944f18683d9a25017e705ae89c46bc1734acada6a5d39346e56fa3fe9"],
  [5415,1,5422,6,"a561e07097a87455d9e085e87c4723ac1a2066cbf03064c1b885367b22f01704"],
  [5471,1,5483,1,"9f80ca760d27e3057ad1eaf3caa73e762220ccc2eb09202cd9f7f7b9527b34ae"],
  [5487,0,5499,1,"6e82db62fe4e1fecc190da20fc90a718fd99a2e332ed45724a02786fee0b79d8"],
  [5709,0,5722,20,"93f726c319dd30d677a8c91825935cf170fe7538d4e0cf09ae18aed71392ea71"],
  [8171,0,8204,7,"450a07f93f5a32ebb27d4b8c80c88bcb7daec006949c49b788632365d3afa7f7"],
  [8172,0,8212,13,"967db1aa9f7fa9afb5a3ec467b2c22b321054c6d6110f8ff697d95417719b9c4"],
  [10365,0,10418,1,"547c807623c6c81ed27d0d387e7090e24402ba3d4c9d848a9ab1c08f1fe8f808"],
  [10369,1,10423,3,"54cceaff9940a2f51a4ddffe7fdf4082fbce93d4a5daa06e21562a5962345abe"],
  [10373,0,10429,1,"0ff9935d629b20521b2ae79ff6ea5e2e0c61b5a4f4f873d34f72a0a1fca87a8c"],
  [10698,0,10755,6,"5a99989a9255153be8fda528e94d32bdaa1ac5dbec3afbd6da0931969dd26711"],
  [10700,1,10763,2,"caf958c24728064ebcfadfb1dac96e439aa52a798ddabaea34014ad75013c1b7"],
 ]],
 PairedPhotographyFootprint:["9f1277a765f6a8caba443132d6a7668da6e4b7d8391ae531e1fea34cee540a2a",[
  [16,1,16,14,"9d6b99cb570ebbf7c4903e518768d9dfd001c56165c898210b2eae59dc36da30"],
 ]],
};
const pin='3f8400c31c6bef27f297b3276d440379de8e691c';
const markers={
 main:'let strictDryOpeningPhoto:StrictDryOpeningPhoto.Immutable?',
 PairedPhotographyFootprint:'static func opaqueOpeningChain(',
};
const digest=text=>createHash('sha256').update(text).digest('hex');
const parents=new Map();

export function beforeExactDryOpening(text,name){
 assert(Object.hasOwn(layouts,name),'Unknown opening photo snapshot file');
 if(!text.includes(markers[name]))return text;
 const [seal,spans]=layouts[name];
 let prior=parents.get(name);
 if(prior===undefined){
  prior=execFileSync('git',['show',pin+':native/Sources/TailfinMetal/'+name+'.swift'],
   {encoding:'utf8',maxBuffer:2000000});
  assert.equal(digest(prior),seal);
  parents.set(name,prior);
 }
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,h] of [...spans].reverse()){
  assert.equal(digest(lines.slice(b,b+bc).join('\n')),h,'Opening photo hunk differs');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const restored=lines.join('\n');
 assert(restored===prior,'Unexpected bytes outside exact opening photo spans');
 return restored;
}
