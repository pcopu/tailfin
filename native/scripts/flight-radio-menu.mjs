/* Compare original Audio panel state/controls using offline station identities only. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const stations=Function(stripTypeScriptTypes(original('config/radio.catalog.ts')).replaceAll('export ','')+'\nreturn RADIO_STATIONS;')();
const audio=original('ui/menu/AudioPanel.tsx');
const status=Function('station','soundMuted','radio','t','const off=station.id==="off";\n'+
  audio.slice(audio.indexOf('  const status = '),audio.indexOf('  return ('))+'\nreturn status;');
const choose=Function('soundMuted','s','handle',audio.match(/if \(soundMuted\) handle\.toggleAudioMute\(\);\s*handle\.setRadio\(s\.id\);/)[0]);
const retry=Function('station','handle',audio.match(/handle\.setRadio\(station\.streamUrl \? 'first-light' : station\.id\)/)[0]);
const cycleSource=original('app/scene-director.ts').match(/const cycleRadio = \(\) => \{[\s\S]+?\n  \};/)[0];
const cycle=Function('RADIO_STATIONS','state','setRadio','callbacks',cycleSource+'\ncycleRadio();');
assert.match(audio,/onClick=\{\(\) => handle\.setRadio\('off'\)\}/);
assert.match(audio,/onClick=\{handle\.toggleAudioMute\}/);
const temp=mkdtempSync(join(tmpdir(),'tailfin-radio-menu-'));
try {
  const swift=join(temp,'main.swift'),exe=join(temp,'probe');
  writeFileSync(swift,`
import Foundation
let all=CabinRadio.Station.allCases
var rows=[[String]]()
for before in all {for phase:[CabinRadio.Phase].Element in [.off,.connecting,.playing,.error] {for muted in [false,true] {
    if before == .off && phase != .off {continue}
    let state=CabinRadio.MenuSnapshot(station:before,phase:phase,muted:muted)
    var actions:[CabinRadio.MenuAction]=all.filter{$0 != .off}.map{.choose($0)}
    actions += [.next,.stop,.retry,.toggleMute]
    for action in actions {
        let intent=state.resolve(action)
        rows.append([before.rawValue,phase.rawValue,muted ? "1":"0",state.statusKey,state.retryKey ?? "",
                     intent.station?.rawValue ?? "",intent.toggleMute ? "1":"0"])
    }
}}}
let preflight=CabinRadio.MenuSnapshot.self
precondition(preflight.presentationMuted(outputMuted:false,effectsPlaying:false,station:.off))
precondition(!preflight.presentationMuted(outputMuted:false,effectsPlaying:false,station:.playing))
precondition(preflight.presentationMuted(outputMuted:true,effectsPlaying:false,station:.playing))
precondition(!preflight.changesEnginePlaying(current:false,requestedMute:true))
precondition(preflight.changesEnginePlaying(current:false,requestedMute:false))
precondition(preflight.changesEnginePlaying(current:true,requestedMute:true))
precondition(!preflight.changesEnginePlaying(current:true,requestedMute:false))
print(String(decoding:try JSONEncoder().encode(rows),as:UTF8.self))
`);
  execFileSync('swiftc',[swift,'native/Sources/TailfinCore/CabinRadio.swift','-o',exe]);
  const actual=JSON.parse(execFileSync(exe));
  const expected=[];
  for(const before of stations)for(const phase of ['off','connecting','playing','error'])for(const muted of [false,true]) {
    if(before.id==='off'&&phase!=='off')continue;
    const prefix=[before.id,phase,muted?'1':'0',status(before,muted,{state:phase},v=>v),
      phase==='error'?(before.streamUrl?'radio.localFallback':'radio.retry'):''];
    const state={station:'',toggle:false};
    const handle={setRadio:v=>{state.station=v;},toggleAudioMute:()=>{state.toggle=true;}};
    const row=action=>{
      state.station='';state.toggle=false;action();
      return [...prefix,state.station,state.toggle?'1':'0'];
    };
    for(const next of stations.slice(1))expected.push(row(()=>choose(muted,next,handle)));
    expected.push(row(()=>cycle(stations,{currentRadioStation:before.id},handle.setRadio,undefined)));
    expected.push(row(()=>handle.setRadio('off')));
    expected.push(row(()=>{if(phase==='error')retry(before,handle);}));
    expected.push(row(handle.toggleAudioMute));
  }
  assert.deepEqual(actual,expected);
  const metal='native/Sources/TailfinMetal/';
  const mixer=readFileSync(metal+'FlightAudioMetal.swift','utf8'),app=readFileSync(metal+'main.swift','utf8');
  const menu=readFileSync(metal+'NativeFlightHub.swift','utf8');
  assert.ok(app.includes('self?.flightSound?.radioMenu(action)'));
  assert.ok(/if request\.toggleMute \{[\s\S]+?changesEnginePlaying\(current:playing,requestedMute:requested\)[\s\S]+?else \{muted=requested;applyRadioGain\(\)\}[\s\S]+?if let station=request\.station \{_=selectStation\(station\)\}/.test(mixer));
  assert.ok(/timer,forMode:\.modalPanel/.test(menu)&&/radioStatusTimer\?\.invalidate\(\)/.test(menu));
  assert.ok(menu.includes('radioRetryButton?.isHidden=current.retryKey == nil'));
  console.log(`${actual.length} exact original radio-menu station, mute, status, retry/fallback and stop/next transitions. No audio playback, URL request or stream permissions exercised.`);
} finally {rmSync(temp,{recursive:true,force:true});}
