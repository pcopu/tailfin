import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {execFileSync,spawnSync} from 'node:child_process';
import {loadUpstream,locales} from './export-local-atlas.mjs';

const repo=fileURLToPath(new URL('../..',import.meta.url));
const root=mkdtempSync(join(tmpdir(),'tailfin-atlas-check-'));
execFileSync("swift",["build","--package-path","native"],{cwd:repo,stdio:"inherit"});
const bin=join(execFileSync('swift',['build','--package-path','native','--show-bin-path'],{cwd:repo,encoding:'utf8'}).trim(),'TailfinMetal');
const run=(...args)=>spawnSync(bin,args,{cwd:repo,encoding:'utf8',maxBuffer:5*1024*1024});
function result(...args) {const out=run(...args);assert.equal(out.status,0,out.stderr);return JSON.parse(out.stdout);}
let assertions=0;
try {
  for(const locale of locales) {
    const {runtime,search,catalog}=loadUpstream(locale);
    assert.equal(catalog.destinations.length,322);
    const file=join(root,locale+'.json');writeFileSync(file,JSON.stringify(catalog));
    const forQuery=['','Lofoten','Mont Blanc','Table Mountain','YG','中国','桂林','パリ','東京湾','Türkiye','Étretat','Гималаи',
      'Arctic Ocean','africa coast','NZ','ZGKL','gln','reine','ｅｖｅｒｅｓｔ','레이크'];
    for(const [q,g] of [...forQuery.map(q=>[q,'']),['','Asia'],['','North America'],['','Atlantic'],['','Arctic'],['','glacier'],['lake','Europe']]){
      const expected=(q ? search(q,1000) : runtime.GLOBAL_LANDMARKS.toSorted((a,b)=>runtime.previewRank(a.id)-runtime.previewRank(b.id)))
        .filter(p=>!g||p.category===g||runtime.continentOf(p)===g||p.ocean===g).map(p=>p.id);
      const rows=result('--atlas-search',file,q,g);
      assert.deepEqual(rows.map(p=>p.id),expected,locale+' '+q+' '+g);
      assertions++;
    }
    const pinned=catalog.destinations.find(p=>p.id==='lofoten-islands');
    const rows=result('--atlas-search',file,'lofoten-islands','Europe');
    assert.deepEqual(rows.find(r=>r.id==='lofoten-islands'),pinned);
  }
  const {catalog}=loadUpstream('en'),p=catalog.destinations.find(p=>p.id==='lofoten-islands');
  const terrain=join(root,'terrain');mkdirSync(join(terrain,'tiles','0'),{recursive:true});
  writeFileSync(join(terrain,'stream.json'),JSON.stringify({latitude:p.launch.lat,longitude:p.launch.lon,zoom:0,spacing:450}));
  const file=join(root,'en.json');
  assert.match(run('--atlas-check',file,terrain,p.id,'heavy').stderr,/needs local terrain coverage/);
  const tile=Buffer.alloc(256*256*3);
  for(let i=0;i<tile.length;i+=3) {tile[i]=135;tile[i+1]=208;}
  writeFileSync(join(terrain,'tiles','0','0-0.rgb'),tile);
  for(const profile of ['light','heavy']){
    const flight=result('--atlas-check',file,terrain,p.id,profile);
    assert.deepEqual(flight.position,[0,p.launch.altM,0]);
    assert.equal(flight.frame.aircraft,profile==='heavy'?'a350-1000':'sr22t');
    assert.equal(flight.frame.headingDeg,p.launch.headingDeg);
    assert.equal(flight.frame.view.target.fov,p.launch.target.fov);
    assert.equal(flight.frame.weather,p.launch.weather);
    assert.equal(flight.frame.sunElevation,p.launch.sunElevation);
    for(const [i,want] of [p.launch.target.x,p.launch.target.elevation,p.launch.target.z].entries()){
      assert(Math.abs(flight.subjectPosition[i]-want)<1e-7);
    }
  }
  for(const [mode,shot] of [['chase',1],['survey',6]]){
    const flight=result('--atlas-check',file,terrain,p.id,'light',mode);
    assert.equal(flight.frame.shotId,shot);
    assert.equal(flight.frame.headingDeg,p.direct.headingDeg);
    assert.equal(flight.frame.lat,p.direct.lat);
    assert.equal(flight.frame.sunElevation,p.direct.sunElevation);
    assert.equal(flight.frame.view.target?.fov,mode==='survey'?p.direct.target.fov:undefined);
  }
  const paired=join(root,'world');
  mkdirSync(join(paired,'elevation','0'),{recursive:true});
  mkdirSync(join(paired,'imagery','0'),{recursive:true});
  writeFileSync(join(paired,'surface.json'),JSON.stringify({latitude:p.launch.lat,longitude:p.launch.lon,
    spacing:450,baseDEM:0,baseColor:0}));
  writeFileSync(join(paired,'elevation','0','0-0.rgb'),tile);
  assert.match(run('--atlas-world-check',file,paired,p.id,'heavy').stderr,/needs local terrain coverage/);
  writeFileSync(join(paired,'imagery','0','0-0.rgb'),tile);
  assert.deepEqual(result('--atlas-world-check',file,paired,p.id,'heavy'),result('--atlas-check',file,terrain,p.id,'heavy'));
  const coordinate='19.75°N 37.50°W',input=result('--atlas-coordinate-preview',coordinate)[0].destination;
  const typed=join(root,'typed');mkdirSync(join(typed,'tiles','0'),{recursive:true});
  writeFileSync(join(typed,'stream.json'),JSON.stringify({latitude:input.launch.lat,longitude:input.launch.lon,zoom:0,spacing:450}));
  assert.match(run('--atlas-check',file,typed,coordinate,'heavy').stderr,/needs local terrain coverage/);
  writeFileSync(join(typed,'tiles','0','0-0.rgb'),tile);
  for(const [mode,shot] of [['chase',1],['survey',6],['formation',7]]) {
    const prepared=result('--atlas-check',file,typed,coordinate,'heavy',mode);
    const expected=mode==='formation' ? input.launch:input.direct;
    assert.equal(prepared.frame.shotId,shot);
    assert.equal(prepared.frame.headingDeg,expected.headingDeg);
    assert(Math.abs(prepared.frame.lat-expected.lat)<1e-9 && Math.abs(prepared.frame.lon-expected.lon)<1e-9);
    if(shot!==1)assert.equal(prepared.subjectPosition[1],2000,'Local admitted flat synthetic DEM, not a fabricated landmark elevation.');
  }
  console.log(`322 pinned destinations × 13 locales, ${assertions} exact ranking/filter lists; Lofoten launch and terrain refusal verified, no generated catalog stored.`);
} finally {rmSync(root,{recursive:true,force:true});}
