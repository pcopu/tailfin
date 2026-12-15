// Compare the local Atlas → Flyby review journey to original, pinned source.
// No network, images, flight renderer, or OS clipboard access is involved.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {source,loadUpstream} from './export-local-atlas.mjs';

const read=file=>execFileSync('git',['show',source+':'+file],{encoding:'utf8'});
const ui=read('src/ui/atlas/FlybyDialog.tsx');
const code=read('docs/sharing.md').split('\n').find(line=>line.startsWith('tf:'));
const degrees=ui.match(/const coordinates = formatLatLon\(at.lat, at.lon, (\d+)\);/)[1];
const heading=new Function('at','return '+ui.match(/\{(String\(Math.round\(at\.headingDeg\)[^}]+)\}°/)[1]+'+"°"');
const fn=read('src/navigation/global-geocoder.ts').match(/export function formatLatLon[^]*?^}/m)[0];
const coordinates=new Function(stripTypeScriptTypes(fn.replace('export ',''))+';return formatLatLon')();
const {catalog}=loadUpstream('en');
const places=catalog.destinations;
const points=[[0,0],[-0.000005,0.000005],[1/64,-1/64],[-85,180],[85,-180],[1e-17,-1e-17]];
for(let i=1;i<=500;i++) points.push([Math.sin(i)*85,Math.cos(i)*180]);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-atlas-review-'));
try {
    const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
    const objects=readdirSync(join(build,'TailfinCore.build')).filter(n=>n.endsWith('.swift.o')).map(n=>join(build,'TailfinCore.build',n));
    assert(objects.length,'Build TailfinCore first');
    const file=join(tmp,'catalog.json'),swift=join(tmp,'main.swift'),exe=join(tmp,'review');
    writeFileSync(file,JSON.stringify(catalog));
    writeFileSync(swift,String.raw`
import Foundation
import TailfinCore
let atlas=try LocalAtlas(file:URL(fileURLWithPath:CommandLine.arguments[1]))
var status=FlightNavigationStatus()
for (index,p) in atlas.destinations.enumerated() {
    let link=try AtlasDestinationLink.make(landmark:p.id,coordinate:SIMD2(p.lat,p.lon),deployment:"https://example.invalid")
    let review=try AtlasFlyby.preview(link,atlas:atlas,profile:.light,allowAircraftChange:false)
    let prior=status.destinationID
    status.start(token:index,label:review.label,destinationID:review.destinationID)
    precondition(!status.finish(token:index-1,committed:true) && status.destinationID==prior)
    precondition(status.finish(token:index,committed:true) && status.destinationID==p.id)
    precondition(review.frame.lat==p.launch.lat && review.frame.lon==p.launch.lon)
    print([p.id,review.coordinates!,review.heading,review.cameraKey].joined(separator:"|"))
}
while let pair=readLine() {
    let v=pair.split(separator:" ").map {Double($0)!}
    print(AtlasCoordinate.display(latitude:v[0],longitude:v[1])!+"|"+AtlasCoordinate.display(latitude:v[0],longitude:v[1],precise:false)!)
}
let fix=try AtlasFlyby.preview("19.75,-37.5",atlas:atlas,profile:.light,allowAircraftChange:false)
precondition(fix.destinationID==nil && fix.coordinates=="19.75000°N 037.50000°W" && fix.frame.lat != 19.75)
let actual=try AtlasFlyby.preview(CommandLine.arguments[2],atlas:atlas,profile:.heavy,allowAircraftChange:false)
precondition(actual.destinationID==nil && actual.cameraKey=="camera.formation" && actual.heading=="180°")
status.arrive(at:actual.label,destinationID:actual.destinationID)
precondition(status.destinationID==nil)
`);
    execFileSync('swiftc',[...process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[],'-I',join(build,'Modules'),swift,...objects,'-o',exe]);
    const out=execFileSync(exe,[file,code],{input:points.map(p=>p.join(' ')).join('\n'),encoding:'utf8'}).trimEnd().split('\n');
    const expected=places.map(p=>[p.id,coordinates(p.lat,p.lon,+degrees),heading(p),'camera.formation'].join('|'));
    for(const [a,b] of points) expected.push(coordinates(a,b,+degrees)+'|'+coordinates(a,b,3));
    assert.deepEqual(out,expected);
    console.log(places.length+' local destination link→review→selection journeys, '+points.length+' exact precision pairs, typed fix and original A350 review passed.');
} finally {rmSync(tmp,{recursive:true,force:true});}
