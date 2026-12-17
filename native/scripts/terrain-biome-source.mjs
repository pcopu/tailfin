// Read the exact Swift multiline shader literal, including shared noise.
// Does not preprocess, normalize whitespace, or change shader bytes.
export function biomeShader(swift) {
 const dedent=s=>s.split('\n').map(l=>l.startsWith('    ')?l.slice(4):l).join('\n');
 const whole=swift.match(/static let source="""\n([^]*?)\n    """/);
 if(whole)return dedent(whole[1]);
 const noise=swift.match(/static let noise="""\n([^]*?)\n    """/);
 const joined=swift.match(/static let source=("(?:\\.|[^"\\])*")\+noise\+("(?:\\.|[^"\\])*")\+"""\n([^]*?)\n    """/);
 if(!noise||!joined)throw new Error('unrecognized TerrainBiomeMetal.source');
 return JSON.parse(joined[1])+dedent(noise[1])+JSON.parse(joined[2])+dedent(joined[3]);
}
