const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const {stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=file=>execFileSync('git',['show',pin+':'+file],{encoding:'utf8'});
const src=get('src/avionics/deck-panels.ts').split('export function instrumentCarrier')[1];
const fleet=get('src/config/fleet.catalog.ts');
const model=fleet.match(/model: '(A350-1000)'/)[1],tag=fleet.match(/tag: '(N350FX)'/)[1];
const expected=[],gradient=[],transform=[];
let rect=[];
const hex=x=>Number.parseInt(x.slice(1),16);
const ctx={
 scale:(...x)=>transform.push(x),translate:(...x)=>transform.push(x),
 createLinearGradient:(...x)=>{assert.deepEqual(x,[0,-957,0,-276]);return {addColorStop:(n,color)=>gradient.push([n,hex(color)])}},
 fillRect:(...x)=>assert.deepEqual(x,[-1296,-957,2592,681]),
 save(){},restore(){},beginPath(){},roundRect(...x){rect=x},
 fill(){const [x,y,w,h,r]=rect;expected.push({x,y,w,h,r,blur:this.shadowBlur,ink:hex(this.fillStyle),text:null})},
 fillText(text,x,y){expected.push({x,y,w:Number(this.font.match(/ (\d+)px/)[1]),h:0,r:0,blur:0,ink:hex(this.fillStyle),text})},
};
const make=new Function('createPaint',stripTypeScriptTypes('function instrumentCarrier'+src)+';return instrumentCarrier;')((w,h)=>{
 assert.equal(w,3072);assert.equal(h,808);return {ctx,texture:{}};
});
make(null,model,tag);
assert.deepEqual(transform,[[3072/2592,808/681],[1296,957]]);
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-airbus-carrier-'));
try{
 const main=path.join(temp,'main.swift'),exe=path.join(temp,'run');
 fs.writeFileSync(main,`import Foundation
 struct Result: Encodable {let marks:[AirbusCarrier.Mark];let gradient:[Double];let colors:[UInt32]}
 let r=Result(marks:AirbusCarrier.plan(),gradient:AirbusCarrier.gradient,colors:AirbusCarrier.gradientInks)
 FileHandle.standardOutput.write(try JSONEncoder().encode(r))
 `);
 execFileSync('swiftc',['native/Sources/TailfinCore/AirbusCarrier.swift',main,'-o',exe]);
 const result=JSON.parse(execFileSync(exe));
 assert.deepEqual(gradient,result.gradient.map((x,i)=>[x,result.colors[i]]));
 assert.equal(result.marks.length,expected.length);
 for(const [i,e] of expected.entries()){
   const a=result.marks[i];
   for(const k of ['x','y','w','h','r','blur'])assert(Math.abs(e[k]-a[k])<1e-10,i+' '+k);
   assert.equal(a.ink,e.ink);assert.equal(a.text??null,e.text);
 }
 function sample(marks,x,y){
   const u=(x+.5)*2592/3072-1296,v=(y+.5)*681/808-957;
   for(let i=marks.length-1;i>=0;i--){
     const r=marks[i];if(r.text)continue;
     const a=Math.abs(u-r.x-r.w/2), b=Math.abs(v-r.y-r.h/2);
     const radius=Math.min(r.r,r.w/2,r.h/2);
     if(a>r.w/2||b>r.h/2)continue;
     if(Math.hypot(Math.max(0,a-r.w/2+radius),Math.max(0,b-r.h/2+radius))<=radius)return r.ink;
   } return null;
 }
 let n=0,opaque=0;
 for(let y=0;y<808;y+=4)for(let x=0;x<3072;x+=4){
   const a=sample(result.marks,x,y);assert.equal(a,sample(expected,x,y));n++;if(a!=null)opaque++;
 }
 assert(opaque>n/3);
 console.log(`${expected.length} exact original Canvas drawing commands, gradient, and ${n} solid geometry pixel samples (${opaque} marked). Not CoreGraphics font/shadow raster proof.`);
}finally{fs.rmSync(temp,{recursive:true,force:true});}
