#if os(macOS)
import AppKit
import ImageIO
import MetalKit
import TailfinCore
import UniformTypeIdentifiers

@MainActor enum AirframePaintMetal {
    struct Draw {
        struct DataMaps {
            let inputs:AirframeOptics.SurfaceMaps
            let normal,arm,ao:MTLTexture
            let normalSampler,armSampler,aoSampler:MTLSamplerState
        }
        let start,count:Int
        let decal:Bool
        var texture:MTLTexture
        var sampler:MTLSamplerState
        let emissionMap:MTLTexture
        let emissionSampler:MTLSamplerState
        let optics:AirframeOptics.Binding
        let center:SIMD3<Float>
        /// texture-present and cutoff (negative means opaque).
        var options:SIMD2<Float>
        var data:DataMaps?=nil
        var cockpit:AirframeMesh.CockpitSurface?=nil
        var airbusGroup=0,airbusCoating=0
        var airbusSpecial:AirframeOptics.AirbusSpecial = .none
        var airbusBlend=false
        var airbusRoughness:Float=1,airbusMetalness:Float=1
        var airbusClearcoat:SIMD2<Float>?=nil
        var cirrusLayer:Int=0
    }

    /// The raw model has no texture or sampler per role. Allocate each
    /// sRGB map once at flight admission; animated draws reuse that map.
    static func unbaked(gpu:MTLDevice,model:AirframeMesh,paint:LocalAirlinerPaint,current:[Draw])throws->[Draw] {
        try unbaked(gpu:gpu,model:model,finish:paint.finish,art:paint.art,current:current)
    }

    static func unbaked(gpu:MTLDevice,model:AirframeMesh,finish:AircraftFinish,art:LocalSponsorArt,current:[Draw])throws->[Draw] {
        guard art.has(finish), current.count==model.surfaces.count,Set(model.airlinerMaps.values)==["Skin","Wing","Fin"],
              let scheme=AircraftFinish.Scheme(rawValue:finish.livery) else {throw AirframeLiveFinish.Issue.material}
        let d=MTLSamplerDescriptor()
        d.minFilter = .linear;d.magFilter = .linear;d.mipFilter = .linear;d.maxAnisotropy=16
        guard let sampler=gpu.makeSamplerState(descriptor:d) else {throw AirframeMesh.Issue.format}
        let loader=MTKTextureLoader(device:gpu)
        var result=current
        for role in ["Skin","Wing","Fin"] {
            let image:NSImage?
            switch role {
            case "Skin": image=AirlinerWingPreview.body(finish,art:art)
            case "Wing": image=AirlinerWingPreview.raster(scheme)
            default: image=AirlinerWingPreview.fin(finish)
            }
            guard let cg=image?.cgImage(forProposedRect:nil,context:nil,hints:nil),
                  cg.width==(role=="Skin" ? 4096:2048),cg.height==1024 else {throw AirframeLiveFinish.Issue.material}
            let map=try loader.newTexture(cgImage:cg,options:[.SRGB:true,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                                                               .generateMipmaps:true])
            for (index,name) in model.airlinerMaps where name==role {
                guard result[index].options.x==0,result[index].airbusGroup==1 else {throw AirframeLiveFinish.Issue.material}
                result[index].texture=map;result[index].sampler=sampler;result[index].options.x=1
            }
        }
        return result
    }

    static func generated(gpu:MTLDevice,model:AirframeMesh,finish:AircraftFinish,art:LocalSponsorArt,current:[Draw])throws->[Draw] {
        let slots=try AirframeLiveFinish.generatedSlots(model,finish:finish,artwork:art.available)
        guard current.count==model.surfaces.count,
              let scheme=AircraftFinish.Scheme(rawValue:finish.livery),
              let wing=AirlinerWingPreview.raster(scheme),let fin=AirlinerWingPreview.fin(finish),
              let body=AirlinerWingPreview.body(finish,art:art) else {throw AirframeLiveFinish.Issue.material}
        let images=["Skin":body,"Wing":wing,"Fin":fin]
        let loader=MTKTextureLoader(device:gpu)
        var maps=[String:MTLTexture](),result=current
        for slot in slots {
            let baseline=current[slot.surface],key=slot.name+(slot.mipmapped ? ":mip":"")
            guard baseline.options.x==1,baseline.start==model.surfaces[slot.surface].start,
                  baseline.count==model.surfaces[slot.surface].count else {throw AirframeLiveFinish.Issue.material}
            let tex:MTLTexture
            if let prepared=maps[key] {tex=prepared}
            else {
                guard let image=images[slot.name],let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil),
                      cg.width==(slot.name=="Skin" ? 4096:2048),cg.height==1024 else {throw AirframeLiveFinish.Issue.material}
                tex=try loader.newTexture(cgImage:cg,options:[.SRGB:true,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                                                             .generateMipmaps:slot.mipmapped])
                maps[key]=tex
            }
            result[slot.surface]=Draw(start:baseline.start,count:baseline.count,decal:baseline.decal,texture:tex,
                sampler:baseline.sampler,emissionMap:baseline.emissionMap,emissionSampler:baseline.emissionSampler,
                optics:baseline.optics,center:baseline.center,options:baseline.options,data:baseline.data,cockpit:baseline.cockpit,airbusGroup:baseline.airbusGroup,airbusCoating:baseline.airbusCoating,airbusSpecial:baseline.airbusSpecial,airbusBlend:baseline.airbusBlend,airbusRoughness:baseline.airbusRoughness,airbusMetalness:baseline.airbusMetalness,airbusClearcoat:baseline.airbusClearcoat,cirrusLayer:baseline.cirrusLayer)
        }
        return result
    }

    static func generatedCirrus(gpu:MTLDevice,model:AirframeMesh,finish:AircraftFinish,art:LocalSponsorArt,
                                base:URL,current:[Draw])throws->[Draw] {
        let slots=try AirframeLiveFinish.generatedCirrusSlots(model,finish:finish,artwork:art.available)
        let verified=try LocalCirrusBase.read(base)
        guard model.surfaces.count==current.count,
              let body=AirlinerWingPreview.cirrus(finish,verified:verified,art:art),
              let left=AirlinerWingPreview.cirrusWing(.github,finish:finish,art:art,forUpload:true),
              let right=AirlinerWingPreview.cirrusWing(.x,finish:finish,art:art,forUpload:true)
        else {throw AirframeLiveFinish.Issue.material}
        let images=["Mat_FuselagePaint":body,"GitHub_livery":left,"X_livery":right]
        let loader=MTKTextureLoader(device:gpu)
        var maps=[String:MTLTexture](),result=current
        for slot in slots {
            let old=current[slot.surface],key=slot.name+(slot.mipmapped ? ":mip":"")
            guard old.options.x==1,old.decal==slot.flipY,old.start==model.surfaces[slot.surface].start,
                  old.count==model.surfaces[slot.surface].count else {throw AirframeLiveFinish.Issue.material}
            let tex:MTLTexture
            if let known=maps[key] {tex=known}
            else {
                guard let cg=images[slot.name]?.cgImage(forProposedRect:nil,context:nil,hints:nil),
                      cg.width==slot.width,cg.height==slot.height else {throw AirframeLiveFinish.Issue.material}
                // Lossless straight-alpha PNG at the same boundary as prepared
                // maps, with the original CanvasTexture flip already applied.
                let bytes=NSMutableData()
                guard let dest=CGImageDestinationCreateWithData(bytes as CFMutableData,UTType.png.identifier as CFString,1,nil)
                else {throw AirframeLiveFinish.Issue.material}
                CGImageDestinationAddImage(dest,cg,nil)
                guard CGImageDestinationFinalize(dest) else {throw AirframeLiveFinish.Issue.material}
                tex=try loader.newTexture(data:bytes as Data,options:[.SRGB:true,
                    .origin:MTKTextureLoader.Origin.topLeft.rawValue,.generateMipmaps:slot.mipmapped])
                guard tex.width==slot.width,tex.height==slot.height else {throw AirframeLiveFinish.Issue.material}
                maps[key]=tex
            }
            result[slot.surface]=Draw(start:old.start,count:old.count,decal:old.decal,texture:tex,sampler:old.sampler,
                emissionMap:old.emissionMap,emissionSampler:old.emissionSampler,optics:old.optics,center:old.center,options:old.options,data:old.data,cockpit:old.cockpit,airbusGroup:old.airbusGroup,airbusCoating:old.airbusCoating,airbusSpecial:old.airbusSpecial,airbusBlend:old.airbusBlend,airbusRoughness:old.airbusRoughness,airbusMetalness:old.airbusMetalness,airbusClearcoat:old.airbusClearcoat,cirrusLayer:old.cirrusLayer)
        }
        return result
    }

    static func cirrusInspection(gpu:MTLDevice,model:AirframeMesh,finish:AircraftFinish,
                                 base:LocalCirrusBase.InspectionAtlas,art:LocalSponsorArt,current:[Draw])throws->[Draw] {
        guard let plan=model.cirrusInspection,art.has(finish),current.count==model.surfaces.count,
              let body=AirlinerWingPreview.cirrus(finish,original:base,art:art)
        else {throw AirframeLiveFinish.Issue.material}
        let loader=MTKTextureLoader(device:gpu)
        func load(_ image:NSImage,width:Int,height:Int)throws->MTLTexture {
            guard let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil),
                  cg.width==width,cg.height==height else {throw AirframeLiveFinish.Issue.material}
            // Preserve straight alpha for the CanvasTexture-equivalent wing maps.
            let bytes=NSMutableData()
            guard let dest=CGImageDestinationCreateWithData(bytes as CFMutableData,UTType.png.identifier as CFString,1,nil)
            else {throw AirframeLiveFinish.Issue.material}
            CGImageDestinationAddImage(dest,cg,nil)
            guard CGImageDestinationFinalize(dest) else {throw AirframeLiveFinish.Issue.material}
            let texture=try loader.newTexture(data:bytes as Data,options:[.SRGB:true,
                .origin:MTKTextureLoader.Origin.topLeft.rawValue,.generateMipmaps:true])
            guard texture.width==width,texture.height==height else {throw AirframeLiveFinish.Issue.material}
            return texture
        }
        let sampler=MTLSamplerDescriptor()
        sampler.minFilter = .linear;sampler.magFilter = .linear;sampler.mipFilter = .linear
        sampler.sAddressMode = .clampToEdge;sampler.tAddressMode = .clampToEdge
        guard let sampling=gpu.makeSamplerState(descriptor:sampler) else {throw AirframeLiveFinish.Issue.material}
        let bodyTexture=try load(body,width:4096,height:4096)
        var proposed=current
        for index in plan.paintSurfaces {
            proposed[index].texture=bodyTexture;proposed[index].sampler=sampling;proposed[index].options.x=1
        }
        var start=model.vertices.count
        for decal in plan.decals {
            guard let wing=AirlinerWingPreview.cirrusWing(decal.service,finish:finish,art:art,forUpload:true)
            else {throw AirframeLiveFinish.Issue.material}
            let texture=try load(wing,width:1536,height:256)
            proposed.append(Draw(start:start,count:decal.vertices.count,decal:true,texture:texture,sampler:sampling,
                emissionMap:bodyTexture,emissionSampler:sampling,optics:.inert,center:.zero,options:SIMD2(1,-2)))
            start+=decal.vertices.count
        }
        return proposed
    }

    static func draws(gpu:MTLDevice,model:AirframeMesh?,count:Int,plate:URL?=nil,generateCarrier:Bool=false)throws -> [Draw] {
        func address(_ gltf:Int)->MTLSamplerAddressMode {
            switch gltf {case 33071: .clampToEdge;case 33648: .mirrorRepeat;default: .repeat}
        }
        let descriptor=MTLSamplerDescriptor()
        descriptor.minFilter = .linear;descriptor.magFilter = .linear
        guard let whiteSampler=gpu.makeSamplerState(descriptor:descriptor) else {throw AirframeMesh.Issue.format}
        let whiteDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:1,height:1,mipmapped:false)
        whiteDesc.storageMode = .shared;whiteDesc.usage = .shaderRead
        guard let white=gpu.makeTexture(descriptor:whiteDesc) else {throw AirframeMesh.Issue.limits}
        let pixel:[UInt8]=[255,255,255,255]
        pixel.withUnsafeBytes {white.replace(region:MTLRegionMake2D(0,0,1,1),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:4)}
        guard let model else {
            return [Draw(start:0,count:count,decal:false,texture:white,sampler:whiteSampler,emissionMap:white,
                         emissionSampler:whiteSampler,optics:.inert,center:.zero,options:SIMD2(0,-1))]
        }

        let driver=MTKTextureLoader(device:gpu)
        var carrier:(MTLTexture,MTLSamplerState)?
        if let plate {
            guard model.surfaces.contains(where:{$0.airbusCarrier}),
                  model.surfaces.contains(where:{$0.airbusGroup==1}),model.surfaces.contains(where:{$0.airbusGroup==2})
            else {throw AirframeMesh.Issue.geometry}
            let stamp=try plate.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard stamp.isRegularFile==true,stamp.isSymbolicLink != true,let size=stamp.fileSize,(24...12_582_912).contains(size)
            else {throw AirframeMesh.Issue.limits}
            let bytes=try Data(contentsOf:plate)
            guard bytes.count==size,let source=CGImageSourceCreateWithData(bytes as CFData,nil),
                  let kind=CGImageSourceGetType(source),(kind as String)==UTType.png.identifier,CGImageSourceGetCount(source)==1,
                  let meta=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any],
                  meta[kCGImagePropertyPixelWidth as String] as? Int==3072,
                  meta[kCGImagePropertyPixelHeight as String] as? Int==808 else {throw AirframeMesh.Issue.format}
            let texture=try driver.newTexture(data:bytes,options:[.SRGB:true,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                                                                 .generateMipmaps:true])
            let d=MTLSamplerDescriptor()
            d.magFilter = .linear;d.minFilter = .linear;d.mipFilter = .linear
            guard texture.width==3072,texture.height==808,let sampler=gpu.makeSamplerState(descriptor:d)
            else {throw AirframeMesh.Issue.format}
            carrier=(texture,sampler)
        }
        if carrier==nil,generateCarrier,model.surfaces.contains(where:{$0.airbusCarrier}),
           model.surfaces.contains(where:{$0.airbusGroup==1}),model.surfaces.contains(where:{$0.airbusGroup==2}),
           let image=AirbusCarrierMetal.image() {
            let texture=try driver.newTexture(cgImage:image,options:[.SRGB:true,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                                                                   .generateMipmaps:true])
            let d=MTLSamplerDescriptor()
            d.magFilter = .linear;d.minFilter = .linear;d.mipFilter = .linear;d.maxAnisotropy=16
            guard texture.width==AirbusCarrier.width,texture.height==AirbusCarrier.height,
                  let sampler=gpu.makeSamplerState(descriptor:d) else {throw AirframeMesh.Issue.format}
            carrier=(texture,sampler)
        }
        var totalPixels=carrier==nil ? 0:3072*808,authoredPixels=0
        var images=[Int:(MTLTexture,MTLSamplerState)](),linear=[Int:(MTLTexture,MTLSamplerState)]()
        let colorIDs=Set(model.surfaces.flatMap {[$0.paint,$0.optics.emissionMap].compactMap {$0}})
        let dataIDs=Set(model.surfaces.compactMap {$0.maps}.flatMap {[$0.normal,$0.arm,$0.ao].compactMap {$0}})
        for (id,paint) in model.paints.enumerated() {
            let authored=paint.authored
            let expected=authored != nil ? UTType(filenameExtension:"webp")?.identifier
                : (paint.mime=="image/png" ? UTType.png : UTType.jpeg).identifier
            guard let expected,
                  let source=CGImageSourceCreateWithData(paint.bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
                  let sourceType=CGImageSourceGetType(source),(sourceType as String)==expected,CGImageSourceGetCount(source)==1,
                  let metadata=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any],
                  let width=metadata[kCGImagePropertyPixelWidth as String] as? Int,let height=metadata[kCGImagePropertyPixelHeight as String] as? Int,
                  (1...4096).contains(width),(1...4096).contains(height)
            else {throw AirframeMesh.Issue.format}
            if let authored {
                // Pinned originals have their own exact, bounded allocation;
                // never extend the admitted budget for caller GLB textures.
                guard width==authored.width,height==authored.width,
                      colorIDs.contains(id)==authored.srgb,dataIDs.contains(id) != authored.srgb
                else {throw AirframeMesh.Issue.format}
                authoredPixels+=width*height
                guard authoredPixels<=51_380_224 else {throw AirframeMesh.Issue.limits}
            } else {
                totalPixels+=width*height*((colorIDs.contains(id) ? 1:0)+(dataIDs.contains(id) ? 1:0))
                guard totalPixels<=25_165_824 else {throw AirframeMesh.Issue.limits}
            }
            let d=MTLSamplerDescriptor(),s=paint.sampler
            d.magFilter=s.mag==9728 ? .nearest : .linear
            d.minFilter=[9728,9984,9986].contains(s.min) ? .nearest : .linear
            d.mipFilter=[9984,9985].contains(s.min) ? .nearest : [9986,9987].contains(s.min) ? .linear : .notMipmapped
            d.sAddressMode=address(s.wrapS);d.tAddressMode=address(s.wrapT)
            if authored != nil {d.maxAnisotropy=8}
            guard let sampler=gpu.makeSamplerState(descriptor:d) else {throw AirframeMesh.Issue.format}
            func make(_ color:Bool)throws->(MTLTexture,MTLSamplerState) {
                let options:[MTKTextureLoader.Option:Any]=[.SRGB:color,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                    .generateMipmaps:d.mipFilter != .notMipmapped]
                let tex:MTLTexture
                if authored != nil {
                    guard let image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCache:false] as CFDictionary)
                    else {throw AirframeMesh.Issue.format}
                    tex=try driver.newTexture(cgImage:image,options:options)
                } else {
                    tex=try driver.newTexture(data:paint.bytes,options:options)
                }
                guard tex.width==width,tex.height==height else {throw AirframeMesh.Issue.format}
                return (tex,sampler)
            }
            if colorIDs.contains(id) {images[id]=try make(true)}
            if dataIDs.contains(id) {linear[id]=try make(false)}
        }
        return model.surfaces.map { surface in
            let selected=surface.paint.flatMap {images[$0]} ?? (surface.airbusCarrier ? carrier:nil)
            let emission=surface.optics.emissionMap.flatMap {images[$0]}
            let data:Draw.DataMaps?=surface.maps.map { inputs in
                let n=inputs.normal.flatMap {linear[$0]} ?? (white,whiteSampler)
                let mr=inputs.arm.flatMap {linear[$0]} ?? (white,whiteSampler)
                let ao=inputs.ao.flatMap {linear[$0]} ?? (white,whiteSampler)
                return .init(inputs:inputs,normal:n.0,arm:mr.0,ao:ao.0,normalSampler:n.1,armSampler:mr.1,aoSampler:ao.1)
            }
            var center=SIMD3<Float>.zero
            if (surface.optics.prop != .none || surface.optics.canopy || surface.airbusBlend) && surface.count>0 {
                var lo=model.vertices[surface.start].position,hi=lo
                for i in surface.start..<(surface.start+surface.count) {
                    let p=model.vertices[i].position
                    lo=SIMD3(min(lo.x,p.x),min(lo.y,p.y),min(lo.z,p.z))
                    hi=SIMD3(max(hi.x,p.x),max(hi.y,p.y),max(hi.z,p.z))
                }
                center=(lo+hi)*0.5
            }
            return Draw(start:surface.start,count:surface.count,decal:surface.decal,texture:selected?.0 ?? white,sampler:selected?.1 ?? whiteSampler,
                        emissionMap:emission?.0 ?? white,emissionSampler:emission?.1 ?? whiteSampler,optics:surface.optics,center:center,
                        options:SIMD2(selected == nil ? 0 : 1,surface.decal ? -2 : surface.cutoff ?? -1),data:data,cockpit:surface.cockpit,airbusGroup:surface.airbusGroup,airbusCoating:surface.airbusCoating,airbusSpecial:surface.airbusSpecial,airbusBlend:surface.airbusBlend,airbusRoughness:surface.airbusRoughness,airbusMetalness:surface.airbusMetalness,airbusClearcoat:surface.airbusClearcoat,cirrusLayer:surface.cirrusLayer)
        }
    }
}
#endif
