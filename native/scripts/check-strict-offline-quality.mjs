import {withoutVerifiedSurveyProjection} from './strict-survey-projection-source.mjs';
import {withoutVerifiedStrictDrawableResize} from './strict-drawable-history-source.mjs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,readdirSync,realpathSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {stripTypeScriptTypes as strip} from 'node:module';

const native=fileURLToPath(new URL('../',import.meta.url));
const baseline='8527d865b4012fffca33172c601bfb0555ad6ee3';
const read=p=>readFileSync(join(native,p),'utf8');
const old=p=>execFileSync('git',['show',baseline+':native/'+p],{encoding:'utf8'});
const sourceIndex=process.argv.indexOf('--source');
assert(sourceIndex>=0&&process.argv[sourceIndex+1],'Supply exact pinned stock flight-quality.ts with --source.');
const bytes=readFileSync(process.argv[sourceIndex+1]);
const sha=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
assert.equal(sha,'518ab769a425eda5b3dff59d199a0dffb0f0c48a');
const code=strip(bytes.toString('utf8'),{mode:'strip'})
 .replace(/^import .*?;\s*$/gm,'').replace(/\bexport\s+/g,'');
const factory=new Function(code+'\nreturn createFlightQuality;')();
const seen={};
for(const mode of [undefined,'auto','performance','balanced','high','ultra']) {
 const controller=factory((status,budget)=>{seen[mode??'default']={status,budget};},mode);
 assert.deepEqual(seen[mode??'default'].status,controller.status());
}
assert.deepEqual(seen.default,seen.auto);
assert.equal(seen.default.status.mode,'auto');assert.equal(seen.default.status.level,'high');
const hostPath='Sources/TailfinMetal/main.swift',corePath='Sources/TailfinCore/FlightQuality.swift';
const host=read(hostPath),core=read(corePath);
const selection=/            if offlineRenderer == \.strictHDR \{\n                view.renderQuality=FlightQuality.Preference.controllerForStrictInteractiveOffline\(view.handling.quality\)\n            \} else \{\n                view.renderQuality=FlightQuality.Preference.controllerForLaunch\(view.handling.quality,\n                    supplied:supplied,explicitHandling:handlingURL != nil\)\n            \}/;
assert.match(host,selection);
assert.equal(withoutVerifiedStrictDrawableResize(withoutVerifiedSurveyProjection(host)).replace(selection,'            view.renderQuality=FlightQuality.Preference.controllerForLaunch(view.handling.quality,\n                supplied:supplied,explicitHandling:handlingURL != nil)'),old(hostPath));
const entry=/        \/\/\/ A strict offline flight is interactive even though its library\n        \/\/\/ path is explicit. The renderer choice is not a Graphics choice.\n        public static func controllerForStrictInteractiveOffline\(_ preference:Self\?\)->Controller \{\n            controller\(preference \?\? \.auto\)\n        \}\n/;
assert.match(core,entry);
assert.equal(core.replace(entry,''),old(corePath));
for(const p of ['Sources/TailfinCore/OfflineFlightLibrary.swift','Sources/TailfinCore/FlightHandlingLocation.swift','Sources/TailfinCore/FlightHandling.swift','Sources/TailfinMetal/FlightHandlingLaunchCheck.swift'])
 assert.equal(read(p),old(p));

const nativeBudgets={};
for(const row of core.matchAll(/case \.(performance|balanced|high|ultra): Budget\(scale:([0-9.]+),raw:(\d+),resolve:(\d+),pixels:(\d+),minDPR:([0-9.]+),maxDPR:([0-9.]+)\)/g)) {
 const [scale,raw,resolve,pixels,minDpr,maxDpr]=row.slice(2).map(Number);
 nativeBudgets[row[1]]={screen:{pixels,minDpr,maxDpr},clouds:{scale,raw,resolve}};
}
assert.equal(Object.keys(nativeBudgets).length,4);
for(const [key,value] of Object.entries(nativeBudgets)) assert.deepEqual(value,seen[key].budget);
const raster=({screen,clouds},width,height)=>{
 const f=Math.min(1,Math.sqrt(screen.pixels/(width*height)));
 const w=Math.floor(width*f),h=Math.floor(height*f);
 const rw=Math.round(w*clouds.scale),rh=Math.round(h*clouds.scale);
 const a=Math.min(1,clouds.raw/Math.max(rw,rh)),b=Math.min(1,clouds.resolve/Math.max(w,h));
 return {scene:[w,h],raw:[Math.round(rw*a),Math.round(rh*a)],resolved:[Math.round(w*b),Math.round(h*b)]};
};
const fresh=raster(seen.default.budget,2000,1300),legacy=raster(seen.balanced.budget,2000,1300);
assert.deepEqual(fresh,{scene:[2000,1300],raw:[1280,832],resolved:[2000,1300]});
assert.deepEqual(legacy,{scene:[1894,1231],raw:[972,632],resolved:[1894,1231]});
console.log(JSON.stringify({pinnedQualityChoices:Object.keys(seen).length,fresh,legacy,savedChoicesKeepPrecedence:true,rendered:false}));
if(process.argv.includes('--linked')){
 const build=resolve(process.env.TAILFIN_BUILD??join(native,'.build','debug')),objects=join(build,'TailfinCore.build');
 const temporary=realpathSync(mkdtempSync(join(tmpdir(),'tailfin-strict-quality-proof-')));
 try {
   const exe=join(temporary,'run');
   execFileSync(process.env.SWIFTC??'swiftc',['-parse-as-library','-I',join(build,'Modules'),'-I',join(native,'Sources','CZlib'),
     '-o',exe,join(native,'scripts','strict-offline-quality-fixture.swift'),
     ...readdirSync(objects).filter(f=>f.endsWith('.swift.o')).map(f=>join(objects,f))],{stdio:'inherit',timeout:55000});
   const result=JSON.parse(execFileSync(exe,{encoding:'utf8',timeout:20000}));
   assert.deepEqual(result,{fresh,legacy,choiceCases:5,defaultCases:4,refused:11,readsOnly:true,rendered:false});
   console.log(JSON.stringify(result));
 } finally{rmSync(temporary,{recursive:true,force:true});}
}
