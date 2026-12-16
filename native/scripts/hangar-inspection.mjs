// Replay the pinned upstream inspector through a numeric CanvasTarget rather than a GPU.
// Optional local original GLBs are read only; no model or artwork is written.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {projectCirrus} from './cirrus-projection.mjs';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const read=p=>execFileSync('git',['show',pin+':'+p],{encoding:'utf8'});
const original=read('src/aircraft/inspection.ts');
const input=read('src/ui/hangar/AircraftPreview.tsx');
const metal=readFileSync('native/Sources/TailfinMetal/HangarPreviewMetal.swift','utf8');
const picker=readFileSync('native/Sources/TailfinMetal/LocalHangarPicker.swift','utf8');
const editor=readFileSync('native/Sources/TailfinMetal/LocalLiveryDraft.swift','utf8');
const draft=editor.match(/@objc private func inspectDraft\(\)\{([\s\S]+?)\n    \}/)?.[1]??'';
assert.match(draft,/!composing[\s\S]*\.localBadges\.has\(finish\)[\s\S]*draftPreview\?\(finish\)/);
assert.doesNotMatch(draft,/write\(|save\(|Saves?|book\(|Board\(/);
assert.match(picker,/source\.inspectAirlinerDraft\(finish,art:art\)/);
assert.match(picker,/source\.inspectCirrusDraft\(finish,art:art\)/);
assert.match(metal,/AirframePaintMetal\.cirrusInspection/);

assert.match(metal,/AirframePaintMetal\.draws\(gpu:gpu,model:model/);
assert.match(metal,/render\(plan\.opaque,solid,writeDepth\)[\s\S]*render\(plan\.transparent\(camera:camera\),alpha,readDepth\)/);
assert.match(metal,/sourceRGBBlendFactor = \.sourceAlpha/);
assert.match(metal,/if\(flags\.y>=0\.f && material\.a<flags\.y\) discard_fragment/);
assert.match(metal,/m\.sampler/);
assert.match(metal,/isPaused=true; enableSetNeedsDisplay=true/);
assert.match(picker,/source\.switching\(to:plane\.profile,id:selected\.id,optics:true\)/);
assert.match(metal,/Metal could not finish this local preview\. Your selection has not changed/);

const bare=src=>stripTypeScriptTypes(src,{mode:'strip'}).replace(/^import [^;]+;$/gm,'').replace(/^export /gm,'');
const wheel=input.match(/preview.current\?\.zoom\((Math.exp\([^;]+)\);/)[1];
const wheelZoom=new Function('e','return '+wheel);
assert.match(input,/if \(e.ctrlKey \|\| e.metaKey\) return;/);
assert.match(input,/if \(e.metaKey \|\| e.ctrlKey \|\| e.altKey\) return;/);
const keyMap=Object.create(null);
for(const [_,key,effect] of input.matchAll(/case '([^']+)':\s*((?:orbit|preview.current\?\.(?:zoom|pose))\([^)]*\));/g)) keyMap[key]=effect;
keyMap['+']=keyMap['='];
const keyEffect=new Function('orbit','preview','effect','return eval(effect)');
const buttonZoom=[...input.matchAll(/onClick=\{\(\) => preview.current\?\.zoom\(([^)]*)\)\}/g)]
 .map(m=>new Function('return '+m[1])());

class V {
 constructor(x=0,y=0,z=0){this.set(x,y,z)}
 set(x,y,z){this.x=x;this.y=y;this.z=z;return this}
 a(){return [this.x,this.y,this.z]}
 copy(v){return this.set(...v.a())}
 add(v){return this.set(this.x+v.x,this.y+v.y,this.z+v.z)}
 multiplyScalar(s){return this.set(this.x*s,this.y*s,this.z*s)}
}
for(const [file,re] of [
 ['src/aircraft/models/a350/assemble.ts',/exterior: body/],
 ['src/aircraft/models/sr22t/assemble.ts',/material.name === 'Mat_PropBlur'\) obj.visible = false/]
]) assert.match(read(file),re);
assert.match(read('src/aircraft/models/sr22t/assemble.ts'),/blade\.opacity = 1;[\s\S]*?blade\.depthWrite = true;[\s\S]*?blade\.transparent = false;/);

function reference(test) {
 const gradients=[], stages=[], views=[];
 let scheduled, camera, buffer, dataset='overview';
 class DirectionalLight {
  constructor(color,intensity){this.color=color;this.intensity=intensity;this.position=new V();this.shadow={
   camera:{updateProjectionMatrix(){}},mapSize:{set:(...xy)=>{this.shadow.size=xy}},dispose(){}}}
 }
 function createPaint(w,h){
  function gradient(...from){const stops=[]; gradients.push([from,stops]);return {addColorStop:(...stop)=>stops.push(stop)}}
  return {texture:{},ctx:{createLinearGradient:gradient,createRadialGradient:gradient,fillRect(){}}}
 }
 const THREE={
  Vector3:V,
  MathUtils:{clamp:(v,lo,hi)=>Math.max(lo,Math.min(hi,v))},
  CanvasTarget:class {setDrawingBufferSize(w,h,r){canvas.width=Math.floor(w*r);canvas.height=Math.floor(h*r);buffer=[canvas.width,canvas.height,r]}},
  Scene:class {add(...items){if(items.length===4)stages.push(...items)}},
  Box3:class {setFromObject(){return this} getSize(out){return out.set(...test.max.map((x,i)=>x-test.min[i]))}
   getCenter(out){return out.set(...test.max.map((x,i)=>(x+test.min[i])*0.5))}},
  PerspectiveCamera:class {constructor(fov,aspect,near,far){Object.assign(this,{fov,aspect,near,far,position:new V()});camera=this}
   lookAt(target){this.target=target.a()} updateProjectionMatrix(){}},
  DirectionalLight,
  HemisphereLight:class {constructor(...args){this.args=args}},
 };
 const src=new Function('THREE','DisposableBag','createPaint','bindPaint','FLEET','requestAnimationFrame','ResizeObserver',
  bare(original)+';return createInspection;');
 const renderer={getCanvasTarget(){},setCanvasTarget(){},render(){
  views.push([camera.position.a(),camera.target,camera.fov,camera.near,camera.far,camera.aspect,buffer]);
 }};
 const canvas={isConnected:!test.still,clientWidth:test.width,clientHeight:test.height};
 const preview=src(THREE,class {track(x){return x} add(){}},createPaint,()=>()=>{}, {plane:{span:test.span}},
  fn=>{scheduled=fn;return 1},class {observe(){}})(renderer,canvas,{exterior:{clone:()=>({position:new V(),quaternion:{identity(){}}})}},'plane',{});
 for(const {type,v=0,w=0,key='',modifier=0} of test.ops){
  let handled=true;
  switch(type){
   case 0:preview.pose(['overview','profile','above','tail'][v]);dataset=['overview','profile','above','tail'][v];break;
   case 1:preview.orbit(v,w);dataset=null;break;
   case 2:
    handled=!(modifier&3);
    if(handled)preview.zoom(wheelZoom({deltaY:v}));
    break;
   case 3:
    handled=!(modifier&7) && Object.hasOwn(keyMap,key);
    if(handled) {
     keyEffect((x,y)=>{preview.orbit(x,y);dataset=null},{current:preview},keyMap[key]);
     if(key==='Home')dataset='overview';
    }
    break;
   case 4:preview.zoom(buttonZoom[v]);break;
  }
  if(scheduled){
   const f=scheduled;scheduled=null;f();
   views[views.length-1].push(handled,dataset);
  }
 }
 const [hemi,k,e,r]=stages;
 return {
  views, gradients,
  lighting:[hemi.args,k.color,k.intensity,k.position.a(),e.color,e.intensity,e.position.a(),r.color,r.intensity,r.position.a(),
     k.shadow.camera.right,k.shadow.camera.near,k.shadow.camera.far,k.shadow.bias,k.shadow.normalBias,k.shadow.size[0],k.shadow.radius],
 };
}

const ops=[{type:0,v:0},{type:0,v:1},{type:0,v:2},{type:0,v:3},{type:1,v:9,w:-36},{type:1,v:17,w:700},
 {type:2,v:345},{type:2,v:-500},{type:2,v:-24,modifier:1},{type:2,v:200,modifier:2},
 {type:2,v:3,modifier:4}, ...[0,1].map(v=>({type:4,v}))];
for(const key of ['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','+','=','-','Home','Tab'])
 for(let modifier=0;modifier<8;modifier++) ops.push({type:3,key,modifier});
ops.push(...Array.from({length:12},()=>({type:4,v:1})),...Array.from({length:20},()=>({type:4,v:0})));
const fixtures=[
 {min:[-6,-0.8,-4],max:[6,2,5],span:11.67},
 {min:[-31,-4,-36],max:[33,10,37],span:64.75},
].flatMap(f=>[[640,360,false],[340,620,false],[1900,750,false],[640,360,true]].map(([width,height,still])=>({...f,width,height,still,ops})));

const root=mkdtempSync(join(tmpdir(),'tailfin-inspection-'));
try{
 const build=execFileSync('swift',['build','--package-path','native','--show-bin-path'],{encoding:'utf8'}).trim();
 const objects=readdirSync(join(build,'TailfinCore.build')).filter(f=>f.endsWith('.swift.o')).map(f=>join(build,'TailfinCore.build',f));
 const swift=join(root,'main.swift'), data=join(root,'input.json'), exe=join(root,'inspect');
 writeFileSync(data,JSON.stringify(fixtures));
 writeFileSync(swift,`import Foundation
import TailfinCore
struct Op:Decodable {let type:Int,v:Double?,w:Double?,key:String?,modifier:Int?}
struct Fixture:Decodable {let min,max:SIMD3<Double>;let span,width,height:Double;let still:Bool;let ops:[Op]}
let fixtures=try JSONDecoder().decode([Fixture].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
func vec(_ v:SIMD3<Double>)->[Double] {[v.x,v.y,v.z]}
var rows=[Any]()
for f in fixtures {
 let bounds=HangarInspection.Bounds(min:f.min,max:f.max)!
 let view=HangarInspection.Viewport(width:f.width,height:f.height)!
 let light=HangarInspection.lighting(bounds:bounds,span:f.span)!
 var session=HangarInspection(still:f.still)
 func snapshot(_ handled:Bool)->[Any] {
    let camera=session.camera(bounds:bounds,span:f.span,viewport:view)!
    let projection=camera.project(camera.target)!
    precondition(abs(projection.x/projection.w)<1e-12 && abs(projection.y/projection.w)<1e-12)
    let delta=camera.target-camera.position
    let distance=sqrt(delta.x*delta.x+delta.y*delta.y+delta.z*delta.z)
    let atNear=camera.project(camera.position+delta*(camera.near/distance))!
    let atFar=camera.project(camera.position+delta*(camera.far/distance))!
    precondition(abs(atNear.z/atNear.w)<1e-10 && abs(atFar.z/atFar.w-1)<1e-12)
    return [vec(camera.position),vec(camera.target),camera.verticalFOV,camera.near,camera.far,camera.aspect,
            [Double(view.width),Double(view.height),view.ratio],handled,session.selectedPreset?.rawValue as Any? ?? NSNull()]
 }
 var views=[snapshot(true)]
 for op in f.ops {
   let v=op.v ?? 0,m=op.modifier ?? 0
   var handled=true
   switch op.type {
    case 0:session.pose(HangarInspection.Preset.allCases[Int(v)])
    case 1:session.orbit(dx:v,dy:op.w ?? 0)
    case 2:handled=session.wheel(deltaY:v,control:m&2 != 0,command:m&1 != 0)
    case 3:handled=session.key(op.key!,command:m&1 != 0,control:m&2 != 0,option:m&4 != 0)
    default:session.buttonZoom(inward:v==1)
   }
   views.append(snapshot(handled))
 }
 let hemi:[Double]=[Double(light.hemisphereSky),Double(light.hemisphereGround),light.hemisphereStrength]
 rows.append(["views":views,"lighting":[hemi,light.keyColor,light.keyStrength,vec(light.key),light.edgeColor,light.edgeStrength,vec(light.edge),
  light.rimColor,light.rimStrength,vec(light.rim),light.shadowHalfExtent,light.shadowNear,light.shadowFar,light.shadowBias,
  light.shadowNormalBias,light.shadowSize,light.shadowRadius],
  "colors":[light.gradient,light.skyColors,light.glowColors,[light.glowCenter.x,light.glowCenter.y,light.glowRadius]]])
}
precondition(HangarDrawPlan.acceptsAirframeBufferLayout)
var assets=[Any]()
var cirrusProjection=[Any]()
for (i,path) in CommandLine.arguments.dropFirst(2).enumerated() {
 let mesh=try AirframeMesh.read(file:URL(fileURLWithPath:path),optics:true)
 precondition((try? mesh.hangarExterior(i==0 ? .heavy:.light))==nil)
 let body=try mesh.hangarExterior(i==0 ? .light:.heavy)
 let stock=mesh.vertices.count
 let visible=body.surfaces.reduce(0) {$0+mesh.surfaces[$1].count}
 let blades=body.opaquePropBlades.reduce(0) {$0+mesh.surfaces[$1].count}
 let plan=try HangarDrawPlan(model:mesh,profile:i==0 ? .light:.heavy)
 precondition((try? HangarDrawPlan(model:mesh,profile:i==0 ? .heavy:.light))==nil)
 let viewport=HangarInspection.Viewport(width:680,height:410)!
 var inspection=HangarInspection()
 let span=i==0 ? 11.68 : 64.75
 var counts=[String:Int](), textured=0
 for preset in HangarInspection.Preset.allCases {
    inspection.pose(preset)
    let camera=inspection.camera(bounds:body.bounds,span:span,viewport:viewport)!
    let sorted=plan.transparent(camera:camera), forward=camera.target-camera.position
    func depth(_ d:HangarDrawPlan.Draw)->Double {
       let xyz=d.center*forward
       return xyz.x+xyz.y+xyz.z
    }
    precondition(zip(sorted,sorted.dropFirst()).allSatisfy{depth($0)>=depth($1)})
    let combined=plan.opaque+sorted
    precondition(combined.count==body.surfaces.count && Set(combined.map{$0.surface})==Set(body.surfaces))
    precondition(combined.allSatisfy{ d in
        let source=mesh.surfaces[d.surface]
        return d.start==source.start && d.count==source.count && d.opacity>0 && d.opacity<=1
    })
    precondition(plan.opaque.allSatisfy{ !$0.blends } && sorted.allSatisfy{ $0.blends })
    precondition(plan.opaque.filter{body.opaquePropBlades.contains($0.surface)}.count==body.opaquePropBlades.count)
    if preset == .overview {
       for d in combined {
          counts[d.material.rawValue,default:0]+=d.count
          textured += d.usesLocalTexture ? d.count : 0
       }
    }
 }
 if i==0 {
    let stock=try Data(contentsOf:URL(fileURLWithPath:path))
    var draft=AircraftFinish.Draft(.factory(.light));draft.github.visible=false;draft.x.visible=false
    let finish=try draft.finish(.light)
    var sponsor=draft
    sponsor.github = .init(true,"cirrus-demo")
    let blocked=try sponsor.finish(.light)
    precondition((try? CirrusInspectionPaint.prepare(stock,finish:blocked,artwork:[]))==nil)
    precondition((try? CirrusInspectionPaint.prepare(stock,finish:.factory(.heavy),artwork:[]))==nil)
    let painted=try CirrusInspectionPaint.prepare(stock,finish:finish,artwork:[])
    let planned=try HangarDrawPlan(model:painted,profile:.light)
    let cfg=painted.cirrusInspection!
    precondition(planned.exterior.surfaces==body.surfaces && planned.exterior.bounds.center==body.bounds.center && planned.exterior.bounds.size==body.bounds.size)
    precondition(painted.sourceSHA256==mesh.sourceSHA256 && mesh.cirrusInspection==nil)
    for (a,b) in zip(mesh.vertices,painted.vertices) { precondition(a.position==b.position && a.normal==b.normal) }
    for item in planned.opaque where cfg.paintSurfaces.contains(item.surface) {precondition(item.usesLocalTexture)}
    let camera=HangarInspection().camera(bounds:body.bounds,span:11.68,viewport:.init(width:680,height:410)!)!
    let decals=planned.transparent(camera:camera).filter{$0.surface>=mesh.surfaces.count}
    let stream=HangarDrawPlan.vertices(for:painted)
    precondition(decals.count==2 && decals.allSatisfy{$0.blends && $0.material == .decal && $0.usesLocalTexture})
    precondition(decals.map{$0.count}.sorted()==cfg.decals.map{$0.vertices.count}.sorted())
    precondition(stream.count==mesh.vertices.count+cfg.decals.reduce(0){$0+$1.vertices.count})
    cirrusProjection=[cfg.paintSurfaces.count,cfg.rewrittenOccurrences,cfg.decals.map { decal in
       decal.vertices.map { v in [v.position.x,v.position.y,v.position.z,v.normal.x,v.normal.y,v.normal.z,v.uv.x,v.uv.y] }
    }]
 }
 if i==1 {
    let stockBytes=try Data(contentsOf:URL(fileURLWithPath:path))
    let authoredRoles=mesh.airlinerAccentSurfaceIndices
    var seen=[Set<SIMD3<Float>>]()
    for scheme in AircraftFinish.schemes(.heavy) {
       var draft=AircraftFinish.Draft(.factory(.heavy));draft.livery=scheme.rawValue
       draft.github.visible=false;draft.x.visible=false
       let finish=try draft.finish(.heavy),result=try AirlinerPaintAdmission.prepare(stockBytes,finish:finish,artwork:[])
       let dynamic=result.model,painted=try HangarDrawPlan(model:dynamic,profile:.heavy)
       let slots=dynamic.airlinerMaps
       precondition(result.slots.skin==1 && result.slots.wing==9 && result.slots.fin==2 && result.slots.accents==5)
       precondition(painted.exterior.surfaces==body.surfaces && painted.exterior.bounds.center==body.bounds.center && painted.exterior.bounds.size==body.bounds.size)
       precondition(Set(painted.opaque.filter{$0.usesLocalTexture && slots[$0.surface] != nil}.map{$0.surface})==Set(slots.keys))
       // The GLB shares Gold with one FlightDeck primitive. That interior
       // primitive is not drawn in the inspection, so compare exterior colors.
       let exterior=Set(body.surfaces)
       var changed=Set<SIMD3<Float>>()
       precondition(authoredRoles.count==4)
       for (number,range) in mesh.surfaces.enumerated() {
          for index in range.start..<(range.start+range.count) {
             let a=mesh.vertices[index],b=dynamic.vertices[index]
             precondition(a.position==b.position && a.normal==b.normal)
             if authoredRoles.contains(number){changed.insert(SIMD3(b.color.x,b.color.y,b.color.z))}
             else if exterior.contains(number) && slots[number]==nil {precondition(a.color==b.color)}
          }
       }
       seen.append(changed)
    }
    precondition(seen.count==3 && Set(seen).count==3 && seen.allSatisfy{$0.count==2})
    var sponsor=AircraftFinish.Draft(.factory(.heavy))
    sponsor.github = .init(true,"tailfin-demo")
    sponsor.x.visible=false
    let visible=try sponsor.finish(.heavy)
    precondition((try? AirlinerPaintAdmission.prepare(stockBytes,finish:visible,artwork:[]))==nil)
    precondition((try? AirlinerPaintAdmission.prepare(stockBytes,finish:.factory(.light),artwork:[]))==nil)
 }
 assets.append([stock,visible,blades,vec(body.bounds.center),vec(body.bounds.size),counts,textured])
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:[rows,assets,cirrusProjection]))
`);
 execFileSync('swiftc',[...(process.platform==='linux'?['-I','native/Sources/CZlib','-lz']:[]),
  '-I',join(build,'Modules'),swift,...objects,'-o',exe]);
 const paths=process.argv.slice(2);
 assert.ok(paths.length===0 || paths.length===2,'Supply both original local decoded GLBs, Cirrus then A350, or none.');
 const [actual,assets,cirrus]=JSON.parse(execFileSync(exe,[data,...paths],{maxBuffer:10_000_000}));
 const close=(a,b)=>{
   if(Array.isArray(b)){assert.ok(Array.isArray(a));assert.equal(a.length,b.length);a.forEach((x,i)=>close(x,b[i]))}
   else if(typeof b==='number')assert.ok(Math.abs(a-b)<1e-9*Math.max(1,Math.abs(b)),a+' != '+b);
   else assert.equal(a,b);
 };
 let count=0;
 for(let i=0;i<actual.length;i++){
   const expected=reference(fixtures[i]),rows=actual[i];
   // render() is only called on a redraw; the last rendered pose must persist for rejected keys/wheels.
   const views=expected.views.slice();
   let j=0, last=views[j].slice(0,7);
   close(rows.views[0].slice(0,7),last);
   for(const [k,op] of ops.entries()){
      const known=op.type===3 && Object.hasOwn(keyMap,op.key);
      const handled=op.type===3 ? known && !op.modifier:op.type===2 ? !(op.modifier&3):true;
      if(handled) {last=views[++j].slice(0,7); close(rows.views[k+1],views[j]);}
      else {close(rows.views[k+1].slice(0,7),last);assert.equal(rows.views[k+1][7],false);assert.equal(rows.views[k+1][8],rows.views[k][8]);}
      count++;
   }
   assert.equal(j,views.length-1);
   close(rows.lighting,expected.lighting);
   const [sky,glow]=expected.gradients;
   close(rows.colors,[sky[1].map(x=>x[0]),sky[1].map(x=>parseInt(x[1].slice(1),16)),
    glow[1].map(x=>parseInt(x[1].slice(1),16)),glow[0].slice(3)]);
 }
 function assetReference(path,light) {
   const b=readFileSync(path),len=b.readUInt32LE(12),doc=JSON.parse(b.subarray(20,20+len));
   const bin=28+len, top=doc.scenes[doc.scene??0].nodes;
   let total=0,visible=0,blades=0,textured=0;
   const materials={};
   const lo=[Infinity,Infinity,Infinity],hi=lo.map(v=>-v);
   const all=doc.nodes.findIndex(n=>n.name==='Airframe');
   function add(a,b) {return a.map((x,i)=>x+b[i])}
   function cross([x,y,z],[u,v,w]) {return [y*w-z*v,z*u-x*w,x*v-y*u]}
   function transform(n,point,reset) {
    if(n.matrix&&!reset) return [0,1,2].map(i=>n.matrix[i]*point[0]+n.matrix[i+4]*point[1]+n.matrix[i+8]*point[2]+n.matrix[i+12]);
    const p=point.map((x,i)=>x*(n.scale?.[i]??1));
    if(reset)return p;
    const q=n.rotation??[0,0,0,1],c=cross(q,p).map(x=>x*2);
    return add(add(add(p,c.map(x=>x*q[3])),cross(q,c)),n.translation??[0,0,0]);
   }
   function visit(id,chain,body) {
    const node=doc.nodes[id],parents=[...chain,id];
    for(const p of doc.meshes[node.mesh]?.primitives??[]) {
      const pos=doc.accessors[p.attributes.POSITION],n=doc.accessors[p.indices]?.count??pos.count;
      total+=n;
      if(!light&&!body&&id!==all)continue;
      const material=doc.materials[p.material]??{},name=material.name;
      if(!light||name!=='Mat_PropBlur') {
        visible+=n;
        const mode=material.alphaMode??'OPAQUE';
        const style=mode==='MASK'?'cutout':mode==='BLEND'?['GitHub_livery','X_livery'].includes(name)?'decal':'glass':'opaque';
        materials[style]=(materials[style]??0)+n;
        if(material.pbrMetallicRoughness?.baseColorTexture)textured+=n;
      }
      if(light&&name==='Mat_PropBlade')blades+=n;
      assert.equal(pos.componentType,5126);
      const view=doc.bufferViews[pos.bufferView],start=bin+(view.byteOffset??0)+(pos.byteOffset??0);
      for(let i=0;i<pos.count;i++){
        const q=start+i*(view.byteStride??12);
        let xyz=[b.readFloatLE(q),b.readFloatLE(q+4),b.readFloatLE(q+8)];
        for(const id of parents.slice().reverse()){
          xyz=transform(doc.nodes[id],xyz,!light&&id===all);
          if(!light&&id===all)break;
        }
        xyz.forEach((x,i)=>{lo[i]=Math.min(lo[i],x);hi[i]=Math.max(hi[i],x)});
      }
    }
    for(const child of node.children??[])visit(child,parents,body||id===all);
   }
   for(const id of top)visit(id,[],false);
   return [total,visible,blades,lo.map((x,i)=>(x+hi[i])/2),lo.map((x,i)=>hi[i]-x),materials,textured];
 }
 for(const [i,path] of paths.entries()){
   const expected=assetReference(path,i===0);
   assert.deepEqual(assets[i].slice(0,3),expected.slice(0,3));
   for(const j of [3,4])expected[j].forEach((x,k)=>assert.ok(Math.abs(assets[i][j][k]-x)<5e-5,'original mesh bounds differ'));
   assert.deepEqual(assets[i].slice(5),expected.slice(5));
 }
 if(paths.length===2) {
   const file=readFileSync(paths[0]),len=file.readUInt32LE(12);
   const doc=JSON.parse(file.subarray(20,20+len)),bin=file.subarray(28+len);
   const added=new Map();
   const over=projectCirrus(doc,bin,(b,count,type)=>{
      const index=doc.accessors.push({count,type})-1;
      added.set(index,b);
      return index;
   });
   const hull=doc.nodes.find(n=>n.name==='Fuselage_Body');
   const uri=doc.meshes[hull.mesh].primitives.find(p=>doc.materials[p.material].name==='Mat_FuselagePaint');
   const raw=JSON.parse(file.subarray(20,20+len));
   const sourceHull=raw.nodes.find(n=>n.name==='Fuselage_Body');
   const source=raw.meshes[sourceHull.mesh].primitives.find(p=>raw.materials[p.material].name==='Mat_FuselagePaint');
   const [indices,uv]=[raw.accessors[source.indices],raw.accessors[source.attributes.TEXCOORD_0]];
   const [iv,uvv]=[raw.bufferViews[indices.bufferView],raw.bufferViews[uv.bufferView]];
   const readIndex=({5121:'readUInt8',5123:'readUInt16LE',5125:'readUInt32LE'})[indices.componentType];
   const size=({5121:1,5123:2,5125:4})[indices.componentType];
   const rewritten=added.get(uri.attributes.TEXCOORD_0);
   let occurrences=0;
   for(let i=0;i<indices.count;i++) {
      const j=bin[readIndex]((iv.byteOffset??0)+(indices.byteOffset??0)+i*(iv.byteStride??size));
      if(rewritten.readFloatLE(j*8)!==bin.readFloatLE((uvv.byteOffset??0)+(uv.byteOffset??0)+j*(uvv.byteStride??8))) occurrences++;
   }
   assert.deepEqual(cirrus.slice(0,2),[7,occurrences]);
   assert.deepEqual(cirrus[2].map(v=>v.length),over.vertices);
   let words=0,maxDelta=0;
   for(const [i,name] of ['GitHub_livery','X_livery'].entries()){
      const node=doc.nodes.find(n=>n.name===name);
      const p=doc.meshes[node.mesh].primitives[0].attributes;
      const [pos,normal,tex]=[added.get(p.POSITION),added.get(p.NORMAL),added.get(p.TEXCOORD_0)];
      for(const [v,got] of cirrus[2][i].entries()){
         const expected=[0,1,2].map(x=>pos.readFloatLE(v*12+x*4)).concat(
           [0,1,2].map(x=>normal.readFloatLE(v*12+x*4)),[0,1].map(x=>tex.readFloatLE(v*8+x*4)));
         for(let k=0;k<8;k++) {const delta=Math.abs(got[k]-expected[k]); maxDelta=Math.max(maxDelta,delta);words++;}
      }
   }
   assert.ok(maxDelta<=2e-6,'Original projected decal geometry drift: '+maxDelta);
   console.log('Actual Cirrus: '+words+' source projector words, '+occurrences+' wheel-spat UV occurrences; two transparent overlay draws. Max delta '+maxDelta+'.');
 }
 console.log(`${count} original preview pose/zoom/key/wheel actions matched, eight viewport/stage combinations and Metal near/far projection checked; ${paths.length} actual local aircraft verified by vertex bounds, surface/material membership, embedded paint, alpha and depth order.`);
}finally{rmSync(root,{recursive:true,force:true})}
