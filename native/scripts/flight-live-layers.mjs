/* Drive the pinned viewport store and actual native layer reducer with the same menu events. */
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=p=>execFileSync('git',['show',pin+':src/'+p],{encoding:'utf8'});
const strip=s=>stripTypeScriptTypes(s).replace(/^import[^;]+;\s*/gm,'').replaceAll('export ','');
const toggles=Function(strip(get('app/flight-layers.ts'))+'\nreturn buildFlightLayerToggles;')();
const store=get('engine/core/viewport-controls.ts').match(/  setLayerVisible\(id: string, visible: boolean\): void \{[\s\S]+?\n  \}/)[0];
const set=Function(strip('class Viewport {\n'+store+'\n}')+'\nreturn Viewport.prototype.setLayerVisible;')();
const panel=get('ui/menu/FlightOptions.tsx');
assert.match(panel,/onChange=\{\(value\) => viewportControls\.setLayerVisible\(layer\.id, value\)\}/);
const ids=['aircraft','clouds','terrain','ocean','weatherFx'];
const sequences=[];
for(let i=0;i<120;i++) {
  const rotate=Array.from({length:5},(_,k)=>ids[(i+k*(i%4+1))%5]);
  const events=rotate.flatMap((layer,k)=>[[layer,false],[layer,false],['close',false],[layer,k%2===0],[layer,true]]);
  // No ocean available in an elevation-only native viewport. No runtime
  // request may enable a non-existent water pass in this compatibility lane.
  sequences.push([i%2===0,events]);
}
function reference([hasOcean,events]) {
  let resets=0,changes=0;
  const group={visible:true},state={cloudsVisible:true,weatherFxVisible:true};
  const terrain={land:true,ocean:true,setTerrainVisible(v){this.land=v;},setOceanVisible(v){this.ocean=v;}};
  const layers=toggles({aircraftGroup:group,state,terrain,atmosphere:{resetTemporalHistory(){resets++;}}});
  const viewport={current:{layerToggles:layers.filter(l=>hasOcean||l.id!=='ocean')},emit(){changes++;}};
  return events.map(([layer,value])=>{
    const weatherWas=state.weatherFxVisible,resetBefore=resets,changesBefore=changes;
    set.call(viewport,layer,value);
    return [group.visible,state.cloudsVisible,terrain.land,terrain.ocean,state.weatherFxVisible,
      changes!==changesBefore,resets!==resetBefore,weatherWas&&!state.weatherFxVisible];
  });
}
const temp=mkdtempSync(join(tmpdir(),'tailfin-live-layers-'));
try {
  const swift=join(temp,'main.swift'),exe=join(temp,'probe');
  writeFileSync(swift,`
import Foundation
var output=[[[Bool]]]()
while let input=readLine() {
    let row=try! JSONSerialization.jsonObject(with:Data(input.utf8)) as! [Any]
    let hasOcean=row[0] as! Bool
    var layers=FlightLayers(),journey=[[Bool]]()
    for event in row[1] as! [[Any]] {
        let change=FlightLayers.Layer(rawValue:event[0] as! String)
        let effect:FlightLayers.Edit?=change.flatMap { layer in
            layer == .ocean && !hasOcean ? nil : layers.set(layer,visible:event[1] as! Bool)
        }
        journey.append([layers.aircraft,layers.clouds,layers.terrain,layers.ocean,layers.weatherEffects,
                        effect != nil,effect?.resetCloudHistory ?? false,effect?.stopWeatherEffects ?? false])
    }
    output.append(journey)
}
print(String(decoding:try JSONSerialization.data(withJSONObject:output),as:UTF8.self))
`);
  execFileSync('swiftc',[swift,'native/Sources/TailfinCore/Atmosphere.swift','native/Sources/TailfinCore/FlightLayers.swift','-o',exe]);
  const actual=JSON.parse(execFileSync(exe,{input:sequences.map(e=>JSON.stringify(e)).join('\n')}));
  assert.deepEqual(actual,sequences.map(reference));
  const metal='native/Sources/TailfinMetal/';
  const app=readFileSync(metal+'main.swift','utf8');
  const menu=readFileSync(metal+'NativeFlightHub.swift','utf8');
  assert.ok(/onLayerVisibility:changeFlightLayer/.test(app),'Layer changes must reach the live view');
  assert.ok(/guard layer != \.ocean \|\| localOcean else \{return\}/.test(app));
  assert.ok(/if edit\.resetCloudHistory \{invalidateLayerHistory=true\}/.test(app));
  assert.ok(/if edit\.stopWeatherEffects \{flightSound\?\.clearThunder\(stop:true\)\}/.test(app));
  assert.ok(/button\.action=#selector\(changedLayer\(_:\)\)/.test(menu));
  assert.ok(!/onLayerVisibility\(|next\.layers/.test(menu.slice(menu.indexOf('let result=box.runModal()'))));
  console.log(`${actual.flat().length} pinned original render-layer edits, duplicates, closes and unavailable-ocean controls. Same layer, history and weather effects transitions.`);
} finally {rmSync(temp,{recursive:true,force:true});}
