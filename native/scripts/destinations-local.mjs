// End-to-end named destination launch preflight against disposable Terrarium tiles.
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, rmSync, writeFileSync, symlinkSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const repo=fileURLToPath(new URL('../..',import.meta.url));
const root=mkdtempSync(join(tmpdir(),'tailfin-destinations-'));
const run=(...args)=>spawnSync('swift',['run','--package-path','native','TailfinMetal',...args],
  {cwd:repo,encoding:'utf8'});
const regions=[
  ['swiss-alps','Swiss Alps','LSZS',46.58,7.98,'4200.0,1800.0',8],
  ['norwegian-fjords','Norway Fjords','ENAL',62.12,7.05,'-29500.0,-5500.0',0],
  ['sf-bay','SF Bay','KSFO',37.82,-122.46,'2500.0,45500.0',0],
];
const tile=Buffer.alloc(256*256*3);
for(let i=0;i<tile.length;i+=3) {tile[i]=135;tile[i+1]=208;} // 2000 m synthetic plateau
function rejected(...args) {
  const out=run('--check-destination',root,...args);
  assert.equal(out.status,1,out.stderr);
  assert.equal(out.stdout,'');
}
try {
  for(const [id,label,icao,latitude,longitude,spawn,points] of regions) {
    const directory=join(root,id), tiles=join(directory,'tiles');
    mkdirSync(tiles,{recursive:true});
    writeFileSync(join(tiles,'0-0.rgb'),tile);
    mkdirSync(join(tiles,'0'));
    writeFileSync(join(tiles,'0','0-0.rgb'),tile);
    for(const rolling of [false,true]) {
      const manifest=join(directory,rolling?'stream.json':'terrain.json');
      writeFileSync(manifest,JSON.stringify({latitude,longitude,zoom:0,spacing:450,region:id,
        ...(rolling?{}:{tiles:[{x:0,y:0}]})}));
      const out=run('--check-destination',root,id);
      assert.equal(out.status,0,id+' rolling='+rolling+' '+out.stderr);
      assert.equal(out.stdout.trim(),`${label} | ${icao} | ${rolling?'rolling':'fixed'} | 129² terrain | ${points} points | spawn ${spawn}`);
      rmSync(manifest);
    }
  }
  const swiss=join(root,'swiss-alps'), other=join(root,'sf-bay'), manifest=join(swiss,'stream.json');
  const config=JSON.stringify({latitude:46.58,longitude:7.98,zoom:0,spacing:450,region:'swiss-alps'});
  writeFileSync(manifest,config);
  writeFileSync(join(swiss,'terrain.json'),config);
  rejected('swiss-alps'); // ambiguous fixed/rolling
  rmSync(join(swiss,'terrain.json'));
  rejected('../swiss-alps');
  writeFileSync(manifest,JSON.stringify({latitude:37.82,longitude:-122.46,zoom:0,spacing:450,region:'sf-bay'}));
  rejected('swiss-alps'); // conflicting region in otherwise valid manifest
  rmSync(manifest);
  writeFileSync(join(other,'stream.json'),config);
  symlinkSync(join(other,'stream.json'),manifest);
  rejected('swiss-alps'); // no manifest symlink imports
  rmSync(manifest);
  rmSync(join(swiss,'tiles'),{recursive:true});
  symlinkSync(join(other,'tiles'),join(swiss,'tiles'),'dir');
  writeFileSync(manifest,config);
  rejected('swiss-alps'); // no terrain directory symlink imports
  rmSync(manifest);
  rmSync(join(swiss,'tiles'));
  mkdirSync(join(swiss,'tiles'));
  writeFileSync(manifest,config);
  const inventory=run('--flight-hub-inventory',root);
  assert.equal(inventory.status,0,inventory.stderr);
  const rows=JSON.parse(inventory.stdout);
  assert.deepEqual(rows.map(r=>r.id),regions.map(r=>r[0]));
  assert.deepEqual(rows.map(r=>r.tourWaypoints),[8,0,0]);
  assert.equal(rows[0].terrain,'rolling');
  assert(!Object.hasOwn(rows[1],'terrain'));
  assert(!Object.hasOwn(rows[2],'terrain')); // valid format, wrong geographic region
  rmSync(join(other,'stream.json'));
  writeFileSync(join(other,'terrain.json'),JSON.stringify({latitude:37.82,longitude:-122.46,zoom:0,spacing:450,region:'sf-bay',tiles:[{x:0,y:0}]}));
  assert.equal(JSON.parse(run('--flight-hub-inventory',root).stdout)[2].terrain,'fixed');
  const dateLine=join(root,'date-line');
  mkdirSync(join(dateLine,'tiles','0'),{recursive:true});
  writeFileSync(join(dateLine,'tiles','0','0-0.rgb'),tile);
  writeFileSync(join(dateLine,'stream.json'),JSON.stringify({latitude:0,longitude:179.95,zoom:0,spacing:450}));
  const crossing=run('--check-terrain-start',dateLine,'0,-179.95');
  assert.equal(crossing.status,0,crossing.stderr);
  const exportCode=run('--make-flight-place','0,-179.95000');
  assert.equal(exportCode.status,0,exportCode.stderr);
  assert.equal(run('--make-flight-place','0.015625,-0.015625').stdout.trim(),'tf:version=1;lat=0.01563;lon=-0.01563');
  assert.equal(exportCode.stdout.trim(),'tf:version=1;lat=0;lon=-179.95');
  assert.equal(run('--check-flight-place',dateLine,exportCode.stdout.trim()).stdout,crossing.stdout);
  for(const input of ['tf:version=1;lat=0;lon=-179.95',
                      'https://example.invalid/?flight=tf%3Aversion%3D1%3Blat%3D0%3Blon%3D-179.95',
                      '?flight=tf:version=1;lat=0;lon=-179.95 #Tailfin']) {
    const out=run('--check-flight-place',dateLine,input);
    assert.equal(out.status,0,out.stderr);
    assert.equal(out.stdout,crossing.stdout);
  }
  for(const input of ['tf:version=1;lat=0;lon=-179.95;shot=6',
                      'tf:version=1;lat=0;lon=0;lat=1','tf:version=1;landmark=matterhorn',
                      'tf:version=2;lat=0;lon=0','tf:version=1;lat=86;lon=0',
                      '?flight=tf:version=1;lat=0;lon=0&flight=tf:version=1;lat=0;lon=0']) {
    assert.equal(run('--check-flight-place',dateLine,input).status,1,input);
  }
  const projected=Number(crossing.stdout.match(/start at ([^,]+),/)?.[1]);
  assert(Math.abs(projected-40075016.68557849*0.1/360)<1e-7);
  assert.match(crossing.stdout,/2000.0 m; 1 tiles/);
  for(const invalid of ['90,0','nan,0','0,181','0,','0,1,2']) {
    const rejected=run('--check-terrain-start',dateLine,invalid);
    assert.equal(rejected.status,1,rejected.stderr);
  }
  rmSync(join(dateLine,'tiles','0','0-0.rgb'));
  assert.equal(run('--check-terrain-start',dateLine,'0,-179.95').status,1);
  const plan=run('--plan-terrain-start',dateLine,'0,-179.95');
  assert.equal(plan.status,0,plan.stderr);
  assert.equal(plan.stdout,'tiles/0/0-0.rgb\n');
  writeFileSync(join(dateLine,'stream.json'),JSON.stringify({latitude:0,longitude:179.95,zoom:5,spacing:450}));
  const seamPlan=run('--plan-terrain-start',dateLine,'0,-179.95');
  assert.equal(seamPlan.status,0,seamPlan.stderr);
  assert.deepEqual(seamPlan.stdout.trim().split('\n'),['tiles/5/31-15.rgb','tiles/5/0-15.rgb','tiles/5/31-16.rgb','tiles/5/0-16.rgb']);
  console.log('Antimeridian start matches wrapped Mercator distance; five bad coordinates and missing terrain rejected.');
  console.log('6 named local destinations loaded through fixed/rolling preflight; 5 invalid inputs rejected.');
} finally {
  rmSync(root,{force:true,recursive:true});
}
