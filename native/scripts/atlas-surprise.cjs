const assert=require('node:assert/strict'),{execFileSync}=require('node:child_process');
const fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const source=execFileSync('git',['show','522c6550e0181cd64bef41434d4a724f6037a105:src/ui/atlas/Destinations.tsx'],{encoding:'utf8'});
const body=source.split('  const shuffle = () => {\n')[1].split('\n  };')[0];
const code=require('node:module').stripTypeScriptTypes('function action(){'+body+'}');
const oracle=new Function('matches','ordered','selected','Math','collection','choose',code+';action();');
const cases=[];
for(const n of [0,1,2,7])for(const selected of [null,'p0','p1','p4','p6','absent'])
 for(const u of [0,.00001,.124999,.125,.14,.49,.5,.68,.8,.9,.99999]){
   cases.push({matches:Array.from({length:n},(_,i)=>'p'+i),ordered:['p4','p0','p3','p2','p1','p6','p5'],selected,u});
 }
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'tailfin-surprise-'));
try{
 const cli=path.join(temp,'main.swift'),exe=path.join(temp,'run'),input=path.join(temp,'input.json');
 fs.writeFileSync(cli,`import Foundation
 struct Case: Decodable {let matches,ordered:[String];let selected:String?;let u:Double}
 for p in try JSONDecoder().decode([Case].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))) {
   if let c=AtlasSurprise.choose(matches:p.matches,ordered:p.ordered,selected:p.selected,unit:p.u) {
     print(c.id,c.resetCollection)
   } else {print("none")}
 }
 precondition(AtlasSurprise.choose(matches:[],ordered:[],selected:nil,unit:0)==nil)
 precondition(AtlasSurprise.choose(matches:[],ordered:["x"],selected:nil,unit:1)==nil)
 precondition(AtlasSurprise.choose(matches:[],ordered:["x"],selected:nil,unit:.nan)==nil)
 `);
 fs.writeFileSync(input,JSON.stringify(cases));
 execFileSync('swiftc',['native/Sources/TailfinCore/AtlasSurprise.swift',cli,'-o',exe]);
 const actual=execFileSync(exe,[input],{encoding:'utf8'}).trim().split('\n');
 let expected=cases.map(({matches,ordered,selected,u})=>{
   let reset=false,id;
   const list=x=>x.map(id=>({id}));
   oracle(list(matches),list(ordered),{id:selected},{random:()=>u,floor:Math.floor},
          v=>{assert.equal(v,'all');reset=true;},v=>{id=v;});
   return id+' '+reset;
 });
 assert.deepEqual(actual,expected);
 console.log(cases.length+' original Atlas selection cases; no-repeat, short/empty collection reset, catalog order and invalid entropy.');
}finally{fs.rmSync(temp,{recursive:true,force:true});}
