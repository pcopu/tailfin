// Original browser coordinatePlace, toggle, storage and recent replay vs native
// local Atlas reopen/clear. No clipboard, providers, real user fixes or AppKit.
import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,readFileSync,writeFileSync,readdirSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {stripTypeScriptTypes} from 'node:module';
import {source} from './export-local-atlas.mjs';

const repo=fileURLToPath(new URL('../..',import.meta.url));
const read=p=>execFileSync('git',['show',source+':'+p],{cwd:repo,encoding:'utf8'});
const clean=s=>stripTypeScriptTypes(s.replace(/^import [^]*?;\s*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const geo=read('src/navigation/global-geocoder.ts');
const browserPlace=new Function(clean(geo.slice(0,geo.indexOf('export function landmarkToLocationResult'))+
  geo.slice(geo.indexOf('export function coordinatePlace'),geo.indexOf('/** Never submit')))+
  ';return input=>coordinatePlace(parseCoordinates(input));')();
const nativeBin=join(repo,'native/.build/debug');
const root=mkdtempSync(join(tmpdir(),'tailfin-coordinate-bookmarks-'));
const file=join(root,'prefs.json'),catalog=join(root,'catalog.json'),fixture=join(root,'main.swift'),exe=join(root,'journey');
try {
  execFileSync('node',['native/scripts/export-local-atlas.mjs','en',catalog],{cwd:repo,stdio:'ignore'});
  const places=JSON.parse(readFileSync(catalog)).destinations;
  const publicA=places.find(x=>x.id==='lofoten-islands'),publicB=places.find(x=>x.id==='mount-fuji');
  assert(publicA&&publicB);
  writeFileSync(file,JSON.stringify({version:1,saved:[publicA.id],recent:[publicB.id]}));
  const actual=new Function('isQualityMode','DEFAULT_FLIGHT_SETTINGS','readFinish','findLandmarkById','asList','isRecord','jsonSlot',
     clean(read('src/platform/storage/catalog.ts'))+'\n'+clean(read('src/platform/storage/preferences.ts'))+
     ';return {preferences,rememberDestination};')(()=>false,{},()=>{},id=>places.find(p=>p.id===id),
        v=>Array.isArray(v)?v:[],v=>v&&typeof v==='object',(_,parse)=>{let state;return {read:()=>parse(state),write:x=>state=x};});
  actual.preferences.saved.write([publicA]);actual.preferences.recent.write([publicB]);
  const toggleText=read('src/ui/atlas/Destinations.tsx').match(/const next = (starred \? saved\.filter\(\(p\) => p\.id !== selected\.id\) : \[selected, \.\.\.saved\]);/)?.[1];
  assert(toggleText);
  const toggle=new Function('starred','saved','selected','return '+toggleText);
  const A='22.125011,-48.500011',B='22.125019,-48.500019';
  const q=[
    ['save',A],['visit',A],['visit',B],['save','90,179.99961'],['visit','-90,-179.99962'],
    ['save','-0,-0'],['save','-0.0000002,-0.0000002'],['visit',publicA.id],['save',publicB.id],
    ...Array.from({length:31},(_,i)=>['visit',`${25.01234+i/100},${-44.123456-i/10}`]),
    ['visit',A],['save',B],['save',A],['visit',B],['clear',''],['visit',publicB.id],
  ];
  assert(browserPlace(A).id===browserPlace(B).id&&browserPlace(A).lat!==browserPlace(B).lat);
  const denormal=b=>Object.is(b,-0)?0:b;
  const summary=list=>list.map(({id,lat,lon,region})=>({id,lat:denormal(lat),lon:denormal(lon),region}));
  const expected=q.map(([event,value])=>{
    if(event==='clear')actual.preferences.recent.write([]);
    else {
      const picked=places.find(p=>p.id===value)??browserPlace(value);
      if(event==='visit')actual.rememberDestination(picked);
      else {
        const current=actual.preferences.saved.read();
        actual.preferences.saved.write(toggle(current.some(p=>p.id===picked.id),current,picked));
      }
    }
    return [summary(actual.preferences.saved.read()),summary(actual.preferences.recent.read())];
  });
  writeFileSync(fixture,`
import Foundation
import TailfinCore
let args=CommandLine.arguments, file=URL(fileURLWithPath:args[1]), atlas=try LocalAtlas(file:URL(fileURLWithPath:args[2]))
let data=FileHandle.standardInput.readDataToEndOfFile(), actions=try JSONDecoder().decode([[String]].self,from:data)
var answer=[[[Row]]]()
struct Row:Encodable {let id:String;let lat,lon:Double;let region:String}
func row(_ place:LocalAtlas.Destination)->Row {Row(id:place.id,lat:place.lat,lon:place.lon,region:place.region)}
for action in actions {
  var states=try AtlasPreferences.load(file)
  if action[0]=="clear" {states.clearRecent()}
  else {
    let place=atlas.destinations.first{$0.id==action[1]} ?? AtlasCoordinate.parse(action[1])!.destination()!
    if action[0]=="save" {states.toggle(place)} else {states.remember(place)}
  }
  try states.write(file)
  let restored=try AtlasPreferences.load(file)
  precondition(restored==states)
  answer.append([restored.savedPlaces(in:atlas).map(row),restored.recentPlaces(in:atlas).map(row)])
}
let before=try AtlasPreferences.load(file)
let journal=file.deletingLastPathComponent().appendingPathComponent("history.json")
let storage=FlightLibraryStorage(atlas:journal,handling:nil,finishes:nil,album:nil)
let a=AtlasCoordinate.parse("${A}")!.destination()!,b=AtlasCoordinate.parse("${B}")!.destination()!
precondition(a.id==b.id && a.lat != b.lat && b.coordinateFix != nil)
var state=before
state.clearRecent();state.remember(a);try state.write(journal)
let open=storage.measure()
state.remember(b);try state.write(journal)
precondition(open.recent==state.recent && !storage.clearRecent(confirmed:open.recentVersion!))
let revised=storage.measure()
let split=revised.recentBytes!+revised.settingsBytes!
let bytes=try Data(contentsOf:journal).count
precondition(split==bytes)
let reloaded=try AtlasPreferences.load(journal)
let destination=reloaded.recentPlaces(in:atlas)[0]
for mode in [LocalAtlas.Mode.chase,.survey,.formation] {
  let first=try destination.frame(.heavy,mode:mode),second=try b.frame(.heavy,mode:mode)
  let encoder=JSONEncoder();encoder.outputFormatting = .sortedKeys
  let firstBytes=try encoder.encode(first),secondBytes=try encoder.encode(second)
  precondition(firstBytes==secondBytes)
}
precondition(storage.clearRecent(confirmed:revised.recentVersion!))
let final=try AtlasPreferences.load(journal)
precondition(final.savedPlaces(in:atlas).map(\\.id)==before.savedPlaces(in:atlas).map(\\.id) && final.recent.isEmpty)
FileHandle.standardOutput.write(try JSONEncoder().encode(answer))
`);
  const objects=join(nativeBin,'TailfinCore.build');
  execFileSync('swiftc',['-I',join(nativeBin,'Modules'),'-I','native/Sources/CZlib','-lz',
    fixture,'native/Sources/TailfinMetal/FlightLibraryStorage.swift','native/Sources/TailfinMetal/TileCachePanel.swift',
    ...readdirSync(objects).filter(n=>n.endsWith('.swift.o')).map(n=>join(objects,n)),'-o',exe],{stdio:'inherit'});
  assert.deepEqual(JSON.parse(execFileSync(exe,[file,catalog],{input:JSON.stringify(q)})).map(s=>s.map(summary)),expected);
  const persisted=JSON.parse(readFileSync(file));
  assert.equal(persisted.recentFixes,undefined);
  assert(persisted.savedFixes[browserPlace(A).id]);
  for(const [i,mutated] of [
    {...persisted,savedFixes:{}},
    {...persisted,savedFixes:{...persisted.savedFixes,unlinked:{lat:25,lon:-45,polarClamped:false}}},
    {...persisted,savedFixes:{...persisted.savedFixes,[browserPlace(A).id]:{lat:92,lon:-48.5,polarClamped:false}}},
    {...persisted,savedFixes:{...persisted.savedFixes,[browserPlace(A).id]:{lat:22.125011,lon:-48.500011,polarClamped:true}}},
  ].entries()){
    const bad=join(root,`bad-${i}`),serialized=JSON.stringify(mutated);
    writeFileSync(bad,serialized);
    const r=spawnSync(join(nativeBin,'TailfinMetal'),['--atlas-preferences',bad,'clear-recent']);
    assert.equal(r.status,1,r.error?.message || r.stderr?.toString());assert.equal(readFileSync(bad,'utf8'),serialized);
  }
  console.log(`${q.length} executed coordinate bookmark/history events; exact fix after reopen, 24-item history, shared IDs with distinct fixes, flight poses and stale-clear/refusal checks passed.`);
} finally {rmSync(root,{recursive:true,force:true});}
