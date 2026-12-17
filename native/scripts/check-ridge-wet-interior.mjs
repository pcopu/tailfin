// Compile the shipped scalar Metal receiver admission under a portable
// C++ harness. Compare output to independent typed Float32 conditions.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {fileURLToPath} from 'node:url';
import {join} from 'node:path';

const source=readFileSync(fileURLToPath(new URL('../Sources/TailfinMetal/RidgeWaterReceiverMetal.swift',import.meta.url)),'utf8');
const match=source.match(/bool ridgeMayReplaceWater\([^}]+\}/);
assert(match,'Compiled wet-only decision missing');
const nums=['-0.001','0','0.50','0.99','0.9998','0.9998999','0.9999','0.9999001','1','1.000001','NAN','INFINITY','-INFINITY'];
const heights=['-450','0','8.9999','9','9.0001','38','NAN','INFINITY','-INFINITY'];
let wanted='';
const read=x=>x==='NAN'?NaN:x==='INFINITY'?Infinity:x==='-INFINITY'?-Infinity:Math.fround(Number(x));
const threshold=Math.fround(.9999);
for(const predicate of [false,true])for(const src of nums)for(const old of nums)for(const measured of nums)for(const rawHeight of heights){
    const h=read(rawHeight),weights=[src,old,measured].map(read);
    wanted+=predicate && Number.isFinite(h) && h<=9 && weights.every(x=>threshold<=x && x<=1)?'1':'0';
}
const d=mkdtempSync(join(tmpdir(),'tailfin-ridge-wet-only-'));
try{
    const target=join(d,'run'),path=join(d,'wet.cpp');
    const cpp=values=>values.map(x=>/[A-Z]/.test(x)?x: (/\./.test(x)?x+'f':x+'.f')).join(',');
    writeFileSync(path,`#include <cmath>
#include <iostream>
using std::isfinite;
${match[0]}
int main(){
 const float coverage[]={${cpp(nums)}}, height[]={${cpp(heights)}};
 for(bool ok:{false,true})for(float a:coverage)for(float b:coverage)for(float c:coverage)for(float h:height)
  std::cout<<(ridgeMayReplaceWater(ok,a,b,c,h)?1:0);
}
`);
    execFileSync(process.env.CXX??'c++',['-std=c++17',path,'-o',target],{stdio:'inherit'});
    const got=execFileSync(target,{encoding:'utf8'});
    assert.equal(got,wanted);
    console.log(JSON.stringify({rendered:false,sourceGuardCases:got.length,admitted:got.replaceAll('0','').length,
        excludesDryAmbiguousOutsideAndInvalid:true,changesWaterClassification:false}));
} finally {rmSync(d,{recursive:true,force:true});}
