const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict'),fs=require('node:fs');
const pin='522c6550e0181cd64bef41434d4a724f6037a105';
const raw=(p)=>execFileSync('git',['show',pin+':src/world/'+p],{encoding:'utf8'});
const body=(source)=>stripTypeScriptTypes(source.replace(/^import .*$/gm,''),{mode:'strip'}).replaceAll('export ','');
const group={
  willis:['landmarks/american-towers.ts','willisTower'],empire:['landmarks/american-towers.ts','empireState'],
  flyer:['landmarks/observatories.ts','singaporeFlyer'],taj:['landmarks/landmark-architecture.ts','tajMahal'],
  marina:['landmarks/landmark-architecture.ts','marinaBaySands'],burj:['landmarks/landmark-models.ts','burjKhalifa'],
  oneWorld:['landmarks/landmark-models.ts','worldTradeCenter'],shanghai:['landmarks/landmark-models.ts','shanghaiTower'],
  pearl:['landmarks/landmark-models.ts','orientalPearl'],opera:['landmarks/landmark-models.ts','operaHouse']
};
const app=body(raw('city/city-geometry.ts').split('interface Footprint')[0]);
const builder=body(raw('landmarks/architecture.ts'));
const capture=`
const originalArchitecture=architecture;
const transforms=[],ops=[];
architecture=function(...args) {
  transforms.push(args);
  const target=originalArchitecture(...args);
  return Object.fromEntries(Object.entries(target).map(([name,fn])=>[name,(...args)=>{
    if(!['ring','finish'].includes(name))ops.push([name,...args]);
    return fn(...args);
  }]));
};`;
const mode=process.argv[2];assert(['generate','verify'].includes(mode));
for(const id of process.argv.slice(3)){
  assert(group[id]);const [file,fn]=group[id];
  const source=body(raw(file).split('export const SITE_BUILDERS')[0]);
  const {reference,transforms,ops}=new Function(app+builder+capture+source+`;const reference=${fn}();return {reference,transforms,ops}`)();
  assert.equal(transforms.length,1);
  const [angle=0,datum=0,x=0,z=0]=transforms[0];
  const payload={angle,datum,x,z,ops};
  const path='native/Sources/TailfinCore/AuthoredRecipes/'+id+'.json';
  const json=JSON.stringify(payload,null,0)+'\n';
  if(mode==='generate'){fs.writeFileSync(path,json);console.log(id+' '+ops.length+' primitive calls / '+json.length+' bytes');continue;}
  assert.equal(fs.readFileSync(path,'utf8'),json);
  const actual=JSON.parse(execFileSync('native/.build/debug/TailfinMetal',['--check-city-landmark',id],{maxBuffer:32*1024*1024}));
  assert.equal(actual.length,reference.indices.length*10);
  let delta=[0,0],diff=[0,0];
  for(let i=0;i<reference.indices.length;i++)for(let j=0;j<10;j++){
    const a=Math.fround(actual[i*10+j]),b=reference.vertices[reference.indices[i]*10+j],err=Math.abs(a-b);
    if(j>=6)assert.equal(a||0,b||0);
    else {
      const lane=j<3?0:1;
      if(a!==b)diff[lane]++;
      delta[lane]=Math.max(delta[lane],err);
      assert(err<=(j<3?0.0000611:2.4e-7),JSON.stringify({id,i,j,a,b}));
    }
  }
  console.log(id+': '+reference.indices.length+' vertices; position/normal differing words '+diff.join('/')+'; maximum '+delta.join('/')+'; exact datum and paint');
}
