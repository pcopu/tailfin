const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const {stripTypeScriptTypes}=require('node:module');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=file=>execFileSync('git',['show',pin+':'+file],{encoding:'utf8'});
const clean=text=>stripTypeScriptTypes(text.replace(/^import [^]*?;\s*$/gm,'')).replaceAll('export ','');
const geocoder=get('src/navigation/global-geocoder.ts');
const geoData=get('src/world/geo-math.ts');
const geoName=geoData.slice(geoData.indexOf('export function wrapLongitudeDeg'),geoData.indexOf('export function wrapLongitudeDeg')+400);
const wrap=geoName.match(/^export function wrapLongitudeDeg[^]*?^}/m)[0];
const bound=geoData.slice(geoData.indexOf('export function isPolarLatitude'),geoData.indexOf('/** Exact inverse local-tangent'));
const constants=get('src/world/world-constants.ts').split('\n').filter(line=>/^export const (EARTH_CIRCUMFERENCE_M|MAX_WEB_MERCATOR_LAT|POLAR_FALLBACK_LAT|DEG2RAD) =/.test(line)).join('\n');
const project=new Function(clean(wrap+'\n'+bound+'\n'+constants)+
  'const clampCPU=(v,a,b)=>Math.min(b,Math.max(a,v));return createGlobalGeoTransform;')();
const source=new Function('createGlobalGeoTransform',clean(geocoder.slice(0,geocoder.indexOf('export function landmarkToLocationResult'))+
  geocoder.slice(geocoder.indexOf('export function coordinatePlace'),geocoder.indexOf('/** Never submit')))+
  clean(get('src/navigation/overflight.ts'))+
  'return {parseCoordinates,coordinatePlace,overflight,atlasConditions};')(project);
const corpus=['27.988°N 86.925°E','N 27.988 E 86.925','35°21\'38"N 138°43\'39"E','4 8','4.25; -8.4','5/6',
  '45,179.9999','-44,-179.9999','-45;180','89.9,90','90,180','-89.999,-180','-0 -0',' +.5, -.5 ',
  '１２．３，－４５．６','90.1,0','0,180.1','N45 N22','E3,4','3,4S','54°60\'S,7W','1,2,3','',
  'not a place','https://tailfin.app/?flight=x','#flight=x','N4N,5','4°30’30”S,2°59′01″W',
  '30º 10, 10º 15','N 1; E 2','W0;S0','36°20.4′ N, 83°1.2′ W','48.2N 16.3E',
  '10.1235,5.9995','-0.0005,0.0005'];
for(let i=0;i<500;i++){
 const lat=((i*2137%18001)-9000)/100,lon=((i*17*131%36001)-18000)/100;
 corpus.push(i%4===0?`${lat},${lon}`:i%4===1?`${Math.abs(lon)}${lon<0?'W':'E'},${Math.abs(lat)}${lat<0?'S':'N'}`:
   i%4===2?`${lat} / ${lon}`:`${lat} ${lon}`);
}
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--atlas-coordinate-preview',...corpus],{encoding:'utf8',maxBuffer:4*1024*1024}));
let accepted=0;
function close(a,b,t=1e-9){assert(Math.abs(a-b)<=t,`${a} != ${b}`);}
for(const [index,input] of corpus.entries()){
 const fix=source.parseCoordinates(input),row=rows[index];
 if(!fix){assert.equal(row.fix,undefined,input);continue;}
 accepted++;
 assert(row.fix,input);close(row.fix.lat,fix.lat);close(row.fix.lon,fix.lon);assert.equal(row.fix.polarClamped,fix.polarClamped);
 assert.equal(row.fix.formatted,fix.formatted,input);
 const place=source.coordinatePlace(fix);
 assert.equal(row.destination.id,place.id,input);
 assert.equal(row.destination.label,place.name);assert.equal(row.destination.localizedRegion,place.subtitle);
 for(const lens of [undefined,7]){
   const path=source.overflight(place,lens),sun=source.atlasConditions(path);
   const native=lens===7?row.destination.launch:row.destination.direct;
   for(const key of ['lat','lon','headingDeg'])close(native[key],path[key]);
   assert.equal(native.altM,path.recommendedAltM);
   close(native.target.x,path.target.x,1e-6);close(native.target.z,path.target.z,1e-6);
   assert.equal(native.target.fov,path.target.fov);assert.equal(native.target.elevation,undefined);
   for(const key of ['sunAzimuth','sunElevation','cloudCoverage','weather'])assert.equal(native[key],sun[key]);
 }
}
console.log(`${corpus.length} pinned coordinate inputs, ${accepted} admitted preview and two path/target checks each. No network or DEM claim.`);
