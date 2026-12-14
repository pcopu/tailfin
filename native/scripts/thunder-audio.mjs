import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const read=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{encoding:'utf8'});
const bare=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import .*$/gm,'').replaceAll('export ','');
const flash=new Function(bare(read('src/atmosphere/weather-lighting.ts'))+';return sampleStormFlash;')();
const leader=read('src/atmosphere/leader.ts');
const onlyCenter=leader.slice(0,leader.indexOf('  const right = new Vector3'))+'return center;\n}';
const center=new Function(bare(onlyCenter)+';return buildDischarge;')();
const originalThunder=new Function('Math',bare(read('src/audio/thunder.ts'))+';return playThunderBurst;');
const synth=read('src/audio/engine-synth.ts');
const sourceNoise=new Function('Math',bare(synth.slice(synth.indexOf('function createSeamlessNoiseBuffer'),synth.indexOf('function createSoftClipCurve')))+';return createSeamlessNoiseBuffer;');
const result=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--storm-thunder'],{maxBuffer:4e6}));
let values=0,max=0;
function close(a,b,tol=3e-10){assert(Number.isFinite(a)&&Number.isFinite(b));const d=Math.abs(a-b);max=Math.max(max,d);assert(d<=tol,`${a} vs ${b}`);values++;}
function prng(state){const m=Object.create(Math);m.random=()=>((state=(Math.imul(1664525,state)+1013904223)>>>0)/4294967296);return m;}
result.flash.forEach((sample,i)=>{const oracle=flash(i*.041);assert.equal(sample.id,oracle.id);for(const k of ['age','intensity','channel','soft'])close(sample[k],oracle[k]);});
result.centers.forEach((v,i)=>{
  const start={x:100,y:4500,z:-500,clone:()=>({x:100,y:4500,z:-500})};
  const wanted=center(i,start,Math.sin(i),-Math.cos(i),i%2===1,2500,12600);
  v.forEach((x,j)=>close(x,[wanted.x,wanted.y,wanted.z][j]));
});
for(let n=0;n<12;n++){
  const brown={},pink={},created=[];
  const connect=()=>({connect});
  let sample,filter,env,pan;
  const now=17;
  const ctx={currentTime:now,createBufferSource(){
    sample={connect,playbackRate:{},addEventListener(){},start(t,skip){this.at=t;this.skip=skip;},stop(t){this.stopAt=t;
      created.push({delay:this.at-now,duration:t-this.at-.024,top:filter.top,low:filter.low,peak:env.peak,
        pan:pan.pan.value,rate:this.playbackRate.value,skip:this.skip,brown:this.buffer===brown});}};
    return sample;},
    createBiquadFilter(){return filter={Q:{},frequency:{setValueAtTime(v){filter.top=v;},exponentialRampToValueAtTime(v){filter.low=v;}}};},
    createGain(){return env={gain:{setValueAtTime(){},linearRampToValueAtTime(v){env.peak=v;},exponentialRampToValueAtTime(){}}};},
    createStereoPanner(){return pan={pan:{}};},
  };
  originalThunder(prng(57+n))({ctx,brownBuffer:brown,pinkBuffer:pink,compressor:{}},.2+n*.06,n/5-1,n%2===0);
  assert.equal(created.length,10);
  for(const [j,p] of result.peals[n].entries()){
    const expected=created[j];assert.equal(p.brown,expected.brown);
    for(const k of ['delay','duration','top','low','peak','pan','rate','skip'])close(p[k],expected[k]);
  }
}
for(const [i,color] of ['pink','brown'].entries()){
  const ctx={sampleRate:8000,createBuffer(ch,n){const data=Array.from({length:ch},()=>new Float32Array(n));
    return {getChannelData:i=>data[i]};}};
  const ref=sourceNoise(prng(171))(ctx,.25,color);
  for(let ch=0;ch<2;ch++){
    const f=ref.getChannelData(ch);
    assert.deepEqual(Buffer.from(result.noise[2*i+ch],'base64'),Buffer.from(f.buffer));
  }
}
let enabled=false,inside=false,started=0,played=-1;
const strikes=[];
for(let n=0;n<4600;n++){
  const elapsed=n/60,active=n<2300||n>=2540,imc=n>=2540;
  if(enabled!==active||inside!==imc||elapsed<started){enabled=active;inside=imc;played=-1;started=elapsed;}
  const f=flash(elapsed-started);
  if(enabled&&f.age>=0&&f.id!==played){played=f.id;strikes.push(n);}
}
assert.deepEqual(result.strikes,strikes);
for(const [i,meters] of [0,180,1200,2400,5000,7e4].entries()){
  const m=Math.max(180,Math.min(5000,meters));
  close(result.arrivals[i].delay,m/343);close(result.arrivals[i].proximity,1/(1+(m/2400)**2));
}
console.log(`Thunder: ${values} original numeric values (max delta ${max}), 8,000 exact PCM source words, ${strikes.length} discharge events, audible-energy stereo render.`);
