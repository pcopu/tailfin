import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
const root=fileURLToPath(new URL('../..',import.meta.url));
const read=path=>readFileSync(new URL('../../'+path,import.meta.url),'utf8');
const strip=path=>stripTypeScriptTypes(read(path).replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const model=new Function(strip('src/config/audio-profiles.ts')+'\n'+strip('src/config/camera-profiles.ts')+
  '\nconst FLEET={sr22t:{audio:PISTON_AUDIO,camera:LIGHT_CAMERA},"a350-1000":{audio:TURBOFAN_AUDIO,camera:HEAVY_CAMERA}};\n'+
  strip('src/audio/listener-mix.ts')+';return listenerMix;')();
const originalLayers=new Function('flightRecordings','AudioBufferSourceNode',
  strip('src/audio/airframe.ts')+';return airframeLayers;');
const actual=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--flight-audio-controls'],{cwd:root,encoding:'utf8'}));
const shots=['chase','cockpit','wing','airToAir','valley','survey','formation'];
let index=0,max=0,compared=0;
function numeric(observed,expected,label) {
  const delta=Math.abs(observed-expected); max=Math.max(max,delta); compared++;
  assert(delta<1e-10,label+': '+observed+' vs '+expected);
}
for(const [kind,aircraft] of [null,'sr22t','a350-1000'].entries()) {
  for(const mode of shots) for(let i=0;i<12;i++) {
    const expected=model(aircraft,mode,{iasKt:i*32,rpm:i*290,throttle:i/9,stall:false,weather:i%2===0?'imc-storm':'sky-clear'},
      (i-2)/8,(kind+i%3)/4);
    const row=actual[index++];
    assert.equal(row.cabin,expected.cabin);
    for(const key of ['speed','windGain','rain','rpm','throttle'])numeric(row[key],expected[key],key);
    const calls=[];
    const param=()=>({value:0,setTargetAtTime(v){calls.push(v);}});
    class AudioBufferSourceNode {
      constructor(){for(const n of ['gain','pan','frequency','Q','playbackRate'])this[n]=param();}
      connect(other){return other;} start(){} setPeriodicWave(){}
    }
    const make=()=>new AudioBufferSourceNode();
    const ctx={createStereoPanner:make,createGain:make,createBufferSource:make,createBiquadFilter:make,
               createOscillator:make,createPeriodicWave(){}};
    const graph=originalLayers(()=>({update(){}}),AudioBufferSourceNode)(ctx,make(),make(),{}, {}, {}, []);
    graph.update(0,expected,{inCloud:i/16,rollDeg:i*7-20},0);
    const fanKeys=['pan','level','hz','tone','jetHz','jetGain','shearHz','shearGain','inletHz','inletGain','spoolHz','spoolGain'];
    assert.equal(calls.length,30);
    row.fans.forEach((fan,side)=>fanKeys.forEach((k,j)=>numeric(fan[k],calls[side*12+j],k)));
    for(const [key,j] of [['windHz',25],['flow',26],['chopHz',27],['glassGain',29]])numeric(row[key],calls[j],key);
  }
}
assert.equal(actual.length,index);
console.log(index+' upstream listener/airframe cases, '+compared+' numeric targets; max delta '+max+'. Includes light, heavy, detached, all seven views, storm, wind and both fans.');

const loopCode=strip('src/audio/flight-recordings.ts');
const makeLoop=new Function(loopCode.slice(0,loopCode.indexOf('function flightRecordings'))+';return overlapLoop;')();
const swiftLoops=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--flight-audio-loops'],{cwd:root,encoding:'utf8',maxBuffer:8*1024*1024}));
const configs=[[0,8000,.59],[31,44100,.59],[519,48000,1.12],[51200,48000,.59],[123456,44100,1.12]];
for(const [i,[length,rate,fade]] of configs.entries()){
  const data=Float32Array.from({length},(_,k)=>((k*61)%1021-510)/512);
  const ctx={createBuffer:(channels,length)=>{const out=new Float32Array(length);return {getChannelData:()=>out};}};
  const loop=makeLoop(ctx,{sampleRate:rate,length,numberOfChannels:1,getChannelData:()=>data},fade).getChannelData(0);
  const raw=new Uint32Array(loop.buffer);
  assert.equal(raw.length,swiftLoops[i].length);
  for(let j=0;j<raw.length;j++)assert.equal(raw[j],swiftLoops[i][j]);
}
console.log(swiftLoops.flat().length+' looped PCM words match the upstream Float32 output exactly.');

const catalog=new Function(strip('src/config/radio.catalog.ts')+';return {RADIO_STATIONS,getRadioStation};')();
const resolve=[],volumeLog=[];
const studio={start:()=>new Promise((yes,no)=>resolve.push([yes,no])),stop(){},dispose(){},volume:v=>volumeLog.push(v)};
const browserRadio=new Function('getRadioStation','window',strip('src/audio/cabin-radio.ts')+';return createCabinRadio;')
  (catalog.getRadioStation,{clearTimeout() {}})(()=>false,()=>{},()=>studio);
const expected=[];
function state() {
  const s=browserRadio.getRadioState();
  expected.push({...s,duck:s.state==='playing'?1-s.volume*.93:1,gain:s.state==='playing'?s.volume:0});
}
state();
browserRadio.setRadioStation('first-light');state();
browserRadio.setRadioVolume(2);state();
browserRadio.setRadioStation('salt-air');state();
resolve[0][0]();await Promise.resolve();state();
resolve[1][0]();await Promise.resolve();state();
browserRadio.setRadioVolume(.37);state();
browserRadio.setRadioStation('salt-air');state();
browserRadio.setRadioStation('nocturne');resolve[2][1]();await Promise.resolve();state();
browserRadio.setRadioStation('off');state();
browserRadio.dispose();state();
const nativeRadio=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--cabin-radio'],{cwd:root,encoding:'utf8'}));
assert.deepEqual(nativeRadio.catalog,catalog.RADIO_STATIONS.map(s=>[s.id,s.label,s.callsign,s.freqMhz]));
assert.deepEqual(nativeRadio.states,expected);
// Replay the source controller with deterministic transport events. No network or audio hardware.
assert.deepEqual(nativeRadio.streams,catalog.RADIO_STATIONS.map(s=>s.streamUrl));
assert.deepEqual(nativeRadio.offline,catalog.RADIO_STATIONS.map(()=>null));
let receiver,deadline,timestamp=0;
const clock={
  setTimeout(fn,delay){deadline={fn,due:timestamp+delay};return 1;},
  clearTimeout(){deadline=undefined;}
};
class EventReceiver {
  constructor(){receiver=this;this.events={};}
  addEventListener(name,fn){this.events[name]=fn;}
  pause(){} removeAttribute(){} load(){} play(){return Promise.resolve();}
}
const liveRadio=new Function('getRadioStation','window','Audio',strip('src/audio/cabin-radio.ts')+';return createCabinRadio;')
  (catalog.getRadioStation,clock,EventReceiver)(()=>false,()=>{},()=>null);
liveRadio.setRadioStation('swiss-jazz');
const streamStates=[];
for(const [now,event] of [[0,null],[9000,'playing'],[10000,'waiting'],[11000,'waiting'],[23900,null],[24000,null],[25000,'playing']]){
  timestamp=now;
  if(deadline&&deadline.due<=now)deadline.fn();
  if(event)receiver.events[event]();
  const s=liveRadio.getRadioState();
  streamStates.push({...s,duck:s.state==='playing'?1-s.volume*.93:1,gain:s.state==='playing'?receiver.volume:0});
}
assert.deepEqual(nativeRadio.observed,streamStates);
liveRadio.dispose();
console.log(nativeRadio.streams.filter(Boolean).length+' opt-in stream sources, none by default; '+streamStates.length+' offline states including rebuffer, timeout and late playback.');
console.log('All '+nativeRadio.catalog.length+' original radio presets and '+expected.length+' exact state transitions, including stale requests, error, mute duck target and disposal.');

let randomState=431;
const math=Object.create(Math,{random:{value:()=>{randomState=(Math.imul(1664525,randomState)+1013904223)>>>0;return randomState/4294967296;}}});
const dropMaker=new Function('Math',strip('src/audio/airframe.ts')+';return dropletTexture;')(math);
const originalRain=dropMaker({sampleRate:8000,createBuffer:(channels,length)=>{
  const samples=Array.from({length:channels},()=>new Float32Array(length));
  return {getChannelData:c=>samples[c],samples};
}}).samples;
const nativeRain=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--flight-rain-texture'],{cwd:root,encoding:'utf8',maxBuffer:4*1024*1024}));
let rainMax=0;
for(let c=0;c<2;c++){
  assert.equal(nativeRain[c].length,originalRain[c].length);
  nativeRain[c].forEach((value,i)=>{rainMax=Math.max(rainMax,Math.abs(Math.fround(value)-originalRain[c][i]));});
}
assert(rainMax<5e-7);
console.log('Stereo glazing impact texture: '+originalRain[0].length*2+' PCM samples versus seeded upstream; max difference '+rainMax+'.');

const flapReport=JSON.parse(execFileSync('swift',['run','--package-path','native','TailfinReplay','--flap-audio'],{cwd:root,encoding:'utf8'}));
assert.deepEqual(flapReport,[-1,0,-1,0,1.37,0.91,0.47,0,-1,-1,0.47]);
console.log('11 flap motor transitions: initial select, ignored light/held input, switch fade, wing/cockpit/exterior gains.');
