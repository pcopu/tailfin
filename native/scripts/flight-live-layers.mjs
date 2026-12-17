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
if(process.argv[2]==='--alpine-linked') {
  const bin=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
  const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
  assert.match(host,/guard layer != \.ocean \|\| exposesOceanLayer else \{return\}/);
  assert.match(host,/localOcean:exposesOceanLayer,sceneryCredits:/);
  assert.match(host,/if visible.terrain \|\| \(palette != nil && alpineWetPass\)/);
  assert.match(host,/if \(visible.terrain \|\| alpineWetPass\),let surface,surface.heights === samples/);
  assert.match(host,/terrainVisible:visible.terrain \|\| alpineWetPass/);
  assert(/land:visible.terrain,shore:alpineWetPass && alpineNightWater,mapReady:alpineMap != nil/.test(host));
  const night=readFileSync('native/Sources/TailfinMetal/AlpineNightMetal.swift','utf8');
  assert(/AlpineNightLights.active\(solar,landVisible:land \|\| shore,mapValid:mapReady\)/.test(night));
  assert(/\(requested && AlpineNightLights.active\(solar,landVisible:land,mapValid:true\)\)/.test(night));
  assert.match(host,/wetVisible:layers.ocean && \(visible.terrain \|\| alpineWetPass\)/);
  const terrain=get('world/terrain/terrain-shader.ts');
  const cut=terrain.match(/If\(mix\(uLandVisible, uWaterVisible, waterMask\)\.lessThan\(0.5\), \(\) => \{\s*Discard\(\);\s*\}\);/)[0];
  const allows=Function('land','water','mask',`let keep=true;
    const uLandVisible=Number(land),uWaterVisible=Number(water),waterMask=mask;
    const mix=(a,b,t)=>({lessThan:x=>a*(1-t)+b*t<x});
    const If=(flag,f)=>{if(flag)f();};const Discard=()=>{keep=false;};
    ${cut}
    return keep;`);
  const start=host.indexOf('const bool mappedPair=actualPair');
  const finish=host.indexOf('#ifdef TAILFIN_POLAR_LAND_MATERIAL',start);
  assert(start>=0&&finish>start);
  const parts=host.slice(start,finish);
  assert.match(parts,/const bool alpineOpticalPair=mappedPair \|\| inferredPair/);
  assert.match(parts,/alpineInferredSupport\(inputs.farMask,inputs.midMask,p.ocean.x/);
  assert.match(parts,/if\(mix\(p.ocean.x,p.ocean.y,alpineWet.z\)<.5f\) discard_fragment\(\)/);
  assert.match(parts,/else if\(p.ocean.x<.5f\)[^]*?discard_fragment\(\)/);
  const rows=JSON.parse(execFileSync(bin,['--check-alpine-water-layers'],{encoding:'utf8',timeout:15000}));
  assert.equal(rows.length,32);let transferred=0,shadeCases=0;
  for(const [mask,row] of rows.entries()) {
    const [local,shelf,map,land,water]=Array.from({length:5},(_,k)=>Boolean(mask&(1<<k)));
    const [state]=reference([local||shelf,[['terrain',land]]]);
    const [,both]=reference([local||shelf,[['terrain',land],['ocean',water]]]);
    assert.equal(state[2],land);
    assert.deepEqual(row,{local,shelf,map,land,water:both[3],control:local||shelf,
      wetPass:shelf&&map&&!land&&both[3]});
    if(row.wetPass)transferred++;
    for(const wet of [0,.01,.499,.5,.501,.92,1]){
      const admitted=allows(row.land,row.water,wet);
      assert.equal(admitted,row.land&&row.water || row.land&&wet<=.5 || row.water&&wet>=.5);
      shadeCases++;
    }
  }
  assert.equal(transferred,2);
  console.log(JSON.stringify({alpineLayerOptions:rows.length,wetOnlyAdmissions:transferred,waterMaskChecks:shadeCases,
    rendered:false,provider:false}));
  process.exit(0);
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
  assert.ok(/guard layer != \.ocean \|\| exposesOceanLayer else \{return\}/.test(app));
  assert.match(app,/oceanControl\(local:localOcean,alpineShelf:alpineMappedSurface != nil\)/);
  assert.match(app,/localOcean:exposesOceanLayer,sceneryCredits:/);
  assert.ok(/if edit\.resetCloudHistory \{invalidateLayerHistory=true\}/.test(app));
  assert.ok(/if edit\.stopWeatherEffects \{flightSound\?\.clearThunder\(stop:true\)\}/.test(app));
  assert.ok(/button\.action=#selector\(changedLayer\(_:\)\)/.test(menu));
  assert.ok(!/onLayerVisibility\(|next\.layers/.test(menu.slice(menu.indexOf('let result=box.runModal()'))));
  console.log(`${actual.flat().length} pinned original render-layer edits, duplicates, closes and unavailable-ocean controls. Same layer, history and weather effects transitions.`);
} finally {rmSync(temp,{recursive:true,force:true});}
