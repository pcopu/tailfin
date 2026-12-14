import assert from 'node:assert/strict';
import {deflateSync} from 'node:zlib';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const root=mkdtempSync(join(tmpdir(),'mapzen-fixture-')),exe='native/.build/debug/TailfinReplay';
const file=join(root,'tile.png');
const crc=(bytes)=>{
 let n=0xffffffff;
 for(const b of bytes) {n^=b;for(let j=0;j<8;j++)n=(n>>>1)^((n&1)?0xedb88320:0);}
 return (n^0xffffffff)>>>0;
};
const chunk=(type,data)=>{
 const body=Buffer.concat([Buffer.from(type),data]),out=Buffer.alloc(data.length+12);
 out.writeUInt32BE(data.length);body.copy(out,4);out.writeUInt32BE(crc(body),data.length+8);return out;
};
const png=(channels,{badAlpha=false,unrecognized=false,width=256,extra=0}={})=>{
 const head=Buffer.alloc(13);head.writeUInt32BE(width);head.writeUInt32BE(256,4);head[8]=8;head[9]=channels===3?2:6;
 const raw=Buffer.alloc(256*(256*channels+1)+extra),pixels=Buffer.alloc(256*256*channels),want=Buffer.alloc(256*256*3);
 function predictor(a,b,c){const p=a+b-c,aa=Math.abs(p-a),bb=Math.abs(p-b),cc=Math.abs(p-c);return aa<=bb&&aa<=cc?a:bb<=cc?b:c;}
 for(let y=0;y<256;y++){
  const filter=y%5,start=y*256*channels,scan=y*(256*channels+1);
  raw[scan]=filter;
  for(let j=0;j<256*channels;j++){
   const c=j%channels,x=Math.floor(j/channels);
   const v=c===3?(badAlpha?251:255):(c===0?128+x%12:c===1?(x+7*y)%256:(x*31+y)%256);
   pixels[start+j]=v;
   if(c<3)want[(y*256+x)*3+c]=v;
   const a=j>=channels?pixels[start+j-channels]:0,b=y?pixels[start+j-256*channels]:0,cc=y&&j>=channels?pixels[start+j-256*channels-channels]:0;
   const pred=[0,a,b,(a+b)>>1,predictor(a,b,cc)][filter];
   raw[scan+1+j]=(v-pred)&255;
  }
 }
 const payload=deflateSync(raw);
 const bytes=Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',head),
   ...(unrecognized?[chunk('FAKE',Buffer.alloc(0))]:[]),chunk('IDAT',payload.subarray(0,100)),
   chunk('IDAT',payload.subarray(100)),chunk('IEND',Buffer.alloc(0))]);
 return [bytes,want];
};
try{
 for(const channels of [3,4]){
  const [image,data]=png(channels);writeFileSync(file,image);
  assert.deepEqual(execFileSync(exe,['--decode-mapzen-fixture',file]),data);
 }
 const malformed=[png(4,{badAlpha:true})[0],png(3,{unrecognized:true})[0],png(3,{width:257})[0],png(3,{extra:1})[0]];
 const broken=Buffer.from(png(3)[0]);broken[66]^=1;
 malformed.push(broken,broken.subarray(0,200));
 for(const image of malformed){writeFileSync(file,image);assert.notEqual(spawnSync(exe,['--decode-mapzen-fixture',file]).status,0);}
 console.log('Mapzen PNG: 131,072 generated RGB/RGBA pixels exact across all filters; malformed alpha, dimensions, type, CRC, overlong inflate and truncation refused.');
}finally{rmSync(root,{recursive:true,force:true});}
