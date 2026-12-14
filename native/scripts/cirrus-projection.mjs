// Project the exact Tailfin Cirrus wing sheets using the six ordered clipping
// planes and winding cases of three.js DecalGeometry (MIT, mrdoob/three.js r187).
export const sides=[[-1,'GitHub_livery'],[1,'X_livery']];
const size=[2.39,.37,.92], c=Math.cos(-Math.PI/2),s=Math.sin(-Math.PI/2);
const lerp=(a,b,t)=>a.map((v,i)=>v+t*(b[i]-v));
const dot=(a,b)=>a.reduce((acc,v,i)=>acc+v*b[i],0);
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const unit=a=>{const l=Math.hypot(...a);if(!l)throw Error('Invalid decal normal.');return a.map(v=>v/l);};
export function project(triangles,side){
  const x=side*3.26,projector=p=>[p[0]-x,c*(p[1]-.16)+s*p[2],-s*(p[1]-.16)+c*p[2]];
  const output=[],f=Math.fround;
  for(const input of triangles){
    let faces=[input.map(v=>({p:projector(v.p),n:v.n}))];
    for(const [axis,sign] of [[0,1],[0,-1],[1,1],[1,-1],[2,1],[2,-1]]){
      const next=[];
      for(const face of faces){
        const d=face.map(v=>v.p[axis]*sign-size[axis]/2),outside=d.map(v=>v>0);
        const hits=outside.filter(Boolean).length;
        const clip=(i,j)=>{const t=d[i]/(d[i]-d[j]);return {p:lerp(face[i].p,face[j].p,t),n:lerp(face[i].n,face[j].n,t)};};
        if(hits===0)next.push(face);
        if(hits===1){
          const i=outside.indexOf(true);
          if(i===0){const a=clip(0,1),b=clip(0,2);next.push([face[1],face[2],a],[b,a,face[2]]);}
          if(i===1){const a=clip(1,0),b=clip(1,2);next.push([a,face[2],face[0]],[face[2],a,b]);}
          if(i===2){const a=clip(2,0),b=clip(2,1);next.push([face[0],face[1],a],[b,a,face[1]]);}
        }
        if(hits===2){const i=outside.indexOf(false);next.push([face[i],clip(i,(i+1)%3),clip(i,(i+2)%3)]);}
      }
      faces=next;
    }
    for(const face of faces){
      if(f(face[0].n[1])<=.64)continue; // the original top-facing triangle test
      for(const {p,n} of face)output.push({
        p:[f(p[0]+x),f(c*p[1]-s*p[2]+.16),f(s*p[1]+c*p[2])],
        n:n.map(f),uv:[f(.5+p[0]/size[0]),f(.5+p[1]/size[1])],
      });
      if(output.length>125_000)throw Error('Projected decal exceeds the vertex budget.');
    }
  }
  return output;
}
const identity=[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1];
const matrix=n=>{
  if(n.matrix){if(n.matrix.length!==16||!n.matrix.every(Number.isFinite))throw Error('Invalid transform.');return n.matrix;}
  const [x,y,z,w]=n.rotation??[0,0,0,1],[a,b,d]=n.scale??[1,1,1],[tx,ty,tz]=n.translation??[0,0,0];
  const values=[(1-2*y*y-2*z*z)*a,(2*x*y+2*w*z)*a,(2*x*z-2*w*y)*a,0,
    (2*x*y-2*w*z)*b,(1-2*x*x-2*z*z)*b,(2*y*z+2*w*x)*b,0,
    (2*x*z+2*w*y)*d,(2*y*z-2*w*x)*d,(1-2*x*x-2*y*y)*d,0,tx,ty,tz,1];
  if(!values.every(Number.isFinite))throw Error('Invalid transform.');return values;
};
const mul=(a,b)=>a.map((_,i)=>[0,1,2,3].reduce((acc,j)=>acc+a[j*4+i%4]*b[(i>>2)*4+j],0));
const position=(p,m)=>[0,1,2].map(i=>p[0]*m[i]+p[1]*m[i+4]+p[2]*m[i+8]+m[i+12]);
const normal=(p,m)=>{
  const a=m.slice(0,3),b=m.slice(4,7),c=m.slice(8,11);
  const u=cross(b,c),v=cross(c,a),w=cross(a,b),d=dot(a,u);
  if(!Number.isFinite(d)||Math.abs(d)<1e-12)throw Error('Degenerate wing transform.');
  return unit([0,1,2].map(i=>(p[0]*u[i]+p[1]*v[i]+p[2]*w[i])/d));
};
function accessor(doc,bin,i,type,required){
  const a=doc.accessors[i],v=doc.bufferViews[a?.bufferView];
  const count=a?.count,dims=type==='SCALAR'?1:type==='VEC2'?2:3,bytes={5121:1,5123:2,5125:4,5126:4}[a?.componentType];
  const base=(v?.byteOffset??0)+(a?.byteOffset??0),stride=v?.byteStride??dims*bytes;
  if(a?.type!==type||!required.includes(a.componentType)||a.normalized||a.sparse||v?.buffer!==0||
     !Number.isSafeInteger(count)||count<1||count>750_000||
     !Number.isSafeInteger(base)||base<0||!Number.isSafeInteger(stride)||stride<dims*bytes||
     !Number.isSafeInteger(v.byteLength)||base+stride*(count-1)+dims*bytes>(v.byteOffset??0)+v.byteLength||
     base+stride*(count-1)+dims*bytes>bin.length)throw Error('Unsupported wing vertex data.');
  const read={5121:'readUInt8',5123:'readUInt16LE',5125:'readUInt32LE',5126:'readFloatLE'}[a.componentType];
  return {count,get(j){
    if(!Number.isInteger(j)||j<0||j>=count)throw Error('Invalid wing vertex index.');
    const result=Array.from({length:dims},(_,k)=>bin[read](base+stride*j+k*bytes));
    if(!result.every(Number.isFinite))throw Error('Non-finite wing data.');
    return result;
  }};
}
export function projectCirrus(doc,bin,append){
  const scene=doc.scenes?.[doc.scene??0];
  if(!scene?.nodes?.length||doc.materials.some(m=>sides.some(([,name])=>m.name===name)))
    throw Error('Expected an unmodified Cirrus scene without existing decal materials.');
  let hulls=0,wings=0,rewritten=0,selectedVertices=0;
  const result=[[],[]],visited=new Set();
  function visit(id,parent,inHull,depth){
    if(visited.has(id)||depth>32||!doc.nodes?.[id])throw Error('Invalid Cirrus hierarchy.');
    visited.add(id);
    const n=doc.nodes[id],local=matrix(n),world=mul(parent,local);
    const match=n.name==='Fuselage_Body';if(match)hulls++;
    if((match||inHull)&&n.mesh!==undefined){
      if(!doc.meshes[n.mesh]?.primitives)throw Error('Invalid Cirrus mesh.');
      // Upstream traversal skips grouped/multi-material submeshes; split GLB primitives
      // are treated as their distinct glTF loader meshes.
      const src=doc.meshes[n.mesh];
      if(src.primitives.some(p=>doc.materials[p.material]?.name==='Mat_FuselagePaint')){
        n.mesh=doc.meshes.push({...src,primitives:src.primitives.map(p=>({...p,attributes:{...p.attributes}}))})-1;
      }
      for(const p of doc.meshes[n.mesh].primitives){
        if(doc.materials[p.material]?.name!=='Mat_FuselagePaint')continue;
        if((p.mode??4)!==4||p.extensions?.KHR_draco_mesh_compression)throw Error('Decode Cirrus geometry before projection.');
        const a=accessor(doc,bin,p.attributes.POSITION,'VEC3',[5126]);
        const b=accessor(doc,bin,p.attributes.NORMAL,'VEC3',[5126]);
        const uv=accessor(doc,bin,p.attributes.TEXCOORD_0,'VEC2',[5126]);
        const indices=p.indices===undefined?null:accessor(doc,bin,p.indices,'SCALAR',[5121,5123,5125]);
        const count=indices?.count??a.count;
        if(count%3||a.count!==b.count||a.count!==uv.count||selectedVertices+count>750_000)throw Error('Invalid Cirrus wing dimensions.');
        selectedVertices+=count;wings++;
        const transformed=Array.from({length:a.count},(_,j)=>({p:position(a.get(j),world),n:normal(b.get(j),world)}));
        const copy=Buffer.alloc(uv.count*8);
        for(let j=0;j<uv.count;j++){
          let [x,y]=uv.get(j);
          // glTF TEXCOORD_0 is read directly by the upstream GLTFLoader.
          if(x>=.359&&x<=.461&&y>=.2&&y<=.29&&transformed[j].p[1]<-.7){x=.163+(x-.36)*.109;rewritten++;}
          copy.writeFloatLE(x,j*8);copy.writeFloatLE(y,j*8+4);
        }
        p.attributes.TEXCOORD_0=append(copy,uv.count,'VEC2');
        const triangles=[];
        for(let i=0;i<count;i+=3)triangles.push([0,1,2].map(k=>transformed[indices?indices.get(i+k)[0]:i+k]));
        for(let side=0;side<2;side++){
          const candidate=project(triangles,sides[side][0]);
          if(candidate.length+result[side].length>125_000)throw Error('Cirrus decal budget exceeded.');
          // Do not spread a potentially large array as arguments.
          for(const v of candidate)result[side].push(v);
        }
      }
    }
    for(const child of n.children??[])visit(child,world,inHull||match,depth+1);
  }
  for(const root of scene.nodes)visit(root,identity,false,0);
  if(hulls!==1||!wings||result.some(v=>!v.length))throw Error('Could not project both decals on the original Cirrus wing geometry.');
  result.forEach((vertices,i)=>{
    const name=sides[i][1];
    function pack(field,width){
      const bytes=Buffer.alloc(vertices.length*width*4);
      vertices.forEach((row,j)=>row[field].forEach((v,k)=>bytes.writeFloatLE(v,(j*width+k)*4)));
      return append(bytes,vertices.length,'VEC'+width);
    }
    const attributes={POSITION:pack('p',3),NORMAL:pack('n',3),TEXCOORD_0:pack('uv',2)};
    const material=doc.materials.push({name,alphaMode:'BLEND',
      pbrMetallicRoughness:{baseColorFactor:[1,1,1,.94],roughnessFactor:.32,metallicFactor:.13}})-1;
    const mesh=doc.meshes.push({primitives:[{attributes,material}]})-1;
    scene.nodes.push(doc.nodes.push({name,mesh})-1);
  });
  return {wings,rewritten,vertices:result.map(v=>v.length)};
}
