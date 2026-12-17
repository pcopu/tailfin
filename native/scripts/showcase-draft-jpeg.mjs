import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const ffmpeg=process.env.TAILFIN_FFMPEG ?? '/usr/bin/ffmpeg';
const ffprobe=process.env.TAILFIN_FFPROBE ?? '/usr/bin/ffprobe';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const original=execFileSync('git',['show',pin+':scripts/record-showcase/ffmpeg-encode.mjs'],{encoding:'utf8'});
const cli=execFileSync('git',['show',pin+':scripts/record-showcase.mjs'],{encoding:'utf8'});
assert.match(cli,/format: 'jpeg', quality: 98/);
const oracle=new Function(original.replace(/^import .+;$/m,'').replaceAll('export function','function')+';return buildFfmpegArgs;')();
const d=mkdtempSync(join(tmpdir(),'tailfin-x264-draft-'));
const width=96,height=64,count=8,fps=24;
function jpeg(w,h,t){
    const raw=Buffer.alloc(w*h*3);
    for(let y=0,p=0;y<h;y++)for(let x=0;x<w;x++){
        raw[p++]=(x*3+y+t*11)&255;raw[p++]=(x+y*7+t*13)&255;raw[p++]=(x*y+t*19)&255;
    }
    return execFileSync(ffmpeg,['-hide_banner','-loglevel','error','-f','rawvideo','-pixel_format','rgb24','-video_size',w+'x'+h,
       '-i','-','-frames:v','1','-pix_fmt','yuvj420p','-threads','1','-c:v','mjpeg','-q:v','2','-f','image2pipe','-'],
       {input:raw,timeout:5000});
}
try{
    const stage=join(d,'stage'),negative=join(d,'negative');mkdirSync(stage);mkdirSync(negative);
    const wrong=join(d,'wrong-size.jpg');writeFileSync(wrong,jpeg(48,32,9));
    const frames=Array.from({length:count},(_,i)=>{
        const p=join(d,'frame'+i+'.jpg');writeFileSync(p,jpeg(width,height,i));return p;
    });
    const main=join(d,'main.swift'),probe=join(d,'probe');
    writeFileSync(main,`import Foundation
public struct AirframeMesh {func admitsSwitch(to:FlightAirframe,optics:Bool)->Bool {true}}
public enum FlightAirframe {case light}
let a=CommandLine.arguments,ffmpeg=URL(fileURLWithPath:a[1])
let archive="/caller-held-archive"
let fast=try ShowcaseRendering(options:[archive,"--fast","--ffmpeg",a[1]][...],director:true)
let reordered=try ShowcaseRendering(options:[archive,"--ffmpeg",a[1],"--fast"][...],director:false)
precondition(fast.hdr && fast.sourceFrame == .draftJPEG && reordered.sourceFrame == .draftJPEG)
for invalid in [[archive,"--fast"],["--fast","--ffmpeg",a[1]],[archive,"--fast","--ffmpeg",a[1],"--fast"],
                [archive,"--ffmpeg",a[1],"--fast","true"],[archive,"--fast","--ffmpeg","ffmpeg"]] {
    do {_=try ShowcaseRendering(options:invalid[...],director:false);fatalError("Unexpected draft fell through")}catch{}
}
let policy=try ShowcaseExportPolicy(fps:${fps},frames:${count},width:${width},height:${height})
precondition(fast.summary(policy).contains("encoder=source-x264-mjpeg-q98"))
let pipe=try ShowcaseX264Pipe(executable:ffmpeg,policy:policy,stage:URL(fileURLWithPath:a[2]),frame:fast.sourceFrame)
let first=try Data(contentsOf:URL(fileURLWithPath:a[5])),wrong=try Data(contentsOf:URL(fileURLWithPath:a[4]))
for bad in [Data(first.dropLast(2)),first+first,wrong,Data([137,80,78,71,13,10,26,10]),Data(first.prefix(8)),first+Data([0])] {
    do {try pipe.append(bad) {_ in fatalError("Submitted an invalid draft")};fatalError("Invalid draft accepted")}
    catch ShowcaseX264.Issue.input {}
    precondition(pipe.ready)
}
let badPipe=try ShowcaseX264Pipe(executable:ffmpeg,policy:policy,stage:URL(fileURLWithPath:a[3]))
do {try badPipe.append(first) {_ in fatalError("JPEG passed to PNG encoder")};fatalError("Wrong wire format accepted")}
catch ShowcaseX264.Issue.input{}
badPipe.cancel()
for path in a.dropFirst(5){
    let data=try Data(contentsOf:URL(fileURLWithPath:path)),done=DispatchSemaphore(value:0)
    precondition(pipe.ready)
    try pipe.append(data) {result in if case .failure(let error)=result {fatalError(error.localizedDescription)};done.signal()}
    precondition(done.wait(timeout:.now()+3) == .success)
}
let finished=DispatchSemaphore(value:0)
try pipe.finish {result in if case .failure(let error)=result {fatalError(error.localizedDescription)};finished.signal()}
precondition(finished.wait(timeout:.now()+15) == .success && !pipe.ready)
var rows=[[String]]()
for fps in [15,24,30,60,120] {for s in [SIMD2(16,16),SIMD2(720,480),SIMD2(1920,1080),SIMD2(3840,2160),SIMD2(2160,3840)] {
    let q=try ShowcaseExportPolicy(fps:fps,frames:1,width:s.x,height:s.y,raster:.originalUltra)
    rows.append(ShowcaseX264.arguments(q,destination:URL(fileURLWithPath:"/new-output.mp4"),frame:fast.sourceFrame))
}}
FileHandle.standardOutput.write(try JSONEncoder().encode(rows))`);
    const src='native/Sources/TailfinCore/';
    execFileSync('swiftc',[...['FlightQuality','ShowcaseExportPolicy','ShowcaseRendering','ShowcaseX264'].map(x=>src+x+'.swift'),main,'-o',probe],
        {timeout:30000,stdio:'inherit'});
    const seen=JSON.parse(execFileSync(probe,[ffmpeg,stage,negative,wrong,...frames],{timeout:30000,encoding:'utf8'}));
    const combinations=[15,24,30,60,120].flatMap(fps=>[[16,16],[720,480],[1920,1080],[3840,2160],[2160,3840]].map(([width,height])=>({fps,width,height,fast:true})));
    assert.deepEqual(seen,combinations.map(a=>oracle({...a,outMp4:'/new-output.mp4'})));
    const output=join(stage,'output.mp4'),ref=join(d,'original.mp4');
    execFileSync(ffmpeg,['-hide_banner','-loglevel','error',...oracle({fps,width,height,fast:true,outMp4:ref})],
        {input:Buffer.concat(frames.map(x=>readFileSync(x))),timeout:30000});
    assert.deepEqual(readFileSync(output),readFileSync(ref));
    const seenVideo=JSON.parse(execFileSync(ffprobe,['-v','error','-show_streams','-show_frames','-of','json',output],
        {timeout:10000,encoding:'utf8'}));
    assert.equal(seenVideo.streams.length,1);assert.equal(seenVideo.frames.length,count);
    const v=seenVideo.streams[0];
    for(const [field,wanted] of Object.entries({codec_name:'h264',color_space:'bt709',color_range:'tv',
        color_transfer:'bt709',color_primaries:'bt709',width,height,avg_frame_rate:'24/1'}))assert.equal(v[field],wanted,field);
    seenVideo.frames.forEach(({pts_time},i)=>assert(Math.abs(Number(pts_time)-i/fps)<1e-6));
    console.log(`${seen.length} original draft command vectors, ${count} real JPEG pipe frames, byte-identical same-input original x264 MP4 (${readFileSync(output).length} bytes). Twelve format/policy refusals; exact Rec.709 video/times. No Apple capture, Chromium JPEG-byte, or speed claim.`);
} finally {rmSync(d,{recursive:true,force:true});}
