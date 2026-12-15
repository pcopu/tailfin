import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {mkdirSync,mkdtempSync,writeFileSync,rmSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {loadUpstream,source} from './export-local-atlas.mjs';
const get=p=>execFileSync('git',['show',source+':'+p],{encoding:'utf8'});
const txt=get('src/navigation/global-geocoder.ts');
const original=new Function(stripTypeScriptTypes(txt.slice(txt.indexOf('export function isSharedInput'),txt.indexOf('export async function searchGlobalPlaces')).replace('export ',''))+';return isSharedInput')();
const code=get('docs/sharing.md').split('\n').find(x=>x.startsWith('tf:'));
assert(code);
const url='https://unused.invalid/view?flight='+encodeURIComponent(code);
const root=mkdtempSync(join(tmpdir(),'tailfin-atlas-flyby-')),catalog=join(root,'atlas.json'),cli='native/.build/debug/TailfinMetal';
const run=(raw,profile='heavy',mode)=>spawnSync(cli,['--atlas-flyby-input',catalog,profile,raw,...(mode?[mode]:[])],{encoding:'utf8'});
const getRow=(...args)=>{const r=run(...args);assert.equal(r.status,0,r.stderr);return JSON.parse(r.stdout);};
try{
 const {catalog:records}=loadUpstream('en');
 writeFileSync(catalog,JSON.stringify(records)); 
 for(const input of ['','Lofoten','90,0','?x=1','?flight=x','?%66light=x','?FLIGHT=x','#flight=invalid','#tailfin text','#tailfin',
   'TF9:future','https://localhost/','http://unused.invalid',url,code,' //example.com','?flight=a&flight=b','  '+code+'  '])
   assert.equal(getRow(input,'heavy','classify'),original(input),input);
 const view=getRow(code),form=getRow(url);
 assert.deepEqual(view,form);assert.equal(view.kind,'view');
 assert.deepEqual(getRow('?flight='+encodeURIComponent(code)),view);
 assert.deepEqual(getRow(code+'\n#Tailfin'),view);
 assert.equal(view.frame.aircraft,'a350-1000');assert.equal(view.frame.shotId,7);
 assert.equal(view.frame.view.target.x,7770.6);assert.equal(view.frame.view.target.z,5479);
 assert.equal(view.frame.weather,'golden-cumulus');assert.equal(view.frame.sunAzimuth,238);
 assert.equal(run(code,'light').status,1);assert.match(run(code,'light').stderr,/different aircraft/);
 assert.deepEqual(getRow(code,'light','launch'),view);
 for(const bad of [url+'&flight='+encodeURIComponent(code),code.replace(';targetZ=5479',''),code+';alt=6000','https://unused.invalid/']) {
   assert.equal(run(bad).status,1,bad);
 }
 const lm=getRow('tf:version=1;landmark=lofoten-islands','light');
 assert.equal(lm.kind,'landmark');assert.equal(lm.frame.aircraft,'sr22t');
 assert.deepEqual(getRow('lofoten-islands','light'),lm);
 assert.equal(getRow('tf:version=1;lat=19.75;lon=-37.5').kind,'coordinates');
 const paired=join(root,'world'),start=[view.frame.lat,view.frame.lon],tile=Buffer.alloc(256*256*3);
 for(let i=0;i<tile.length;i+=3)tile[i]=128;
 mkdirSync(join(paired,'elevation','0'),{recursive:true});mkdirSync(join(paired,'imagery','0'),{recursive:true});
 writeFileSync(join(paired,'surface.json'),JSON.stringify({latitude:start[0],longitude:start[1],spacing:450,baseDEM:0,baseColor:0}));
 writeFileSync(join(paired,'elevation','0','0-0.rgb'),tile);
 const runLive=()=>spawnSync(cli,['--check-atlas-handoff',paired,start.join(','),code,'heavy'],{encoding:'utf8'});
 const absent=runLive();assert.notEqual(absent.status,0,'No initial admitted packet with missing imagery');
 writeFileSync(join(paired,'imagery','0','0-0.rgb'),tile);
 const admitted=runLive();assert.equal(admitted.status,0,admitted.stderr);
 const report=JSON.parse(admitted.stdout);
 assert(report.oldRemained && report.isolated && report.replaced);
 assert.equal(report.destination.frame.shotId,view.frame.shotId);
 assert.deepEqual(report.destination.frame.view,view.frame.view);
 console.log('Original Atlas link classifier, framed/landmark/place variants, one exact authentic Lofoten code, rejected malformed/wrong-aircraft inputs, and local synthetic terrain admission verified.');
}finally{rmSync(root,{recursive:true,force:true});}
