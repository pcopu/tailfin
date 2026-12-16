// A transport-free command-level check of the production native scenery path.
import {deflateSync,crc32} from 'node:zlib';
import {execFileSync,execFile,spawnSync} from 'node:child_process';
import {promisify} from 'node:util';
import {createServer} from 'node:http';
import assert from 'node:assert/strict';
import {mkdtempSync,rmSync,writeFileSync,readdirSync,mkdirSync,readFileSync,realpathSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const built=resolve(process.argv[2] ?? join(native,'.build','debug'));
const objectDir=join(built,'TailfinCore.build');
const compiler=process.env.SWIFTC || 'swiftc';
const scratch=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-global-scenery-')));

function chunk(name,data) {
 const payload=Buffer.concat([Buffer.from(name),data]);
 const bytes=Buffer.alloc(8+payload.length);
 bytes.writeUInt32BE(data.length);
 payload.copy(bytes,4);
 bytes.writeUInt32BE(crc32(payload),4+payload.length);
 return bytes;
}
function png(metres,gradient=false) {
 const head=Buffer.alloc(13),raw=Buffer.alloc(256*(256*3+1));
 head.writeUInt32BE(256);head.writeUInt32BE(256,4);head[8]=8;head[9]=2;
 for(let y=0;y<256;y++)for(let x=0;x<256;x++){
  const i=y*769+x*3+1,value=metres+32768+(gradient?(x+2*y)%157:0);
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
   join(native,'Sources','TailfinMetal','MapzenRollingFlight.swift'),
   join(native,'scripts','global-scenery-fixture.swift'),...objects],{stdio:'inherit'});
 execFileSync(exe,[west,east],{stdio:'inherit'});

 const parent=join(scratch,'cache'),sentinel=join(parent,'unrelated.txt');
 mkdirSync(parent);writeFileSync(sentinel,'untouched');
 const metal=join(built,'TailfinMetal'),run=promisify(execFile);
 const cli=(...args)=>JSON.parse(execFileSync(metal,args,{encoding:'utf8'}));
 const usage=()=>cli('--tile-cache-usage','--mapzen',parent);
 assert.deepEqual(usage(),{count:0,bytes:0});
 const calls=[],valid=new Set();
 let images=[readFileSync(west),readFileSync(east)];
 const server=createServer((req,res)=>{
  const match=req.url?.match(/^\/(primary|alternate)\/terrarium\/(10)\/(\d+)\/(\d+)\.png$/);
  if(!match){res.writeHead(400).end();return;}
  const [,rail,z,x,y]=match,tx=Number(x),key=[z,x,y].join('/');
  if(rail==='primary'||(tx>=14&&tx<=60)){
   calls.push([rail,key,503]);res.writeHead(503).end('fixture unavailable');return;
  }
  if(tx>=965&&tx<=1005){
   calls.push([rail,key,422]);res.writeHead(200,{'Content-Type':'image/png'}).end('corrupt PNG body');return;
  }
  calls.push([rail,key,200]);valid.add(key);
  res.writeHead(200,{'Content-Type':'image/png'}).end(images[tx>=512?0:1]);
 });
 try {
  await new Promise((ok,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',ok);});
  const host='http://127.0.0.1:'+server.address().port;
  const online=JSON.parse((await run(exe,[west,east,parent,'prime',host])).stdout);
  assert.equal(online.length,4);
  assert(calls.some(([rail,,status])=>rail==='alternate'&&status===503));
  assert(calls.some(([rail,,status])=>rail==='alternate'&&status===422));
  for(let i=0;i<calls.length;i+=2){
   assert.deepEqual(calls[i],['primary',calls[i+1][1],503]);
   assert.equal(calls[i+1][0],'alternate');
  }
  assert.deepEqual(usage(),{count:valid.size,bytes:valid.size*256*256*3});
  const seen=calls.length;
  const offline=JSON.parse((await run(exe,[west,east,parent,'reopen',host])).stdout);
  assert.deepEqual(offline,online);
  const receipt=cli('--check-mapzen-terrain','84.7,180','--from-cache',parent);
  assert.equal(receipt.height,1500);assert.equal(receipt.tiles,36);
  assert.equal(calls.length,seen);
  assert.notEqual(spawnSync(metal,['--tile-cache-clear','--mapzen',parent]).status,0);
  assert.equal(usage().count,valid.size);
  assert.deepEqual(cli('--tile-cache-clear','--mapzen',parent,'--confirm'),{count:0,bytes:0});
  assert.equal(readFileSync(sentinel,'utf8'),'untouched');
  assert.notEqual(spawnSync(metal,['--check-mapzen-terrain','84.7,180','--from-cache',parent]).status,0);
  assert.equal(calls.length,seen);
  console.log('Mapzen disk cache: '+valid.size+' valid tiles from '+seen+' loopback requests; four rolling meshes byte-identical in a new offline process; native cache-only check, inspection, and scoped clear passed.');
  images=[png(1000,true),png(2000,true)];calls.length=0;
  const rebased=await run(exe,[west,east,parent,'rebase',host]);
  // At most 36 planned addresses per admitted window, two rails per address,
  // and one attempted address for the deliberate failed 22nd window.
  assert(calls.length>30&&calls.length<=(21*36+1)*2,String(calls.length)+' route requests');
  assert(calls.some(([rail,,status])=>rail==='alternate'&&status===503));
  assert(rebased.stdout.includes('21 loopback windows, 2 atomic origin shifts and 2 longitude-seam crossings'));
  process.stdout.write(rebased.stdout);
  console.log(calls.length+' localhost calls (including the deliberate failed fetch).');
 }finally{await new Promise(ok=>{server.closeAllConnections();server.close(ok);});}
} finally {
 rmSync(scratch,{recursive:true,force:true});
}
