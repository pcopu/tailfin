/* Compare original published budgets and live manual/auto transitions (no Metal). */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const js=stripTypeScriptTypes(get('engine/core/flight-quality.ts')).replaceAll('export ','');
const original=Function(js+'\nreturn {createFlightQuality,FLIGHT_BUDGETS,QUALITY_LEVELS};')();
assert.match(get('ui/menu/FlightOptions.tsx'),/handle\.setQuality\(mode\);\s*preferences\.quality\.write\(mode\);/);
const picks=[...original.QUALITY_LEVELS,'auto'];
const journeys=picks.flatMap((initial,i)=>picks.map((next,j)=>[initial,[
  next, ...(Array.from({length:210},(_,k)=>k%3===0?72+(k%11):32+(k%7))),
  picks[(i+j+1)%5], ...(Array.from({length:380},(_,k)=>k%2?16:10)),
  'auto', ...(Array.from({length:385},(_,k)=>k%2?18:10)),
  'ultra', 'balanced', 'balanced', 'auto',
]]));
function run([initial,events]) {
  const controller=original.createFlightQuality(()=>{},initial);
  return events.map(event=>{
    const before=controller.status();
    if(typeof event==='number')controller.observe(event);else controller.select(event);
    const s=controller.status(),b=original.FLIGHT_BUDGETS[s.level];
    const differs=Object.keys(s).some(k=>s[k]!==before[k]);
    return [s.mode,s.level,s.measuredMs,b.screen.pixels,b.clouds.raw,b.clouds.resolve,differs];
  });
}
const temp=mkdtempSync(join(tmpdir(),'tailfin-live-quality-'));
try {
  const core='native/Sources/TailfinCore/';
  const lang=join(temp,'FlightLanguage.swift'),swift=join(temp,'main.swift'),exe=join(temp,'probe');
  const hub=readFileSync(core+'FlightHubSettings.swift','utf8');
  writeFileSync(lang,hub.slice(0,hub.indexOf('/// The live viewport clock')));
  writeFileSync(swift,`
import Foundation
let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let settings=directory.appendingPathComponent("prefs.json")
let refusal=directory.appendingPathComponent("unsafe-link.json")
let base=FlightHandling(turnResponse:.quick,autoLevel:false,reduceFlashes:true,language:"de")
try base.save(settings)
try FileManager.default.createSymbolicLink(at:refusal,withDestinationURL:settings)
var out=[[[Any]]]()
while let json=readLine() {
    let input=try! JSONSerialization.jsonObject(with:Data(json.utf8)) as! [Any]
    let initial=FlightQuality.Preference(rawValue:input[0] as! String)!
    var mode=initial
    var controller=FlightQuality.Preference.controller(initial)
    var rows=[[Any]]()
    for event in input[1] as! [Any] {
        let prior=(mode,controller.level,controller.measured)
        if let ms=event as? Double {_=controller.observe(ms)}
        else {
            mode=FlightQuality.Preference(rawValue:event as! String)!
            controller.select(mode.manual)
        }
        let b=controller.level.budget
        rows.append([mode.rawValue,controller.level.rawValue,controller.measured.map{$0 as Any} ?? NSNull(),b.pixels,b.raw,b.resolve,
                     mode != prior.0 || controller.level != prior.1 || controller.measured != prior.2])
    }
    out.append(rows)
    var pref=base
    try pref.applyQuality(mode,savingAt:settings)
    let read=try FlightHandling.load(settings)
    precondition(pref==read && read.turnResponse == .quick && !read.autoLevel && read.reduceFlashes==true && read.language=="de")
    do {
        try pref.applyQuality(.performance,savingAt:refusal)
        preconditionFailure("Unexpected linked preference write")
    } catch {
        let still=try FlightHandling.load(settings)
        precondition(pref.quality == .performance && still==read)
    }
}
let nativeDefault=FlightQuality.Preference.controller(nil)
precondition(nativeDefault.manual == .balanced && nativeDefault.level == .balanced)
print(String(decoding:try JSONSerialization.data(withJSONObject:out),as:UTF8.self))
`);
  execFileSync('swiftc',[swift,lang,...['FlightHandling','FlightQuality','FlightHubStrings'].map(n=>core+n+'.swift'),'-o',exe]);
  const actual=JSON.parse(execFileSync(exe,[temp],{input:journeys.map(r=>JSON.stringify(r)).join('\n'),maxBuffer:10_000_000}));
  assert.deepEqual(actual,journeys.map(run));
  const metal='native/Sources/TailfinMetal/';
  const app=readFileSync(metal+'main.swift','utf8'),ui=readFileSync(metal+'NativeFlightHub.swift','utf8');
  assert.ok(/onQuality:changeFlightQuality/.test(app));
  assert.ok(/renderQuality\.select\(choice\.manual\)[\s\S]+?invalidateLayerHistory=true[\s\S]+?handling\.applyQuality\(choice,savingAt:handlingURL\)/.test(app));
  assert.ok(/quality=onQuality\(next\)/.test(ui)&&!/onQuality\(|next\.flight\.quality/.test(ui.slice(ui.indexOf('let result=box.runModal()'))));
  console.log(`${journeys.length} original Auto/manual journeys; ${actual.flat().length} exact quality and budget rows; saved, blocked and native default states preserved.`);
} finally {rmSync(temp,{recursive:true,force:true});}
