import {beforeExactDryOpening} from './strict-dry-opening-photo-snapshot-source.mjs';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
const pin='3f8400c31c6bef27f297b3276d440379de8e691c';
const from=(folder,name)=>`native/Sources/Tailfin${folder}/${name}.swift`;
const read=(folder,name)=>readFileSync(from(folder,name),'utf8');
const old=(folder,name)=>execFileSync('git',['show',pin+':'+from(folder,name)],{encoding:'utf8'});
function section(s,a,b) {
 const first=s.indexOf(a),last=s.indexOf(b,first+a.length);
 assert(first>=0&&last>first,[a,b].join(' | '));return s.slice(first,last);
}
const metal=read('Metal','main'),host=old('Metal','main'),stream=read('Core','SurfaceStream'),
 input=read('Metal','LocalSurfaceInput'),tier=read('Metal','StrictDryOpeningPhoto');
const packing=read('Metal','PairedPhotographyFootprint');
for(const n of ['StrictOfflineDryMaterial','StrictDryPhotoFootprint','TerrainImageTapsMetal','CloudGraphInputs',
 'CloudScenePipeline','SceneryCapture','CloudRawMetal','CloudTemporalMetal'])assert.equal(read('Metal',n),old('Metal',n));
for(const n of ['TerrainStream','EarthTerrain','GroundMesh'])assert.equal(read('Core',n),old('Core',n));
assert.equal(section(stream,'    private static let linear','public enum SurfaceDetail'),
 section(old('Core','SurfaceStream'),'    private static let linear','public enum SurfaceDetail'));
assert.equal(section(stream,'    private func keys','    public func request'),
 section(old('Core','SurfaceStream'),'    private func keys','    public func request'));
assert.equal(section(input,'    private static func readTile','    private static func read(_'),
 section(old('Metal','LocalSurfaceInput'),'    private static func readTile','    private static func read(_'));
assert.equal(section(input,'        let stream=try SurfaceStream','        return Self(anchor:anchor,stream:stream'),
 section(old('Metal','LocalSurfaceInput'),'        let stream=try SurfaceStream','        return Self(anchor:anchor,stream:stream'));
assert.equal(packing.slice(packing.indexOf('        while let last=')),old('Metal','PairedPhotographyFootprint').slice(
 old('Metal','PairedPhotographyFootprint').indexOf('        while let last=')));

const beforeShader=section(host,'    private static let renderBody = """','private final class FlightView: MTKView');
const realShader=section(metal,'    private static let renderBody = """','private final class FlightView: MTKView');
const areaPrefix='        #ifdef TAILFIN_STRICT_DRY_OPENING_PHOTO\n'
 +'        const float2 openingPhotoUV=(s.world.xz-p.grid.xy)/(p.grid.z*(p.grid.w-1.f));\n'
 +'        const TerrainImageTaps dryTap=terrainAtlasTaps(openingPhotoUV,320.f,strictDryPhoto);\n'
 +'        #else\n';
const areaSuffix='        #endif\n        #endif\n        const float dryDistance=';
function withoutArea(s){
 assert.equal(s.split(areaPrefix).length,2);assert.equal(s.split(areaSuffix).length,2);
 return s.replace(areaPrefix,'').replace(areaSuffix,'        #endif\n        const float dryDistance=');
}
assert.equal(withoutArea(realShader),beforeShader);
assert.equal(section(metal,'                let dryPhotograph=','                let openingPhoto:'),
 section(host,'                let dryPhotograph=','                func bindDry('));
assert.equal(section(metal,'                    if let dryPhotograph,let photoOption {','                var cloudBound=false'),
 section(host,'                    if let dryPhotograph,let photoOption {','                var cloudBound=false'));
assert.equal(section(metal,'                var cloudBound=false','                if cloudBound,let basis='),
 section(host,'                var cloudBound=false','                if cloudBound,let basis='));
assert.equal(section(metal,'                if cloudBound,let basis=','            if let pairedPhoto {'),
 section(host,'                if cloudBound,let basis=','            if let pairedPhoto {'));
assert.equal(section(metal,'                if strictDryPhotograph != nil','                if strictDryOpeningPhoto != nil'),
 section(host,'                if strictDryPhotograph != nil','                if sceneryOuter != nil'));
assert.match(metal,/if let openingPhoto,let photoOption,let options=strictDryOpeningPSOs \{[\s\S]+?if let area \{\s*encoder.setRenderPipelineState\(area\)\s*encoder.setFragmentTexture\(openingPhoto,index:StrictDryPhotoFootprint.textureSlot\)\s*return\s*\}/);
for (const [node,area] of [['strictDryPhotoPSO','base'],['strictDryPhotoAerialPSO','aerial'],
 ['strictDryPhotoCloudPSO','cloud'],['strictDryPhotoCloudAerialPSO','cloudAerial']]){
 assert(metal.includes('photoOption === '+node+' {area=options.'+area+'}'));
}
assert.match(metal,/if let baseline,\(strictDryPhotoAerialPSO==nil \|\| aerial != nil\),\s*\(strictDryPhotoCloudPSO==nil \|\| cloud != nil\),\(strictDryPhotoCloudAerialPSO==nil \|\| both != nil\)/);
assert.match(metal,/else \{strictOpeningPhoto=nil\}[\s\S]*?strictOpeningRGB=nil\s*let view = try FlightView/);
assert.match(metal,/grid:uniform.grid,samples:samples,mask:dry.mask,device:device,reset:resetGeneration,\s*rebased:pairedRolling != nil \|\| cloudOrigin != .zero,transitioning:blend != nil \|\| oldSurface != nil/);
assert.match(input,/admitsOpeningRGB:!allowCascade && parent==nil && m.offlineAlternates != true &&\s*m.vectorSurfaceZoom==nil && m.waterCoverageZoom==nil/);
assert.match(stream,/retainOpeningRGB && generation==0 && current==nil && cache.isEmpty &&\s*detail==nil && snap==nil && overlay==nil && budgetFallbacks.isEmpty/);
assert.match(stream,/retainOpeningRGB:retain\)\s*try check\(ticket\)\s*current=made.surface\s*return Result\(surface:made.surface/);
assert.match(tier,/StrictDryPhotoFootprint.whollyObserved\(dry.mask\),\s*let actual=StrictOfflineDryMaterial.Pair\(anchor:anchor,snapshot:snapshot\),actual==dry.pair,/);
assert.match(tier,/source === surface.color,heights === surface.heights,heights === samples,self.mask === mask/);
assert.match(tier,/self==current && reset==0 && !rebased && !transitioning/);
assert.match(tier,/image !== source,image !== mask,image.pixelFormat == .rgba8Unorm_srgb/);
assert.match(tier,/let allocation=gpu.heapTextureSizeAndAlign\(descriptor:descriptor\).size\s*guard \(546_120\.\.\.1_048_576\).contains\(allocation\),[\s\S]+?\(546_120\.\.\.1_048_576\).contains\(texture.allocatedSize\)/);
const creation=section(stream,'    public struct OpeningRGB','    public enum Issue');
assert(!/source\(|\.get\(|readTile|FileHandle|TileDiskCache|await|transport/.test(creation));
for (const [a,b] of [
 ['openingPhotoUV,320.f','openingPhotoUV,321.f'],
 ['#ifdef TAILFIN_STRICT_DRY_OPENING_PHOTO','#ifdef TAILFIN_NONSTRICT_PHOTO'],
 ['TAILFIN_ALPINE_PHOTO','TAILFIN_OTHER_PHOTO']
])assert.throws(()=>assert.equal(withoutArea(realShader.replace(a,b)),beforeShader));

for(const [name,live,prior,pairs] of [
 ['main',metal,host,[
  ['openingPhotoUV,320.f','openingPhotoUV,321.f'],
  ['grid:uniform.grid,samples:samples,mask:dry.mask','grid:uniform.grid,samples:samples,mask:dummy'],
  ['rebased:pairedRolling != nil || cloudOrigin != .zero','rebased:false'],
  ['return\n                        }\n                    }\n                    if let dryPhotograph',
   'return\n                        }\n                    }\n                    if let unrelatedPhotograph'],
  ['    private var elapsed = 0.0','    private var elapsed = 1.0'],
 ]],
 ['PairedPhotographyFootprint',packing,old('Metal','PairedPhotographyFootprint'),[
  ['result.count==9','result.count==8'],['t<halfCodes[mid]','t<=halfCodes[mid]'],
 ]],
]){
 assert.equal(beforeExactDryOpening(live,name),prior);
 for(const [a,b] of pairs){
  assert(live.includes(a));assert.throws(()=>assert.equal(beforeExactDryOpening(live.replace(a,b),name),prior));
 }
}
const side=320,delta=768.3250101681;
function axis(lo,width,n=side) {
 const hi=lo+width,start=lo+width/(2*n),last=hi-width/(2*n),m=1e-5;
 return {safe:Math.floor(start-m)-.5>lo+m&&Math.ceil(last+m)+.5<hi-m,
         tiles:Math.floor(Math.ceil(hi)/256)-Math.floor(Math.floor(lo)/256)+1};
}
const axes=Array.from({length:1024},(_,i)=>axis(256*60+(i+.5)/4,delta));
let good=0,covered=0;
for(const x of axes)for(const y of axes){
 if(x.tiles*y.tiles<=24){covered++;if(x.safe&&y.safe)good++;}
}
assert.deepEqual([covered,good],[1048551,262135]);
const held=[83355.8110664715,125084.46508965186];
assert(held.map(x=>axis(x,delta)).every(x=>x.tiles===4&&x.safe));
assert(!axis(15360.125,delta).safe);
assert(axis(15360.375,delta).safe);
assert(!axis(15360.5000001,1024,1024).safe);
for(let i=0;i<1024;i++)assert(axis(256*60+i/4,1024,1024).tiles>=5);

let texels=side,axesTaps=0,bytes=0;
const mips=[];
while(true){
 bytes+=texels*texels*4;mips.push(texels);if(texels===1)break;
 const child=texels>>1;
 for(let j=0;j<child;j++){
  const t=(j+.5)/child*texels-.5;
  assert(Math.floor(t)>=0&&Math.ceil(t)<texels);axesTaps++;
 }
 texels=child;
}
assert.deepEqual(mips,[320,160,80,40,20,10,5,2,1]);
assert.equal(bytes,546120);
const floating=(origin,spacing,count)=>{
 const f=Math.fround,span=spacing*(count-1),packed=f(f(spacing)*(count-1));
 return (Math.abs(f(origin)-origin)+Math.abs(packed-span)+4*2**-23*packed)/span;
};
let grids=0,maxGridError=0;
for(const n of [129,257])for(let i=0;i<65536;i++){
 const s=20+i/65535*980,origin=-s*(n-1)*.5,error=floating(origin,s,n);
 assert(error<1/4096);maxGridError=Math.max(maxGridError,error);grids++;
}
assert(floating(2**24+.9,20,129)>1/4096);
const attested=new Uint8Array(1024*1024*2);
for(let i=1;i<attested.length;i+=2)attested[i]=255;
const allDry=m=>m.length===attested.length && m.every((x,i)=>x===(i%2?255:0));
assert(allDry(attested));
for(const i of [0,1,2046,2047,1024*1024,attested.length-2,attested.length-1]){
 const mutated=attested.slice();mutated[i]=i%2?0:1;assert(!allDry(mutated));
}
console.log(JSON.stringify({exactBaselineShaderRestored:true,rawReaderUnchanged:true,phasePairs:axes.length**2,
 supportedPhasePairs:good,ordinaryTilePlans:covered,newReads:0,extraDisk:0,packedMipBytes:bytes,boundedPayloadBytes:24*256*256*3+bytes+1048576,axisMipTaps:axesTaps,
 grids,maxGridError,edgeAndWetUnknownControls:true,sourceAndIndependentModelOnly:true,rendered:false}));

const ownFixture=process.argv.indexOf('--fixture');
if(ownFixture!==-1){
 const path=process.argv[ownFixture+1];assert(path);
 const result=JSON.parse(execFileSync(path,{encoding:'utf8',timeout:25000}));
 assert.deepEqual([result.reads,result.extraReads,result.mipBytes,result.maskRefusals,result.identityRefusals,result.rendered],
                  [32,0,546120,7,11,false]);
 assert.equal(result.mipSHA256.length,9);
 assert(result.mipSHA256.every(hash=>/^[a-f0-9]{64}$/.test(hash)));
 console.log(JSON.stringify(result));
}
