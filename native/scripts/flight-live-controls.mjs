/* Compare reachable aircraft-menu altitude choices and verify immediate routing. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const flight=source('ui/menu/FlightOptions.tsx');
for(const binding of [/onChange=\{h\.setAutopilot\}/,/onChange=\{h\.setFlaps\}/,/onValue=\{h\.setTargetAltitude\}/,
  /onChange=\{\(v\) => viewportControls\.setTimeScale\(v\)\}/,/if \(shot\) h\.setShot\(shot\.id\)/,
  /onChange=\{chrome\.setHudVisible\}/,/preferences\.turnResponse\.write\(response\);\s*h\.setTurnResponse\(response\)/,
  /preferences\.autoLevel\.write\(enabled\);\s*h\.setAutoLevel\(enabled\)/]) assert.match(flight,binding);
assert.match(flight,/h\.reset\(\);\s*viewportControls\.setTimeScale\(1\);\s*\}\}\s*>[\s\S]+?t\('flight\.reset'\)/);
const audio=source('ui/menu/AudioPanel.tsx');
assert.match(audio,/onValue=\{handle\.setEffectsVolume\}/);
assert.match(audio,/onValue=\{handle\.setRadioVolume\}/);
const sky=source('simulation/flight-atmosphere.ts');
const constants=[...sky.matchAll(/export const ALTITUDE_(?:MIN|MAX|STEP)_M = [^;]+;/g)].map(m=>m[0].slice(7)).join('\n');
const cruise=source('config/constants.ts').match(/export const CRUISE_ALTITUDE_METERS = [^;]+;/)[0].slice(7);
const original=Function(stripTypeScriptTypes(cruise+'\n'+constants+'\n'+sky.match(/export function snapTargetAltitudeM[\s\S]+?\n\}/)[0].slice(7))
  +'\nconst clamp=(x,a,b)=>Math.min(b,Math.max(a,x));return snapTargetAltitudeM;')();
const points=Array.from({length:210},(_,i)=>1500+i*62.5).concat([Infinity,-Infinity,NaN]);
const temp=mkdtempSync(join(tmpdir(),'tailfin-live-flight-controls-'));
try {
  const swift=join(temp,'main.swift'),exe=join(temp,'probe');
  writeFileSync(swift,`
import Foundation
while let row=readLine() {
    print(Int(Altitude.target(selected:Double(row) ?? .nan,terrainPeak:0).selected))
}
`);
  execFileSync('swiftc',[swift,'native/Sources/TailfinCore/Altitude.swift','-o',exe]);
  const result=execFileSync(exe,{input:points.join('\n')}).toString().trim().split('\n').map(Number);
  assert.deepEqual(result,points.map(original));
  const base='native/Sources/TailfinMetal/';
  const app=readFileSync(base+'main.swift','utf8'),ui=readFileSync(base+'NativeFlightHub.swift','utf8');
  for(const [name,native] of [['autopilot','flight.setAutopilot'],['flaps','flight.setFlaps'],['altitude','flight.selectAltitude'],
      ['rate','flightRate='],['camera','cutCamera'],['hud','hud.isHidden'],['effects','flightSound?.changeEffectsVolume'],['music','flightSound?.changeRadioVolume']]) {
    assert.ok(ui.includes('onFlightControl(.'+name+'('),name+' must operate before closing AppKit');
    const callback=app.slice(app.indexOf('func changeLiveFlightControl('),app.indexOf('func openFlightMenu('));
    assert.ok(callback.split('\n').some(s=>s.includes('case .'+name+'(')&&s.includes(native)),name+' must update the actual flight');
  }
  assert.ok(/altitude\.isContinuous=true/.test(ui)&&/onFlightControl:changeLiveFlightControl/.test(app));
  assert.ok(/onFlightControl\(\.handling\(\.response\(mode\)\)\)/.test(ui)&&/onFlightControl\(\.handling\(\.autoLevel\(level\.state == \.on\)\)\)/.test(ui));
  assert.ok(/handling\.applyControl\(edit,savingAt:handlingURL\)/.test(app));
  assert.ok(!/onFlightControl\(|next\.(altitude|autopilot|flaps|rate|camera|hud)/.test(ui.slice(ui.indexOf('let result=box.runModal()'))));
  assert.ok(/button\("flight.reset",action:#selector\(resetLiveFlight\)\)/.test(ui));
  const reset=ui.slice(ui.indexOf('func resetLiveFlight('),ui.indexOf('func changedFlightControl('));
  assert.ok(/let reset=onReset\(\)[\s\S]+?displayConditions/.test(reset) && !/stopModal\(|close\(/.test(reset));
  assert.ok(/func resetForFlightMenu\(\)[\s\S]+?resetFlight\(\);course=courseStart[\s\S]+?flightPaused=true\s+return flightMenuPresentation\(\)/.test(app));
  assert.ok(/onReset:resetForFlightMenu/.test(app));
  const labels=readFileSync('native/Sources/TailfinCore/FlightHubStrings.swift','utf8');
  assert.equal([...labels.matchAll(/"flight\.reset":/g)].length,13);
  assert.equal([...labels.matchAll(/"graphics\.sampling":/g)].length,13);
  console.log(`${result.length} exact pinned altitude choices/refusals, ten existing live bindings, and held native reset entry and labels verified.`);
} finally {rmSync(temp,{force:true,recursive:true});}
