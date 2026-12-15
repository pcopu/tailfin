import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/simulation/flight-input.ts'],{encoding:'utf8'});
const original=new Function('window','HTMLElement','const CAMERA_MODE_BY_SHOT={};'+
 stripTypeScriptTypes(source.replace(/^import .*$/gm,'')).replaceAll('export ','')+
 ';return bindFlightInputListeners;');
const sequences=[];
for(const key of ['KeyA','KeyD','ArrowLeft','ArrowRight','KeyQ','KeyE','KeyL','KeyW','KeyS','ArrowUp','ArrowDown'])
 for(const timing of ['tap','hold','paused','blur','repeat','zero','overlap'])
   sequences.push([key,timing]);
const temp=mkdtempSync(join(tmpdir(),'tailfin-flight-key-'));
try {
  const binary=join(temp,'probe'),main=join(temp,'main.swift');
  writeFileSync(main,`
  while let line=readLine() {
    let f=line.split(separator:" ").map(String.init), key=f[0], mode=f[1]
    var latch=FlightKeyLatch()
    let paused=mode=="paused"
    latch.press(key,paused:paused,repeatKey:mode=="repeat")
    if mode=="overlap" {latch.press("KeyL",paused:false)}
    if mode=="blur" {latch.clear()}
    if mode != "hold" {latch.release(key)}
    let snapshots=[latch.sample(dt:mode=="zero" || paused ? 0 : 1,paused:paused),
                   latch.sample(dt:1,paused:false),latch.sample(dt:1,paused:false)]
    print(snapshots.map{$0.sorted().joined(separator:",")}.joined(separator:"|"))
  }`);
  execFileSync('swiftc',['native/Sources/TailfinCore/FlightKeyLatch.swift',main,'-o',binary]);
  const rows=execFileSync(binary,{input:sequences.map(row=>row.join(' ')).join('\n')})
    .toString().trimEnd().split('\n');
  assert.equal(rows.length,sequences.length);
  for(const [i,[code,mode]] of sequences.entries()){
    const events={};
    const window={addEventListener:(name,fn)=>events[name]=fn,removeEventListener(){}};
    const domElement={addEventListener(){},removeEventListener(){}};
    let paused=mode==='paused';
    const input=original(window,class {})({domElement,isPaused:()=>paused,isDisposed:()=>false});
    events.keydown({code,repeat:mode==='repeat',preventDefault(){}});
    if(mode==='overlap')events.keydown({code:'KeyL'});
    if(mode==='blur')events.blur();
    if(mode!=='hold')events.keyup({code});
    const snapshot=dt=>[...input.sampleKeys(dt)].sort().join(',');
    const initial=snapshot(mode==='zero'||paused?0:1);paused=false;
    assert.equal(rows[i],[initial,snapshot(1),snapshot(1)].join('|'),[code,mode].join(' '));
    input.dispose();
  }
  console.log(sequences.length+' original key-event sequences match across three sampled frames each.');
} finally {rmSync(temp,{recursive:true,force:true});}
