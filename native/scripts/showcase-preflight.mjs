import assert from 'node:assert/strict';
import {mkdtempSync,mkdirSync,rmSync,writeFileSync,readFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync,spawnSync} from 'node:child_process';
const directory=mkdtempSync(join(tmpdir(),'tailfin-take-'));
const catalog=join(directory,'catalog.json');
const bin='native/.build/debug/TailfinMetal';
const tile=(r,g,b)=>{
  const v=Buffer.alloc(256*256*3);
  for(let i=0;i<v.length;i+=3){v[i]=r;v[i+1]=g;v[i+2]=b;}
  return v;
};
try {
  execFileSync(process.execPath,['native/scripts/export-local-atlas.mjs','en',catalog]);
  const {destinations}=JSON.parse(readFileSync(catalog));
  for(const [slug,id] of [['lofoten','lofoten-islands'],['yellowstone','yellowstone-spring'],['manhattan','new-york-manhattan']]) {
    const plan=`examples/${slug}.json`,source=JSON.parse(readFileSync(plan));
    const {lat,lon,target}=destinations.find(p=>p.id===id).launch;
    const root=join(directory,slug);mkdirSync(root);
    const input={latitude:lat,longitude:lon,spacing:450,baseDEM:0,baseColor:0,detailDEM:1,detailColor:1};
    const config=join(root,'surface.json');writeFileSync(config,JSON.stringify(input));
    const args=['--showcase-preflight',plan,catalog,root,'60'];
    for(const [layer,data] of [['elevation',tile(128,73,0)],['imagery',tile(120,135,148)]]) {
      for(const [z,tiles] of [[0,[[0,0]]],[1,[[0,0],[0,1],[1,0],[1,1]]]]) {
        const path=join(root,layer,String(z));mkdirSync(path,{recursive:true});
        for(const [x,y] of tiles) {
          if(layer==='imagery'&&z===1)continue;
          writeFileSync(join(path,`${x}-${y}.rgb`),data);
        }
      }
    }
    assert.match(spawnSync(bin,args,{encoding:'utf8'}).stderr,/complete local detail/);
    for(const x of [0,1])for(const y of [0,1])
      writeFileSync(join(root,'imagery','1',`${x}-${y}.rgb`),tile(120,135,148));
    const first=execFileSync(bin,args,{encoding:'utf8'});
    const a=JSON.parse(first),b=JSON.parse(execFileSync(bin,args,{encoding:'utf8'}));
    assert.deepEqual(a,b);
    const overfly=source.cues.find(c=>c.call==='overfly');
    assert.equal(a.destination,id);assert.equal(a.shot,7);assert.equal(a.spanMeters,overfly.spanMeters);
    assert.equal(a.aircraft,source.cues.find(c=>c.call==='setAircraft').args[0]);
    assert.equal(a.weather,source.cues.find(c=>c.call==='setWeather').args[0]);
    assert.deepEqual(a.sun,source.cues.find(c=>c.call==='setTimeOfDay').args);
    assert.deepEqual([a.elevationZoom,a.imageryZoom],[1,1]);assert.equal(a.poses.length,180);
    assert.equal(a.poses.at(-1).time,3);assert.equal(a.subject[3],target.fov);
    const motion=source.cues.at(-1),end=a.poses.at(-1).camera;
    assert(Math.abs(end.yaw-(.315+motion.orbit[0]*.00165))<1e-12);
    assert(Math.abs(end.pitch-(.525-motion.orbit[1]*.0023))<1e-12);
    assert(Math.abs(end.zoom-Math.exp(motion.zoom*.0011))<1e-12);
    assert.notDeepEqual(a.poses[0].position,a.poses.at(-1).position);
    writeFileSync(config,JSON.stringify({...input,spacing:20}));
    assert.match(spawnSync(bin,args,{encoding:'utf8'}).stderr,/complete local detail/);
  }
  console.log('540 deterministic flight and camera poses from 3 upstream plans, paired detail and full span required. Offline synthetic tiles only.');
} finally {rmSync(directory,{recursive:true,force:true});}
