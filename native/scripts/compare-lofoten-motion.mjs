// The pinned author's camera track on a locked Golden Cumulus scene.
// Report clock/camera/scope evidence. Never render or infer parity from it.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync,readFileSync,realpathSync,rmSync,statSync,existsSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {isAbsolute, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = fileURLToPath(new URL('../..', import.meta.url));
const pin = '522c6550e0181cd64bef41434d4a724f6037a105';
const drawable = [2000, 1300], fps = 60, total = 180, anchors = [0, 59, 119, 179];
const sha = value => createHash('sha256').update(value).digest('hex');
const sha256 = x => typeof x === 'string' && /^[0-9a-f]{64}$/.test(x);
const read = path => execFileSync('git', ['show', pin+':'+path], {cwd:root,encoding:'utf8'});
const planPath = join(root, 'examples/lofoten.json');
const shot = read('examples/lofoten.json');
assert.equal(sha(shot), '5377ef7d962592d2a7f9d085cd959d541b643dc3e90ef50036539700483cd5f4');
assert.equal(readFileSync(planPath,'utf8'), shot, 'Use the exact stock cue artifact');
const plan = JSON.parse(shot);
assert.deepEqual(plan.cues.at(-1), {at:0,duration:3,orbit:[82,-30],zoom:-80});
const sourceTracks = read('scripts/record-showcase/profiles.mjs');
const sourceDirector = read('scripts/record-showcase/browser-recorder.mjs');
const compile = new Function(sourceTracks.slice(sourceTracks.indexOf('export function compilePlanTracks'))
  .replace('export ', '')+'\nreturn compilePlanTracks;')();
const apply = new Function('serializeArg',sourceDirector.slice(sourceDirector.indexOf('export async function applyFrameDirector('))
  .replace('export ', '')+'\nreturn applyFrameDirector;')(JSON.stringify);
const tracks = compile(plan, fps);
assert.equal(tracks.totalFrames, total);
const heightSHA256 = '3c1bc0d3b14ba4e92328cd8d6da620382dbc9a0a9b93d3b1dea2f611de5574f3';
const rgbaSHA256 = '411348b978c945674fd68d236e3bbe1f23c3c3250fdae6ca80acbb1817e028ff';
const LOCAL_GRID = {grid:257,spacing:85.9375,origin:[-11000,-11000],heightSHA256,rgbaSHA256};
const gridSHA256 = sha(JSON.stringify(LOCAL_GRID));
const initialWind = [205440.9598012898, -78443.65166966675];
const hero = [205428.9598012898, -78435.25166966675];
const target = [7770.6,5.614099382032785,5479];
const start = [0,6000,0];
const originalModel = '0314ca0e05ff09e4df49ded6c4c5fcbd8d6b47ac261045d0da5c70f1e4a6c815';
const decoded = new Set([
  '6239395d877011d11c5b4d6af366d0cce9bf1574ae3e8ac1a113d1c73c7fbbd9',
  '7b2da0de788399dbd32fffc9e3521b4b798ae60a4bef56b2607888097f96b9c4',
]);
const clamp = (x,a,b) => Math.max(a, Math.min(b,x));
const dist = (a,b) => Math.hypot(...a.map((v,i)=>v-b[i]));
const dot = (a,b) => a.reduce((n,v,i)=>n+v*b[i],0);
const vector = (value,n) => Array.isArray(value) && value.length===n && value.every(Number.isFinite);

async function schedule() {
  let yaw=0,pitch=0,zoom=1,prior=null;
  const rows=[];
  for (let index=0; index<total; index++) {
    const pointer=[];
    await apply({eval:async()=>{},send:async(_,event)=>{
      const k={mousePressed:'down',mouseMoved:'move',mouseReleased:'up',mouseWheel:'wheel'}[event.type];
      assert(k);
      pointer.push({kind:k,x:k==='wheel'?event.deltaX:event.x,y:k==='wheel'?event.deltaY:event.y});
    }},{frame:index,...tracks,centerX:0,centerY:0});
    for (const {kind,x,y} of pointer) {
      if (kind==='move' && prior) {
        yaw=clamp(yaw+(x-prior[0])*.00165,-.52,.955);
        pitch=clamp(pitch-(y-prior[1])*.0023,-.3,.99);
      }
      if (kind==='move'||kind==='down') prior=[x,y];
      if (kind==='up') prior=null;
      if (kind==='wheel') zoom=clamp(zoom*Math.exp(y*.0011),3.5/32,57/32);
    }
    const time=(index+1)/fps;
    rows.push({index,time,pointer,orbit:[yaw,pitch,zoom],fov:32*zoom,
               wind:[initialWind[0]+20*time,initialWind[1]-14*time]});
  }
  assert(dist(rows.at(-1).orbit,[82*.00165,30*.0023,Math.exp(-80*.0011)]) < 1e-12);
  return rows;
}

const verifyVector = (value, target, eps, field) => {
  assert(vector(value,target.length) && dist(value,target)<eps,field);
};

function projection(row, expected) {
  const [f,u]=[row.forward,row.up];
  assert(Math.abs(Math.hypot(...f)-1)<1e-4 && Math.abs(Math.hypot(...u)-1)<1e-4 && Math.abs(dot(f,u))<1e-4,
    'Camera basis is not normalized and orthogonal');
  const r=[f[1]*u[2]-f[2]*u[1],f[2]*u[0]-f[0]*u[2],f[0]*u[1]-f[1]*u[0]];
  const t= Math.tan(row.fov*Math.PI/360);
  for (const [p,kx,ky] of [[start,1,1],
    [[target[0],target[1]-(target[0]**2+target[2]**2)/12742000,target[2]],-.61,-.58]]) {
    const v=p.map((val,i)=>val-row.eye[i]), depth=dot(v,f);
    assert(depth>0,'Subject is behind the camera');
    const px=dot(v,r)/(depth*t*drawable[0]/drawable[1]);
    const py=dot(v,u)/(depth*t);
    // 2000x1300 is beyond the stock smoothstep's 1.45 upper edge.
    const x=clamp(-.435+expected.orbit[0],-.52,.52)*kx;
    const y=clamp(-.23+expected.orbit[1],-.53,.53)*ky;
    assert(Math.hypot((x-px)*1000,(y-py)*650)<1, 'Camera composition moved from source projection');
  }
}

function windowTrace(trace, rows, renderer) {
  assert.equal(trace.version,2);
  assert.match(trace.takeID,/^[a-zA-Z0-9-]{8,64}$/);
  assert.equal(trace.renderer,renderer);
  assert.deepEqual(trace.drawable,drawable);
  assert.deepEqual(trace.hdrScene,drawable);
  assert.equal(trace.quality,'high');
  assert.equal(trace.fps,fps);
  assert.equal(trace.flightHeld,true);
  assert.equal(trace.constantGrid,true);
  assert.equal(trace.hardwareAttested,true);
  assert.equal(trace.displayEncoding,'sRGB');
  assert.equal(trace.elapsedAtStart,0);
  assert.equal(trace.zeroDeltaWarmupDraws,8);
  assert.equal(trace.cacheFallback,false);
  assert.equal(trace.weather,'golden-cumulus');
  assert.equal(trace.coverage,.51);
  assert.deepEqual(trace.sun,[14,238]);
  assert.deepEqual(trace.terrain,LOCAL_GRID);
  assert.match(trace.revision,/^[a-f0-9]{40}$/);
  assert(renderer==='WebGPU' ? trace.revision===pin && trace.rawModelSHA256===originalModel : decoded.has(trace.rawModelSHA256));
  assert.equal(trace.frames.length,total,'Incomplete render window');
  for (const [i, row] of trace.frames.entries()) {
    const expected=rows[i];
    assert.equal(row.index,i,'Out-of-order or skipped tick');
    assert(Math.abs(row.time-expected.time)<1e-7,'Wrong post-advance time');
    assert.equal(row.weatherAdvances,i+1,'Extra or missing atmosphere ticks');
    assert.equal(row.gpuCompleted,true);
    assert.equal(row.fallback,false);
    assert.equal(row.projectedMaskPoseIndex,i);
    assert(sha256(row.inputSHA256) && sha256(row.poseMaskSHA256) && sha256(row.pngSHA256));
    assert.equal(row.inputSHA256,gridSHA256,'Possibly changed paired inputs');
    assert(row.eye.length===3 && row.eye.every(Number.isFinite));
    assert(vector(row.forward,3) && vector(row.up,3));
    assert(Math.abs(row.fov-expected.fov)<1e-4,'FOV was not advanced with zoom track');
    verifyVector(row.aircraftPosition,start,1e-5,'Body moved in camera-only control');
    verifyVector(row.orbit,expected.orbit,1e-6,'Wrong authored camera orbit');
    verifyVector(row.wind,expected.wind,.02,'Wrong clamped settle or per-tick wind');
    verifyVector(row.hero,hero,.02,'Hero moved with camera rather than aircraft');
    projection(row,expected);
  }
  assert.equal(new Set(anchors.map(i=>trace.frames[i].poseMaskSHA256)).size,anchors.length,
    'Reused the still-frame geometry mask across time anchors');
}

// Admission only: require the exact shared static starting state without
// creating an album or drawing. A future timed loop starts from this state.
function admitStart(metal,world,nativeModel,originalGLB) {
  assert(statSync(nativeModel).size<=16_000_000 && statSync(originalGLB).size<=16_000_000);
  const localHash=sha(readFileSync(nativeModel)), upstreamHash=sha(readFileSync(originalGLB));
  assert(decoded.has(localHash),'Need admitted native decoded A350');
  assert.equal(upstreamHash,originalModel,'Need the exact original compressed A350');
  const code=read('docs/sharing.md').split('\n').find(line=>line.startsWith('tf:version=1;lat=67.98178;'));
  assert(code,'Missing pinned frozen scene code');
  const dir=mkdtempSync(join(tmpdir(),'tailfin-motion-admission-'));
  const album=join(dir,'unwritten');
  const args=['--framed-flyby',code,'--world-surface',world,'--airframe',nativeModel,
    '--airframe-rig','enabled','--airframe-optics','experimental','--renderer','experimental-hdr',
    '--capture-framed-once','enabled','--album',album,
    '--ocean-surface','experimental','--cloud-phase','original-flyby',
    '--output-transform','original-browser','--capture-drawable','2000x1300',
    '--source-bloom','original-browser','--airbus-exterior-optics','experimental',
    '--airbus-self-shadow','experimental'];
  try {
    const r=JSON.parse(execFileSync(metal,['--check-framed-capture',...args],{encoding:'utf8'}));
    assert(!existsSync(album),'Read-only preflight created an album');
    assert.equal(r.rendered,false);
    assert.equal(r.airframeSHA256,localHash);
    assert.equal(r.bindings,13);
    assert.equal(r.ocean,true);
    assert.equal(r.classifiedWater,true);
    assert.equal(r.proceduralOceanSegments,undefined);
    assert.equal(r.paint,undefined);
    assert.equal(r.outputTransform,'original-browser');
    assert.equal(r.sourceBloom,true);
    assert.equal(r.airbusExteriorOptics,true);
    assert.equal(r.airbusSelfShadow,true);
    assert.deepEqual(r.requestedDrawable,{width:2000,height:1300,quality:'high'});
    assert.equal(r.surface.heightSHA256,heightSHA256);
    assert.equal(r.surface.rgbaSHA256,rgbaSHA256);
    assert.equal(r.flyby.canonicalCode,code);
    verifyVector(r.flyby.position,start,1e-6,'Unexpected preflight aircraft position');
    verifyVector(r.flyby.subjectPosition,target,1e-6,'Unexpected preflight target');
    verifyVector(r.cloudPhase.wind,initialWind,1e-5,'Unexpected settled wind');
    verifyVector(r.cloudPhase.hero,hero,1e-5,'Unexpected settled hero');
    return {rendered:false,nativeModelSHA256:localHash,originalModelSHA256:upstreamHash,
            actualDryFramedReport:r};
  } finally {
    // No cleanup beyond the helper's own isolated temporary directory.
    rmSync(dir,{recursive:true,force:true});
  }
}

function pngBytes(folder,file,expectedSHA) {
  const image=evidence(folder,file,24_000_000);
  assert.equal(image.toString('hex',0,16),'89504e470d0a1a0a0000000d49484452','Need original PNG');
  assert.deepEqual([image.readUInt32BE(16),image.readUInt32BE(20)],drawable);
  assert.equal(image[24],8);
  assert([2,6].includes(image[25]),'Need truecolor PNG');
  assert.equal(image.subarray(-12).toString('hex'),'0000000049454e44ae426082','Truncated PNG');
  assert.equal(sha(image),expectedSHA,'PNG bytes do not match the actual completed-draw trace');
}

function anchorReceipt(folder,row,trace) {
  const bytes=evidence(folder,row.anchorReceipt,65536);
  assert.equal(sha(bytes),row.anchorReceiptSHA256);
  const r=JSON.parse(bytes);
  const metal=trace.renderer==='Metal';
  assert.equal(r.renderer,metal?'experimental-hdr':'WebGPU');
  assert.equal(r.gpuCompleted,true);
  assert.equal(metal?r.sha256:r.pngSHA256,row.pngSHA256);
  assert.equal(metal?r.airframeSHA256:r.rawModelSHA256,trace.rawModelSHA256);
  assert.equal(metal?r.surface.heightSHA256:r.heightSHA256,heightSHA256);
  assert.equal(metal?r.surface.rgbaSHA256:r.rgbaSHA256,rgbaSHA256);
  if (metal) {
    assert.equal(r.fallback,false);
    assert.equal(r.blending,false);
    assert.equal(r.cockpit,false);
    assert.equal(r.airframeDraws,81);
    assert.equal(r.paint,undefined);
    assert.equal(r.proceduralOceanSegments,undefined);
    assert.equal(r.cloudField,'original');
    assert.equal(r.ocean,true);
    assert.equal(r.classifiedWater,true);
    assert.equal(r.outputTransfer.transform,'original-browser');
    assert.equal(r.airbusExterior.environmentReady,true);
    assert(r.airbusExterior.shadedDraws>0 && r.airbusExterior.clearcoatedDraws>0);
    assert.equal(r.airbusSelfShadow.scope,'a350-exterior-self');
    assert(r.airbusSelfShadow.casterDraws>0);
    assert.deepEqual(r.bloomMipSizes,[[1000,650],[500,325],[250,162],[125,81],[62,40]]);
    verifyVector(r.cloudPhase.wind,initialWind,1e-5,'Native anchor did not start at the pinned phase');
    assert.deepEqual([r.width,r.height],drawable);
    const {drawableWidth,drawableHeight,sceneWidth,sceneHeight,depthWidth,depthHeight,quality,metalDevice}=r.raster;
    assert.deepEqual([drawableWidth,drawableHeight,sceneWidth,sceneHeight,depthWidth,depthHeight],[...drawable,...drawable,...drawable]);
    assert.equal(quality,'high');
    assert(typeof metalDevice==='string' && metalDevice.length>0);
  } else {
    assert.equal(r.pinnedOriginal,pin);
    assert.equal(r.stockProviderCoverage,false);
    assert.equal(r.finiteLocalGrid,true);
    assert.equal(r.paint,'authored-no-repaint');
    assert.deepEqual(r.rasterDimensions,drawable);
    verifyVector(r.restoredWindOffset,row.wind,1e-5,'Original GPU state has stale weather');
    verifyVector(r.restoredHeroCenter,row.hero,1e-5,'Original GPU state has stale hero');
    assert(Math.abs(r.elapsedSeconds-row.time)<1e-7,'Original GPU state is from a different frame');
    assert(Math.abs(r.effectiveCloudCoverage-.7092)<1e-6,'Unexpected effective cloud coverage');
  }
  // Must be emitted with the actual PNG, not inferred from a sidecar
  // template or a timestamp. Current one-shot receipts lack this record.
  const m=r.motion;
  assert.equal(m.takeID,trace.takeID);
  assert.equal(m.index,row.index);
  assert.equal(m.time,row.time);
  assert.equal(m.weatherAdvances,row.weatherAdvances);
  assert.equal(m.inputSHA256,row.inputSHA256);
  assert.equal(m.poseMaskSHA256,row.poseMaskSHA256);
  assert.equal(m.fallback,false);
  assert.deepEqual(m.hdrScene,drawable);
  assert.equal(m.displayEncoding,'sRGB');
  for (const k of ['eye','forward','up']) verifyVector(r[k],row[k],1e-6,'Anchor pose does not match completed draw');
  verifyVector(m.wind,row.wind,1e-6,'Anchor weather has stale phase');
  verifyVector(m.hero,row.hero,1e-6,'Anchor hero differs from trace');
  assert(Math.abs(r.fov-row.fov)<1e-6,'Anchor lens differs from trace');
}

function evidence(folder, file, cap) {
  assert(typeof file==='string'&&!isAbsolute(file));
  const path=join(folder,file);
  assert(path.startsWith(folder+'/') && realpathSync(path)===path,'Evidence must stay local, no links');
  const p=statSync(path);
  assert(p.isFile()&&p.size>0&&p.size<=cap,'Unexpected evidence format or length');
  return readFileSync(path);
}

const [mode, ...args]=process.argv.slice(2);
const rows=await schedule();
if (mode==='plan' && [2,4].includes(args.length)) {
  const [metal,world]=args.map(path=>realpathSync(path));
  const result=JSON.parse(execFileSync(metal,['--showcase-plan',planPath,String(fps)],{encoding:'utf8'}));
  assert.equal(result.frames.length,total);
  for (const [i,row] of result.frames.entries()) {
    assert.equal(row.index,i);
    assert.equal(row.time,i/fps);
    assert.equal(row.dt,1/fps);
    assert.deepEqual(row.pointer,rows[i].pointer);
  }
  const terrain=JSON.parse(execFileSync(metal,['--check-world-detail',world,'67.98178,12.90236'],{encoding:'utf8'}));
  assert.equal(terrain.status,'detail');
  assert.equal(terrain.surface.heightSHA256,heightSHA256);
  assert.equal(terrain.surface.rgbaSHA256,rgbaSHA256);
  const cov=JSON.parse(execFileSync(metal,['--inspect-ocean-surface',world],{encoding:'utf8'}));
  assert.deepEqual([cov.water,cov.land,cov.covered],[44823,21226,66049]);
  console.log(JSON.stringify({version:1,source:pin,cue:'camera track only; not original clear overfly',
    test:'original CDP pointer schedule vs Swift on all ticks',rendered:false,anchors,drawable,fps,
    terrain:LOCAL_GRID,gridSHA256,start,target,initialWind,hero,
    startingInputAdmission:args.length===4?admitStart(metal,world,...args.slice(2).map(f=>realpathSync(f))):'not run',
    rows},null,2));
} else if(mode==='admit' && args.length===1) {
  const manifest=realpathSync(args[0]);
  const folder=manifest.slice(0,manifest.lastIndexOf('/'));
  const spec=JSON.parse(evidence(folder,manifest.slice(folder.length+1),65536));
  assert.equal(spec.version,2);
  const raw=[];
  for (const kind of ['native','browser']) {
    const entry=spec[kind];
    assert.equal(sha(evidence(folder,entry.hardwareLog,4_000_000)),entry.hardwareLogSHA256);
    const input=evidence(folder,entry.trace,1_000_000);
    assert.equal(sha(input),entry.traceSHA256);
    const trace=JSON.parse(input);
    windowTrace(trace,rows,kind==='native'?'Metal':'WebGPU');
    const files=new Set();
    for (const row of trace.frames) {
      assert(!files.has(row.png),'Reused an image file as a separate completed draw');
      files.add(row.png);
      pngBytes(folder,row.png,row.pngSHA256);
    }
    const pngs=new Set();
    for (const i of anchors) {
      const row=trace.frames[i];
      anchorReceipt(folder,row,trace);
      pngs.add(row.pngSHA256);
      const mask=evidence(folder,row.anchorMask,2_600_000);
      assert.equal(mask.length,2_600_000);
      assert(mask.every(v=>v===0 || v===1));
      assert.equal(sha(mask),row.poseMaskSHA256);
    }
    assert.equal(pngs.size,anchors.length,'A still image was reused for motion');
    raw.push(trace.frames);
  }
  for (let i=0; i<total; i++) {
    const [n,b]=raw.map(trace=>trace[i]);
    assert.equal(n.inputSHA256,b.inputSHA256);
    assert.equal(n.poseMaskSHA256,b.poseMaskSHA256);
    verifyVector(n.eye,b.eye,.003,'Different camera positions');
    verifyVector(n.forward,b.forward,1e-5,'Different camera direction');
    verifyVector(n.up,b.up,1e-5,'Different camera rotation');
  }
  console.log(JSON.stringify({status:'scene declarations and capture sequence checked',
    anchors,total,pngFilesVerified:2*total,anchorReceiptsVerified:2*anchors.length,
    timeline:'post-advance 60Hz event cadence, not a wall-clock speed claim',visualVerdict:'not assessed; inspect both complete clips privately',performance:'not measured'}));
} else {
  console.error('Usage: node native/scripts/compare-lofoten-motion.mjs plan TAILFIN_METAL WORLD [DECODED_A350 ORIGINAL_A350] | admit MANIFEST');
  process.exit(2);
}
