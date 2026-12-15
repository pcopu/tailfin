import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {values} from './emit-flight-hub-locales.mjs';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/ui/FlightHub.tsx'],{encoding:'utf8'});
const original = new Function('f','params','return [' +
  ['TAS','HDG','ALT','V/S'].map(tag=>{
    const section=source.slice(source.indexOf('\n          '+tag+'\n'));
    const expression=section.match(/<span>\{([^}]+)\}/)[1];
    return expression.replace(/^format\.number\((.*)\)$/,'$1');
  }).join(',') + ','+source.match(/\{(f\.msaActive \? [^}]+)\}/)[1].replace("t('hud.terrain')","'terrain'").replace("t('flight.manual')","'manual'")+'];');
const samples=[];
for(const heading of [0,.4999,.5,9,99.6,359.499,359.5,359.999])
 for(const climb of [-105.001,-105,-104.999,-5,-4,0,4,5,105])
  for(const [floor,ap] of [[4200,false],[4200,true],[4201,false],[4201,true]])
   samples.push([140.5,heading,4232.5,climb,floor,4200,+ap]);
const temp=mkdtempSync(join(tmpdir(),'tailfin-hud-'));
try {
 const main=join(temp,'main.swift'),binary=join(temp,'check');
 writeFileSync(main,`
while let line=readLine() {
 let v=line.split(separator:" ").compactMap {Double($0)}
 let h=FlightHUD(tasKnots:v[0],headingDegrees:v[1],altitudeMeters:v[2],verticalFeetPerMinute:v[3],
                 terrainFloor:v[4],selectedAltitude:v[5],autopilot:v[6]==1)
 let mode=h.mode == .terrain ? "terrain" : h.mode == .autopilot ? "AP" : "manual"
 print("\\(h.tas);\\(h.heading);\\(h.altitude);\\(h.vertical);\\(mode)")
}`);
 execFileSync('swiftc',['native/Sources/TailfinCore/FlightHUD.swift',main,'-o',binary]);
 const rows=execFileSync(binary,{input:samples.map(s=>s.join(' ')).join('\n')}).toString().trim().split('\n');
 assert.equal(rows.length,samples.length);
 samples.forEach(([tasKt,headingDeg,posY,vsiFpm,floor,selected,ap],i)=>{
   assert.equal(rows[i],original({tasKt,headingDeg,posY,vsiFpm,msaActive:floor>selected},{autopilot:!!ap}).join(';'));
 });
 const labels=values(); assert.equal(Object.keys(labels).length,13);
 for(const ui of Object.values(labels))for(const label of ['hud.title','hud.terrain','flight.manual'])assert(ui[label].length>0);
 console.log(rows.length+' original HUD samples and 39 language labels verified.');
}finally{rmSync(temp,{recursive:true,force:true});}
