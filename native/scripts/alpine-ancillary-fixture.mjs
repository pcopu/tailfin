/* Author-owned synthetic fixture for the real offline Alpine shelf producer. */
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync,lstatSync,mkdirSync,readdirSync,readFileSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {crc32,deflateSync} from 'node:zlib';

const hash=b=>createHash('sha256').update(b).digest('hex');
function png(alpha,channels=4) {
  const size=256,stride=size*channels,header=Buffer.alloc(13);
  header.writeUInt32BE(size,0);header.writeUInt32BE(size,4);header[8]=8;header[9]=channels===4?6:2;
  const previous=Buffer.alloc(stride),row=Buffer.alloc(stride),raw=Buffer.alloc(size*(stride+1));
  for(let y=0;y<size;y++){
    for(let x=0;x<size;x++){
      const k=x*channels;
      row[k]=199;row[k+1]=77;row[k+2]=4;
      if(channels===4)row[k+3]=alpha[y*size+x];
    }
    const k=y*(stride+1),filter=y%2===0?0:2;
    raw[k]=filter;
    for(let x=0;x<stride;x++)raw[k+1+x]=(row[x]-(filter===2?previous[x]:0))&255;
    row.copy(previous);
  }
  const chunk=(name,bytes)=>{
    const body=Buffer.concat([Buffer.from(name),bytes]),n=Buffer.alloc(4),crc=Buffer.alloc(4);
    n.writeUInt32BE(bytes.length);crc.writeUInt32BE(crc32(body));return Buffer.concat([n,body,crc]);
  };
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),
    chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
}

export function alpineAncillaryFixture({check,terrain,root,rawSurface,surfacePins,nightPlan,pin,revision}) {
  const raw=join(root,'raw-night'),z=join(raw,String(nightPlan.zoom));
  mkdirSync(z,{recursive:true});
  const marker=join(raw,'source-revision');
  writeFileSync(marker,revision+'\n');
  const alphaPins=[],alpha=new Map();
  const labels=nightPlan.slots.map(({file},i)=>{
    const bytes=Buffer.alloc(65_536);
    for(let y=0;y<256;y++)for(let x=0;x<256;x++)bytes[y*256+x]=((x*7+y*5+i*29)&255);
    alpha.set(file,bytes);
    const name=join(raw,file.slice(0,-6)+'.png');
    writeFileSync(join(raw,file),bytes);
    writeFileSync(name,png(bytes));
    alphaPins.push({file,sha256:hash(bytes)});
    return {name,file,center:bytes[128*256+128]};
  });
  alphaPins.sort((a,b)=>Buffer.compare(Buffer.from(a.file),Buffer.from(b.file)));
  const run=(source,out,kind,local=terrain)=>spawnSync(check,
      ['--prepare-alpine-ancillary',local,source,out,kind],{encoding:'utf8',timeout:120_000});
  let complete=0,refused=0;
  const prepare=(source,out,kind,shelf,pins,bytes)=>{
    const r=run(source,out,kind);assert.equal(r.status,0,r.stderr);
    assert.deepEqual(JSON.parse(r.stdout),{rendered:false,provider:false,verifiedProvenance:false,
      kind,revision,tiles:9,totalBytes:bytes,values:pins.map(p=>({file:p.file??p.tile,sha256:p.sha256}))});
    assert.deepEqual(JSON.parse(readFileSync(join(out,shelf),'utf8')),{version:1,upstream:pin,revision,inputs:pins});
    assert.equal(readFileSync(join(out,'source-revision'),'utf8'),revision+'\n');
    for(const item of pins) {
      const file=item.file??item.tile,actual=readFileSync(join(out,file));
      if (kind==='surface')assert(actual.equals(readFileSync(join(source,file))));
      else assert(actual.equals(alpha.get(file)));
    }
    complete++;
  };
  const preparedSurface=join(root,'prepared-surface'),preparedAlpha=join(root,'prepared-alpha');
  const preparedPNG=join(root,'prepared-png'),bad=join(root,'must-not-publish');
  prepare(rawSurface,preparedSurface,'surface','alpine-surface.json',surfacePins,37_748_736);
  prepare(raw,preparedAlpha,'night-alpha','alpine-night.json',alphaPins,589_824);
  prepare(raw,preparedPNG,'night-png','alpine-night.json',alphaPins,589_824);
  const external=spawnSync(check,['--check-alpine-night',terrain,preparedSurface,preparedPNG],
    {encoding:'utf8',timeout:120_000});
  assert.equal(external.status,0,external.stderr);
  const mosaic=JSON.parse(external.stdout);
  assert.deepEqual(mosaic.centers,labels.map(p=>p.center));assert(mosaic.alignedAfterRebase);
  const no=(src=raw,dst=bad,kind='night-png',existing=false)=>{
    const r=run(src,dst,kind);
    assert.equal(r.status,1,r.error?.message??r.stderr);assert.equal(r.stdout,'');assert(r.stderr.length);
    assert.equal(existsSync(dst),existing);
    assert(!readdirSync(root).some(n=>n.startsWith('.tailfin-alpine-ancillary-')));
    refused++;
  };
  const existingIndex=readFileSync(join(preparedPNG,'alpine-night.json'));
  no(raw,preparedPNG,'night-png',true);
  assert(existingIndex.equals(readFileSync(join(preparedPNG,'alpine-night.json'))));
  no(raw,join(raw,'inside-input'));
  no(raw,bad,'invalid');
  writeFileSync(marker,'other-revision\n');no();writeFileSync(marker,revision+'\n');
  const last=labels.find(p=>p.file===alphaPins.at(-1).file),original=readFileSync(last.name);
  rmSync(last.name);no();
  writeFileSync(last.name,png(alpha.get(last.file),3));no();
  const malformed=Buffer.from(original);malformed[malformed.length-1]^=1;
  writeFileSync(last.name,malformed);no();
  rmSync(last.name);symlinkSync(labels.find(p=>p.file!==last.file).name,last.name);no();
  rmSync(last.name);writeFileSync(last.name,original);
  const link=join(root,'dangling-shelf');symlinkSync(bad,link);no(raw,link);
  assert(lstatSync(link).isSymbolicLink());
  const lastSurface=join(rawSurface,surfacePins.at(-1).tile),surfaceOriginal=readFileSync(lastSurface);
  const corrupt=Buffer.from(surfaceOriginal);corrupt[3]=0;
  writeFileSync(lastSurface,corrupt);no(rawSurface,bad,'surface');
  writeFileSync(lastSurface,surfaceOriginal);

  console.log(JSON.stringify({alpineAncillary:{rendered:false,provider:false,complete,refused,surfaceBytes:37_748_736,
    alphaBytes:589_824,externalMosaic:true,alphaFormatsMatch:true}}));
}
