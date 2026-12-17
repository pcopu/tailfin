import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes as strip} from 'node:module';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/simulation/flight-input.ts'],{encoding:'utf8'});
const original=new Function('window','HTMLElement',strip(source.slice(source.indexOf('function isTypingTarget')).replace('export function','function'))+'\nreturn bindFlightInputListeners;');
class Surface {
  handlers=new Map();
  captured=new Set();
  addEventListener(name,callback){this.handlers.set(name,callback)}
  removeEventListener(name){this.handlers.delete(name)}
  setPointerCapture(id){assert.ok(!this.captured.has(id));this.captured.add(id)}
  releasePointerCapture(id){assert.ok(this.captured.delete(id))}
  dispatch(name,event={}){this.handlers.get(name)?.(event)}
}
const choices=[0,1,2,3,4,5,6,7,8,9,10];
let seed=0x88713315;
const rand=limit=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return (seed>>>5)%limit};
const streams=Array.from({length:96},()=>Array.from({length:125},()=>[choices[rand(choices.length)],rand(3),rand(2),rand(500),rand(500)]));
// Directed paths prevent the random interleavings from undersampling real holds.
for(let i=0;i<96;i++){
  const j=i%3, other=(j+1)%3;
  streams.push([
    [0,j,1,i,100],[1,j,0,i+1,90], // secondary down cannot capture
    [0,j,0,i,100],[0,other,0,900,900],[1,other,0,901,901],
    [1,j,0,i+7,106],[2,other,0,0,0],[1,j,0,i+17,93],
    [2+i%3,j,0,0,0],[1,j,0,i+18,89], // up/cancel/lost capture
    [0,j,0,i,100],[6,0,0,0,0],[1,j,0,i+5,105], // focus loss
    [0,j,0,i,100],[8,0,0,0,0],[1,j,0,i+7,106],[8,0,1,0,0],[1,j,0,i+9,99],
    [5,j,0,0,119],[9,0,1,0,0],[5,j,0,0,120],[9,0,0,0,0],[5,j,0,0,121],
  ]);
}
const actual=[];
for(const rows of streams){
  const win=new Surface(), dom=new Surface();
  let controlled=true,cockpit=false,disposed=false,received;
  const bindings=original(win,Surface)({domElement:dom,isPaused:()=>true,isDisposed:()=>disposed,isControlled:()=>controlled,
    getCameraMode:()=>cockpit?'cockpit':'chase',onSelectCameraMode:()=>{},onToggleAutopilot:()=>{},onCycleFlaps:()=>{},
    onPointerDrag:(x,y)=>{received=`drag ${x} ${y}`},onWheelZoom:dy=>{received=`wheel ${dy}`}});
  for(const [op,id,button,x,y] of rows){
    const p={pointerId:id,button,clientX:x,clientY:y};received='-';
    if(op<=4) dom.dispatch(['pointerdown','pointermove','pointerup','pointercancel','lostpointercapture'][op],p);
    if(op===5){let prevented=false;dom.dispatch('wheel',{deltaY:y,preventDefault:()=>{prevented=true}});assert.equal(prevented,received!=='-')}
    if(op===6)win.dispatch('blur');
    if(op===7)bindings.clear();
    if(op===8)controlled=!!button;
    if(op===9)cockpit=!!button;
    if(op===10)disposed=!!button;
    actual.push(received);
  }
  bindings.dispose();assert.equal(dom.handlers.size,0);assert.equal(dom.captured.size,0);assert.equal(win.handlers.size,0);
}
const tmp=mkdtempSync(join(tmpdir(),'tailfin-gestures-'));
try {
  const host=readFileSync('native/Sources/TailfinMetal/main.swift','utf8');
  assert.match(host,/var acceptsFlightPointer:Bool \{\s*showcase==nil && framedWarmup==nil && scenery==nil && !quickMenuOpen && albumPresentation==nil/);
  assert.match(host,/return SIMD2\(Double\(p\.x\),-Double\(p\.y\)\)/);
  assert.match(host,/mouseDown\(with event:NSEvent\)[\s\S]*?event\.buttonNumber==0[\s\S]*?cameraGesture\.press/);
  assert.match(host,/mouseDragged\(with event:NSEvent\)[\s\S]*?cameraGesture\.move[\s\S]*?camera\.drag\(horizontal:delta\.x,vertical:delta\.y/);
  assert.match(host,/mouseUp\(with event:NSEvent\) \{cameraGesture\.release/);
  assert.match(host,/cameraGesture\.acceptsWheel\(controlled:acceptsFlightPointer,cockpit:camera\.mode == \.cockpit\)/);
  assert.match(host,/func flightWindowResigned\(_ note:Notification\) \{clearFlightInput\(\)\}/);
  assert.match(host,/override func resignFirstResponder\(\)->Bool \{clearFlightInput\(\)/);
  assert.match(host,/quickMenuOpen=true;updateQuickControls\(\)[\s\S]*?flightPaused=true;clearFlightInput\(\)/);
  const main=join(tmp,'main.swift'),bin=join(tmp,'probe');
  writeFileSync(main,`var gesture=FlightCameraGesture(), controlled=true, cockpit=false, disposed=false
while let line=readLine() {
    if line=="reset" {gesture.clear();controlled=true;cockpit=false;disposed=false;continue}
    let a=line.split(separator:" ").map{Int($0)!}, point=SIMD2(Double(a[3]),Double(a[4]))
    var printed=false
    switch a[0] {
    case 0: gesture.press(id:a[1],button:a[2],at:point,controlled:controlled && !disposed)
    case 1: if let d=gesture.move(id:a[1],to:point,controlled:controlled && !disposed) {print("drag \\(Int(d.x)) \\(Int(d.y))");printed=true}
    case 2,3,4: gesture.release(id:a[1])
    case 5: if gesture.acceptsWheel(controlled:controlled && !disposed,cockpit:cockpit) {print("wheel \\(a[4])");printed=true}
    case 6,7: gesture.clear()
    case 8: controlled=a[2]==1
    case 9: cockpit=a[2]==1
    case 10: disposed=a[2]==1
    default: fatalError()
    }
    if !printed {print("-")}
}
`);
  execFileSync('swiftc',['native/Sources/TailfinCore/FlightCameraGesture.swift',main,'-o',bin]);
  const expected=execFileSync(bin,{input:streams.flatMap(v=>['reset',...v.map(row=>row.join(' '))]).join('\n')}).toString().trimEnd().split('\n');
  assert.deepEqual(expected,actual);
  const drags=expected.filter(x=>x.startsWith('drag')).length,wheels=expected.filter(x=>x.startsWith('wheel')).length;
  assert.ok(drags>25 && wheels>200);
  console.log(`${expected.length} exact pinned browser input events; ${drags} client-coordinate drags and ${wheels} accepted wheel events. Paused orbit, competing pointer, lost capture, focus/reset, cockpit and uncontrolled events exercised. No AppKit runtime claim.`);
} finally {rmSync(tmp,{recursive:true,force:true})}
