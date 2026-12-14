import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {stripTypeScriptTypes as types} from 'node:module';
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const get=f=>execFileSync('git',['show',pin+':src/'+f],{encoding:'utf8'});
const g=get('world/geo-math.ts'),n=get('world/terrain/night-lights.ts'),w=get('world/world-constants.ts');
const pick=(s,name)=>s.match(new RegExp('(?:export )?function '+name+'\\([\\s\\S]*?\\n\\}'))[0].replace('export ','');
const scalars=w.match(/^export const (EARTH_CIRCUMFERENCE_M|DEG2RAD|MAX_WEB_MERCATOR_LAT|POLAR_FALLBACK_LAT).*;$/gm).map(l=>l.replace('export ',''));
const range=Function('GRID',
 types([scalars.join('\n'),...['clampCPU','mercatorY','wrapLongitudeDeg','isPolarLatitude','createGeoTransform','createGlobalGeoTransform'].map(s=>pick(g,s)),pick(n,'nightLightWindow')].join('\n'))+
 ';return nightLightWindow;')(3);
const rows=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--nasa-night-source']));
for(const row of rows){
 const p=range(...row.coord);
 assert.equal(row.zoom,p.zoom);assert.equal(row.left,p.left);assert.equal(row.top,p.top);
 assert.ok(Math.abs(row.uv[0]-p.u)<1e-12 && Math.abs(row.uv[1]-p.v)<1e-12);
 assert.ok(Math.abs(row.scale-p.uvScale)<1e-15);
 const expected=[];
 for(const y of [1,0,2]) for(const x of [1,0,2]) if(p.top+y>=0 && p.top+y<2**p.zoom) {
  const n=2**p.zoom,world=((p.left+x)%n+n)%n;
  expected.push(`https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Night_Lights/default/2016-01-01/GoogleMapsCompatible_Level8/${p.zoom}/${p.top+y}/${world}.png`);
 }
 assert.deepEqual(row.urls,expected);
}
console.log('NASA VIIRS: original 3×3 viewport, scale, date, sequential priority and longitude/latitude boundary coverage.');
