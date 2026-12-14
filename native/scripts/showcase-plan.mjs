// Run the native director through the CLI and compare against upstream's actual CDP event generator.
import assert from 'node:assert/strict';
import { readFileSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { execFileSync, spawnSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { parsePlan } from '../../scripts/record-showcase/plan.mjs';
import { compilePlanTracks } from '../../scripts/record-showcase/profiles.mjs';
import { applyFrameDirector } from '../../scripts/record-showcase/browser-recorder.mjs';

const bin='native/.build/debug/TailfinMetal';
let frames=0;
for (const name of ['lofoten','yellowstone','manhattan']) {
  const file=`examples/${name}.json`;
  const plan=parsePlan(JSON.parse(readFileSync(file,'utf8')));
  for(const requested of [1,23.976,60,144]) {
    const result=JSON.parse(execFileSync(bin,['--showcase-plan',file,String(requested)],{maxBuffer:16_000_000}));
    const fps=Math.max(15,Math.min(120,Math.round(requested)));
    const tracks=compilePlanTracks(plan,fps);
    assert.equal(result.fps,fps);
    assert.equal(result.initialShot,plan.initialShot);
    assert.equal(result.frames.length,tracks.totalFrames);
    for(const actual of result.frames) {
      const expected=[];
      await applyFrameDirector({
        eval:async()=>{},
        send:async (_type,event)=>{const kind={mousePressed:'down',mouseMoved:'move',mouseReleased:'up',mouseWheel:'wheel'}[event.type];
          expected.push({kind,x:kind==='wheel'?event.deltaX:event.x,y:kind==='wheel'?event.deltaY:event.y});
        }
      },{frame:actual.index,...tracks,centerX:0,centerY:0});
      assert.equal(actual.time,actual.index/fps);
      assert.equal(actual.dt,1/fps);
      assert.deepEqual(actual.pointer.map(p=>[p.kind,p.x,p.y]),expected.map(p=>[p.kind,p.x,p.y]));
      assert.deepEqual(actual.cues,tracks.instantByFrame.get(actual.index)??[]);
      assert.equal(actual.cut,actual.index===0);
      assert.equal(actual.spanMeters,actual.index===0?plan.cues.find(c=>c.spanMeters!==undefined).spanMeters:undefined);
      frames++;
    }
  }
}
const directory=mkdtempSync(join(tmpdir(),'tailfin-showcase-'));
try {
  const file=join(directory,'plan.json');
  for(const bad of [{duration:0},{initialShot:8},{cues:[{at:0}]},{cues:[{shot:1,args:[]}]},
     {cues:[{call:'overfly',args:['site',5]}]},{typo:1},{cues:[{call:'setWeather',args:[true]}]},
     {duration:300}]) {
    writeFileSync(file,JSON.stringify(bad));
    assert.equal(spawnSync(bin,['--showcase-plan',file,'120']).status,1);
  }
} finally {rmSync(directory,{recursive:true,force:true});}
console.log(`Showcase director: ${frames} exact source frames, 3 real plans, 8 rejected inputs.`);
