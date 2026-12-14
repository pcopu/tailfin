const assert=require('node:assert/strict');
const {execFileSync}=require('node:child_process');
const {mkdtempSync,writeFileSync,symlinkSync,rmSync,readFileSync}=require('node:fs');
const {tmpdir}=require('node:os');
const {join}=require('node:path');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=execFileSync('git',['show',pin+':src/world/terrain/terrain-imagery.ts'],{encoding:'utf8'});
const cut=source.slice(source.indexOf('  const baseCentered'),source.indexOf('  const uvMid'));
assert(cut.includes('const inBaseColor'));
const oracle=new Function('uvBaseRaw','uBaseBounds',`
 class N {
  constructor(v){this.v=v}
  op(y,f){const b=y instanceof N?y.v:y;return new N(Array.isArray(this.v)?this.v.map((x,i)=>f(x,Array.isArray(b)?b[i]:b)):f(this.v,b))}
  sub(y){return this.op(y,(a,b)=>a-b)} mul(y){return this.op(y,(a,b)=>a*b)}
  oneMinus(){return new N(1-this.v)} get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
 }
 const float=x=>new N(x),abs=v=>v.op(0,Math.abs),max=(a,b)=>a.op(b,Math.max);
 const length=v=>float(Math.hypot(...v.v)),mix=(a,b,t)=>float(a.v+(b.v-a.v)*t.v);
 const smoothstep=(a,b,v)=>{const t=Math.min(1,Math.max(0,(v.v-a.v)/(b.v-a.v)));return float(t*t*(3-2*t))};
 uvBaseRaw=new N(uvBaseRaw);
 `+cut+'return inBaseColor.v');
const shader=readFileSync('native/Sources/TailfinMetal/TerrainImageTapsMetal.swift','utf8');
for(const term of ['max_anisotropy(16)','gradient2d(dx,dy)','level(8.f)'])assert(shader.includes(term));
const scratch=mkdtempSync(join(tmpdir(),'tailfin-atlas-'));
try {
 const exact=join(scratch,'full.rgba'),short=join(scratch,'short.rgba'),over=join(scratch,'over.rgba'),link=join(scratch,'link.rgba');
 const n=2048*2048*4;
 const data=Buffer.alloc(n,240);data[0]=17;data[n-1]=197;
 writeFileSync(exact,data);writeFileSync(short,data.subarray(1));writeFileSync(over,Buffer.concat([data,Buffer.alloc(1)]));symlinkSync(exact,link);
 const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-base-atlas',exact,short,over,link]));
 for(const [x,y,result] of rows)assert(Math.abs(oracle([x,y],{w:1})-result)<2e-12);
 assert(rows.some(r=>r[2]===1)&&rows.some(r=>r[2]===0)&&rows.some(r=>r[2]>0&&r[2]<1));
 console.log(rows.length+' executed original far atlas feather cases; exact bounded RGBA admission and three refusal paths passed');
} finally {rmSync(scratch,{recursive:true,force:true});}
