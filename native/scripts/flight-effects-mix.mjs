import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from "node:module";
const original=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/audio/flight-audio.ts'],{encoding:'utf8'});
const synth=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/audio/engine-synth.ts'],{encoding:'utf8'});
const gain=Number(synth.match(/MASTER_VOLUME = ([\d.]+)/)[1]);
const body=stripTypeScriptTypes(original.slice(original.indexOf('  function updateMix()'),original.indexOf('  let _unlocked')),{mode:'strip'});
const oracle=new Function('MASTER_VOLUME','ctx','station','paused','_muted','input',`
let effectsVolume=.68,mixTarget=-1,disposed=false;
const radio={getRadioState:()=>station},graph={ctx:ctx.clock,masterGain:{gain:ctx.gain}};
const clamp=(v,a,b)=>Math.min(b,Math.max(a,v));
${body}
setEffectsVolume(input);
`);
const values=[-1,0,.32,.68,.91,1,2],expected=[];
for(const effects of values)for(const radio of values)for(const playing of [false,true])
for(const paused of [false,true])for(const muted of [false,true]){
  let result;
  oracle(gain,{clock:{currentTime:1},gain:{cancelScheduledValues(){},setTargetAtTime(v){result=v}}},
    {state:playing?'playing':'off',volume:Math.max(0,Math.min(1,radio))},paused,muted,effects);
  expected.push(result);
}
const first=gain*.68*Math.exp(-1);
expected.push(first,gain+(first-gain)*Math.exp(-1));
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--flight-effects-mix']));
assert.equal(actual.length,expected.length);
let max=0;actual.forEach((v,i)=>{max=Math.max(max,Math.abs(v-expected[i]));});
assert(max<1e-14,max);
console.log(`Independent flight-effects/radio mix: ${actual.length} original level and response values, max delta ${max}.`);
