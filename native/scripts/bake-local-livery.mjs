// Run only pinned MIT project paint recipes in a fresh, offline local Canvas profile.
// Run with Node 24+: node native/scripts/bake-local-livery.mjs CHROME AIRCRAFT FINISH BASE_PNG|- NEW_DIRECTORY
import {execFileSync} from 'node:child_process';
import {closeSync,fstatSync,lstatSync,mkdtempSync,mkdirSync,openSync,readSync,realpathSync,rmSync,writeFileSync,constants} from 'node:fs';
import {dirname,join,resolve} from 'node:path';
import {tmpdir} from 'node:os';
import {stripTypeScriptTypes} from 'node:module';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';

export const upstream='522c6550e0181cd64bef41434d4a724f6037a105';
export const bounds={
  sr22t:{Mat_FuselagePaint:[4096,4096],GitHub_livery:[1536,256],X_livery:[1536,256]},
  'a350-1000':{Skin:[4096,1024],Wing:[2048,1024],Fin:[2048,1024]},
};
const root=fileURLToPath(new URL('../..',import.meta.url));
export function readLocal(path,cap) {
  if(realpathSync(path)!==resolve(path)||!lstatSync(path).isFile())throw Error('Expected a local regular file, no symlinks.');
  const fd=openSync(path,constants.O_RDONLY|constants.O_NOFOLLOW);
  try {
    const s=fstatSync(fd);
    if(!s.isFile()||s.size<1||s.size>cap)throw Error('File exceeds its local input budget.');
    const data=Buffer.alloc(s.size);
    for(let pos=0;pos<s.size;) {
      const bytes=readSync(fd,data,pos,s.size-pos,null);
      if(bytes===0)throw Error('File truncated while reading.');
      pos+=bytes;
    }
    if(fstatSync(fd).size!==s.size)throw Error('File grew while reading.');
    if(data.length!==s.size)throw Error('File changed while reading.');
    return data;
  } finally {closeSync(fd);}
}
export function pngDimensions(data) {
  if(data.length<33||data.subarray(0,8).toString('hex')!=='89504e470d0a1a0a'||
     data.readUInt32BE(8)!==13||data.toString('ascii',12,16)!=='IHDR')throw Error('Expected an ordinary PNG.');
  return [data.readUInt32BE(16),data.readUInt32BE(20)];
}
export const sha=data=>createHash('sha256').update(data).digest('hex');
const source=p=>execFileSync('git',['show',`${upstream}:${p}`],{cwd:root,encoding:'utf8',maxBuffer:500_000});
const js=p=>stripTypeScriptTypes(source(p),{mode:'strip'}).replace(/^import\b[^;]*;\s*$/gm,'').replace(/^export /gm,'');
export function program() {
  const lineup=source('src/config/fleet.catalog.ts');
  const fleet={};
  for(const id of Object.keys(bounds)) {
    const b=lineup.match(new RegExp(`['"]?${id}['"]?\\s*:\\s*\\{([\\s\\S]*?)liveries:\\s*(\\[[^\\]]+\\])`));
    if(!b)throw Error('Pinned manifest missing aircraft.');
    fleet[id]={model:b[1].match(/model: '([^']+)'/)[1],tag:b[1].match(/tag: '([^']+)'/)[1],
      liveries:JSON.parse(b[2].replaceAll("'",'"'))};
  }
  const files=['config/liveries.catalog','platform/records','config/brand','aircraft/finish','aircraft/lettering',
    'aircraft/felix-signature','aircraft/github-mark','aircraft/markings','aircraft/paint-patterns'];
  const wrap=(p,what)=>`(()=>{${js('src/aircraft/models/'+p+'/paint.ts')};return ${what};})()`;
  return `const FLEET=${JSON.stringify(fleet)};\n`+files.map(p=>js('src/'+p+'.ts')).join('\n')+
    `\nconst buildAirliner=${wrap('a350','airlinerRig')};const buildCirrus=${wrap('sr22t','cirrusRig')};`;
}
const paint=async({profile,raw,base})=>{
  let rig;
  if(profile==='sr22t') {
    const image=new Image();image.src='data:image/png;base64,'+base;await image.decode();
    rig=buildCirrus(image,FLEET[profile].model);
  } else rig=buildAirliner(FLEET[profile].model,FLEET[profile].tag);
  const result={finish:readFinish(profile,raw),maps:{}};
  for(const [name,surface] of rig.surfaces) {
    const canvas=document.createElement('canvas');canvas.width=surface.width;canvas.height=surface.height;
    surface.draw(canvas.getContext('2d',{alpha:true}),result.finish);
    let ready=canvas;
    // glTF maps use top-left image orientation; bake the original CanvasTexture flip into the PNG.
    if(surface.flipY) {
      ready=document.createElement('canvas');ready.width=canvas.width;ready.height=canvas.height;
      const c=ready.getContext('2d');c.translate(0,ready.height);c.scale(1,-1);c.drawImage(canvas,0,0);
    }
    result.maps[name]=ready.toDataURL('image/png').slice(22);
  }
  return result;
};
export function bake({chrome,profile,finish,base,output}) {
  if(!Object.hasOwn(bounds,profile))throw Error('Expected sr22t or a350-1000.');
  const blob=base==='-'?null:readLocal(base,24_000_000);
  if(profile==='sr22t') {
    if(!blob||pngDimensions(blob).some(v=>v<1||v>4096))throw Error('Cirrus requires an explicitly supplied original fuselage PNG.');
  } else if(blob)throw Error('A350 recipe does not take a base PNG.');
  const raw=JSON.parse(readLocal(finish,16384));
  const dest=resolve(output);
  if(realpathSync(dirname(dest))!==dirname(dest))throw Error('Destination parent must be a local non-symlink directory.');
  const folder=mkdtempSync(join(tmpdir(),'tailfin-paint-'));
  try {
    const html=join(folder,'paint.html');
    const body=`<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'nonce-paint'; img-src data:"><body><pre id="result"></pre><script nonce="paint">`+
      program().replaceAll('</script','<\\/script')+'\nconst request='+JSON.stringify({profile,raw,base:blob?.toString('base64')}).replaceAll('<','\\u003c')+
      `;(${paint.toString()})(request).then(v=>document.getElementById('result').textContent=JSON.stringify(v),e=>document.getElementById('result').textContent=JSON.stringify({error:String(e)}));</script>`;
    writeFileSync(html,body,{flag:'wx',mode:0o600});
    const out=execFileSync(resolve(chrome),['--headless','--disable-gpu','--disable-background-networking','--no-first-run',
      '--disable-component-update','--no-proxy-server','--host-resolver-rules=MAP * ~NOTFOUND','--virtual-time-budget=30000',
      '--user-data-dir='+join(folder,'profile'),'--dump-dom',pathToFileURL(html).href],
      {encoding:'utf8',maxBuffer:128_000_000,timeout:90000,stdio:['ignore','pipe','pipe']});
    const node=out.match(/<pre id="result">([^<]+)<\/pre>/);
    if(!node)throw Error('Canvas recipe returned no output.');
    const result=JSON.parse(node[1].replaceAll('&lt;','<').replaceAll('&gt;','>').replaceAll('&amp;','&'));
    if(result.error)throw Error(result.error);
    const manifest={schema:1,source:upstream,aircraft:profile,finish:result.finish,maps:{}};
    const encoded=[];
    for(const [name,wh] of Object.entries(bounds[profile])) {
      const data=Buffer.from(result.maps[name],'base64');
      if(data.length>24_000_000||pngDimensions(data).some((v,i)=>v!==wh[i]))throw Error('Unexpected paint PNG dimensions.');
      const file=name+'.png';manifest.maps[name]={file,width:wh[0],height:wh[1],sha256:sha(data)};
      encoded.push([file,data]);
    }
    mkdirSync(dest,{mode:0o700});
    try {
      for(const [path,data] of encoded)writeFileSync(join(dest,path),data,{flag:'wx',mode:0o600});
      writeFileSync(join(dest,'paint.json'),JSON.stringify(manifest,null,2)+'\n',{flag:'wx',mode:0o600});
    } catch(e) {rmSync(dest,{recursive:true,force:true});throw e;}
    return manifest;
  } finally {rmSync(folder,{recursive:true,force:true});}
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [chrome,profile,finish,base,output]=process.argv.slice(2);
  if(!output||process.argv.length!==7)throw Error('Usage: CHROME AIRCRAFT FINISH.json BASE.png|- NEW_DIRECTORY');
  console.log(JSON.stringify(bake({chrome,profile,finish,base,output})));
}
