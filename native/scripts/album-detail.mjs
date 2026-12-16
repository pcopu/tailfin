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
const composer=execFileSync('git',['show',pin+':src/ui/album/PhotoCollage.tsx'],{encoding:'utf8'});
const initial=composer.match(/useState\(\(\) => (photos\.slice\(0, 4\)\.toReversed\(\))\)/)[1];
const initialOriginal=new Function('photos','return '+initial);
const allows=composer.match(/const ultra = (pieces\.every\([^\n]+\));/)[1];
const allowsOriginal=new Function('pieces','return '+allows);
assert.match(source,/photos\.length >= 4[\s\S]*?t\('collage.make'\)/);
assert.match(source,/photos\.map\(\(photo\)[\s\S]*?onClick=\{\(\) => open\(photo.id\)\}/);
assert.match(source,/className="tf-circle tf-back" onClick=\{\(\) => open\(\)\}/);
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
let saved=try (1...6).map { offset in
    try album.save(original:png,thumbnail:png,frame:frame,captured:Date(timeIntervalSince1970:Double(offset)))
}
let all=try album.list()
precondition(all.map(\\.id)==saved.reversed().map(\\.id))
for count in 0...all.count {
    let subset=Array(all.prefix(count))
    var gallery=AlbumGallerySelection(subset.map(\\.id))
    precondition(gallery.route == .grid)
    gallery.openCollage()
    precondition(gallery.route == (count>=4 ? .collage:.grid))
    let offsets=gallery.initialCollage.compactMap { id in subset.firstIndex(where:{$0.id==id}) }
    print("collage \\(count) \\(offsets.map(String.init).joined(separator:","))")
    gallery.back()
    gallery.openPhoto(UUID())
    precondition(gallery.route == .grid)
    for p in subset {
        gallery.openPhoto(p.id)
        precondition(gallery.route == .photo(p.id))
        gallery.back()
        precondition(gallery.route == .grid)
    }
}
let sizes=[SIMD2(3839,2160), SIMD2(3840,2159), SIMD2(3840,2160), SIMD2(4000,2200)]
for i in sizes.indices { for j in sizes.indices {
    let pieces=[sizes[i],sizes[j],sizes[2],sizes[3]]
    print("resolution \\(i) \\(j) \\(AlbumGallerySelection.collageAllows8K(pieces))")
}}
var gallery=AlbumGallerySelection(all.map(\\.id))
gallery.openPhoto(all[0].id)
gallery.step(-1)
precondition(gallery.route == .photo(saved[0].id))
let choice=saved[0]
let original=try album.image(saved[1].id)
try album.remove(choice.id)
gallery.didRemove(choice.id)
let remaining=try album.list()
let remainingData=try album.image(saved[1].id)
precondition(gallery.route == .grid && remaining.map(\\.id)==gallery.ids && remainingData==original && original==png)
print("gallery selection and deletion")
`);
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),
   '-I',join(build,'Modules'),swift,...objects,'-o',exe]);
 const rows=execFileSync(exe,[join(root,'fixture')]).toString().trim().split('\n');
 assert.equal(rows.pop(),'gallery selection and deletion');
 let navigation=0, compositions=0, resolutions=0;
 const sizes=[[3839,2160],[3840,2159],[3840,2160],[4000,2200]];
 for(const row of rows){
   const [a,b,c,d]=row.split(' ');
   if(a==='collage'){
     const count=+b;
     assert.deepEqual(c ? c.split(',').map(Number):[], count>=4 ? initialOriginal(Array.from({length:count},(_,i)=>i)):[]);
     compositions++;
   }else if(a==='resolution'){
     const pieces=[sizes[+b],sizes[+c],sizes[2],sizes[3]].map(([width,height])=>({width,height}));
     assert.equal(d==='true',allowsOriginal(pieces));
     resolutions++;
   }else {
     const [length,i,dir,out]=[a,b,c,d].map(Number);
     assert.equal(out,original({length},i,dir)); navigation++;
   }
 }
 assert.deepEqual([navigation,compositions,resolutions],[418,7,16]);
 console.log('418 original navigation steps, seven gallery sizes and 16 resolution choices match; confirmed delete removes only the selected photo and returns to the gallery.');
}finally{rmSync(root,{recursive:true,force:true});}
