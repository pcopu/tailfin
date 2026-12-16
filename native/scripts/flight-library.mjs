// Compare the storage journey with the source app. Fixture-only album,
// bookmarks, settings and recent destinations; no production directories.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {source} from './export-local-atlas.mjs';

const read=path=>execFileSync('git',['show',source+':'+path],{encoding:'utf8'});
const usage=read('src/platform/storage/usage.ts').replace(/^import .*$/gm,'');
const store=read('src/ui/menu/DeviceStorage.tsx');
assert.match(store,/onClick=\{clearRecent\}/);
assert.match(store,/onClick=\{\(\) => setConfirm\(true\)\}/);
const png='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=';
const image=new Blob([Buffer.from(png,'base64')]);
const cursor=values=>({openCursor:()=>({
    addEventListener(type,fn){
        assert.equal(type,'success');
        let i=0;
        const next=()=>{this.result=i<values.length?{value:values[i++],continue:next}:null;fn();};
        next();
    },
})});
const removed=[];
const browser=new Function('storageCatalog','isRecord','forget','albumTransaction',
    stripTypeScriptTypes(usage).replaceAll('export ','')+';return deviceStorage;')(
    {settings:{recent:'visits'}},v=>v&&typeof v==='object',id=>removed.push(id),
    async (_,run)=>run(cursor([{thumbnail:image},{thumbnail:image}]),cursor([image,image])));
const original=await browser.album(new AbortController().signal);
assert.deepEqual(original,{count:2,bytes:4*image.size});
browser.clearRecent();
assert.deepEqual(removed,['visits']);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-storage-'));
try {
    const main=join(tmp,'main.swift'),exe=join(tmp,'report');
    const bin=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
    const dir=join(bin,'TailfinCore.build');
    const objects=readdirSync(dir).filter(f=>f.endsWith('.swift.o')).map(f=>join(dir,f));
    assert(objects.length,'Build TailfinCore first');
    writeFileSync(main,`
import Foundation
import TailfinCore
let root=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let file=root.appendingPathComponent("atlas.json")
let handling=root.appendingPathComponent("flight.json"),finishes=root.appendingPathComponent("paint.json")
let album=try FlightAlbum(directory:root.appendingPathComponent("album"))
let library=FlightLibraryStorage(atlas:file,handling:handling,finishes:finishes,album:album)
let empty=library.measure()
precondition(empty.settingsBytes==0 && empty.recent==[] && empty.originals==0)
try FlightHandling().save(handling)
try HangarFinishes().save(finishes)
var prefs=AtlasPreferences()
prefs.toggle("landmark-a");prefs.remember("landmark-b")
try prefs.write(file)
let frame=FlightAlbum.Frame(location:nil,altM:5000,headingDeg:20,aircraft:.light,weather:.goldenCumulus,daylight:.midday,shot:.chase)
let png=Data(base64Encoded:"${png}")!
let first=try album.save(original:png,thumbnail:png,frame:frame)
let second=try album.save(original:png,thumbnail:png,frame:frame)
let snapshot=library.measure()
let expected=try [file,handling,finishes].reduce(0){try $0+Data(contentsOf:$1).count}
precondition(snapshot.settingsBytes!+snapshot.recentBytes! == expected)
print(snapshot.originals!,snapshot.photoBytes!)
prefs.remember("landmark-c")
try prefs.write(file)
precondition(!library.clearRecent(confirmed:snapshot.recentVersion!))
let confirmed=library.measure().recentVersion!
prefs.toggle("landmark-d")
try prefs.write(file)
precondition(library.clearRecent(confirmed:confirmed))
let final=library.measure()
precondition(final.recent==[] && final.originals==snapshot.originals && final.photoBytes==snapshot.photoBytes)
let images=try [album.image(first.id),album.image(second.id)]
precondition(images==[png,png])
let symlink=root.appendingPathComponent("alias")
try FileManager.default.createSymbolicLink(at:symlink,withDestinationURL:file)
let alias=FlightLibraryStorage(atlas:symlink,handling:nil,finishes:nil,album:nil)
precondition(alias.measure().recent==nil && !alias.clearRecent(confirmed:confirmed))
let malformed=root.appendingPathComponent("bad.json")
let data=Data("malformed".utf8)
try data.write(to:malformed)
let bad=FlightLibraryStorage(atlas:malformed,handling:nil,finishes:nil,album:nil)
precondition(bad.measure().recent==nil && !bad.clearRecent(confirmed:confirmed))
let check=try Data(contentsOf:malformed)
precondition(data==check)
`);
    execFileSync('swiftc',[...process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[],
        '-I',join(bin,'Modules'),main,'native/Sources/TailfinMetal/FlightLibraryStorage.swift',
        'native/Sources/TailfinMetal/TileCachePanel.swift',...objects,'-o',exe]);
    const out=execFileSync(exe,[tmp],{encoding:'utf8'}).trim().split(' ').map(Number);
    assert.deepEqual(out,[original.count,original.bytes]);
    assert.deepEqual(JSON.parse(readFileSync(join(tmp,'atlas.json'))),{version:1,recent:[],saved:['landmark-d','landmark-a']});
    console.log('Original photo+thumbnail accounting and Recent-only clearing match. Intervening bookmark preserved; stale confirmation, symlink and malformed state refused.');
} finally {rmSync(tmp,{recursive:true,force:true});}
