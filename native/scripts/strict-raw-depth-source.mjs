// Historical probes compare their exact scene-pipeline scope with the original
// narrow addition removed. The raw-depth differential separately checks the
// complete recovered baseline against its actual parent.
export function withoutStrictRawDepth(source) {
 if (!source.includes('strictRawSceneDepth:Bool=false')) return source;
 return source.replace(',strictRawDepth:retainStrictCameraSource','')
   .replace('                strictRawSceneDepth:Bool=false,beforeBake:', '                beforeBake:')
   .replace(/        var storedRawDepth:CloudRenderGraph.StoredRawDepth\?\n        func encodeScene\(_ lighting:CloudNativeCaches.View\?\)throws \{[^]*?\n        \}\n        if !env.enabled/, '        if !env.enabled')
   .replace('            try encodeScene(nil)','            try renderScene(buffer.pass(clear:sky),light,nil)')
   .replace('                try encodeScene(baked)','                try renderScene(buffer.pass(clear:sky),light,baked)')
   .replace('weather:weather,noise:base,\n                storedRawDepth:storedRawDepth)', 'weather:weather,noise:base)');
}
