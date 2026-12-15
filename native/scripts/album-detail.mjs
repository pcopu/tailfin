import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/ui/album/Album.tsx'],{encoding:'utf8'});
const formula=source.match(/open\(photos\[([^\]]+)\]\?\.id\)/)[1];
const original=new Function('photos','index','n','return '+formula);
assert.match(source,/await removePhoto\(current.id\);[\s\S]*?open\(\);/);
const root=mkdtempSync(join(tmpdir(),'tailfin-album-detail-'));
try {
 const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objects=readdirSync(join(build,'TailfinCore.build')).filter(f=>f.endsWith('.swift.o')).map(f=>join(build,'TailfinCore.build',f));
 const swift=join(root,'main.swift'), exe=join(root,'check');
 writeFileSync(swift,`import Foundation
import TailfinCore
for count in 2...20 {
 for i in 0..<count {for direction in [-1,1] {
   print("\\(count) \\(i) \\(direction) \\(AlbumPhotoSelection.step(index:i,count:count,direction:direction)!)")
 }}
}
let album=try FlightAlbum(directory:URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true))
let frame=FlightAlbum.Frame(location:nil,altM:5000,headingDeg:20,aircraft:.light,weather:.goldenCumulus,daylight:.midday,shot:.chase)
let png=Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!
let first=try album.save(original:png,thumbnail:png,frame:frame,captured:Date(timeIntervalSince1970:1))
let second=try album.save(original:png,thumbnail:png,frame:frame,captured:Date(timeIntervalSince1970:2))
let choice=try album.list()[AlbumPhotoSelection.step(index:0,count:2,direction:1)!]
precondition(choice.id==first.id)
try album.remove(choice.id)
let remaining=try album.list()
let original=try album.image(second.id)
precondition(remaining.map(\\.id)==[second.id] && original==png)
print("selected photo only")
`);
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),
   '-I',join(build,'Modules'),swift,...objects,'-o',exe]);
 const rows=execFileSync(exe,[join(root,'fixture')]).toString().trim().split('\n');
 assert.equal(rows.pop(),'selected photo only');
 for(const row of rows){const [length,i,dir,out]=row.split(' ').map(Number); assert.equal(out,original({length},i,dir));}
 assert.equal(rows.length,418);
 console.log('418 original album navigation steps match; actual selected-photo deletion preserves the other photo byte-for-byte.');
}finally{rmSync(root,{recursive:true,force:true});}
