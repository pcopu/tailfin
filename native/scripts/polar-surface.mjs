// Exercise the native flight patch generator against the exact upstream
// elevation and 256x256 compositor. No network requests or imagery assets.
import { execFileSync, spawnSync } from 'node:child_process';
import assert from 'node:assert/strict';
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
    + portion(geo,'export function wrapLongitudeDeg','export function evaluatePolarElevation')
    + portion(geo,'export function evaluatePolarElevation','export function classifyRegionFromGeo')
    + portion(atlas,'function paintPolarFallbackAtlas','// Fade only the boundaries');
const constants='const DEG2RAD=Math.PI/180,EARTH_CIRCUMFERENCE_M=40075016.68557849,METERS_PER_LAT_DEG=EARTH_CIRCUMFERENCE_M/360,MAX_WEB_MERCATOR_LAT=85.05112878,POLAR_FALLBACK_LAT=85.05;';
const {elevation,paint,globalChart,worldToGeo,reproject}=new Function('TILE_PX',constants+stripTypeScriptTypes(reference,{mode:'strip'})
    .replaceAll('export function ','function ')
    + '\nreturn {elevation:evaluatePolarElevation,paint:paintPolarFallbackAtlas,globalChart:createGlobalGeoTransform,worldToGeo,reproject:createWorldReprojection}')(256);
const cli='native/.build/debug/TailfinMetal';
function inspect(mode,x,z,origin){
    const argv=['--check-polar-surface',mode,String(x),String(z)];
    if(origin) argv.push('--polar-origin',origin.join(','));
    return JSON.parse(execFileSync(cli,argv,{cwd,encoding:'utf8'}));
}
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const side=256, spacing=128, dx=side*spacing;
let heights=0,colors=0,shared=0;
for(const [mode,lat] of [['arctic',88],['antarctic',-88]]) {
    let prior;
    for(const [x,z] of [[0,0],[8200,0],[8200,-8200],[-8200,-8200]]) {
        const native=inspect(mode,x,z);
        assert(!('origin' in native) && !('position' in native) && !('reprojected' in native));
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
let poses=0,clamped=0,maxDegrees=0,maxMeters=0;
for (const [mode,s] of [['arctic',1],['antarctic',-1]]) {
    for(const origin of [[s*85.05000001,180],[s*88.7,-179.95],[s*89.999,-180],[s*90,179.999]]) {
        const og=globalChart(...origin);
        for(const point of [[0,0],[777,-s*9000],[-2912,s*8192],[90002,s*45000],[-210000,-s*99000]]) {
            const native=inspect(mode,...point,origin);
            const untagged=inspect(mode,...point);
            const measured=worldToGeo(og,...point);
            const preserved=reproject(og,og)(...point);
            assert.deepEqual(native.origin,origin);
            assert.deepEqual(native.surface,untagged.surface,'Polar anchor must not alter procedural input bytes');
            assert.equal(native.rendered,false);assert.equal(native.procedural,true);
            const degrees=Math.max(Math.abs(native.position[0]-measured.lat),Math.abs(native.position[1]-measured.lon));
            const meters=Math.max(Math.abs(native.reprojected[0]-preserved.x),Math.abs(native.reprojected[1]-preserved.z));
            assert(degrees<6e-12 && meters<1e-6,JSON.stringify({origin,point,degrees,meters}));
            maxDegrees=Math.max(maxDegrees,degrees);maxMeters=Math.max(maxMeters,meters);
            if(Math.abs(measured.lat)===90) clamped++;
            poses++;
        }
    }
}
for(const [mode,origin] of [['arctic','-88,0'],['antarctic','88,0'],['arctic','85.05,180'],
    ['antarctic','-85.05,180'],['arctic','90.00001,0'],['arctic','88,180.00001'],
    ['antarctic','NaN,8'],['arctic','88,Infinity'],['arctic','88,180,0']]) {
    const refused=spawnSync(cli,['--check-polar-surface',mode,'0','0','--polar-origin',origin],{cwd});
    assert.equal(refused.status,1);
}
assert(clamped>0);
let moves=0,held=0,below=0;
for (const [mode,side] of [['arctic',1],['antarctic',-1]]) {
    for(const origin of [[side*85.05000001,180],[side*88.7,-179.95],[side*89.999,179.999]]) {
        for(const [x,z,altitude] of [[29999.99,0,6000],[30000,0,6200],[30000.01,0,6700],[-31999,0,6600],
             [21000,side*22000,6100],[0,-side*80000,6300],[0,side*30100,6400],[32999,-side*1,0]]) {
            const native=JSON.parse(execFileSync(cli,['--check-polar-rebase',mode,origin.join(','),x,z,altitude],{cwd,encoding:'utf8'}));
            const og=globalChart(...origin),next=worldToGeo(og,x,z);
            const allowed=Math.hypot(x,z)>30_000 && Math.abs(next.lat)>85.05 && Math.sign(next.lat)===side;
            assert.equal(native.shifted,allowed);
            assert.equal(native.rendered,false);assert(native.staleFieldRejected);
            assert(native.unchangedTerrain && native.unchangedFlight);
            const cx=Math.sign(x)*Math.round(Math.abs(x/8192))*8192;
            const cz=Math.sign(z)*Math.round(Math.abs(z/8192))*8192;
            const edge=(side,step)=>((side-1)*step/2);
            if(allowed){
                const newChart=globalChart(next.lat,next.lon);
                const reprojected=reproject(og,newChart)(x,z);
                assert(Math.abs(reprojected.x)<1e-8 && Math.abs(reprojected.z)<1e-8);
                assert(Math.abs(native.origin[0]-next.lat)<1e-12 && Math.abs(native.origin[1]-next.lon)<1e-12);
                assert.deepEqual(native.position,[0,altitude,0]);
                assert.deepEqual(native.bounds,[cx-edge(256,128)-x,cz-edge(256,128)-z]);
                assert.equal(native.newFieldAccepted,altitude>0);
                if(altitude===0) below++;
                moves++;
            } else {
                assert.deepEqual(native.origin,origin);
                assert.deepEqual(native.position,[x,altitude,z]);
                assert.deepEqual(native.bounds,[cx-edge(256,128),cz-edge(256,128)]);
                assert.equal(native.newFieldAccepted,false);
                held++;
            }
        }
    }
}
assert(moves>20 && held>12 && below===6);
console.log(JSON.stringify({sourceOriginMoves:moves,sourceHolds:held,belowTerrainReplacementRefused:below,provider:false,rendered:false}));
console.log('Polar flight: '+heights+' Float32 elevations and '+colors+
    ' original scratch RGBA bytes matched, '+shared+' shared samples stable.');
console.log(JSON.stringify({poses,clamped,maxDegrees,maxMeters,invalid:9,rendered:false,provider:false}));
