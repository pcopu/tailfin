import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=f=>execFileSync('git',['show',pin+':src/aircraft/models/sr22t/'+f],{encoding:'utf8'});
const assembly=read('assemble.ts'), material=read('materials.ts');
const update=assembly.match(/for \(const glass of materials\.canopyGlassMaterials\) \{([\s\S]*?)\n  \}/)[1];
const recipe=material.match(/  const incidence = ([\s\S]*?)\n  return glass;/)[1];
const constants=material.match(/name: AIRCRAFT_MATERIALS.Mat_CanopyGlass,([\s\S]*?)\n  \}\);/)[1];
assert.match(constants,/transparent: true/); assert.match(constants,/depthWrite: false/);
assert.match(constants,/side: THREE\.DoubleSide/); assert.match(constants,/ior: 1.49/);
assert.match(material,/matName === AIRCRAFT_MATERIALS.Mat_CanopyGlass \|\|\s*obj.name === AIRCRAFT_NODES.Canopy_Glass/);
const node=n=>({n,oneMinus:()=>node(1-n),mul:k=>node(n*(k?.n??k)),add:k=>node(n+(k?.n??k))});
const smooth=(a,b,v)=>{const x=Math.min(1,Math.max(0,(v.n-a.n)/(b.n-a.n)));return node(x*x*(3-2*x))};
const clamp=(v,a,b)=>node(Math.min(b.n,Math.max(a.n,v.n)));
const mix=(a,b,t)=>node((1-t.n)*a.n+t.n*b.n);
const evaluate=new Function('isInside','rainWetness','height','angle','float','smoothstep','clamp','mix',
 `const glass={};${update}
 const pow=(a,b)=>float(a.n**b.n), abs=(a)=>float(Math.abs(a.n)),dot=()=>float(angle);
 const positionLocal={y:float(height)},normalView=null,positionViewDirection=null,color=float,materialOpacity=float(glass.opacity);
 const incidence = ${recipe}
 return [glass.opacity,glass.roughness,glass.envMapIntensity,glass.opacityNode.n];`);
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--cirrus-canopy-source']));
let i=0;
for(const inside of [false,true])for(const wet of [0,.01,.2,.6,.999,1])for(const y of [-.1,.59,.60,.65,.69,.78,.79,1.2])for(const angle of [-1.3,-1,-.8,-.2,0,.001,.3,.9,1.2]){
 const expected=evaluate(inside,wet,y,angle,node,smooth,clamp,mix);
 expected.forEach((v,j)=>assert.ok(Math.abs(rows[i][j]-v)<1e-12));i++;
}
assert.equal(i,rows.length);
console.log(`Cirrus canopy: ${i} original wetness, incidence and local tint/absorption cases`);
