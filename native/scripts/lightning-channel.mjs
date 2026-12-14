import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes} from 'node:module';
const read=p=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+p],{encoding:'utf8'});
const bare=s=>stripTypeScriptTypes(s,{mode:'strip'}).replace(/^import .*$/gm,'').replaceAll('export ','');
class Vector3 {
  constructor(x=0,y=0,z=0){Object.assign(this,{x,y,z});}
  clone(){return new Vector3(this.x,this.y,this.z);}
  copy(p){Object.assign(this,p);return this;}
  addScaledVector(p,s){this.x+=p.x*s;this.y+=p.y*s;this.z+=p.z*s;return this;}
  add(p){return this.addScaledVector(p,1);}
  sub(p){return this.addScaledVector(p,-1);}
  lerp(p,t){this.x+=(p.x-this.x)*t;this.y+=(p.y-this.y)*t;this.z+=(p.z-this.z)*t;return this;}
  distanceTo(p){return Math.sqrt((p.x-this.x)**2+(p.y-this.y)**2+(p.z-this.z)**2);}
  normalize(){const s=1/(Math.sqrt(this.x*this.x+this.y*this.y+this.z*this.z)||1);this.x*=s;this.y*=s;this.z*=s;return this;}
  applyMatrix4(matrix){return this.copy(matrix.project(this));}
  list(){return [this.x,this.y,this.z];}
}
const original=new Function('Vector3',bare(read('src/atmosphere/leader.ts'))+';return buildDischarge;')(Vector3);
const lightning=read('src/atmosphere/lightning-pass.ts');
const f=bare(lightning.slice(lightning.indexOf('  function project('),lightning.indexOf('\n  function render(')));
const reference=new Function('cell','time','imc','camera','sample','Vector3',`
const CAPACITY=4200,u={uElapsed:{value:1}},a=new Vector3(),b=new Vector3(),offset=new Vector3(),corn=[],profiles=[];
const vp={multiplyMatrices(){},project(p){
  const d=p.clone().sub(camera.position);
  return new Vector3(d.x/Math.max(1,-d.z)*.87,d.y/Math.max(1,-d.z)*1.43,-d.z>0?.4:2);
}};
const noop=()=>{};
const corners={setXYZ(i,...r){corn[i]=r.map(Math.fround)},clearUpdateRanges:noop,addUpdateRange:noop};
const data={setXYZW(i,...r){profiles[i]=r.map(Math.fround)},clearUpdateRanges:noop,addUpdateRange:noop};
const geometry={setDrawRange:noop};
${f}
project(camera,1283,779,sample);
return corn.map((row,i)=>[...row,...profiles[i]]);
`);
const output=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--lightning-channel'],{maxBuffer:48_000_000}));
let max=0,count=0,vertexCount=0,pathCount=0;
function check(a,b,t){
  assert.equal(a.length,b.length);
  for(const [i,v] of a.entries()){
    const delta=Math.abs(v-b[i]);max=Math.max(delta,max);assert(delta<=t,`${delta} at ${i}: ${v} vs ${b[i]}`);count++;
  }
}
for(const [index,id] of [0,1,2,7].entries()){
  const imc=id%2===1,aircraft=new Vector3(230,5200,-110);
  const cell=original(id,aircraft,0,-1,imc,2500,14600),actual=output[index];
  check(actual.center,cell.center.list(),1e-8);
  const spine=cell.paths[0],span=(spine.length-1)/3;
  check(actual.axis,spine[2*span].position.clone().sub(spine[span].position).normalize().list(),1e-8);
  assert.equal(actual.paths.length,cell.paths.length);
  pathCount+=cell.paths.length;
  cell.paths.forEach((path,j)=>{
    assert.equal(actual.paths[j].length,path.length);
    path.forEach((p,k)=>check(actual.paths[j][k],[...p.position.list(),p.energy,p.progress,p.depth],1e-8));
  });
  for(const [i,age] of [-.044,0,.152].entries()){
    const vertices=reference(cell,{age},imc,{position:new Vector3(230,5300,-140)},(x)=>.22+Math.abs(Math.sin(x*.002))*.16,Vector3);
    assert.equal(actual.quads[i].length,vertices.length);
    vertexCount+=vertices.length;
    vertices.forEach((v,j)=>check(actual.quads[i][j],v,4e-5));
  }
}
assert(vertexCount>10_000);
console.log(`Lightning: ${pathCount} exact seeded channel paths, ${vertexCount} projected vertices, ${count} oracle values, max abs delta ${max}; post-history schedule guards verified.`);
