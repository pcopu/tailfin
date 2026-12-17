import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// Exact historical comparison only. Inspect the live shader/packer separately.
const parent='aea59efae0653e3068626e6501144c82e0acbfe8';
const directory='native/Sources/TailfinMetal/';
const digest=text=>createHash('sha256').update(text).digest('hex');
const sealed={
 CloudGraphInputs:["ba20375ae36951d3cb40215ea848fcf98e5e7dde9d12bf64b71aff666075f40e",[
  [23,0,23,10,"405ea61ddc90c84797a27424eb4b0dd87be1be10be66f08825589ad116f7ea19"],
  [24,1,34,2,"8fe73359fc82c803f1bf23d5b346e23ed622cd67cac49682dc859565906486ab"],
  [30,0,41,1,"d794e5c2c9dc77f0796e9be7cc012449ca9dcf16d651013dba718c866d98107f"],
  [43,1,55,1,"6e2b02a4314c861f7c6c74d4e18f2e673c699b541d3d3d5ab1bdede7d71b9e9e"],
  [47,1,59,1,"8539763630cea08c9f51fea2e13ea605eb9d58efa3fc1112b26849e6ee2a7c89"],
 ]],
 CloudRawMetal:["4064693509adcccfe2d336588a6a400201c7bf4759e19ae2bde573875a0d6185",[
  [16,1,16,1,"1772518aa1e3d4ad8051163d04cfadff0ea1b1794b02f92d72718796db7fe5e8"],
  [171,1,171,2,"be38fb32b06e4336594f3ecbae602ae69fea73706465ba11b5e2ed811da74193"],
  [178,1,179,1,"deec911e92d3edc028768d1955d94ad38622856986b7e46775eaccdb279d1d89"],
 ]],
 CloudScenePipeline:["28379876bbdc00e6a517f960c94adcd09a78e224b32fdef52db211e58d668823",[
  [310,0,310,1,"9e013bb278921c55c2241d72191c28e5a0e700c1123c43297a8c9536a0c6fc89"],
  [320,1,321,0,"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
  [324,1,324,2,"5b3217b6c2540ff71ffc90262cf8b94f725f8c63d7033e8633810f5b860b82ee"],
 ]],
};
const baselines=new Map();
export function beforeVerifiedStormWords(text,name){
 assert(Object.hasOwn(sealed,name),'Unknown storm word snapshot file');
 const [fullSeal,spans]=sealed[name];
 if(digest(text)===fullSeal)return text;
 let prior=baselines.get(name);
 if(prior===undefined){
  prior=execFileSync('git',['show',parent+':'+directory+name+'.swift'],{encoding:'utf8'});
  assert.equal(digest(prior),fullSeal);
  baselines.set(name,prior);
 }
 const lines=text.split('\n'),old=prior.split('\n');
 for(const [a,ac,b,bc,seal] of [...spans].reverse()){
  assert.equal(digest(lines.slice(b,b+bc).join('\n')),seal,'Unexpected bytes in exact storm word '+name+' span');
  lines.splice(b,bc,...old.slice(a,a+ac));
 }
 const result=lines.join('\n');
 assert(result===prior,'Unexpected bytes outside exact storm word '+name+' spans');
 return result;
}
