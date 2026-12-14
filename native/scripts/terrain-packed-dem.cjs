const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,writeFileSync,rmSync}=require('node:fs'),{tmpdir}=require('node:os'),{join}=require('node:path');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/streaming/dem-stitcher.ts'],{encoding:'utf8'});
const ref=source.slice(source.indexOf('const HEIGHT_LUT_MIN'),source.indexOf('type DemCache'))+
 source.slice(source.indexOf('export function sweepShelfForward'));
const clamp=(x,a,b)=>Math.min(b,Math.max(a,x));
// Independent numeric equivalent of three's DataUtils truncated normal halves.
// The LUT values are exact f32 and never require nonzero half subnormals.
const toHalfFloat=x=>{
 if(x===0)return 0;const a=Math.abs(x),e=Math.floor(Math.log2(a));
 return (x<0?32768:0)+(e+15)*1024+Math.floor((a/2**e-1)*1024);
};
const bake=new Function('THREE','clampCPU','OPEN_OCEAN_BED_Y',stripTypeScriptTypes(ref,{mode:'strip'}).replaceAll('export ','')+
 ';return (h,out,n,span)=>{if(h.some(x=>x<=0)){const tmp=new Float32Array(h.length);sweepShelfForward(h,tmp,n,span,0,n);sweepShelfBackward(h,tmp,n,span,0,n)}packDemGridToHalfFloat(h,out,n,span)};')({DataUtils:{toHalfFloat}},clamp,-46);
const dir=mkdtempSync(join(tmpdir(),'tailfin-packed-dem-'));
try{
 let verified=0;
 for(const [tier,[n,span]] of [[1024,220000],[1024,64000],[1536,14000]].entries()){
  const raw=new Float32Array(n*n);
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){
   const w=x-n*.48-.047*y;
   raw[y*n+x]=w>0 ? (x*61+y*19)%9600+.4375 : (x*7+y*3)%4===0?-205:0;
  }
  const f=join(dir,'height.f32');writeFileSync(f,Buffer.from(raw.buffer));
  const expected=new Uint16Array(n*n*4);
  bake(raw,expected,n,span);
  const actual=execFileSync('native/.build/debug/TailfinMetal',['--check-packed-dem',tier,span,f],{maxBuffer:32*1024*1024});
  assert(actual.equals(Buffer.from(expected.buffer)),'mismatch tier '+tier);
  assert(expected.some((v,i)=>i%4===3&&v===0));assert(expected.some((v,i)=>i%4===3&&v===15360));
  verified+=expected.length;
 }
 const invalid=join(dir,'bad.f32');writeFileSync(invalid,Buffer.alloc(3));
 assert.throws(()=>execFileSync('native/.build/debug/TailfinMetal',['--check-packed-dem',0,220000,invalid],{stdio:'pipe'}));
 console.log(verified+' exact packed upstream height, signed normal and coverage words across all three full-size tiers; malformed input refused');
}finally{rmSync(dir,{recursive:true,force:true});}
