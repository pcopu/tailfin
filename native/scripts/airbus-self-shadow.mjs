// Source-input walkthrough: orthographic WebGPU light-space math and PCF tap
// positions, with the actual optional stock model. Does not emulate a Metal driver.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,writeFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const source=f=>execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:'+f],{encoding:'utf8'});
const rig=source('src/atmosphere/atmosphere-rig.ts'),fleet=source('src/config/fleet.catalog.ts');
assert.match(source('src/app/create-flight.ts'),/renderer.shadowMap.type = THREE.PCFShadowMap/);
assert.match(source('src/aircraft/models/a350/assemble.ts'),/mesh.castShadow = mesh.receiveShadow = true/);
assert.match(source('src/aircraft/models/a350/assemble.ts'),/m.name === 'Glass' \|\| m.name === 'Skylight'\) m.side = THREE.DoubleSide/);
const half=Number(fleet.match(/shadowHalfExtentM: (42),/)[1]);
const N=Number(rig.match(/sunLight.shadow.mapSize.set\((\d+), \d+\)/)[1]);
const near=Number(rig.match(/sunLight.shadow.camera.near = (\d+)/)[1]);
const far=Number(rig.match(/sunLight.shadow.camera.far = (\d+)/)[1]);
const radius=Number(rig.match(/shadow.radius = ([.\d]+)/)[1]);
const normalMultiplier=Number(rig.match(/shadow.normalBias = texelWorld \* ([.\d]+)/)[1]);
const offset=Number(rig.match(/sunLight.position.copy\(sunLight.target.position\).addScaledVector\(keyDir, (\d+)\)/)[1]);
assert.match(rig,/shadow.bias = -texelWorld \/ \(shadow.camera.far - shadow.camera.near\)/);
const metal=readFileSync('native/Sources/TailfinMetal/AirbusSelfShadowMetal.swift','utf8');
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
assert.match(host,/airbusSelfShadowOptics:Bool=false/);
assert.match(host,/if airbusSelfShadowOptics && !airbusExteriorOptics/);
assert.match(host,/let animated, animated.count==aircraftDraws.count/);
assert.match(host,/caster.setCullMode\(surface.airbusSpecial.doubleSided \? .none:.front\)/);
assert.match(host,/airbusSelfShadow.encode\(buffer\)[\s\S]*?guard let encoder=buffer.makeRenderCommandEncoder\(descriptor:target\)/);
assert.match(host,/let bodyDraws=aircraftDraws.enumerated\(\).filter \{\$0.element.airbusGroup==1\}/);
assert.match(host,/const float3 key=optics.coatLight.xyz\*visibility;[\s\S]*?airbusExtDirect\(n,v,l,key[\s\S]*?airbusExtGGX\(geometric,v,l,coatRough,float3\(.04f\)\)\*key/);
assert.match(metal,/compare_func::less_equal/);assert.match(metal,/map.sample_compare\(depthCompare,uvz.xy\+airbusShadowTap\(pixel,i\),uvz.z\)/);

const tmp=mkdtempSync(join(tmpdir(),'tailfin-airbus-shadow-'));
const dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0),mul=(a,v)=>a.map(x=>x*v),
 add=(a,b)=>a.map((x,i)=>x+b[i]),sub=(a,b)=>add(a,mul(b,-1)),unit=a=>mul(a,1/Math.hypot(...a)),
 cross=([x,y,z],[u,v,w])=>[y*w-z*v,z*u-x*w,x*v-y*u];
const F=Math.fround,fract=x=>F(x-Math.floor(x));
function pcf(s,i){
 const noise=fract(F(F(52.9829189)*fract(F(F(s[0]*F(.06711056))+F(s[1]*F(.00583715))))));
 const theta=F(F(i*F(2.399963229728653))+F(noise*F(Math.PI*2)));
 const r=F(F(Math.sqrt(F((i+.5)/5)))*F(radius/N));
 return mul([Math.cos(theta),Math.sin(theta)],r);
}
try{
 const test=[];const texel=2*half/N;
 for(let i=0;i<192;i++){
   const focus=[i%9===0?-(i+.5)*texel:714533+.181*i,6000-i*.037,-230429.1+i*.27];
   const light=i%16===0?[0,i%32===0?1:-1,0]:unit([Math.sin(i*.93),.783*Math.cos(i*.19),Math.cos(i*.51)]);
   const point=add(focus,[11*Math.sin(i*.42),6*Math.cos(i*.08),70*Math.sin(i*.19)]);
   const normal=unit([Math.sin(i*.44),Math.cos(i*.31),.5]);
   test.push([focus,light,point,normal,[i*7.5+.5,(i%61)*10+.5]]);
 }
 const file=join(tmp,'input'),swift=join(tmp,'probe.swift'),exe=join(tmp,'swift');
 writeFileSync(file,JSON.stringify(test));
 writeFileSync(swift,`import Foundation
import TailfinCore
func vec(_ a:[Double])->SIMD3<Double> {SIMD3(a[0],a[1],a[2])}
func arr(_ a:SIMD3<Double>)->[Double] {[a.x,a.y,a.z]}
let input=try JSONDecoder().decode([[[Double]]].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
var data=[[Any]]()
for f in input {
 let camera=AirbusSelfShadow(position:vec(f[0]),light:vec(f[1]))!
 let caster=camera.caster(vec(f[2])),uv=camera.receiver(vec(f[2]),normal:vec(f[3]))
 let taps=AirbusSelfShadow.offsets(pixel:SIMD2(Float(f[4][0]),Float(f[4][1])))
 data.append([arr(camera.anchor),arr(caster),arr(uv),AirbusSelfShadow.inside(uv),taps.map {[$0.x,$0.y]}])
}
var model:[Int]=[]
if CommandLine.arguments.count==3 {
 let mesh=try AirframeMesh.read(file:URL(fileURLWithPath:CommandLine.arguments[2]),optics:true)
 guard mesh.admitsSwitch(to:.heavy,optics:true) else {throw AirframeMesh.Issue.geometry}
 let body=mesh.surfaces.filter {$0.airbusGroup==1}
 precondition(body.allSatisfy {!$0.decal && !$0.airbusBlend && !$0.optics.canopy && $0.cutoff==nil})
 let controls=AirframeControls()
 let i=AirframeControls.Input(dt:1.0/60,elapsed:2,rpm:1435,throttle:0.5,flaps:0.7,aileron:0.8,elevator:0.6,rudder:0.3,
                                    weather:.goldenCumulus,camera:.chase)
 let pose=mesh.controlledPose(profile:.heavy,input:i,state:controls)!
 precondition(pose.count==mesh.surfaces.count)
 let animated=zip(pose,mesh.surfaces).filter {$0.1.airbusGroup==1 && $0.0.origin != .zero}
 model=[body.count,body.filter {$0.airbusSpecial.doubleSided}.count,body.reduce(0){$0+$1.count/3},animated.count]
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:[data,model]))
`);
 const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objs=readdirSync(join(build,'TailfinCore.build')).filter(f=>f.endsWith('.swift.o')).map(f=>join(build,'TailfinCore.build',f));
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),'-I',join(build,'Modules'),swift,...objs,'-o',exe]);
 const [rows,model]=JSON.parse(execFileSync(exe,[file,...process.argv.slice(2)]));
 let inside=0,maxTap=0;
 function close(a,b,tol){assert(a.every((x,i)=>Math.abs(x-b[i])<tol),a+' != '+b)}
 for(const [i,[focus,l,point,n,pixel]] of test.entries()){
   const l0=unit(l),target=focus.map(x=>Math.round(x/texel)*texel),eye=add(target,mul(l0,offset));
   const z=Math.abs(l0[1])===1?unit(add(l0,[0,0,.0001])):l0, x=unit(cross([0,1,0],z)),y=cross(z,x);
   const project=p=>{const d=sub(p,eye);return [dot(d,x)/half,dot(d,y)/half,(-dot(d,z)-near)/(far-near)]};
   const [a,clip,uv,inFrame,taps]=rows[i],q=project(add(point,mul(n,texel*normalMultiplier)));
   close(a,target,1e-9);close(clip,project(point),4e-12);
   close(uv,[.5+.5*q[0],.5-.5*q[1],q[2]-texel/(far-near)],4e-12);
   assert.equal(inFrame,uv[0]>=0&&uv[0]<=1&&uv[1]>=0&&uv[1]<=1&&uv[2]<=1);
   if(inFrame)inside++;
   taps.forEach((xy,j)=>{
     const expected=pcf(pixel,j);close(xy,expected,4e-8);
     maxTap=Math.max(maxTap,...xy.map((x,k)=>Math.abs(x-expected[k])));
   });
 }
 assert(inside>0&&inside<test.length);
 // Compare the MSL receiver's arithmetic before sampling, via portable Clang.
 const cpp=join(tmp,'taps.cc'),bin=join(tmp,'taps');
 const rendered=metal.match(/float2 airbusShadowTap\([\s\S]*?\n    \}/)[0];
 writeFileSync(cpp,`#include <cmath>
#include <cstdio>
using uint=unsigned; using float2=float __attribute__((ext_vector_type(2)));
float2 v2(float a,float b){return float2{a,b};}
float dot(float2 a,float2 b){return a.x*b.x+a.y*b.y;}
float fract(float x){return x-floor(x);}
`+rendered.replaceAll('float2(', 'v2(')+`
int main(){float p[2];while(fread(p,sizeof(float),2,stdin)==2)for(uint i=0;i<5;i++){const auto v=airbusShadowTap(v2(p[0],p[1]),i);float a[2]={v.x,v.y};fwrite(a,sizeof(float),2,stdout);}}
`);
 execFileSync('clang++',['-std=c++17','-O2','-ffp-contract=off',cpp,'-o',bin]);
 const samples=execFileSync(bin,{input:Buffer.from(new Float32Array(test.flatMap(f=>f[4])).buffer)});
 for(let i=0;i<rows.length;i++)for(let j=0;j<5;j++){
   const p=(i*5+j)*8;close([samples.readFloatLE(p),samples.readFloatLE(p+4)],rows[i][4][j],4e-8);
 }
 if(process.argv[2]){
   assert.equal(model[0],81);assert.equal(model[2],158116);assert(model[1]>0&&model[1]<81&&model[3]>0);
   console.log(`Actual A350 original: ${model[0]} opaque caster draws, ${model[1]} two-sided and ${model[3]} animated at nonzero controls, ${model[2]} triangles; FlightDeck excluded.`);
 }
 console.log(`${rows.length} snapped source projections/receivers (${inside} in-frustum), ${rows.length*5} shipped Vogel taps verified (max CPU delta ${maxTap}); Apple depth sampling not executed.`);
}finally{rmSync(tmp,{recursive:true,force:true})}
