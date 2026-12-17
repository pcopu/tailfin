import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {deflateSync,crc32} from 'node:zlib';
const ffmpeg=process.env.TAILFIN_FFMPEG || '/usr/bin/ffmpeg';
const ffprobe=process.env.TAILFIN_FFPROBE || '/usr/bin/ffprobe';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=execFileSync('git',['show',pin+':scripts/record-showcase/ffmpeg-encode.mjs'],{encoding:'utf8'});
const source=new Function(original.replace(/^import .+;$/m,'').replaceAll('export function','function')+';return buildFfmpegArgs;')();
const temp=mkdtempSync(join(tmpdir(),'tailfin-source-x264-'));
function chunk(name,bytes){const tag=Buffer.from(name),len=Buffer.alloc(4),crc=Buffer.alloc(4);len.writeUInt32BE(bytes.length);crc.writeUInt32BE(crc32(Buffer.concat([tag,bytes])));return Buffer.concat([len,tag,bytes,crc]);}
const width=96,height=64,fps=24,count=8;
function png(i){
  const header=Buffer.alloc(13);header.writeUInt32BE(width);header.writeUInt32BE(height,4);header[8]=8;header[9]=2;
  const bytes=Buffer.alloc(height*(width*3+1));
  for(let y=0;y<height;y++)for(let x=0;x<width;x++){
    const pos=y*(width*3+1)+x*3+1; bytes[pos]=(x*3+y+i*11)&255;bytes[pos+1]=(x+y*7+i*13)&255;bytes[pos+2]=(x*y+i*19)&255;
  }
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('sRGB',Buffer.from([0])),chunk('IDAT',deflateSync(bytes)),chunk('IEND',Buffer.alloc(0))]);
}
try {
  const stage=join(temp,'stage'),cancelStage=join(temp,'cancel'),main=join(temp,'main.swift'),probe=join(temp,'probe');
  mkdirSync(stage,{mode:0o700});mkdirSync(cancelStage,{mode:0o700});
  const files=Array.from({length:count},(_,i)=>{const p=join(temp,i+'.png');writeFileSync(p,png(i));return p;});
  writeFileSync(main,`import Foundation
let args=CommandLine.arguments
public struct AirframeMesh {func admitsSwitch(to:FlightAirframe,optics:Bool)->Bool {true}}
public enum FlightAirframe {case light}
let policy=try ShowcaseExportPolicy(fps:24,frames:${count},width:${width},height:${height})
let source=try ShowcaseRendering(options:["/local/held-archive","--ffmpeg",args[1]][...],director:false)
precondition(source.hdr && source.sourceEncoder?.path==args[1])
for invalid in [["--ffmpeg",args[1]],["/local/held-archive","--ffmpeg","ffmpeg"],
                ["/local/held-archive","--ffmpeg",args[1],"--ffmpeg",args[1]]] {
    do {_=try ShowcaseRendering(options:invalid[...],director:false);fatalError()}catch{}
}
let stage=URL(fileURLWithPath:args[2],isDirectory:true),ffmpeg=URL(fileURLWithPath:args[1])
let pipe=try ShowcaseX264Pipe(executable:ffmpeg,policy:policy,stage:stage)
do {try pipe.append(Data([0,1,2]),finished:{_ in fatalError()});fatalError()}catch{}
for p in args.dropFirst(4){
    let frame=try Data(contentsOf:URL(fileURLWithPath:p));let next=DispatchSemaphore(value:0)
    precondition(pipe.ready)
    try pipe.append(frame) {r in if case .failure(let e)=r {fatalError(String(describing:e))};next.signal()}
    precondition(next.wait(timeout:.now()+3) == .success)
}
let ended=DispatchSemaphore(value:0)
try pipe.finish {r in if case .failure(let e)=r {fatalError(String(describing:e))};ended.signal()}
precondition(ended.wait(timeout:.now()+15) == .success && !pipe.ready)
do {try pipe.finish {_ in fatalError()};fatalError()}catch{}
do {_=try ShowcaseX264Pipe(executable:ffmpeg,policy:policy,stage:stage);fatalError()}catch{}
let cancelled=try ShowcaseX264Pipe(executable:ffmpeg,policy:policy,stage:URL(fileURLWithPath:args[3],isDirectory:true))
cancelled.cancel();precondition(!cancelled.ready)
do {try cancelled.append(Data(contentsOf:URL(fileURLWithPath:args[4]))) {_ in fatalError()};fatalError()}catch{}
var results=[[String]]()
for fps in [15,24,30,60,120] {for dims in [SIMD2(16,16),SIMD2(640,480),SIMD2(1920,1080),SIMD2(3840,2160),SIMD2(2160,3840)] {
    let p=try ShowcaseExportPolicy(fps:fps,frames:1,width:dims.x,height:dims.y,raster:.originalUltra)
    results.append(ShowcaseX264.arguments(p,destination:URL(fileURLWithPath:"/new-output.mp4")))
}}
FileHandle.standardOutput.write(try JSONEncoder().encode(results))
`);
  const core='native/Sources/TailfinCore/';
  execFileSync('swiftc',[...['FlightQuality','ShowcaseExportPolicy','ShowcaseRendering','ShowcaseX264'].map(x=>core+x+'.swift'),main,'-o',probe]);
  const argvRows=JSON.parse(execFileSync(probe,[ffmpeg,stage,cancelStage,...files],{timeout:30000,encoding:'utf8'}));
  const combinations=[15,24,30,60,120].flatMap(fps=>[[16,16],[640,480],[1920,1080],[3840,2160],[2160,3840]].map(([width,height])=>({fps,width,height})));
  assert.deepEqual(argvRows,combinations.map(row=>source({...row,outMp4:'/new-output.mp4'})));
  const reference=join(temp,'original.mp4'),actual=join(stage,'output.mp4');
  execFileSync(ffmpeg,['-hide_banner','-loglevel','error',...source({fps,width,height,outMp4:reference})],
    {input:Buffer.concat(files.map(p=>readFileSync(p))),timeout:30000});
  const artifact=readFileSync(actual);assert.deepEqual(artifact,readFileSync(reference));
  const {streams,frames}=JSON.parse(execFileSync(ffprobe,['-v','error','-show_streams','-show_frames','-of','json',actual],{encoding:'utf8',timeout:10000}));
  assert.equal(streams.length,1);assert.equal(frames.length,count);
  const [v]=streams;
  for(const [key,value] of Object.entries({codec_name:'h264',profile:'High',width,height,pix_fmt:'yuv420p',color_range:'tv',color_space:'bt709',color_transfer:'bt709',color_primaries:'bt709',avg_frame_rate:'24/1'}))assert.equal(v[key],value,key);
  frames.forEach((f,i)=>assert.ok(Math.abs(Number(f.pts_time)-i/fps)<1e-6));
  assert.ok(artifact.indexOf(Buffer.from('moov'))<artifact.indexOf(Buffer.from('mdat')));
  console.log(`25 exact upstream x264 command vectors; ${count} real streamed PNGs gave a byte-identical original H.264 MP4 (${artifact.length} bytes), Rec.709 limited-range video-only, exact timestamps, no overwrite, cancellation refused. No Apple renderer or browser capture claim.`);
} finally {rmSync(temp,{recursive:true,force:true});}
