// Exercise the native flight patch generator against the exact upstream
// elevation and 256x256 compositor. No network requests or imagery assets.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const cwd = fileURLToPath(new URL('../..', import.meta.url));
const pin = '522c6550e0181cd64bef41434d4a724f6037a105';
const source = path => execFileSync('git', ['show', pin + ':' + path], {cwd, encoding:'utf8'});
function portion(text, start, end) {
    const lo=text.indexOf(start), hi=text.indexOf(end,lo+1);
    if(lo<0 || hi<lo) throw Error('Missing reference section: ' + start);
    return text.slice(lo,hi);
}
const geo=source('src/world/geo-math.ts');
const atlas=source('src/world/streaming/atlas-compositor.ts');
const reference=portion(geo,'export function clampCPU','export interface ArchipelagoMasks')
    + portion(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')
    + portion(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries');
const {elevation,paint}=new Function('TILE_PX',stripTypeScriptTypes(reference,{mode:'strip'})
    .replaceAll('export function ','function ')
    + '\nreturn {elevation:evaluatePolarElevation,paint:paintPolarFallbackAtlas}')(256);
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const side=256, spacing=128, dx=side*spacing;
let heights=0,colors=0,shared=0;
for(const [mode,lat] of [['arctic',88],['antarctic',-88]]) {
    let prior;
    for(const [x,z] of [[0,0],[8200,0],[8200,-8200],[-8200,-8200]]) {
        const native=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',
            ['--check-polar-surface',mode,String(x),String(z)],{cwd,encoding:'utf8'}));
        if (native.mode!==mode || native.rendered!==false || native.procedural!==true)
            throw Error('Misidentified surface');
        const centerX=Math.round(x/8192)*8192, centerZ=Math.round(z/8192)*8192;
        const r={minX:centerX-dx/2,maxX:centerX+dx/2,minZ:centerZ-dx/2,maxZ:centerZ+dx/2};
        const nativeGrid=native.surface;
        if(nativeGrid.grid!==side || nativeGrid.spacing!==spacing ||
            nativeGrid.originX!==r.minX+spacing/2 || nativeGrid.originZ!==r.minZ+spacing/2)
            throw Error('Wrong rolling patch lattice');
        const dem=Buffer.alloc(side*side*4), data=new Uint8ClampedArray(dem.length);
        paint({drawImage(){}},side,r,lat,{ctx:{putImageData(){}},img:{data},canvas:{}});
        for(let j=0;j<side;j++) for(let i=0;i<side;i++) {
            const h=elevation(lat,r.minX+(i+.5)*spacing,r.minZ+(j+.5)*spacing);
            const pos=4*(j*side+i);
            dem.writeFloatLE(h,pos);
            if(prior) {
                const prevI=i+(centerX-prior.centerX)/spacing;
                const prevJ=j+(centerZ-prior.centerZ)/spacing;
                if(prevI>=0 && prevI<side && prevJ>=0 && prevJ<side) {
                    const previous=4*(prevJ*side+prevI);
                    if(prior.dem.readUInt32LE(previous)!==dem.readUInt32LE(pos)
                        || [0,1,2,3].some(k=>prior.data[previous+k]!==data[pos+k]))
                        throw Error('Discontinuous overlap');
                    shared++;
                }
            }
        }
        if(nativeGrid.heightSHA256!==hash(dem)||nativeGrid.rgbaSHA256!==hash(data))
            throw Error('Mismatch against '+mode+' source patch at '+[x,z]);
        heights+=side*side; colors+=data.length; prior={centerX,centerZ,dem,data};
    }
}
console.log('Polar flight: '+heights+' Float32 elevations and '+colors+
    ' original scratch RGBA bytes matched, '+shared+' shared samples stable. No GPU or map provider used.');
