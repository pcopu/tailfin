import {execFileSync} from 'node:child_process';
import {mkdtempSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {beforeVerifiedStrictWetNight} from './strict-wet-night-source.mjs';
const stockPin='522c6550e0181cd64bef41434d4a724f6037a105';
const source=(process.env.TAILFIN_WET_SHAFTS_B64
 ?Buffer.from(process.env.TAILFIN_WET_SHAFTS_B64,'base64')
 :execFileSync('git',['show',stockPin+':src/atmosphere/cloud-shafts.ts'])).toString('utf8');
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync as load} from 'node:fs';
const read=(dir,name)=>load('native/Sources/Tailfin'+dir+'/'+name+'.swift','utf8');
const raw=read('Metal','CloudRawMetal'), graph=read('Metal','CloudGraphInputs'), bake=read('Metal','CloudNativeCaches');
const pal=read('Core','SkyLighting'),wx=read('Core','WeatherStyle'),F=Math.fround;
assert.equal(createHash('sha1').update('blob '+Buffer.byteLength(source)+'\0').update(source).digest('hex'),'fc88114fbeb1cff832ea838ffb9e9fd1a550739d');
for(const [file,need] of [[source,'amber.mul(visibility)'],[source,'volume.sunlight(p)'],[raw,'+amber*visibility;'],[raw,'hitDist+=distance*w;hitWeight+=w;trans*=next'],[graph,'solarColor:vec(p.sun,s.aerialExtinction)'],[graph,'SIMD4(Float(x.x),Float(x.y),Float(x.z),Float(w))'],[bake,'guard let self,self.awaiting==work.serial else {return}'],[bake,'bakeField:work.near.field,bakeLight:work.near.light'],[bake,'bakeField:work.far.field,bakeLight:work.far.light'],[bake,'self.history.finish(serial:work.serial,succeeded:success)']]) assert(file.includes(need),need);
const number=new DataView(new ArrayBuffer(4));
const bits=x=>{number.setFloat32(0,x);return number.getUint32(0)};
const readBits=x=>{number.setUint32(0,x);return number.getFloat32(0)};
const disc=pal.match(/let disc=Self.smooth\(([^,]+),([^,]+),apparent\)/).slice(1).map(Number);
const mass=pal.match(/mass=Self.smooth\(([^,]+),([^,]+),apparent\)/).slice(1).map(Number);
const factor=pal.match(/sun=s\*\(disc\*\(([^+]+)\+([^*]+)\*mass\)\)/).slice(1).map(Number);
const [dawn,storm,stormFactor]=pal.match(/let s=Self.mix\(colors\(0x([\da-f]+),0x[\da-f]+,0x[\da-f]+\),Self.linear\(0x([\da-f]+)\),stormMix\*([\d.]+)\)/).slice(1);
const smooth=(a,b,x)=>{const t=Math.max(0,Math.min(1,(x-a)/(b-a)));return t*t*(3-2*t)};
const RGB=(h)=>[16,8,0].map(s=>(parseInt(h,16)>>s&255)/255).map(v=>v<.04045?v*.0773993808:(v*.9478672986+.0521327014)**2.4);
const c=RGB(dawn),q=RGB(storm);
const presets=new Map();
function assembled(e,h,p){
 if(!presets.has(p))presets.set(p,wx.match(new RegExp('case \\.'+p+': \\.init\\(\\[([^\\]]+)\\]\\)'))[1].split(',').map(Number));
 const style=presets.get(p),above=smooth(style[1]-1800,style[1]+300,h),oc=1-.95*above;
 const strength=Math.min(.96,(style[6]*.65+style[7]*.55)*oc)*Number(stormFactor);
 const apparent=e+Math.acos(6371000/(6371000+Math.max(0,h)))/(Math.PI/180);
 assert(e< -4); // Source gold/noon weights are exactly zero.
 const gain=smooth(...disc,apparent)*(factor[0]+factor[1]*smooth(...mass,apparent));
 return c.map((v,i)=>F((v+(q[i]-v)*strength)*gain));
}
const M=(x,y)=>F(F(x)*F(y));
const tone=(rgb,mie,key,base)=>rgb.map((w,i)=>bits(F(F(base[i])+M(M(w,mie),key))));
const allow=(rgb,finite)=>finite&&rgb.length===3&&rgb.every(w=>bits(w)===0);
let assembledRows=0,zeroRows=0,nonzeroRows=0,exact=0,nonzeroCounterexamples=0;
for(const p of ['goldenCumulus','clearAlpine','overcastRain','thunderstorm','imcStorm'])
 for(const e of [-4.000000001,-4.001,-4.01,-4.02,-4.1,-5,-8,-12,-90])
  for(const h of [0,6000,11500,12000,12600,12667,12738,14000,20000,56000,57000,140000]){
   const rgb=assembled(e,h,p),ok=allow(rgb,true);assembledRows++;
   if(ok)zeroRows++;else nonzeroRows++;
   for(let i=0;i<1024;i++){
    const base=[.013+i*.000014,.036+i*.000018,.071+i*.000021],mu=F(i/1023),mie=F(mu**7*1.34+mu**34*3.08+.19);
    const solar=F((i%239)/255),moon=F(i%3===0?.99:(i%29)/255);
    const a=tone(rgb,mie,solar,base),b=tone(rgb,mie,moon,base);
    if(ok){assert.deepEqual(a,b);exact+=3;}
    else if(a.some((v,j)=>v!==b[j]))nonzeroCounterexamples++;
   }
  }
const reject=[[-0,0,0],[readBits(1),0,0],[NaN,0,0],[Infinity,0,0],[0,0,readBits(0x80000001)],[]];
for(const x of reject)assert(!allow(x,true));
assert(!allow([0,0,0],false));
assert(!Number.isFinite(M(0,NaN))&&!Number.isFinite(M(0,Infinity)));
assert(allow(assembled(-8,11500,'overcastRain'),true));
assert(!allow(assembled(-4.01,14000,'overcastRain'),true));
console.log(JSON.stringify({assembledRows,zeroRows,nonzeroRows,exact,nonzeroCounterexamples,negativeControls:reject.length+1,
 dryTwilight14000:assembled(-4.01,14000,'goldenCumulus').map(bits),wetNight11500:assembled(-8,11500,'overcastRain').map(bits),rendered:false}));

const parent='b19274c45e95fa2f8c78b67ee6c8ab18b921941e';
const main=read('Metal','main'),renderer=read('Metal','CloudScenePipeline'),nativeCache=read('Metal','CloudNativeCaches');
const oldSource=(n)=>execFileSync('git',['show',parent+':native/Sources/TailfinMetal/'+n+'.swift'],{encoding:'utf8'});
for(const [name,current,mutations] of [
 ['main',main,[['strictWetNight:strictWetNight','strictWetNight:nil'],['weather == .overcastRain,layers.weatherEffects',
  'weather == .imcStorm,layers.weatherEffects'],['var presentedLight=0.0','var presentedLight=0.1']]],
 ['CloudScenePipeline',renderer,[['caches.canStageStrictWetNight','caches.canStageOutsideProof'],
  ['baked.volumeKey != wetSourceKey','baked.volumeKey == wetSourceKey'],['let wind=c.wind-','let wind=hero-']]],
 ['CloudNativeCaches',nativeCache,[['texture.device === near.field.device','texture.device !== near.field.device'],
  ['var preview=history','var preview=CloudCacheSchedule()'],['self.history.finish(serial:work.serial,succeeded:success)',
   'self.history.finish(serial:work.serial,succeeded:true)']]],
]){
 const baseline=oldSource(name);
 assert.equal(beforeVerifiedStrictWetNight(current,name),baseline);
 for(const [from,to] of mutations){
  assert(current.includes(from));
  assert.throws(()=>assert.equal(beforeVerifiedStrictWetNight(current.replace(from,to),name),baseline));
 }
}
for(const n of ['StrictRenderLunarKey','CloudRawMetal','CloudTemporalMetal','CloudCacheMetal',
 'CloudGraphInputs','CloudRenderGraph','CloudCompositeMetal','CloudSceneTargets','StrictCloudStormGlow','PrecipitationMetal','WindshieldMetal']){
 assert.equal(read('Metal',n),oldSource(n));
}
const gate=read('Metal','StrictWetNightCloudKey');
for(const [contents,test] of [
 [main,/if offlineRenderer == \.strictHDR,strictLunarKey==nil,weather == \.overcastRain,layers.weatherEffects,\s*!wantsWaterReflection,!wantsCloudSurface,!localOcean,harborRenderer==nil,\s*!cockpit,scenery==nil,showcase==nil,framedWarmup==nil,framedMotion==nil,\s*openingFlyby==nil,sourceAlpineEntry==nil,!photographRequested,!photographInFlight/],
 [main,/solar:solarAngles,phase:strictSolarPhase,chart:strictRenderCloudChart,origin:cloudOrigin,\s*wind:settings.wind,hero:renderWeatherHero,elapsed:elapsed/],
 [renderer,/if let strictWetNight,strictCameraSource != nil,targets.transform == \.nativeLinear,bloom==nil,\s*!c.sourceVolumeKey,!c.cockpit,c.lightning==0,c.cockpitWispsForward==nil,strictCockpitWispsVelocity==nil,\s*flash==nil,glass==nil,strictStormGlow==nil,beforeBake==nil,!strictDryCloud,\s*!waterReflection,!cloudSurfaceShadow,!pairedVolumeWater,!pairedVolumeSurface/],
 [renderer,/caches.canStageStrictWetNight\(focus:SIMD2\(camera.eye.x,camera.eye.z\)\+c.wind,shape:cacheShape\(\),\s*key:strictWetNight.key,sigma:env.density\*env.sigma\)/],
 [renderer,/\} else \{wetSourceKey=nil\}\s*let sourceKey=c.sourceVolumeKey \? CloudVolumeKey.originalNight\(elevation:solar.x\):wetSourceKey\s*let volumeDirection=sourceKey\?\.direction \?\? sun/],
 [renderer,/if let wetSourceKey,baked.volumeKey != wetSourceKey \|\| !StrictWetNightCloudKey.blackAmber\(SIMD3\(raw.solarColor.x,raw.solarColor.y,raw.solarColor.z\)\)/],
 [nativeCache,/let flags=zip\(textures,expected\).map[\s\S]+?texture.pixelFormat == \.rgba8Unorm && texture.textureType == \.type3D &&\s*texture.device === near.field.device && texture.mipmapLevelCount==1 && texture.sampleCount==1 &&\s*texture.width==layout.side && texture.height==layout.side && texture.depth==layout.layers/],
 [nativeCache,/var preview=history\s*let work=preview.begin[\s\S]+?let sameKey=committed\?\.key\?\.direction==key.direction/],
 [gate,/phase.knownTop\(for:\.overcastRain\)==Weather.overcastRain.style.cloudTop/],
 [gate,/rgb.x.bitPattern==0 && rgb.y.bitPattern==0 && rgb.z.bitPattern==0/],
 [gate,/weather == \.overcastRain && !overrideStyle && effects && env.enabled/],
 [gate,/self.command==command && self.drawable==drawable/],
])assert(test.test(contents),String(test));
const d=2*51000,p=2**25+d+2*d*d/(2*6371000),t=(2**16+375+p)/Math.fround(0.038),entry=p+t,span=entry+2**25;
assert(p<2**26 && t<2**32 && entry<2**33 && 2*span*span<2**69);
console.log(JSON.stringify({sourceMutations:9,exactOutputsPreservedOutsideBranch:true,boundedEntry:entry,boundedSquaredLookup:2*span*span,rendered:false}));

if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??'native/.build/debug'),objects=join(build,'TailfinCore.build');
 const tmp=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-wet-night-')));
 try {
  const exe=join(tmp,'fixture');
  execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I','native/Sources/CZlib',
    '-o',exe,...['StrictWetNightCloudKey','StrictRenderCloudPhase','StrictRenderCloudColumn','StrictRenderCameraExposure']
     .map(n=>'native/Sources/TailfinMetal/'+n+'.swift'),
    'native/scripts/strict-wet-night-fixture.swift',
    ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
  const check=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:10000}));
  assert.deepEqual(check,{refusals:29,invalidWords:6,cacheRefusals:4,bandRows:32,rendered:false});
  console.log(JSON.stringify(check));
 }finally{rmSync(tmp,{recursive:true,force:true});}
}
