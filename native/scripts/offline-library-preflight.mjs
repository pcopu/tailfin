import assert from 'node:assert/strict';
import {execFileSync,spawnSync} from 'node:child_process';
import {mkdirSync,mkdtempSync,readFileSync,readdirSync,rmSync,symlinkSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const resolver=readFileSync('native/Sources/TailfinMetal/LocalSurfaceInput.swift','utf8');
assert(/LocalSurfaceInput.resolveOpening\(launch.library.worldDirectory,position:nil\)/.test(host));
const preflight=host.slice(host.indexOf('if CommandLine.arguments.dropFirst().first=="--preflight-offline-library"'),
 host.indexOf('if CommandLine.arguments.dropFirst().first=="--check-offline-hdr-policy"'));
assert(/let pending=launch.library.report.atlas/.test(preflight));
assert(/resolvedOpeningPair:!pending,atlasChoicePending:pending/.test(preflight));
assert(!/LocalAtlas|AtlasPicker|AtlasPreferences|FlightHandling|initialAtlasLabel/.test(preflight));
assert(/LocalSurfaceInput.resolveOpening\(worldDirectory,position:geographicStart,\s*cache:tileCacheParent,atlasCoverageError:atlasFile != nil,\s*retainOpeningRGB:offlineRenderer == \.strictHDR && atlasFile==nil && framed==nil &&\s*geographicStart==nil && !pairedRebase\)/.test(host));
assert(/let input=try open\(directory,cache:cache\)\s*let point=try input.origin\(position\)\s*do \{\s*let result=try await input.initial\(position,retainOpeningRGB:retainOpeningRGB && !atlasCoverageError &&\s*cache==nil && position==nil\)\s*return Opening\(input:input,point:point,result:result\)/.test(resolver));
assert(!preflight.includes('retainOpeningRGB'));
if(process.argv.includes('--source-only')) {
 console.log(JSON.stringify({sharedNativeOpeningResolver:true,reportedFieldsAreAggregate:true,gpuChecked:false}));
} else {
 const bin=process.env.TAILFIN_METAL??'native/.build/debug/TailfinMetal';
 const root=mkdtempSync(join(tmpdir(),'tailfin-offline-opening-'));
 const world=join(root,'world'),state=join(root,'state'),config=join(world,'surface.json');
 const strict=['--offline-renderer','strict-hdr'];
 const run=(...args)=>spawnSync(bin,['--preflight-offline-library',...args],{encoding:'utf8',timeout:15000});
 const fail=(...args)=>{
  const r=run(...args);
  assert.equal(r.status,1,r.stderr);
  assert.equal(r.stdout,'');
  assert.equal(r.stderr.trim(),'Unable to resolve a complete local opening pair for the strict offline library.');
  assert(!r.stderr.includes(root));
 };
 function tile(layer,values,byteCount=256*256*3){
  const folder=join(world,layer,'0');
  mkdirSync(folder,{recursive:true});
  const bytes=Buffer.alloc(byteCount);
  for(let i=0;i<bytes.length;i++)bytes[i]=values[i%3];
  writeFileSync(join(folder,'0-0.rgb'),bytes);
 }
 try {
  mkdirSync(world);mkdirSync(state);
  const preference=join(state,'handling.json'),sentinel='not JSON; preflight must not open this preference';
  writeFileSync(preference,sentinel);
  writeFileSync(config,'{}');
  const inventory=JSON.parse(execFileSync(bin,['--check-offline-library',root,...strict],{encoding:'utf8',timeout:15000}));
  assert.equal(inventory.layoutOnly,true);assert.equal(inventory.rendered,false);
  fail(root,...strict); // Inventory is not data admission.
  writeFileSync(config,JSON.stringify({latitude:2,longitude:179.999,spacing:450,baseDEM:0,baseColor:0}));
  tile('elevation',[132,0,0]);
  fail(root,...strict); // DEM alone is not a pair.
  tile('imagery',[80,150,30],3);fail(root,...strict); // Wrong codec payload size is refused.
  tile('imagery',[80,150,30]);
  const good=run(root,...strict);
  assert.equal(good.status,0,good.stderr);
  const result=JSON.parse(good.stdout);
  const bounds=JSON.parse(execFileSync(bin,['--check-world-base',world,'2,179.999'],{encoding:'utf8',timeout:15000}));
  assert.deepEqual(result,{resolvedDefaultPair:true,resolvedOpeningPair:true,atlasChoicePending:false,
   coverage:bounds.status,demZoom:bounds.elevationZoom,
   imageryZoom:bounds.imageryZoom,columns:bounds.count,rows:bounds.count,elevationEncoding:'float32',
   imageryEncoding:'srgba8',rendered:false,gpuChecked:false,provider:false});
  assert.equal(result.coverage,'base');assert.equal(result.rows,129);
  assert(!/sha256|origin|latitude|longitude|1024|179\.999/.test(good.stdout));
  assert(!good.stdout.includes(root));
  const atlasFile=join(root,'atlas.json'),sentinelAtlas='not a catalog; only presence is relevant to this default-pair check';
  writeFileSync(atlasFile,sentinelAtlas);
  const pending=run(root,...strict);assert.equal(pending.status,0,pending.stderr);
  assert.deepEqual(JSON.parse(pending.stdout),{...result,resolvedOpeningPair:false,atlasChoicePending:true});
  assert(!pending.stdout.includes(root) && !pending.stdout.includes(sentinelAtlas));
  assert.equal(readFileSync(atlasFile,'utf8'),sentinelAtlas);rmSync(atlasFile);
  const outside=join(root,'alias');
  symlinkSync(world,outside);
  fail(outside,...strict);fail(root);fail(root,'--offline-renderer','legacy');
  rmSync(join(world,'imagery'),{recursive:true});
  fail(root,...strict);
  assert.deepEqual(readdirSync(state),['handling.json']);
  assert.equal(readFileSync(preference,'utf8'),sentinel);
  console.log(JSON.stringify({defaultOpeningMatchesNoAtlas:true,atlasChoicePendingTested:true,validPair:true,malformedManifestRefused:true,
   missingOrMalformedImageryRefused:true,redacted:true,fixtureOnly:true,gpuChecked:false,refusals:7}));
 }finally{rmSync(root,{recursive:true,force:true});}
}
