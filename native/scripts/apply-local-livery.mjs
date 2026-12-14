// Build a new GLB from a caller-supplied local aircraft and verified local paint maps.

import {linkSync,lstatSync,mkdtempSync,realpathSync,rmSync,writeFileSync} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {bounds,pngDimensions,readLocal,sha,upstream} from './bake-local-livery.mjs';
import {projectCirrus} from './cirrus-projection.mjs';
const maximum=32*1024*1024;
export function parseGLB(data) {
  if(data.length<28||data.length>maximum||data.readUInt32LE(0)!==0x46546c67||
     data.readUInt32LE(4)!==2||data.readUInt32LE(8)!==data.length||data.readUInt32LE(16)!==0x4e4f534a)
    throw Error('Expected bounded glTF 2 binary.');
  const n=data.readUInt32LE(12),p=20+n;
  if(n%4||n>1_500_000||p+8>data.length||data.readUInt32LE(p+4)!==0x004e4942||
     data.readUInt32LE(p)!==data.length-p-8)throw Error('Expected one internal BIN chunk.');
  const doc=JSON.parse(data.toString('utf8',20,p));
  if(doc?.asset?.version!=='2.0'||doc.buffers?.length!==1||Object.hasOwn(doc.buffers[0],'uri')||
     !Number.isInteger(doc.buffers[0].byteLength)||doc.buffers[0].byteLength<0||doc.buffers[0].byteLength>data.length-p-8||
     doc.images?.some(img=>Object.hasOwn(img,'uri'))||doc.extensionsRequired?.length||
     !Array.isArray(doc.meshes)||!Array.isArray(doc.materials)||!Array.isArray(doc.bufferViews)||
     !Array.isArray(doc.accessors))throw Error('Expected a self-contained supported local GLB, not external or Draco data.');
  return {doc,bin:data.subarray(p+8,p+8+doc.buffers[0].byteLength)};
}
export function encodeGLB(doc,bytes) {
  const text=Buffer.from(JSON.stringify(doc));
  if(text.length>1_499_997)throw Error('JSON exceeds GLB import budget.');
  const json=Buffer.concat([text,Buffer.alloc((-text.length)&3,32)]);
  const bin=Buffer.concat([bytes,Buffer.alloc((-bytes.length)&3)]);
  const head=Buffer.alloc(20),chunk=Buffer.alloc(8);
  const length=28+json.length+bin.length;
  if(length>maximum)throw Error('Output exceeds current native GLB import budget.');
  head.writeUInt32LE(0x46546c67,0);head.writeUInt32LE(2,4);head.writeUInt32LE(length,8);
  head.writeUInt32LE(json.length,12);head.writeUInt32LE(0x4e4f534a,16);
  chunk.writeUInt32LE(bin.length,0);chunk.writeUInt32LE(0x004e4942,4);
  return Buffer.concat([head,json,chunk,bin]);
}
export function apply({directory,input,output,projectWing=false,embedFinish=false}) {
  const folder=resolve(directory),out=resolve(output),parent=dirname(out);
  if(realpathSync(folder)!==folder||!lstatSync(folder).isDirectory()||realpathSync(parent)!==parent)
    throw Error('Expected local directories, not symlinks.');
  const manifest=JSON.parse(readLocal(join(folder,'paint.json'),16384));
  const spec=Object.hasOwn(bounds,manifest.aircraft)?bounds[manifest.aircraft]:null;
  if(manifest.schema!==1||manifest.source!==upstream||!spec||!manifest.maps||
     Object.keys(manifest.maps).length!==Object.keys(spec).length)throw Error('Invalid local paint pack.');
  const maps={};
  for(const [name,wh] of Object.entries(spec)) {
    const m=manifest.maps[name],file=name+'.png';
    if(m?.file!==file||m.width!==wh[0]||m.height!==wh[1])throw Error('Unknown map path or dimensions.');
    const bytes=readLocal(join(folder,file),24_000_000);
    if(pngDimensions(bytes).some((v,i)=>v!==wh[i])||sha(bytes)!==m.sha256)throw Error('Map integrity check failed.');
    maps[name]=bytes;
  }
  const {doc,bin}=parseGLB(readLocal(input,maximum));
  doc.images??=[];doc.textures??=[];
  if(!Array.isArray(doc.images)||!Array.isArray(doc.textures))throw Error('Invalid texture table.');
  const chunks=[bin];let length=bin.length;
  function append(bytes,count,type){
    const pad=Buffer.alloc((-length)&3);chunks.push(pad,bytes);length+=pad.length;
    const bufferView=doc.bufferViews.push({buffer:0,byteOffset:length,byteLength:bytes.length})-1;
    length+=bytes.length;
    if(length>maximum)throw Error('Projected geometry exceeds native GLB budget.');
    return doc.accessors.push({bufferView,componentType:5126,count,type})-1;
  }
  if(projectWing&&manifest.aircraft!=='sr22t')throw Error('Wing projection only applies to Cirrus.');
  const projection=projectWing?projectCirrus(doc,bin,append):undefined;
  const parts=doc.meshes.flatMap(mesh=>mesh.primitives);
  const bound=new Set();
  for(const [index,material] of doc.materials.entries()) {
    const name=material.name;
    if(!Object.hasOwn(maps,name))continue;
    const used=parts.filter(primitive=>primitive.material===index);
    if(!used.length)continue;
    if(used.some(primitive=>!Number.isInteger(primitive.attributes?.TEXCOORD_0)||
                           !doc.accessors[primitive.attributes.TEXCOORD_0]))throw Error('Matching surfaces require authored TEXCOORD_0.');
    if(['GitHub_livery','X_livery'].includes(name)&&!['MASK','BLEND'].includes(material.alphaMode))
      throw Error('Native wing decals need authored MASK or dedicated BLEND geometry; no opaque sticker fallback.');
    const map=maps[name],pad=Buffer.alloc((-length)&3);chunks.push(pad,map);length+=pad.length;
    const bufferView=doc.bufferViews.push({buffer:0,byteOffset:length,byteLength:map.length})-1;
    length+=map.length;
    const source=doc.images.push({bufferView,mimeType:'image/png'})-1;
    const prev=material.pbrMetallicRoughness?.baseColorTexture?.index;
    const sampler=doc.textures[prev]?.sampler;
    const texture=doc.textures.push({source,...(sampler===undefined?{}:{sampler})})-1;
    material.pbrMetallicRoughness={...material.pbrMetallicRoughness,
      baseColorFactor:[1,1,1,material.alphaMode==='BLEND'?.94:1],baseColorTexture:{index:texture}};
    bound.add(name);
  }
  const required=manifest.aircraft==='sr22t'?['Mat_FuselagePaint']:['Skin','Wing','Fin'];
  if(required.some(name=>!bound.has(name)))throw Error('The caller-supplied GLB lacks one or more original paint surfaces.');
  const total=length;
  if(total>maximum)throw Error('Combined textures exceed the native GLB budget.');
  doc.buffers[0].byteLength=total;
  const unbound=Object.keys(spec).filter(name=>!bound.has(name));
  if(embedFinish){
    if(doc.extras!==undefined&&(!doc.extras||typeof doc.extras!=='object'||Array.isArray(doc.extras)))
      throw Error('Cannot safely add a Hangar seal to this GLB metadata.');
    doc.extras={...doc.extras,tailfinLocalFinish:{source:upstream,aircraft:manifest.aircraft,
      finish:manifest.finish,bound:[...bound],unbound}};
  }
  const result=encodeGLB(doc,Buffer.concat(chunks,total));
  const stage=mkdtempSync(join(parent,'.tailfin-livery-'));
  try {
    const candidate=join(stage,'plane.glb');writeFileSync(candidate,result,{flag:'wx',mode:0o600});
    linkSync(candidate,out); // no replacement even if a competing process creates the destination
  } finally {rmSync(stage,{recursive:true,force:true});}
  return {aircraft:manifest.aircraft,bound:[...bound],unbound,bytes:result.length,projection};
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [directory,input,output,mode]=process.argv.slice(2);
  if(!output||process.argv.length>6||(mode&&mode!=='--project-cirrus'))throw Error('Usage: PAINT_DIRECTORY AIRFRAME.glb NEW_OUTPUT.glb [--project-cirrus]');
  console.log(JSON.stringify(apply({directory,input,output,projectWing:mode==='--project-cirrus'})));
}
