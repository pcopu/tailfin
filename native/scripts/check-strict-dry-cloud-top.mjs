import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const native=fileURLToPath(new URL('../',import.meta.url));
const src=join(native,'Sources','TailfinMetal');
const core=join(native,'Sources','TailfinCore');
const ogPin='522c6550e0181cd64bef41434d4a724f6037a105',prior='a88ac52ce61010811577880790ced276390bb580';
const git=(ref,p)=>execFileSync('git',['show',ref+':'+p],{encoding:'utf8'});
const read=n=>readFileSync(join(src,n+'.swift'),'utf8');
const volume=git(ogPin,'src/atmosphere/cloud-volume.ts');
const state=readFileSync(join(core,'CloudCacheSchedule.swift'),'utf8');
const before=git(prior,'native/Sources/TailfinCore/CloudCacheSchedule.swift');
const bridge=read('CloudNativeCaches'),receipt=read('StrictDryCloudShadow');
const scheduling=state.slice(state.indexOf('    public mutating func begin('),state.indexOf('    public struct ReceiverTop'));
const oldScheduling=before.slice(before.indexOf('    public mutating func begin('),before.indexOf('    @discardableResult public mutating func finish('));
assert.equal(scheduling,oldScheduling);
assert.equal(state.slice(state.indexOf('    @discardableResult public mutating func finish(')),
             before.slice(before.indexOf('    @discardableResult public mutating func finish(')));
assert.match(state,/fileprivate func changed\(since old:Shape\)->Bool \{\s*abs\(old.coverage-coverage\)>0.0001 \|\| abs\(old.top-top\)>105/);
assert.match(state,/guard pending==nil,let old=lastShape,let lastSun,let lastSigma,/);
assert.match(state,/shape.top != old.top,\s*!shape.changed\(since:old\),shape.coverage==old.coverage,light==lastSun,sigma==lastSigma/);
assert.match(state,/guard nearCenter==near.center,farCenter==far.center else \{return nil\}/);
assert.match(bridge,/if !exact,work==nil,let committed,committed.key==nil,volumeKey==nil,\s+committed.near==n,committed.far==f \{/);
assert.match(bridge,/available.admitsCompletedTop\(\$0,near:expected.near,far:expected.far,basis:basis\)/);
assert.match(bridge,/let admitted=self.history.finish\(serial:work.serial,succeeded:success\)\s+self.committed=admitted \? written:nil\s+self.strictDryHistory=admitted \? recorded:StrictDryCloudShadow.History\(\)/);
assert.match(bridge,/func abandon\(ticket:UInt64\)[^]*?succeeded:false[^]*?strictDryHistory=StrictDryCloudShadow.History\(\)/);
assert.match(receipt,/guard plan.current==basis.top,top>basis.base,top != basis.top/);
assert.match(receipt,/inputNear.field.output != inputFar.field.output,inputNear.lightOutput != inputFar.lightOutput/);
assert.match(receipt,/return admits\(near:actualNear,far:actualFar\)/);
for(const n of ['main','CloudScenePipeline','CloudRawMetal','CloudGraphInputs','CloudSurfaceShadowMetal','TerrainBiomeMetal'])
  assert.equal(read(n),git(prior,'native/Sources/TailfinMetal/'+n+'.swift'));
assert.match(read('main'),/windTop:SIMD4\(Float\(basis.wind.x\),Float\(basis.wind.y\),Float\(basis.top\),0\)/);
assert.match(read('main'),/const float directDrySun=dryAdmitted \? drySun\*cloudSurfaceSun/);

const shapeSource=volume.match(/const shapeChanged =\s*([\s\S]+?);/)[1];
const changed=new Function('u','lastCoverage','lastLayerTop','lastBase','lastSheet','lastStorm','lastClearance','lastHero','return '+shapeSource);
const u={
 uCloudCoverage:{value:.72},uCloudBase:{value:2200},uCloudTop:{value:6800},uOvercastMix:{value:.02},
 uStormDarkening:{value:0},uHeroClearance:{value:.21},uHeroClearPos:{value:[0,0]}
};
const hero={equals:([x,y])=>x===0&&y===0};
const nextUp=x=>{const b=new DataView(new ArrayBuffer(8));b.setFloat64(0,x);b.setBigUint64(0,b.getBigUint64(0)+1n);return b.getFloat64(0)};
const nextDown=x=>{const b=new DataView(new ArrayBuffer(8));b.setFloat64(0,x);b.setBigUint64(0,b.getBigUint64(0)-1n);return b.getFloat64(0)};
const entries=[6800,6818,6850,6905,nextUp(6905),6918,6960,6905,6820,6800,6695,nextDown(6695),6680,6800,6800];
const project=volume.match(/const base = u.uCloudBase.sub\(400\);\s*const height = u.uCloudTop.sub\(base\).add\(280\);/)[0];
const third=volume.match(/vec3\(p.xz.sub\(center\).div\(span\).add\(0.5\), (p.y.sub\(base\).div\(height\))\)/)[1];
const ops=x=>({x,sub:y=>ops(x-(y.x??y)),add:y=>ops(x+(y.x??y)),div:y=>ops(x/(y.x??y))});
const uvw=new Function('u','p',project+'return ('+third+').x;');
const texCoord=(world,base,top)=>(world-base)/(top-base+280);
assert.match(read('CloudSurfaceShadowMetal'),/return float3\(\(p.xz-place.xy\)\/place.z\+\.5f,\(p.y-place.w\)\/\(top-place.w\+280.f\)\);/);
let last=-1,rows=[],max=0,oldDifference=0,comparisons=0,missesBefore=0;
for (const t of entries) {
  u.uCloudTop.value=t;
  const bake=changed(u,last<0?-1:.72,last,2200,.02,0,.21,hero);
  const retained=(!bake&&last!==t) ? last : null;
  rows.push({requested:t,nearBake:bake,farBake:bake,...(retained===null?{}:{retained})});
  if(bake)last=t;
  if(retained!==null)missesBefore++;
  for(const y of [2140,2440,2980,3700,4900,5300,5720,6650,6820]) {
    const original=uvw({uCloudBase:ops(2200),uCloudTop:ops(t)},{y:ops(y)});
    max=Math.max(max,Math.abs(texCoord(y,1800,t)-original));
    if(retained!==null)oldDifference=Math.max(oldDifference,Math.abs(texCoord(y,1800,retained)-original));
    comparisons++;
  }
}
assert.equal(max,0);
assert(missesBefore>7 && oldDifference>.019);
assert.equal(rows[3].retained,6800);assert.equal(rows[4].nearBake,true);
assert.equal(rows[10].retained,6800);assert.equal(rows[11].nearBake,true);
console.log(JSON.stringify({pinnedRows:rows.length,previouslyWithheldSubthresholdRows:missesBefore,sampleCoordinates:comparisons,
  max,wrongOldTopCoordinateDelta:oldDifference,completedOnly:true,rendered:false}));
if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
 const temp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-dry-top-')));
 try{
   const exe=join(temp,'run');
   execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
     '-o',exe,join(src,'StrictRenderCloudPhase.swift'),join(src,'StrictRenderCloudColumn.swift'),join(src,'StrictDryCloudShadow.swift'),
     join(native,'scripts','strict-dry-cloud-top-fixture.swift'),
     ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
   const result=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:45000}));
   assert.deepEqual(result.timeline,rows);
   assert.equal(result.refusals,49);assert.equal(result.rendered,false);
   console.log(JSON.stringify({pinnedSchedulerRows:result.timeline.length,refusals:result.refusals,
     noFalseRenewal:true,stalePairAndFailedCompletionHeld:true,rendered:false}));
 }finally{rmSync(temp,{recursive:true,force:true});}
}
