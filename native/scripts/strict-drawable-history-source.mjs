import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';

// Preserve the old full-file comparison while letting the separately verified
// strict resize change exist. Only these exact added/replaced sections are
// reversible; their anchors, content hashes and the final full file must match.
const resizeSections=[
 ["    private var invalidateLayerHistory=false\n","    private var geoAnchor:GeoAnchor?\n","875b882c3162310309582e98544e445b5ada0d9877b11c354ac95ad13b3afd2d"],
 ["    @objc private func flightWindowResigned(_ note:Notification) {clearFlightInput()}\n","    /// A frame boundary is the only place where a new world basis becomes visible.\n","2b9e1f9f03b8f14f960e216dd7f7ae3efdaf7ef3ef7cbff78cf88542208464e6"],
 ["            if offlineRenderer == .strictHDR {strictExposureObserver.invalidate()}\n            return\n        }\n","        if let locked=framedDrawable {\n            let texture=drawable.texture\n","5e432e18111ba591f4188fcfb688754b7b3ef23a3ac205cab5cb1e62fefb2106"],
 ["            let strictBaseHistoryReset:Bool\n","            let bridge=NativeCloudCamera(eye:SIMD3<Double>(eye),right:SIMD3<Double>(right),up:SIMD3<Double>(up),\n","d6ba09eaec1bf395eebcd93cb5917a3dc8b47165309c7bcd7b7cdffa5c24785d"],
 ["                }) else {throw CloudRenderGraph.Issue.encoder}\n","                if let exposure=work.displayExposure,let displayLocalCloud {\n","39924e3f94b7c680c3893d94cc2bd0bac2b041f67aec2e282c07551035a3b1aa"],
 ["                        self.hdrPolicy.finish(ticket,succeeded:ok)\n                        if self.offlineRenderer == .strictHDR {\n","                            guard ok else {self.stopStrictOfflineRenderer(failure);return}\n","a2446aec0422bba6c8554ff22da57899ee45f3d48730e144ee91167911874e5c"],
];
const tracked='    private var strictDrawableCloudHistory=StrictDrawableCloudHistory()\n';
let baseline;
export function withoutVerifiedStrictDrawableResize(text) {
 if(!text.includes(tracked))return text;
 const previous=baseline??=execFileSync('git',['show',
  '8f58ddbd1d53aac9b4b182f13838efb482b6ce7b:native/Sources/TailfinMetal/main.swift'],{encoding:'utf8'});
 function span(s,before,after){
  const a=s.indexOf(before),j=s.indexOf(after);
  assert(a>=0&&j>=a+before.length&&a===s.lastIndexOf(before)&&j===s.lastIndexOf(after),'Resize source anchors changed');
  return [a+before.length,j];
 }
 for(const [before,after,sealed] of resizeSections){
  const [i,j]=span(text,before,after),[p,q]=span(previous,before,after);
  assert.equal(createHash('sha256').update(text.slice(i,j)).digest('hex'),sealed,'Unexpected resize source');
  text=text.slice(0,i)+previous.slice(p,q)+text.slice(j);
 }
 assert(text===previous,'Unexpected bytes outside the verified resize changes');
 return text;
}
