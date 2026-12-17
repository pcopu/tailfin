/* Compare the original live flash preference/storage behavior and native settings. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const upstream=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const options=upstream('ui/menu/FlightOptions.tsx');
assert.match(options,/preferences\.reduceFlashes\.write\(checked\);\s*h\.setReducedFlashes\(checked\)/);
const languages=upstream('i18n/session.ts');
assert.match(languages,/stored = save\(choice\);/);
assert.match(languages,/update\(\{ \.\.\.prepared, choice, pending: null, problem: stored \? null : 'session' \}\)/);
assert.match(upstream('ui/LanguagePicker.tsx'),/if \(await select\(language\)\) setOpen\(false\)/);
const director=stripTypeScriptTypes(upstream('app/create-flight.ts').match(/const setReducedFlashes = \(reduceFlashes: boolean\) => \{[\s\S]+?\n  \};/)[0]);
const decode=stripTypeScriptTypes('const reduce = '+upstream('platform/storage/preferences.ts').match(/reduceFlashes: jsonSlot\(settings\.reduceFlashes, ([\s\S]+?)\n  \),/)[1].trimEnd().replace(/,$/,'')+';');
const slot=stripTypeScriptTypes(upstream('platform/storage/json-slot.ts')).replaceAll('export ','');
const expected=Function('system','throwAt',`
  const globalThis={matchMedia:()=>({matches:system})};
  let disk=null,params={}, callbacks={onParamsSync:()=>{}},fault=false;
  const localStorage={getItem:()=>disk,setItem:(k,v)=>{if(fault)throw Error('refused');disk=v;}};
  ${slot}
  ${decode}
  ${director}
  const pref=jsonSlot(['reduce-flashes'],reduce);
  return [pref.read(),...[true,false,true,false].map((v,i)=>{
    fault=throwAt===i;
    const saved=pref.write(v);
    setReducedFlashes(v);
    return [params.reduceFlashes,pref.read(),saved,JSON.parse(disk)];
  })];
`);
const ui=upstream('ui/FlightHub.tsx');
const shouldDisarm=Function('armed','flashEnabled','chrome','setArmed',
  ui.match(/if \(armed && \(!flashEnabled \|\| chrome\?\.cleanCaptureMode\)\) setArmed\(false\);/)[0]);
for(const armed of [false,true])for(const available of [false,true]) {
  let result=armed;
  shouldDisarm(armed,available,undefined,v=>{result=v;});
  assert.equal(result,armed&&available);
}
const temp=mkdtempSync(join(tmpdir(),'tailfin-flash-live-'));
try {
  const core='native/Sources/TailfinCore/';
  const lang=join(temp,'FlightLanguage.swift'),swift=join(temp,'main.swift'),exe=join(temp,'probe');
  const hub=readFileSync(core+'FlightHubSettings.swift','utf8');
  writeFileSync(lang,hub.slice(0,hub.indexOf('/// The live viewport clock')));
  writeFileSync(swift,`
import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
var actual:[[Any]]=[]
for system in [false,true] {
    for fault in 0...4 {
        let path=root.appendingPathComponent("prefs-\\(system)-\\(fault).json")
        let refusal=root.appendingPathComponent("redirect-\\(system)-\\(fault).json")
        let fs=FileManager.default
        let original=FlightHandling(turnResponse:.gentle,autoLevel:false,language:"es",quality:.high)
        try original.save(path)
        try fs.createSymbolicLink(at:refusal,withDestinationURL:path)
        var state=original
        var trace:[Any]=[state.effectiveReducedFlashes(sessionOverride:nil,system:system)]
        for (i,value) in [true,false,true,false].enumerated() {
            var success=true
            do {try state.applyReducedFlashes(value,savingAt:fault==i ? refusal : path)}
            catch {success=false}
            let disk=try FlightHandling.load(path)
            precondition(disk.turnResponse == .gentle && !disk.autoLevel && disk.language=="es" && disk.quality == .high)
            let active=state.effectiveReducedFlashes(sessionOverride:nil,system:system)
            trace.append([active,state.reduceFlashes!,success,disk.reduceFlashes.map { $0 as Any } ?? NSNull()])
        }
        actual.append(trace)
        try state.applyReducedFlashes(nil,savingAt:path)
        let reopened=try FlightHandling.load(path)
        precondition(!reopened.effectiveReducedFlashes(sessionOverride:false,system:true))
        precondition(state.effectiveReducedFlashes(sessionOverride:nil,system:system)==system)
    }
}
let controls=root.appendingPathComponent("controls.json")
let denied=root.appendingPathComponent("controls-link.json")
var handling=FlightHandling(turnResponse:.quick,autoLevel:true,reduceFlashes:true,language:"de",quality:.ultra)
try handling.save(controls)
try FileManager.default.createSymbolicLink(at:denied,withDestinationURL:controls)
for response in FlightHandling.Response.allCases {
    try handling.applyControl(.response(response),savingAt:controls)
    for enabled in [false,true] {
        try handling.applyControl(.autoLevel(enabled),savingAt:controls)
        let read=try FlightHandling.load(controls)
        precondition(handling==read && read.autoLevel==enabled && read.turnResponse==response && read.reduceFlashes==true && read.language=="de" && read.quality == .ultra)
    }
}
let stored=handling
do {
    try handling.applyControl(.autoLevel(false),savingAt:denied)
    preconditionFailure("Unexpected write through symlink")
} catch {
    let disk=try FlightHandling.load(controls)
    precondition(!handling.autoLevel && disk==stored)
}
for choice:String? in [nil]+FlightLanguage.tags.map(Optional.some) {
    try handling.applyLanguage(choice,savingAt:controls)
    let fresh=try FlightHandling.load(controls)
    precondition(fresh==handling && fresh.language==choice && fresh.reduceFlashes==true && fresh.quality == .ultra)
}
let lastSaved=try FlightHandling.load(controls)
do {
    try handling.applyLanguage("invalid-language",savingAt:controls)
    preconditionFailure("Unexpected invalid locale")
} catch {
    let current=try FlightHandling.load(controls)
    precondition(handling==lastSaved && current==lastSaved)
}
do {
    try handling.applyLanguage("de",savingAt:denied)
    preconditionFailure("Unexpected linked locale write")
} catch {
    let current=try FlightHandling.load(controls)
    precondition(handling.language=="de" && current==lastSaved && handling.quality==current.quality)
}
print(String(decoding:try JSONSerialization.data(withJSONObject:actual),as:UTF8.self))
`);
  execFileSync('swiftc',[swift,lang,...['FlightHandling','FlightQuality','FlightHubStrings'].map(n=>core+n+'.swift'),'-o',exe]);
  const rows=JSON.parse(execFileSync(exe,[temp]));
  assert.deepEqual(rows,[false,true].flatMap(system=>Array.from({length:5},(_,i)=>expected(system,i))));
  const app=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
  const menu=readFileSync('native/Sources/TailfinMetal/NativeFlightHub.swift','utf8');
  assert.match(menu,/flashes\.action=#selector\(changedReducedFlashes\)/);
  assert.match(menu,/case 0:onReducedFlashes\(nil\)\s+case 1:onReducedFlashes\(true\)\s+case 2:onReducedFlashes\(false\)/);
  assert.match(app,/onReducedFlashes:changeReducedFlashes/);
  assert.match(app,/try handling\.applyReducedFlashes\(requested,savingAt:handlingURL\)[\s\S]+?if !flashShutterAvailable \{shutter\.cancel\(\)\}/);
  assert.ok(/try handling\.applyLanguage\(choice,savingAt:handlingURL\)/.test(app),'Selecting a language must not rewrite live flash preferences');
  assert.match(menu,/language\.action=#selector\(selectLanguage\)/);
  assert.match(menu,/func selectLanguage\(\)\{\s*onLanguage\(selectedLanguage\)/);
  assert.doesNotMatch(menu.slice(menu.indexOf('let result=box.runModal()')),/onReducedFlashes\(|onLanguage\(|next\.flight/);
  console.log('40 original live/blocked-store flash edits and disarm paths, both System defaults, 13 locale choices plus System, handling writes, and unrelated fields preserved.');
} finally {rmSync(temp,{force:true,recursive:true});}
