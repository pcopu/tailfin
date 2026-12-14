import assert from 'node:assert/strict';
import { readFileSync,mkdtempSync,mkdirSync,writeFileSync,rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const repo=fileURLToPath(new URL('../..',import.meta.url));
const run=(...args)=>spawnSync('swift',['run','--package-path','native','TailfinMetal',...args],
  {cwd:repo,encoding:'utf8'});
// This is deliberately read from the pinned original; a changed example must not
// silently become a new acceptance case.
const example=readFileSync(join(repo,'docs/sharing.md'),'utf8').match(/^tf:version=1;lat=67\.98178;.*$/m)?.[0];
assert(example,'the original Lofoten fixture is missing');
const root=mkdtempSync(join(tmpdir(),'tailfin-lofoten-'));
try {
  mkdirSync(join(root,'tiles','0'),{recursive:true});
  const tile=Buffer.alloc(256*256*3);
  for(let i=0;i<tile.length;i+=3){tile[i]=135;tile[i+1]=208;}
  writeFileSync(join(root,'tiles','0','0-0.rgb'),tile);
  writeFileSync(join(root,'stream.json'),JSON.stringify({
    latitude:67.98178,longitude:12.90236,zoom:0,spacing:450,
  }));
  const accepted=run('--check-framed-flyby',root,example);
  assert.equal(accepted.status,0,accepted.stderr);
  const report=JSON.parse(accepted.stdout);
  assert.equal(report.canonicalCode,example);
  assert.equal(report.liveShareCode,example+';elev=2000');
  assert.deepEqual(report.position,[0,6000,0]);
  assert.equal(report.yaw,-Math.PI);
  assert.deepEqual({
    ...report.frame,view:{...report.frame.view,target:{...report.frame.view.target}},
  },{
    lat:67.98178,lon:12.90236,altM:6000,headingDeg:180,aircraft:'a350-1000',shotId:7,
    weather:'golden-cumulus',cloudCoverage:.51,sunElevation:14,sunAzimuth:238,
    view:{yaw:0,pitch:0,zoom:1,target:{x:7770.6,z:5479,fov:32}},
  });
  for(const [i,value] of [7770.6,2000,5479].entries()) assert(Math.abs(report.subjectPosition[i]-value)<1e-7);
  const link=run('--check-framed-flyby',root,'https://example.invalid/?flight='+encodeURIComponent(example));
  assert.equal(link.status,0,link.stderr); assert.deepEqual(JSON.parse(link.stdout),report);
  for(const bad of [example.replace(';yaw=0',''),example.replace(';shot=7',';shot=1'),example.replace(';sunEl=14',';sunEl=90'),
                     example.replace(';weather=golden-cumulus',';weather=not-real'),
                     example.replace(';targetX=7770.6',';targetX=300000'),example+';alt=6000']) {
    assert.equal(run('--check-framed-flyby',root,bad).status,1,bad);
  }
  console.log('Pinned Lofoten A350 frame and URL import, exact code re-export and fixed target pose pass; six invalid frames rejected.');
} finally {rmSync(root,{recursive:true,force:true});}
