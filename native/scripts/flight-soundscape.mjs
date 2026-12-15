// Replay native control updates against the actual browser listener and graph,
// including time constants, throttled frames, pauses and airframe changes.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const source = name => stripTypeScriptTypes(readFileSync('src/'+name+'.ts','utf8').replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const mix = new Function(source('config/audio-profiles')+'\n'+source('config/camera-profiles')+
  '\nconst FLEET={sr22t:{audio:PISTON_AUDIO,camera:LIGHT_CAMERA},"a350-1000":{audio:TURBOFAN_AUDIO,camera:HEAVY_CAMERA}};\n'+
  source('audio/listener-mix')+';return listenerMix;')();
const engine = new Function('Math',source('audio/engine-synth')+
  ';return {updateAudioGraphParams,createSeamlessNoiseBuffer,PARAM_UPDATE_INTERVAL_SEC};');
const original=engine(Math);
const native=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--flight-soundscape'],{maxBuffer:4e6}));
const names=['cutoffHz','resonanceDB','avionicsGain','shaftHz','fireHz','harmonicHz','propHz',
  'engineHz','engineGain','turboHz','turboGain','windHz','windGain','cloudHz','cloudGain',
  'rainHz','rainQ','rainGain','stallGain'];
const shots=['chase','cockpit','wing','airToAir','valley','survey','formation'];
let lastTime=-1,lastAircraft,phase=0,index=0,updates=0,max=0,beeps=0,interruptions=0;
const state={};
function close(a,b,k) {
  const delta=Math.abs(a-b);
  assert.ok(delta<1e-10,k+' '+a+' vs '+b);
  max=Math.max(max,delta);
}
for(const [kind,aircraft] of [null,'sr22t','a350-1000',null].entries()){
  for(const mode of shots)for(let i=0;i<19;i++){
    const row=native.rows[index],now=index++/60,dt=i%5===0?0:1/60;
    phase+=Math.max(0,dt)*4.5;
    close(row.phase,phase,'phase');
    if(aircraft===lastAircraft && now-lastTime<original.PARAM_UPDATE_INTERVAL_SEC) {
      assert.equal(row.target,undefined);
      assert.equal(row.gap,undefined);
    } else {
      const gap=lastTime<0?0:now-lastTime;
      close(row.gap,gap,'gap');
      if(lastTime>=0 && gap<original.PARAM_UPDATE_INTERVAL_SEC)interruptions++;
      lastTime=now;lastAircraft=aircraft;updates++;
      const telemetry={iasKt:i*24,rpm:i*225,throttle:i/14,stall:i%3!==1,
        weather:['sky-clear','thunderstorm','imc-storm'][Math.floor(i/2)%3],inCloud:i/14,altFt:i*2200};
      const listener=mix(aircraft,mode,telemetry,(i-2)/12,kind/4);
      let calls=0;
      const event={setTargetAtTime(goal,time,tau) {
        const k=names[calls++];
        close(row.target[k],goal,k);
        state[k]=k in state?goal+(state[k]-goal)*Math.exp(-gap/tau):goal;
      }};
      const sink={gain:event,frequency:event,Q:event};
      const graph=new Proxy({ctx:{currentTime:now},airframe:{update(){}}},{get:(g,k)=>g[k]??sink});
      original.updateAudioGraphParams(graph,telemetry,listener,phase,0);
      assert.equal(calls,names.length);
      if(row.target.stallGain>0.1)beeps++;
    }
    for(const k of names)close(row.transition[k],state[k],k+' transition');
  }
}
assert.equal(native.rows.length,index);
assert.ok(beeps>0);
assert.equal(interruptions,3);
console.log(index+' flight frames / '+updates+' sound updates; '+(updates*names.length)+' graph targets and '+(index*names.length)+' transition values, max delta '+max+', '+beeps+' open stall gates.');
let words=0;
for(const [i,color] of ['pink','brown','white'].entries()) {
  let seed=100;
  const math=Object.create(Math);
  math.random=()=>((seed=(Math.imul(1664525,seed)+1013904223)>>>0)/4294967296);
  const ctx={sampleRate:8000,createBuffer(channels,n) {
    const pcm=Array.from({length:channels},()=>new Float32Array(n));
    return { getChannelData:channel=>pcm[channel] };
  }};
  const reference=engine(math).createSeamlessNoiseBuffer(ctx,.25,color);
  for(let ch=0;ch<2;ch++){
    const expected=reference.getChannelData(ch);
    const actual=Buffer.from(native.noise[2*i+ch],'base64');
    assert.ok(actual.equals(Buffer.from(expected.buffer)),color+' channel '+ch);
    words+=expected.length;
  }
}
console.log(words+' stereo noise words match browser PCM bit-for-bit (pink, brown, white).');
for(const [i,frequencies] of [[40,120,240.96],[2140,4280],[242]].entries()) {
  const pcm=Buffer.from(native.tones[i],'base64');
  const n=pcm.length/4;
  for(const hz of frequencies) {
    let re=0,im=0;
    for(let j=0;j<n;j++){
      const x=pcm.readFloatLE(j*4),theta=j*2*Math.PI*hz/48000;
      re+=Math.cos(theta)*x;im+=Math.sin(theta)*x;
    }
    const magnitude=2*Math.hypot(re,im)/n;
    assert.ok(Number.isFinite(magnitude)&&magnitude>0.05,hz+' Hz missing or not finite');
  }
}
console.log('All six target frequencies present in generated PCM; no AV device or acoustic equivalence assertion.');
