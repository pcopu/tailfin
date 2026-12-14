const {execFileSync}=require('node:child_process'),{stripTypeScriptTypes}=require('node:module'),assert=require('node:assert/strict');
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/world/city/city-shadows.ts'],{encoding:'utf8'});
const nodes=source.slice(source.indexOf('const WIDTH ='),source.indexOf('// Project along the sun'));
const sample=source.slice(source.indexOf('  const sample ='),source.indexOf('  let stale =')).replaceAll('[Position]','[any]');
const snap=source.slice(source.indexOf('  const step ='),source.indexOf('  function render('));
const stub=`
class N {
 constructor(x){this.v=x instanceof N?x.v:x}
 get x(){return new N(this.v[0])} get y(){return new N(this.v[1])}
 get xz(){return new N([this.v[0],this.v[2]])}
 calc(o,f){o=new N(o).v;const a=this.v;if(Array.isArray(a))return new N(a.map((v,i)=>f(v,Array.isArray(o)?o[i]:o)));return new N(f(a,o));}
 add(o){return this.calc(o,(a,b)=>a+b)}
 sub(o){return this.calc(o,(a,b)=>a-b)}
 mul(o){return this.calc(o,(a,b)=>a*b)}
 div(o){return this.calc(o,(a,b)=>a/b)}
 greaterThan(o){return this.v>o}
 toVar(){return new N(this.v)}
 oneMinus(){return this.calc(1,(a,b)=>b-a)}
 assign(o){this.v=o.v}
 addAssign(o){this.v=this.add(o).v}
}
const float=x=>new N(x),vec2=(x,y)=>new N([x,y]),Fn=f=>f,If=(condition,f)=>{if(condition)f()};
const max=(a,b)=>a.calc(b,Math.max),abs=a=>a.calc(0,Math.abs),clamp=(x,a,b)=>x.calc(0,v=>Math.min(b.v,Math.max(a.v,v)));
const smoothstep=(a,b,x)=>x.calc(0,v=>{const t=Math.min(1,Math.max(0,(v-a.v)/(b.v-a.v)));return t*t*(3-2*t);});
let depth=0;const atlas={};const texture=()=>({level:()=>new N([fixture.depths[depth++]])});
`;
const oracle=new Function('fixture',nodes+stub+stripTypeScriptTypes(snap,{mode:'strip'})+`
const enabled=fixture.visible&&fixture.caster&&fixture.sun[1]>.035;
const active=new N(enabled?1:0),origin=new N(fixture.focus.map(snap));
const incline=vec2(fixture.sun[0],fixture.sun[2]).div(Math.max(fixture.sun[1],.105));
`+stripTypeScriptTypes(sample,{mode:'strip'})+`
const point=new N(fixture.point),p=point.sub(origin),uv=p.xz.sub(incline.mul(p.y)).div(WIDTH).add(.5);
return [...origin.v,...incline.v,...uv.v,sample([point]).v,enabled?1:0];
`);
const specimens=[];
for(const y of [-.1,.035,.036,.105,.55,1])for(const x of [-6078,-5300,-5160,-3,0,3,5160,5300,6078])
 for(const visible of [false,true])for(const caster of [false,true]){
 const p={focus:[-3,63,15],sun:[.32,y,-.5],point:[x,109,12],depths:[110,114,120,127],visible,caster};
 specimens.push(p);
}
const actual=JSON.parse(execFileSync('native/.build/debug/TailfinReplay',['--check-city-shadows'],{input:JSON.stringify(specimens),encoding:'utf8'}));
for(let i=0;i<specimens.length;i++)assert.deepEqual(actual[i],oracle(specimens[i]).map(x=>x||0));
console.log(specimens.length+' executed pinned shadow projection, receiver taps/attenuation and visibility states match');
