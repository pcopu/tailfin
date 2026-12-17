// Assemble an offline operator for Felix Yang's pinned MIT Tailfin compositor.
// This only generates a source operator; it never downloads or bundles data.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';

const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const src=p=>execFileSync('git',['show',pin+':'+p],{
  encoding:'utf8',env:{...process.env,GIT_NO_LAZY_FETCH:'1'}
});
const stock=src('src/world/streaming/atlas-compositor.ts');
const geoText=src('src/world/geo-math.ts');
const cut=(text,first,last)=>{
  const a=text.indexOf(first),b=text.indexOf(last,a+first.length);
  assert(a>=0&&b>a,[first,last]);return text.slice(a,b);
};
const js=text=>stripTypeScriptTypes(text).replaceAll(/^export /gm,'');
const compositor=js(cut(geoText,'export function localOffsetToTileFrac','export function classifyActiveRegion')+
 '\n'+stock.slice(stock.indexOf('export interface PolarScratchCanvas')));
assert(!compositor.includes('</script'));
assert.match(stock,/ctx\.drawImage\(tile, dx - 0\.35, dy - 0\.35, dw \+ 0\.7, dh \+ 0\.7\)/);

// Exact binary64 words independently taken from the browser GeoTransform at
// the stock Alpine origin. Do not use a different host libm's last bits.
const chart={normX0:0, normY0:0, normPerMeter:0,latDeg:46.58,worldCenterX:0,worldCenterZ:0};
for(const [key,word] of Object.entries({normX0:'3fe0b596de8ca11c',normY0:'3fd69e99bd4082c5',normPerMeter:'3e637d93fa633594'}))
  chart[key]=Buffer.from(word,'hex').readDoubleBE();
const constants=src('src/world/world-constants.ts');
const atlasSides=['BASE','MID','DETAIL'].map(t=>Number(constants.match(new RegExp('export const '+t+'_COLOR_SIZE = (\\d+);'))?.[1]));
assert.deepEqual(atlasSides,[2048,4096,4096]);
const constantsJS=js(constants.split('\n').filter(s=>/^export const (?:DETAIL_|FAR_|MID_)/.test(s))
 .filter(s=>!s.includes('=>')).join('\n'));
const calc=src('src/world/streaming/tile-layout.ts');
const originalImageryZoom=js(cut(constants,'export const imageryZoom','export const ESRI_IMAGERY_URL'));
const makeLayout=new Function('geo',constantsJS+'\n'+originalImageryZoom+'\n'
 +js(calc.slice(calc.indexOf('const CLOSE =')))+'\nreturn tileLayout(geo,detailProfile(7000));');
const sourceLayout=makeLayout(chart);
const levels=[sourceLayout.farColors,sourceLayout.midColors,sourceLayout.detailColors];
assert.deepEqual(levels,[[9,10],[9,10,12,13],[9,10,12,13,14]]);
const native=process.env.TAILFIN_METAL_BIN ?? 'native/.build/debug/TailfinMetal';
const plan=JSON.parse(execFileSync(native,['--plan-alpine-source'],{encoding:'utf8'}));
assert(plan.boundsOnly&&!plan.rendered&&!plan.provider);
const bindings=plan.bands.map((band,i)=>{
  const [cx,cz]=band.center,half=band.span/2,n=atlasSides[i],x=cx-half,z=cz-half;
  assert.deepEqual([band.name, cx,cz,band.span,band.imagery.zoom],[
    ['far','mid','detail'][i],[6000,1500,500][i],[0,-6000,-8500][i],[220000,64000,28000][i],levels[i].at(-1)]);
  const word=v=>{const b=Buffer.alloc(8);b.writeDoubleBE(v===0?0:v);return b.readBigUInt64BE().toString(16);};
  return {tier:band.name,n,bytes:n*n*4,zooms:levels[i],rect:{minX:x,minZ:z,maxX:x+band.span,maxZ:z+band.span},
    filename:[band.name,...[x,z,band.span].map(word),band.elevation.zoom,band.imagery.zoom].join('-')+'.rgba'};
});

const deviceFns='const TILE_PX=256,POLAR_FALLBACK_LAT=85.05112878;'
 +'const isPolarLatitude=lat=>Math.abs(lat)>POLAR_FALLBACK_LAT;'
 +'const isValidTileY=(y,z)=>y>=0&&y<2**z;'
 +'const clampCPU=(x,a,b)=>Math.min(b,Math.max(a,x));'
 +'function evaluatePolarElevation(){throw Error("Unadmitted polar photo");}'
 +'function fbm3CPU(){throw Error("No synthetic photo fallback");}';
const compile=doc=>new Function('document',deviceFns+compositor+'\nreturn {createPolarScratchCanvas,compositeGlobalColorAtlas};')(doc);
function planDraws(binding, present) {
  const draws=[],fills=[];
  const ctx={createLinearGradient(){return {addColorStop(){}};}, createImageData(){return {};},
   drawImage(img,...box){draws.push({tile:img.key,box,filter:this.imageSmoothingQuality});},
   fillRect(...box){fills.push({paint:this.fillStyle,box});}};
  const canvas={width:binding.n,getContext(){return ctx;}};
  const {createPolarScratchCanvas,compositeGlobalColorAtlas}=compile({createElement:()=>({getContext:()=>ctx})});
  const queries=new Set();
  const loader={
    peekColorCached(z,x,y){const key=z+'/'+x+'-'+y+'.rgb';queries.add(key);return present?.(key)===false?null:{key};},
    isFallbackColor(){return false;}
  };
  compositeGlobalColorAtlas(canvas,createPolarScratchCanvas(),binding.rect,chart,loader,binding.zooms);
  return {queries:[...queries].sort(),draws,fills};
}
const bands=bindings.map(b=>{
  const result=planDraws(b);
  assert(result.queries.length>result.draws.length && result.draws.length>20);
  assert(result.draws.every(t=>t.tile && t.box.length===4 && t.box.every(Number.isFinite)));
  // With a complete loaded cache no feather-scratch mask is painted.
  assert.deepEqual(result.fills,[{paint:'#09233c',box:[0,0,b.n,b.n]}]);
  return {...b,tiles:result.queries,draws:result.draws.length};
});
const tiles=[...new Set(bands.flatMap(b=>b.tiles))].sort();
assert.equal(tiles.length,1224);
assert.deepEqual(bands.map(b=>[b.tiles.length,b.draws]),[[194,100],[670,429],[583,293]]);
const receipt={version:1,upstream:pin,rendered:false,provider:false,colorEncoding:'srgb-rgba8',
  cachePolicy:'fully-loaded original parent/neighbor compositor, pinned first Alpine view',
  sourceTileBytes:196608,plannedInputBytes:196608*tiles.length,tiles,bands};

const mode=process.argv[2]??'--plan';
if((mode==='--plan' || mode==='--self-test') && process.argv.length<=3){
  if(mode==='--self-test'){
    // Evict precisely one real child/neighbor; the source must expose the
    // draw difference, rather than treating a high-zoom-only pack as complete.
    const near=bands[2],pick=planDraws(near).draws.find(x=>x.tile.startsWith('14/'));
    assert(pick);
    const removed=planDraws(near,key=>key!==pick.tile);
    assert(!removed.draws.some(d=>d.tile===pick.tile));
    assert(removed.draws.some(d=>d.tile?.startsWith('13/')));
    assert(removed.fills.length>1);
    assert.deepEqual(bands.map(b=>b.bytes),[16_777_216,67_108_864,67_108_864]);
    console.log(JSON.stringify({rendered:false,provider:false,tiles:tiles.length,
        perBand:bands.map(b=>[b.tier,b.tiles.length,b.draws,b.bytes]),missingFineChangesReference:true}));
  } else console.log(JSON.stringify(receipt,null,2));
} else if(mode==='--stage' && process.argv.length===4) {
  const body='const receipt='+JSON.stringify(receipt)+';\nconst chart='+JSON.stringify(chart)+';\n'
    +deviceFns+compositor+'\n'+browserMain.toString()+'\nvoid browserMain();';
  const csp=createHash('sha256').update(body).digest('base64');
  const page='<!doctype html><html lang="en"><meta charset="utf-8">'
    +'<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'sha256-'+csp+'\'">'
    +'<title>Offline Alpine imagery composer</title><h1>Offline Alpine imagery composer</h1>'
    +'<p>Select only your authorized local stock RGB tile directory. Nothing uploads. The source imagery must already exist locally.</p>'
    +'<label>Local source pack <input type="file" webkitdirectory id="input"></label><p id="status" aria-live="polite"></p>'
    +'<ul id="out"></ul><script>'+body+'</script>';
  writeFileSync(process.argv[3],page,{flag:'wx'});
  console.log(JSON.stringify({staged:true,rendered:false,provider:false,sha256:createHash('sha256').update(page).digest('hex')}));
} else throw Error('Usage: prepare-alpine-color.mjs --plan | --self-test | --stage NEW.html');

async function browserMain(){
  const $=id=>document.getElementById(id),label=$('status'),out=$('out'),picker=$('input');
  const digest=async b=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',b)),x=>x.toString(16).padStart(2,'0')).join('');
  const canvas=(n,alpha)=>{
    const c=document.createElement('canvas');c.width=c.height=n;
    const ctx=c.getContext('2d',{alpha,colorSpace:'srgb'});
    if(!ctx) throw Error('Browser 2D Canvas is unavailable');
    return [c,ctx];
  };
  let urls=[];
  async function prepare(){
    picker.disabled=true;out.replaceChildren();
    for(const url of urls) URL.revokeObjectURL(url);
    urls=[];
    try{
      if(!globalThis.crypto?.subtle) throw Error('Open the tool in a secure local browser.');
      const files=new Map();
      for(const f of picker.files){
        const path=f.webkitRelativePath.split('/').slice(1).join('/');
        if(files.has(path)) throw Error('Ambiguous local input.');
        files.set(path,f);
      }
      const stamp=files.get('source-revision');
      if(!stamp || stamp.size>81) throw Error('A valid source-revision is required.');
      const revision=await stamp.text();
      if(!/^[A-Za-z0-9._-]{1,80}\n$/.test(revision)) throw Error('Invalid source-revision.');
      for(const t of receipt.tiles){
        if(files.get('imagery/'+t)?.size!==receipt.sourceTileBytes) throw Error('Missing or wrong-size authorized imagery: '+t);
      }
      const results=[];
      for(const band of receipt.bands){
        label.textContent='Composing '+band.tier+' from the full local cache…';
        const present=new Map(),inputs=[];
        for(const t of band.tiles){
          const bytes=new Uint8Array(await files.get('imagery/'+t).arrayBuffer());
          if(bytes.length!==receipt.sourceTileBytes) throw Error('Source disappeared.');
          const [tile,ctx]=canvas(256,false),image=ctx.createImageData(256,256);
          for(let j=0,k=0;j<bytes.length;j+=3,k+=4) {
            image.data[k]=bytes[j];image.data[k+1]=bytes[j+1];image.data[k+2]=bytes[j+2];image.data[k+3]=255;
          }
          ctx.putImageData(image,0,0);
          present.set(t,tile);inputs.push({tile:t,sha256:await digest(bytes)});
        }
        const [target,ctx]=canvas(band.n,false),scratch=createPolarScratchCanvas();
        const loader={peekColorCached(z,x,y){const t=z+'/'+x+'-'+y+'.rgb';const tile=present.get(t);
          if(!tile) throw Error('Original compositor requested an unplanned tile.');return tile;},isFallbackColor(){return false;}};
        compositeGlobalColorAtlas(target,scratch,band.rect,chart,loader,band.zooms);
        const rgba=ctx.getImageData(0,0,band.n,band.n).data;
        if(rgba.length!==band.bytes) throw Error('Wrong destination byte count.');
        for(let i=3;i<rgba.length;i+=4) if(rgba[i]!==255) throw Error('Unexpected translucent imagery.');
        results.push({file:band.filename,bytes:rgba,sha256:await digest(rgba),inputs});
        // Explicitly release per-band Canvas backing stores.
        target.width=target.height=1;for(const c of present.values())c.width=c.height=1;
      }
      const outputs=results.map(r=>({file:r.file,bytes:r.bytes.length,sha256:r.sha256,inputs:r.inputs}));
      results.push({file:'source-revision',bytes:revision},
        {file:'alpine-color-receipt.json',bytes:JSON.stringify({...receipt,revision:revision.trimEnd(),
          browser:navigator.userAgent,composited:true,outputs},null,2)});
      for(const row of results){
        const item=document.createElement('li'),link=document.createElement('a');
        link.textContent=row.file;link.download=row.file;
        const url=URL.createObjectURL(new Blob([row.bytes],{type:'application/octet-stream'}));
        urls.push(url);link.href=url;item.append(link);out.append(item);
      }
      label.textContent='All three Canvas outputs are complete. Save them and the source-revision into a new local folder. This does not verify a flight render.';
    }catch(error){label.textContent=String(error?.message??error);}
    finally{picker.disabled=false;}
  }
  picker.addEventListener('change',prepare);
}
