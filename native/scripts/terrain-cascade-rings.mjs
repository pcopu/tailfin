import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const s=execFileSync('git',['show',pin+':src/world/terrain/terrain-dem-sampler.ts'],{encoding:'utf8'});
const block=s.match(/const computeMidWeightTSL = Fn\([\s\S]+?\{([\s\S]*?)\n  \}\);/)[1];
class N{
 constructor(n){this.n=n;}
 unit(v){return v instanceof N?v.n:v;}
 op(v,fn){const z=this.unit(v);return new N(Array.isArray(this.n)?this.n.map((x,i)=>fn(x,Array.isArray(z)?z[i]:z)):fn(this.n,z));}
 sub(v){return this.op(v,(a,b)=>a-b);}mul(v){return this.op(v,(a,b)=>a*b);}
 oneMinus(){return this.op(1,(a,b)=>b-a);}
 get x(){return new N(this.n[0]);}get y(){return new N(this.n[1]);}
}
const oracle=new Function('xz','uMidBounds','abs','max','length','mix','float','smoothstep',block);
const wrap=x=>new N(x),abs=x=>x.op(1,Math.abs),max=(a,b)=>wrap(Math.max(a.n,b.n));
const mix=(a,b,t)=>wrap(a.n+(b.n-a.n)*t.n);
const smooth=(a,b,x)=>{const q=Math.min(1,Math.max(0,(x.n-a.n)/(b.n-a.n)));return wrap(q*q*(3-2*q));};
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--terrain-cascade-weights'],{maxBuffer:2_000_000}));
for(const [x,y,opacity,w] of rows){
 const answer=oracle(wrap([x,y]),{xy:wrap([0,0]),z:wrap(1),w:wrap(opacity)},abs,max,x=>wrap(Math.hypot(...x.n)),mix,wrap,smooth);
 assert(Math.abs(answer.n-w)<1e-12);
}
const root=mkdtempSync(join(tmpdir(),'tailfin-rings-')),shell='native/.build/debug/TailfinMetal';
const args=['--check-terrain-cascades',root];
function ring(name,spacing,count,plane,shade,longitude=8){
 const dir=join(root,name);mkdirSync(dir,{recursive:true});
 writeFileSync(join(dir,'surface.json'),JSON.stringify({latitude:46,longitude,spacing,baseDEM:0,baseColor:0,cascadeGrid:count}));
 for(const [layer,rgb] of [['elevation',[128+Math.floor(plane/256),plane%256,0]],['imagery',shade]]){
  const path=join(dir,layer,'0');mkdirSync(path,{recursive:true});
  const file=Buffer.alloc(256*256*3);for(let i=0;i<file.length;i+=3)file.set(rgb,i);
  writeFileSync(join(path,'0-0.rgb'),file);
 }
}
const run=()=>JSON.parse(execFileSync(shell,args));
try{
 ring('far',859.375,257,100,[44,78,66]);ring('mid',500,129,900,[84,110,77]);ring('detail',100,129,2000,[130,137,149]);
 let r=run();assert.deepEqual(r.loaded,[true,true,true]);assert.equal(r.height,2000);assert.deepEqual(r.center,[0,0,1]);
 assert.equal(r.spans[0],220000);assert.equal(r.spans[1],64000);assert.equal(r.offEdge,undefined);
 rmSync(join(root,'detail','imagery','0','0-0.rgb'));r=run();
 assert.deepEqual(r.loaded,[true,true,false]);assert.equal(r.height,900);
 ring('detail',100,129,2000,[130,137,149],9);assert.deepEqual(run().loaded,[true,true,false]);
 rmSync(join(root,'mid','imagery','0','0-0.rgb'));r=run();
 assert.deepEqual(r.loaded,[true,false,false]);assert.equal(r.height,100);
 rmSync(join(root,'far','imagery','0','0-0.rgb'));assert.notEqual(spawnSync(shell,args).status,0);
}finally{rmSync(root,{recursive:true,force:true});}
console.log(`Terrain rings: ${rows.length} exact source feather weights; disjoint/missing inputs do not displace complete paired rings, physical far edge fails closed.`);
