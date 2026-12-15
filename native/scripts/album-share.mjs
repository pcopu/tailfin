import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=path=>execFileSync('git',['show',pin+':'+path],{encoding:'utf8'});
const code=read('docs/sharing.md').split('\n').find(line=>line.startsWith('tf:'));
const original=read('src/navigation/flyby-link.ts');
const oracle=new Function('flightCode',stripTypeScriptTypes(original.slice(original.indexOf('export function flybyLink('),
 original.indexOf('/** An absent link'))).replaceAll('export ','')+';return flybyShare;')(code=>code);
const root=mkdtempSync(join(tmpdir(),'tailfin-album-share-'));
try {
 const bin=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objects=readdirSync(join(bin,'TailfinCore.build')).filter(f=>f.endsWith('.swift.o')).map(f=>join(bin,'TailfinCore.build',f));
 const src=join(root,'check.swift'),exe=join(root,'check');
 writeFileSync(src,`import Foundation
import TailfinCore
let code=CommandLine.arguments[1]
let f=FlightPlaceCode.decodeFrame(code)!,v=f.view!,t=v.target!
let anchor=GeoAnchor(latitude:f.lat,longitude:f.lon)!
let coordinate=anchor.coordinates(at:SIMD2(t.x,t.z))!
let subject=FlightAlbum.Conditions.Subject(location:coordinate,fov:t.fov,elevation:t.elevation)
let conditions=FlightAlbum.Conditions(sun:SIMD2(f.sunElevation,f.sunAzimuth),coverage:f.cloudCoverage,subject:subject)
let png=Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!
let album=try FlightAlbum(directory:URL(fileURLWithPath:CommandLine.arguments[2],isDirectory:true))
func save(_ location:SIMD2<Double>?,_ condition:FlightAlbum.Conditions?,_ orbit:CameraInput.Saved?) throws -> FlightAlbum.Photo {
 let frame=FlightAlbum.Frame(location:location,altM:f.altM,headingDeg:f.headingDeg,aircraft:f.airframe,
     weather:Weather(rawValue:f.weather)!,daylight:.midday,shot:FlightCameraMode(rawValue:f.shotId)!,orbit:orbit,conditions:condition)
 return try album.save(original:png,thumbnail:png,frame:frame)
}
var camera=CameraInput();camera.restoreFlyby(v,mode:FlightCameraMode(rawValue:f.shotId)!);let orbit=camera.saved
let location=SIMD2(f.lat,f.lon)
let photo=try save(location,conditions,orbit)
for malformed in [try save(nil,conditions,orbit),try save(location,nil,orbit),try save(location,conditions,nil)] {
 precondition((try? AlbumFlybyShare.make(malformed)) == nil)
}
let variants=try [nil,"https://example.invalid/path?sample=1#tab","http://localhost:8144/"].map {
 try AlbumFlybyShare.make(photo,deployment:$0)
}
print(String(decoding:try JSONEncoder().encode(variants),as:UTF8.self))
`);
 // The fixture is an archived on-disk record, not the current simulator state.
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),'-I',join(bin,'Modules'),src,...objects,'-o',exe]);
 const actual=JSON.parse(execFileSync(exe,[code,join(root,'fixture')],{encoding:'utf8'}));
 assert.deepEqual(actual,['http://localhost/','https://example.invalid/path?sample=1#tab','http://localhost:8144/'].map(base=>oracle(base,code,'Tailfin')));
 console.log('Original public Lofoten photo caption matches locally and as a link; missing coordinate, conditions or framed orbit refused.');
}finally{rmSync(root,{recursive:true,force:true});}
