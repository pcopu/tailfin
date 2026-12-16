// Private paired overlay helper. It never fetches resources, touches desktop
// capture, changes the live canvas, or produces an original Tailfin image.
const protocol='tailfin-webgpu-png-srgb-transport-v1';
const check=(ok,message)=>{if(!ok)throw new Error(message);};
const png=canvas=>new Promise((resolve,reject)=>{
  canvas.toBlob(blob=>blob?.type==='image/png'&&blob.size>40
    ?resolve(blob):reject(new Error('Expected raw PNG serialization')),'image/png');
});
const hash=async blob=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',await blob.arrayBuffer())),
  b=>b.toString(16).padStart(2,'0')).join('');

function observed(context,device) {
  const config=context?.getConfiguration?.();
  check(device && config?.device===device && config.colorSpace==='srgb' &&
    config.toneMapping?.mode==='standard' && ['bgra8unorm','rgba8unorm'].includes(config.format) &&
    ['opaque','premultiplied'].includes(config.alphaMode),'No verified standard SDR WebGPU canvas configuration');
  const viewFormats=Array.from(config.viewFormats??[]);
  check(!viewFormats.length,'Refuse alternate WebGPU view formats');
  return {colorSpace:config.colorSpace,toneMapping:config.toneMapping.mode,format:config.format,
    alphaMode:config.alphaMode,viewFormats};
}

function snapshot(renderer,canvas,context,device) {
  check(renderer.backend?.isWebGPUBackend===true && renderer.backend.device===device &&
    renderer.domElement===canvas && renderer.outputColorSpace==='srgb' && canvas.getContext('webgpu')===context,
    'Expected the actual original WebGPU sRGB context and device');
  return observed(context,device);
}

export async function preparePNGTransportProbe(renderer,canvas) {
  const device=renderer.backend?.device;
  const sceneContext=canvas.getContext('webgpu');
  const initial=snapshot(renderer,canvas,sceneContext,device);
  const sessionID=crypto.randomUUID();
  // This draws four test stripes into a detached canvas on the same device;
  // no Three simulation/scene/temporal state or visible canvas is mutated.
  const probe=document.createElement('canvas');
  probe.width=256;probe.height=4;
  const context=probe.getContext('webgpu');
  check(context,'No WebGPU swatch canvas');
  context.configure({device,format:initial.format,colorSpace:initial.colorSpace,
    toneMapping:{mode:initial.toneMapping},alphaMode:initial.alphaMode,
    usage:GPUTextureUsage.RENDER_ATTACHMENT|GPUTextureUsage.COPY_SRC});
  let calibrationPNG,probeContext;
  try {
    probeContext=observed(context,device);
    check(JSON.stringify(probeContext)===JSON.stringify(initial),'Detached swatch configuration did not match the live context');
    const shader=device.createShaderModule({code:`
      @vertex fn vert(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
        let corners = array<vec2f, 3>(vec2f(-1,-1),vec2f(3,-1),vec2f(-1,3));
        return vec4f(corners[i],0,1);
      }
      @fragment fn frag(@builtin(position) p: vec4f) -> @location(0) vec4f {
        let x=u32(p.x); let y=u32(p.y);
        var rgb=vec3u(x,x,x);
        if (y==1u) { rgb=vec3u(x,255u-x,(73u*x+29u)%256u); }
        if (y==2u) { rgb=vec3u((17u*x+55u)%256u,x,255u-x); }
        if (y==3u) { rgb=vec3u(255u-x,(151u*x+1u)%256u,x); }
        return vec4f(vec3f(rgb)/255.0,1.0);
      }`});
    const pipeline=await device.createRenderPipelineAsync({layout:'auto',
      vertex:{module:shader,entryPoint:'vert'},fragment:{module:shader,entryPoint:'frag',targets:[{format:initial.format}]}});
    const e=device.createCommandEncoder();
    const pass=e.beginRenderPass({colorAttachments:[{view:context.getCurrentTexture().createView(),
      loadOp:'clear',storeOp:'store',clearValue:{r:0,g:0,b:0,a:1}}]});
    pass.setPipeline(pipeline);pass.draw(3);pass.end();
    device.queue.submit([e.finish()]);
    // Start serialization on the exact drawable in this turn, before presentation.
    [calibrationPNG]=await Promise.all([png(probe),device.queue.onSubmittedWorkDone()]);
    check(calibrationPNG.size<=65_536 && JSON.stringify(observed(context,device))===JSON.stringify(probeContext),
      'Swatch context changed or PNG was oversized');
  } finally {
    context.unconfigure();
  }
  const probePNGSHA256=await hash(calibrationPNG);
  function sameConfig() {
    check(JSON.stringify(snapshot(renderer,canvas,sceneContext,device))===JSON.stringify(initial) &&
      canvas.width===2000 && canvas.height===1300,'Browser capture canvas changed after calibration');
  }
  let busy=false;
  return Object.freeze({calibrationPNG,probePNGSHA256,sessionID,
    async capture(draw) {
      check(!busy,'Overlapping color transport capture');
      busy=true;
      try {
        sameConfig();
        // Caller must supply precisely the same synchronous stock draw once
        // (no screenshot, secondary presentation pass or 2D canvas).
        const result=draw();
        check(!result?.then,'Readback requires the synchronous original draw');
        const [image]=await Promise.all([png(canvas),device.queue.onSubmittedWorkDone()]);
        sameConfig();
        return {png:image,colorTransport:{protocol,sessionID,context:{...initial},probeContext:{...probeContext},
          rendererOutputColorSpace:'srgb',
          captureMethod:'HTMLCanvasElement.toBlob:image/png',captureDimensions:[2000,1300],
          probePNGSHA256,capturePNGSHA256:await hash(image)}};
      } finally {busy=false;}
    }});
}
