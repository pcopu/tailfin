import {beforeVerifiedStrictCockpitWisps} from './strict-cockpit-wisps-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {beforeVerifiedStormWords} from './strict-cloud-storm-words-source.mjs';

// This checks exact source, the packed Float32 contract and the shader's
// receiver inputs. It does not execute Metal or establish rendered parity.
const root='native/Sources/TailfinMetal/';
const parent='aea59efae0653e3068626e6501144c82e0acbfe8';
const read=n=>readFileSync(root+n+'.swift','utf8');
const old=n=>execFileSync('git',['show',parent+':'+root+n+'.swift'],{encoding:'utf8'});
const section=(s,a,b)=>{
 const i=s.indexOf(a),j=s.indexOf(b,i+a.length);
 assert(i>=0&&j>i,'Missing source section: '+a);
 return s.slice(i,j);
};
const inputs=read('CloudGraphInputs'),raw=read('CloudRawMetal'),pipeline=read('CloudScenePipeline');
const smoke=read('CloudPipelineSmoke'),temporal=read('CloudTemporalMetal'),graph=read('CloudRenderGraph');
for(const [n,live,inside,outside] of [
 ['CloudGraphInputs',inputs,'scatter ?? c.lightning','volumeLightColor:volumeKey.map'],
 ['CloudRawMetal',raw,'u.flashAxis.w>0.f','rainColumn=u.history.y'],
 ['CloudScenePipeline',pipeline,'strictCloudScatter:boundStorm?.light.intensity','let wind=c.wind-'],
]){
 const previous=old(n);
 const comparison=n==='CloudScenePipeline'?beforeVerifiedStrictCockpitWisps(live,n):live;
 assert.equal(beforeVerifiedStormWords(comparison,n),previous);
 for(const needle of [inside,outside]){
  assert(live.includes(needle));
  assert.throws(()=>beforeVerifiedStormWords(live.replace(needle,needle+'_Changed'),n));
 }
}
for(const n of ['CloudPipelineSmoke','CloudRenderGraph','CloudTemporalMetal','CloudCompositeMetal',
 'LightningMetal','PrecipitationMetal','StrictCloudStormGlow','main']){
 const historical=['CloudRenderGraph','main'].includes(n)?beforeVerifiedStrictCockpitWisps(read(n),n):read(n);
 assert.equal(historical,old(n));
}

function fields(text,kind){
 let stride=0;
 const list=[];
 for(const line of text.split('\n').slice(1)){
  const decl=line.split('//')[0].trim();
  if(!decl)continue;
  const r=kind==='swift'
   ?decl.match(/^var ([\w, ]+):(SIMD4<Float>|simd_float4x4)(?: = \.zero)?$/)
   :decl.match(/^(float4x4|float4) ([\w, ]+);$/);
  assert(r,'Unrecognized packed declaration: '+decl);
  const [names,type]=kind==='swift'?[r[1],r[2]]:[r[2],r[1]];
  const bytes=type==='float4x4'||type==='simd_float4x4'?64:16;
  for(const name of names.split(',').map(x=>x.trim())){
   assert.equal(stride%16,0);
   list.push([name,stride,bytes]);
   stride+=bytes;
  }
 }
 return {stride,alignment:16,list};
}
const rawLayout=fields(section(smoke,'    struct RawUniforms {','    }'),'swift');
const resolveLayout=fields(section(smoke,'    struct ResolveUniforms {','    }'),'swift');
assert.deepEqual(rawLayout,fields(section(raw,'struct TailfinRawUniforms {','};'),'msl'));
assert.deepEqual(resolveLayout,fields(section(temporal,'struct TailfinResolveInputs {','};'),'msl'));
const offset=(layout,key)=>layout.list.find(r=>r[0]===key)[1];
const tintOffset=offset(rawLayout,'history')+8,axisOffset=offset(rawLayout,'flashAxis')+12;
const resolveOffset=offset(resolveLayout,'windAndEffects')+8;
assert.deepEqual([rawLayout.stride,resolveLayout.stride,tintOffset,axisOffset,resolveOffset],[496,272,184,332,56]);
assert.match(inputs,/MemoryLayout<SIMD4<Float>>\.stride==16 && MemoryLayout<SIMD4<Float>>\.alignment==16/);
assert.match(inputs,/MemoryLayout<Raw>\.stride==496 && MemoryLayout<Raw>\.alignment==16/);
assert.match(inputs,/MemoryLayout<Raw>\.offset\(of:\\Raw.history\)==176 && MemoryLayout<Raw>\.offset\(of:\\Raw.flashAxis\)==320/);
assert.match(inputs,/MemoryLayout<Raw>\.offset\(of:\\Raw.inverseProjection\)==336/);
assert.match(inputs,/MemoryLayout<Resolve>\.stride==272 && MemoryLayout<Resolve>\.alignment==16/);
assert.match(inputs,/MemoryLayout<Resolve>\.offset\(of:\\Resolve.windAndEffects\)==48/);
assert.match(graph,/typealias Raw = CloudPipelineSmoke\.RawUniforms/);
assert.match(graph,/typealias Resolve = CloudPipelineSmoke\.ResolveUniforms/);
assert.match(graph,/raw\.history\.x=Float\(history\.sample\)/);
assert.match(graph,/resolve\.windAndEffects\.x=Float\(history\.wind\.x\);resolve\.windAndEffects\.y=Float\(history\.wind\.y\)/);
assert.doesNotMatch(graph,/raw\.flash(?:Axis)?\.w\s*=|raw\.history\.z\s*=|resolve\.windAndEffects\.z\s*=/);
assert.match(graph,/setBytes\(&raw,length:MemoryLayout<Raw>\.stride,index:0\)/);
assert.match(graph,/setBytes\(&resolve,length:MemoryLayout<Resolve>\.stride,index:0\)/);
assert.match(pipeline,/let boundStorm:StrictCloudStormGlow\.Binding\?\s*if let strictStormGlow,let strictStormReduced,strictCameraSource != nil,\s*CloudRenderGraph\.strictCloudScatterLayout,\s*targets\.transform == \.nativeLinear,bloom==nil,flash==nil,wet==nil,\s*!c\.sourceVolumeKey,!waterReflection,!cloudSurfaceShadow,c\.lightning==0,\s*strictStormGlow\.matches\(command:ObjectIdentifier\(command\),drawable:ObjectIdentifier\(drawable\)/);
assert.match(pipeline,/boundStorm=strictStormGlow\s*\} else \{boundStorm=nil\}\s*let \(raw,resolve,_\)=CloudRenderGraph\.uniforms\(camera:camera,conditions:rawResolve,\s*caches:baked,volumeKey:baked\.volumeKey,strictCloudScatter:boundStorm\?\.light\.intensity\)/);
assert.match(pipeline,/history:snapshot,enabled:true,rawUniform:raw,resolveUniform:resolve/);
assert.doesNotMatch(pipeline,/rawResolve\.lightning\s*=/);
assert.match(inputs,/strictCloudScatter:Double\?=nil/);
const packerAdmission=/let scatter=strictCloudScatter\.flatMap \{ \(0\.\.\.1\)\.contains\(\$0\) && Float\(\$0\)>0 \? \$0:nil \}/;
assert.match(inputs,packerAdmission);
assert.match(inputs,/history:SIMD4\(0,Float\(env\.rain\),Float\(c\.lightning\),Float\(env\.imc\)\)/);
assert.match(inputs,/flashAxis:vec\(c\.flashAxis,scatter \?\? 0\)/);
assert.match(inputs,/windAndEffects:SIMD4\(0,0,Float\(scatter \?\? c\.lightning\),Float\(c\.strobe\)\)/);
assert.match(smoke,/flash:\.zero,flashAxis:\.zero/);
assert.match(smoke,/windAndEffects:\.zero/);

const shafts=s=>section(s,'float4 tailfinAirShafts(','float3 tailfinSkyWithoutDiscs(');
assert.equal(shafts(raw),shafts(old('CloudRawMetal')));
assert.doesNotMatch(shafts(raw),/\bflash|\baccum|\bunattenuated/i);
const flashModule=raw.slice(raw.indexOf('float3 tailfinFlash('),raw.indexOf('struct TailfinNear'));
assert(flashModule.length>0);
const choice=flashModule.match(/const float intensity=([^;]+);/)[1];
const threshold=flashModule.match(/if\(intensity<=([.\d]+)f\)/)[1];
assert.equal((raw.match(/u\.flashAxis\.w/g)||[]).length,2);
assert.equal((raw.match(/u\.history\.z/g)||[]).length,2);
assert.match(flashModule,/float3\(1\.13f,1\.38f,2\.61f\)\*mix\(light,diffuse,u\.history\.w\)\*intensity/);
assert.match(raw,/const float next=exp\(-density\*path\*u\.optical.y\),w=trans\*\(1-next\);\s*accum\+=color\*w;hitDist\+=distance\*w;hitWeight\+=w;trans\*=next;/);
assert.match(raw,/const float front=mix\(min\(scene,51000\.0f\),hit\*1000,alpha\);\s*const float airEnd=min\(airExit,min\(scene,min\(front,51000\.0f\)\)\)/);
const rain=shafts(raw).match(/const float3 rainColor=u\.baseAmbient.xyz\*([.\d]+)f\+u\.topAmbient.xyz\*([.\d]+)f\+float3\(([.\d]+)f,([.\d]+)f,([.\d]+)f\)\*u\.history\.z;/);
assert(rain);
const [baseScale,topScale,...rainScale]=rain.slice(1).map(Number);
const temporalInput=temporal.match(/const float flash=clamp\((max\(u\.windAndEffects\.z,u\.windAndEffects\.w\*u\.atmosphere\.x\)),0\.0f,1\.0f\);/)[1];
const choose=new Function('u','return '+choice.replace('0.f','0')+';');
const historyFlash=new Function('u','max','return Math.max(0,Math.min(1,'+temporalInput+'));');
const F=Math.fround,U=(buffer)=>new DataView(buffer.buffer,buffer.byteOffset,buffer.byteLength);
function pack(lightning,cue,admitted,leaked=false){
 const scatter=admitted&&Number.isFinite(cue)&&cue>=0&&cue<=1&&F(cue)>0?F(cue):null;
 const rawUniform=Buffer.alloc(rawLayout.stride),resolveUniform=Buffer.alloc(resolveLayout.stride);
 // Populate all pre-existing fields, then write the four audited ABI words.
 for(const b of [rawUniform,resolveUniform])for(let off=0;off<b.length;off+=4)U(b).setFloat32(off,(off+1)/200,true);
 U(rawUniform).setFloat32(tintOffset,leaked?scatter??lightning:lightning,true);
 U(rawUniform).setFloat32(axisOffset,leaked?0:scatter??0,true);
 U(resolveUniform).setFloat32(resolveOffset,scatter??lightning,true);
 return {rawUniform,resolveUniform};
}
const word=(b,off)=>U(b).getFloat32(off,true);
const rawLight=({rawUniform:b})=>choose({history:{z:word(b,tintOffset)},flashAxis:{w:word(b,axisOffset)}});
const resolveLight=({resolveUniform:b},strobe,amount)=>historyFlash({
 windAndEffects:{z:word(b,resolveOffset),w:strobe},atmosphere:{x:amount}},Math.max);
function rainWord({rawUniform:b},base,top,channel){
 const l=word(b,tintOffset);
 return F(F(F(baseScale*base)+F(topScale*top))+F(rainScale[channel]*l));
}
let defaultBytePairs=0,activeWordPairs=0,unchangedRainWords=0,oldLeaks=0,rawVisible=0;
const edgeCues=[null,-0,0,NaN,Infinity,-.2,1.001,Number.MIN_VALUE];
for(const lightning of [-0,0,.00001,.001,.23,1]) {
 const baseline=pack(lightning,null,false);
 for(const cue of edgeCues)for(const admitted of [false,true]){
  const tested=pack(lightning,cue,admitted);
  assert.deepEqual(tested,baseline);
  assert(Object.is(rawLight(tested),F(lightning)));
  defaultBytePairs++;
 }
 for(const cue of [.0001,.001,.001001,.01,.2,.78,1]){
  const declined=pack(lightning,cue,false);
  assert.deepEqual(declined,baseline);defaultBytePairs++;
 }
}
for(let i=1;i<=4_096;i++){
 // Real strict admission requires c.lightning == 0; both signed encodings qualify.
 const prior=i%2?0:-0,cue=i%37===0?.001:i/4096,expected=F(cue);
 const baseline=pack(prior,null,false),bound=pack(prior,cue,true),oldLeak=pack(prior,cue,true,true);
 assert(Object.is(word(bound.rawUniform,tintOffset),prior));
 assert.equal(rawLight(bound),expected);
 assert.equal(resolveLight(bound,0,0),expected);
 assert(resolveLight(bound,.1,.5)>=expected);
 if(rawLight(bound)>F(Number(threshold)))rawVisible++;
 const resetRaw=Buffer.from(bound.rawUniform),resetResolve=Buffer.from(bound.resolveUniform);
 baseline.rawUniform.copy(resetRaw,axisOffset,axisOffset,axisOffset+4);
 baseline.resolveUniform.copy(resetResolve,resolveOffset,resolveOffset,resolveOffset+4);
 assert.deepEqual(resetRaw,baseline.rawUniform);
 assert.deepEqual(resetResolve,baseline.resolveUniform);
 activeWordPairs++;
 for(let c=0;c<3;c++){
  const base=F(((i*37+c*19)%267)/267),top=F(((i*23+c*29)%389)/389);
  const unlit=rainWord(baseline,base,top,c);
  assert(Object.is(rainWord(bound,base,top,c),unlit));unchangedRainWords++;
  if(!Object.is(rainWord(oldLeak,base,top,c),unlit))oldLeaks++;
 }
}
assert.equal(oldLeaks,unchangedRainWords,'Fixture must detect the former shared-word rain leak');
console.log(JSON.stringify({rawStride:rawLayout.stride,resolveStride:resolveLayout.stride,alignment:16,
 rainWord:tintOffset,rawScatterWord:axisOffset,resolveScatterWord:resolveOffset,defaultBytePairs,activeWordPairs,
 rawVisible,unchangedRainWords,oldLeaks,exactHistoricalMutationsRefused:6,rendered:false}));

// Optional executable ABI check after the build slot is granted. On Linux
// the matrix stand-in is four real Swift SIMD4 columns; Apple uses simd.
if(process.argv.includes('--swift-layout')){
 const declarations=['RawUniforms','ResolveUniforms'].map(n=>section(smoke,'    struct '+n+' {','    }')+'\n    }\n').join('');
 const swiftAdmission=inputs.match(packerAdmission)[0];
 const swiftLayout=section(inputs,'    static let strictCloudScatterLayout =','    static func uniforms');
 const vec=inputs.match(/func vec\(_ x:SIMD3<Double>,_ w:Double=0\)->SIMD4<Float> \{[^\n]+\}/)[0];
 const wordInit=(n,text)=>text.slice(text.indexOf(n)+n.length,text.length);
 const expressions=['history:','flashAxis:','windAndEffects:'].map((key,i)=>{
  const line=inputs.split('\n').find(l=>l.includes(key)&&l.includes(i===1?'scatter ?? 0':'SIMD4('));
  return wordInit(key,line).match(i===1?/^vec\(\S+,scatter \?\? 0\)/:/^SIMD4\([^;]+?\)(?=,midSky|,atmosphere)/)[0];
 });
 const tmp=mkdtempSync(join(tmpdir(),'tailfin-storm-words-'));
 try {
  const source=join(tmp,'check.swift'),exe=join(tmp,'check');
  writeFileSync(source,[
   '#if canImport(simd)','import simd','#else',
   'struct simd_float4x4 { var c0,c1,c2,c3:SIMD4<Float> }','#endif',
   declarations,'enum Witness { typealias Raw=RawUniforms;typealias Resolve=ResolveUniforms',swiftLayout,'}',
   'precondition(Witness.strictCloudScatterLayout)',
   'func words(_ strictCloudScatter:Double?,_ lightning:Double)->[UInt32] {',
   '  let c=(lightning:lightning,flashAxis:SIMD3<Double>.zero,strobe:0.0),env=(rain:0.4,imc:0.2)',
   vec,swiftAdmission,'  return ['+expressions.map((e,i)=>'('+e+').'+(i===1?'w':'z')+'.bitPattern').join(',')+']','}',
   'var rows=0',
   'for light in [0.0,-0.0,0.24,1.0] {',
   '  let value=Float(light).bitPattern',
   '  for cue:Double? in [nil,-0.0,0,Double.leastNonzeroMagnitude,-1,.infinity,.nan,2] {',
   '    precondition(words(cue,light)==[value,0,value]);rows+=1',
   '  }',
   '}',
   'for i in 1...4096 {',
   '  let cue=Double(i)/4096,value=Float(cue).bitPattern',
   '  precondition(words(cue,-0.0)==[Float(-0.0).bitPattern,value,value]);rows+=1',
   '}',
   'print(rows)',
  ].join('\n'));
  execFileSync(process.env.SWIFTC??'swiftc',[source,'-o',exe],{stdio:'inherit',timeout:30000});
  const swiftRows=Number(execFileSync(exe,{encoding:'utf8',timeout:3000}).trim());
  assert.equal(swiftRows,4128);
  console.log(JSON.stringify({swiftRows,actualSwiftSIMDLayout:true,metalShaderExecuted:false}));
 } finally {rmSync(tmp,{recursive:true,force:true});}
}
