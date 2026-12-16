// A transport-free command-level check of the production native scenery path.
import {deflateSync,crc32} from 'node:zlib';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync,readdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const built=resolve(process.argv[2] ?? join(native,'.build','debug'));
const objectDir=join(built,'TailfinCore.build');
const compiler=process.env.SWIFTC || 'swiftc';
const scratch=mkdtempSync(join(tmpdir(),'tailfin-global-scenery-'));

function chunk(name,data) {
 const payload=Buffer.concat([Buffer.from(name),data]);
 const bytes=Buffer.alloc(8+payload.length);
 bytes.writeUInt32BE(data.length);
 payload.copy(bytes,4);
 bytes.writeUInt32BE(crc32(payload),4+payload.length);
 return bytes;
}
function png(metres) {
 const head=Buffer.alloc(13),raw=Buffer.alloc(256*(256*3+1));
 head.writeUInt32BE(256);head.writeUInt32BE(256,4);head[8]=8;head[9]=2;
 const value=metres+32768;
 for(let y=0;y<256;y++)for(let x=0;x<256;x++){
  const i=y*769+x*3+1;
  raw[i]=value>>8;raw[i+1]=value&255;
 }
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',head),
  chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}
try {
 const exe=join(scratch,'route-check'),west=join(scratch,'west.png'),east=join(scratch,'east.png');
 writeFileSync(west,png(1000));writeFileSync(east,png(2000));
 const objects=readdirSync(objectDir).filter(name=>name.endsWith('.swift.o')).map(name=>join(objectDir,name));
 execFileSync(compiler,['-parse-as-library','-I',join(built,'Modules'),'-I',join(native,'Sources','CZlib'),
   '-o',exe,join(native,'Sources','TailfinMetal','TerrainStreamInput.swift'),
   join(native,'scripts','global-scenery-fixture.swift'),...objects],{stdio:'inherit'});
 execFileSync(exe,[west,east],{stdio:'inherit'});
} finally {
 rmSync(scratch,{recursive:true,force:true});
}
