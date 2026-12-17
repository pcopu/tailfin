const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module');
const {mkdtempSync,readFileSync,writeFileSync,rmSync}=require('node:fs'),{tmpdir}=require('node:os'),{join}=require('node:path');
const pin='522c6550e0181cd64bef41434d4a724f6037a105',prior='16045fbb216ed3bf943e8a368ac197698ce395c1';
const asset='native/Sources/TailfinMetal/TerrainPackedDEMMetal.swift';
const oldMSL=execFileSync('git',['show',prior+':'+asset],{encoding:'utf8'});
const newMSL=readFileSync(asset,'utf8');
const body=text=>text.slice(text.indexOf('float4 packedDEMSample'),text.indexOf('\n    """',text.indexOf('float4 packedDEMSample')));
assert.equal(body(newMSL),body(oldMSL),'The opt-in reuses the exact existing packed receiver');
assert.match(newMSL,/fixedNormalSource=sampling[\s\S]+?TAILFIN_FIXED_MACRO_NORMALS/);
const source=execFileSync('git',['show',pin+':src/world/streaming/dem-stitcher.ts'],{encoding:'utf8'});
const ref=source.slice(source.indexOf('const HEIGHT_LUT_MIN'),source.indexOf('type DemCache'))+
  source.slice(source.indexOf('export function sweepShelfForward'));
const half=x=>{if(x===0)return 0;const a=Math.abs(x),e=Math.floor(Math.log2(a));return (x<0?32768:0)+(e+15)*1024+Math.floor((a/2**e-1)*1024);};
const reference=new Function('THREE','clampCPU','OPEN_OCEAN_BED_Y',stripTypeScriptTypes(ref,{mode:'strip'}).replaceAll('export ','')+`
  return (h,out,n,span)=>{
    const d=new Float32Array(h.length);sweepShelfForward(h,d,n,span,0,n);sweepShelfBackward(h,d,n,span,0,n);
    packDemGridToHalfFloat(h,out,n,span);
  };`)({DataUtils:{toHalfFloat:half}},(x,a,b)=>Math.min(b,Math.max(a,x)),-46);
const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
const opt=host.slice(host.indexOf('        #ifdef TAILFIN_FIXED_MACRO_NORMALS'),host.indexOf('        #if defined(TAILFIN_CAPTURE_ANCILLARY) && defined(TAILFIN_PACKED_DEM)'));
assert.match(opt,/const float4 fixedSlope=packedTerrain\(s.world.xz,[\s\S]+?rings.mid,rings.detail,fixedNormalFar,fixedNormalMid,fixedNormalDetail\)/);
assert.match(opt,/normal=normalize\(float3\(fixedSlope.y,sqrt\(max\(1.f-fixedSlope.y\*fixedSlope.y-fixedSlope.z\*fixedSlope.z,\.02f\)\),fixedSlope.z\)\)/);
assert.doesNotMatch(opt,/materialHeight\s*=|waterClass\s*=|vertex\s*=/);
assert.match(host,/let hasTierSourceArm=hasFixedSourceArm \|\| rollingTerrainNormals/);
assert.match(host,/guard !hasFixedSourceArm \|\| \(worldInput==nil && scenery==nil && startingAncillary==nil/);
assert.match(host,/zip\(normals,TerrainPackedDEMMetal.fixedNormalSlots\)/);
assert.match(host,/zip\(normals,sizes\)\.allSatisfy[\s\S]+?t.pixelFormat == \.rgba16Float/);
const tmp=mkdtempSync(join(tmpdir(),'tailfin-fixed-normals-'));
try {
  const main=join(tmp,'main.swift'),exe=join(tmp,'probe');
  writeFileSync(main,`import Foundation
public enum TerrainBaseAtlas {enum Issue:Error {case layout}}
public struct HangarFinishes {static func read(_ file:URL,cap:Int)throws->Data {let b=try Data(contentsOf:file);precondition(b.count<=cap);return b}}
let a=CommandLine.arguments,n=Int(a[1])!,span=Double(a[2])!
let raw=FileHandle.standardInput.readDataToEndOfFile()
let h=raw.withUnsafeBytes {b in (0..<(n*n)).map {Float(bitPattern:UInt32(littleEndian:b.loadUnaligned(fromByteOffset:$0*4,as:UInt32.self)))}}
let bits=try TerrainPackedDEM.pack(h,size:n,span:span)
precondition(h.withUnsafeBytes {Data($0)}==raw)
bits.withUnsafeBytes {FileHandle.standardOutput.write(Data($0))}
`);
  execFileSync('swiftc',['-O','native/Sources/TailfinCore/TerrainPackedDEM.swift',main,'-o',exe]);
  let words=0;
  for(const [n,span,seed] of [[257,220000,3],[129,64000,7],[129,14000,11],[257,14000,13]]){
    const h=new Float32Array(n*n);
    for(let y=0;y<n;y++)for(let x=0;x<n;x++){
      const threshold=n*.36+y*.173;
      h[y*n+x]=x<threshold? -((x*7+y*11+seed)%512)*.25:(((x*67+y*23)*seed)%6700)*.7+.125;
    }
    const expected=new Uint16Array(n*n*4);reference(h.slice(),expected,n,span);
    const actual=execFileSync(exe,[String(n),String(span)],{input:Buffer.from(h.buffer),maxBuffer:2_000_000});
    assert.ok(actual.equals(Buffer.from(expected.buffer)),`Packed DEM mismatch ${n}/${span}`);
    assert.ok(expected.some((v,i)=>i%4===1 && v!==0));
    words+=expected.length;
  }
  console.log(`${words} exact packed original words across four coast/mountain local grids; raw input heights unchanged; actual native fragment reuses the previous sampler without a packed vertex path. No GPU claim.`);
} finally {rmSync(tmp,{recursive:true,force:true});}
