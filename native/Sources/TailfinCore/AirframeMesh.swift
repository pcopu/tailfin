import Foundation

/// Embedded static glTF 2 GLB subset. No external URLs, Draco, skinning or animation.
public struct AirframeMesh: Sendable {
    /// Identifies the bytes that were parsed, not the current contents of the file.
    public let sourceSHA256:String
    public struct Vertex: Sendable {
        public var position, normal: SIMD3<Float>
        public var color: SIMD4<Float>
        public var uv:SIMD2<Float> = .zero
        public var localY:Float = 0
        public var cockpitLocal:SIMD4<Float> = .zero
        public var cockpitNormal:SIMD4<Float> = .zero
        public var cockpitTangent:SIMD4<Float> = .zero
    }
    public struct Paint:Sendable {
        public struct Sampler:Sendable {
            public let mag,min,wrapS,wrapT:Int
        }
        public let bytes:Data
        public let mime:String
        public let sampler:Sampler
        public let authored:CirrusFlightAtlas.Role?
        init(bytes:Data,mime:String,sampler:Sampler,authored:CirrusFlightAtlas.Role?=nil) {
            (self.bytes,self.mime,self.sampler,self.authored)=(bytes,mime,sampler,authored)
        }
    }
    public struct Surface:Sendable {
        public let start,count:Int
        public let paint:Int?
        public let cutoff:Float?
        public let decal:Bool
        public var optics:AirframeOptics.Binding
        public var maps:AirframeOptics.SurfaceMaps?
        public var cockpit:CockpitSurface?
        public let airbusGroup:Int
        public let airbusCoating:Int
        public let airbusSpecial:AirframeOptics.AirbusSpecial
        public let airbusBlend,airbusCarrier:Bool
        public let airbusRoughness,airbusMetalness:Float
        public let airbusClearcoat:SIMD2<Float>?
        public let cirrusLayer:Int
        let node:Int
        let material:Int?
        let materialName:String?
    }
    public struct CockpitSurface:Codable,Sendable {
        public let role:AircraftCockpitRole
        public let metricScale:SIMD3<Float>
        public let atlas:Bool
        public let vertexAO:Bool
    }
    public struct LocalPaint:Decodable,Sendable {
        public struct Finish:Codable,Sendable {
            let livery:String
            let airline,github,x:AircraftFinish.Mark
        }
        public let aircraft,source:String
        public let finish:Finish
        public let bound,unbound:[String]
        public func forAircraft(_ profile:FlightAirframe)throws ->AircraftFinish {
            try AircraftFinish(aircraft:profile,data:JSONEncoder().encode(finish))
        }
    }
    private struct LocalAssetEnvelope:Decodable {
        struct Extras:Decodable {let tailfinLocalFinish:LocalPaint?}
        let extras:Extras?
    }
    public let sealedPaint:LocalPaint?
    public let vertices:[Vertex]
    public let paints:[Paint]
    public let appliedFinishAccents:Int
    /// Unbaked UV0 maps admitted for explicit native painting only.
    public let airlinerMaps:[Int:String]
    public let cirrusInspection:CirrusInspectionPaint?
    public let cirrusAtlasSurfaces:[Int:CirrusFlightAtlas.Part]
    public let surfaces:[Surface]
    public let clips:[Clip]
    public let pilotEye:SIMD3<Double>?
    let restNodes:[Transform],restWorld:[AirframeAffine?],parents:[Int?],nodeOrder:[Int]
    let nodeNames:[String?],hinges:[SIMD3<Double>?]

    public enum Issue: LocalizedError {
        case format, compression, geometry, limits
        public var errorDescription: String? {
            switch self {
            case .format: "Expected an internal-buffer glTF 2 GLB."
            case .compression: "This aircraft needs Draco decompression before import."
            case .geometry: "Unsupported or invalid static aircraft mesh geometry."
            case .limits: "Aircraft mesh exceeds the native import limits."
            }
        }
    }

    fileprivate struct Document: Decodable {
        struct Node: Decodable {
            struct Hinge:Decodable {
                let hinge:[Double]?
                init(from decoder:Decoder) {
                    struct Fields:Decodable {let hinge:[Double]?}
                    hinge=(try? Fields(from:decoder))?.hinge
                }
            }
            let name:String?
            let extras:Hinge?
            let mesh: Int?, children: [Int]?, translation: [Double]?, rotation: [Double]?
            let scale: [Double]?, matrix: [Double]?, skin: Int?
        }
        struct Scene: Decodable { let nodes: [Int] }
        struct Buffer: Decodable { let byteLength: Int; let uri: String? }
        struct View: Decodable { let buffer, byteLength: Int; let byteOffset, byteStride: Int? }
        struct Access: Decodable {
            let bufferView: Int?, byteOffset: Int?, componentType: Int, count: Int, type: String
            let normalized: Bool?, sparse: Ignored?
        }
        struct Ignored: Decodable {}
        struct Primitive: Decodable {
            let attributes: [String:Int], indices: Int?, material: Int?, mode: Int?
            let extensions: [String:Ignored]?, targets: [[String:Int]]?
        }
        struct Mesh: Decodable { let primitives: [Primitive] }
        struct Material: Decodable {
            struct PBR: Decodable {
                struct TextureInfo:Decodable {let index:Int;let texCoord:Int?;let extensions:[String:Ignored]?}
                let baseColorFactor:[Float]?
                let baseColorTexture,metallicRoughnessTexture:TextureInfo?
                let metallicFactor,roughnessFactor:Float?
            }
            struct LinearInfo:Decodable {
                let index:Int;let texCoord:Int?;let extensions:[String:Ignored]?
                let scale,strength:Float?
            }
            struct Emission:Decodable {let emissiveStrength:Float?}
            struct Clearcoat:Decodable {
                let clearcoatFactor,clearcoatRoughnessFactor:Float?
                let clearcoatTexture,clearcoatRoughnessTexture,clearcoatNormalTexture:Ignored?
            }
            struct Extensions:Decodable {
                let KHR_materials_emissive_strength:Emission?
                let KHR_materials_clearcoat:Clearcoat?
            }
            let name:String?
            let pbrMetallicRoughness:PBR?
            let emissiveFactor:[Float]?,emissiveTexture:PBR.TextureInfo?,extensions:Extensions?
            let alphaMode:String?,alphaCutoff:Float?
            let normalTexture,occlusionTexture:LinearInfo?
        }
        struct Image:Decodable {let uri,mimeType,name:String?;let bufferView:Int?}
        struct Texture:Decodable {let source,sampler:Int?}
        struct Sampler:Decodable {let magFilter,minFilter,wrapS,wrapT:Int?}
        let nodes: [Node], meshes: [Mesh], buffers: [Buffer], bufferViews: [View], accessors: [Access]
        let scenes:[Scene],scene:Int?,materials:[Material]?,extensionsRequired:[String]?
        struct Animation:Decodable {
            struct Channel:Decodable {
                struct Target:Decodable {let node:Int?;let path:String}
                let sampler:Int;let target:Target
            }
            struct Track:Decodable {let input,output:Int;let interpolation:String?}
            let name:String?;let channels:[Channel];let samplers:[Track]
        }
        let animations:[Animation]?
        let images:[Image]?,textures:[Texture]?,samplers:[Sampler]?
    }

    struct Transform:Sendable {
        var translation, scale: SIMD3<Double>
        var rotation: SIMD4<Double>
        let basis:[SIMD3<Double>]?
        let flipped:Bool

        fileprivate init(_ node: Document.Node) throws {
            guard node.skin == nil else {throw Issue.geometry}
            if let matrix=node.matrix {
                guard node.translation==nil,node.rotation==nil,node.scale==nil,matrix.count==16,
                      matrix.allSatisfy({$0.isFinite && abs($0)<100_000}),
                      matrix[3]==0,matrix[7]==0,matrix[11]==0,matrix[15]==1
                else {throw Issue.geometry}
                let a=SIMD3(matrix[0],matrix[1],matrix[2]),b=SIMD3(matrix[4],matrix[5],matrix[6])
                let c=SIMD3(matrix[8],matrix[9],matrix[10])
                let det=a.x*(b.y*c.z-b.z*c.y)+a.y*(b.z*c.x-b.x*c.z)+a.z*(b.x*c.y-b.y*c.x)
                guard abs(det)>1e-12 else {throw Issue.geometry}
                flipped=det<0;basis=[a,b,c];scale = .one
                translation=SIMD3(matrix[12],matrix[13],matrix[14]);rotation=SIMD4(0,0,0,1)
                return
            }
            basis=nil
            func vector(_ input: [Double]?,_ fallback: SIMD3<Double>) throws -> SIMD3<Double> {
                guard let input else { return fallback }
                guard input.count==3 && input.allSatisfy({$0.isFinite}) else { throw Issue.geometry }
                return SIMD3(input[0],input[1],input[2])
            }
            translation=try vector(node.translation,.zero)
            scale=try vector(node.scale,.one)
            guard [scale.x,scale.y,scale.z].allSatisfy({abs($0)>1e-8 && abs($0)<100_000}) else {throw Issue.geometry}
            flipped=(scale.x*scale.y*scale.z)<0
            let q=node.rotation ?? [0,0,0,1]
            guard q.count==4 && q.allSatisfy({$0.isFinite}) else { throw Issue.geometry }
            let length=sqrt(q.reduce(0){$0+$1*$1})
            guard abs(length-1)<0.001 else { throw Issue.geometry }
            rotation=SIMD4(q[0],q[1],q[2],q[3])/length
        }

        private func cross(_ a: SIMD3<Double>,_ b: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
        }
        private func rotate(_ v: SIMD3<Double>) -> SIMD3<Double> {
            let q=SIMD3(rotation.x,rotation.y,rotation.z)
            let c=cross(q,v)*2
            return v+c*rotation.w+cross(q,c)
        }
        func position(_ v: SIMD3<Double>) -> SIMD3<Double> {
            guard let basis else {return rotate(v*scale)+translation}
            return basis[0]*v.x+basis[1]*v.y+basis[2]*v.z+translation
        }
        func direction(_ v: SIMD3<Double>) -> SIMD3<Double> {
            guard let basis else {return rotate(v*scale)}
            return basis[0]*v.x+basis[1]*v.y+basis[2]*v.z
        }
        var affine:AirframeAffine {
            let x=SIMD3<Double>(1,0,0),y=SIMD3<Double>(0,1,0),z=SIMD3<Double>(0,0,1)
            return AirframeAffine(x:basis?[0] ?? rotate(x*scale),y:basis?[1] ?? rotate(y*scale),
                                 z:basis?[2] ?? rotate(z*scale),origin:translation)
        }
        func normal(_ v: SIMD3<Double>) -> SIMD3<Double> {
            guard let b=basis else {return rotate(v/scale)}
            let x=cross(b[1],b[2]),y=cross(b[2],b[0]),z=cross(b[0],b[1])
            let det=b[0].x*x.x+b[0].y*x.y+b[0].z*x.z
            return (x*v.x+y*v.y+z*v.z)/det
        }
    }

    public static func read(file:URL,finish:AircraftFinish?=nil,optics:Bool=false,paintAirliner:Bool=false)throws -> AirframeMesh {
        guard file.isFileURL else {throw Issue.format}
        let props=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard props.isRegularFile==true,props.isSymbolicLink != true,
              let size=props.fileSize,(28...32*1024*1024).contains(size) else {throw Issue.limits}
        let f=try FileHandle(forReadingFrom:file)
        defer {try? f.close()}
        let bytes=try f.read(upToCount:size+1) ?? Data()
        guard bytes.count==size else {throw Issue.format}
        return try AirframeMesh(data:bytes,finish:finish,optics:optics,paintAirliner:paintAirliner)
    }

    public init(data: Data,finish:AircraftFinish?=nil,optics:Bool=false,paintAirliner:Bool=false,inspectCirrus:Bool=false,cirrusAtlas:CirrusFlightAtlas?=nil) throws {
        guard data.count >= 28, data.count <= 32*1024*1024 else { throw Issue.limits }
        sourceSHA256=LocalDigest.sha256(data)
        let data=Array(data)
        func word(_ offset: Int,_ width: Int=4) -> UInt32 {
            (0..<width).reduce(0) { $0 | (UInt32(data[offset+$1]) << (8*$1)) }
        }
        guard word(0)==0x46546C67, word(4)==2, Int(word(8))==data.count else { throw Issue.format }
        let jsonLength=Int(word(12)), binHeader=20+jsonLength
        guard word(16)==0x4E4F534A, jsonLength <= 1_500_000,
              binHeader+8<=data.count, word(binHeader+4)==0x004E4942 else { throw Issue.format }
        let binLength=Int(word(binHeader)), bin=binHeader+8
        guard binLength == data.count-bin else { throw Issue.format }
        let header=Data(data[20..<binHeader])
        let d=try JSONDecoder().decode(Document.self,from:header)
        sealedPaint=(try? JSONDecoder().decode(LocalAssetEnvelope.self,from:header))?.extras?.tailfinLocalFinish
        if d.extensionsRequired?.contains("KHR_draco_mesh_compression")==true { throw Issue.compression }
        let extensionSet=Set(d.extensionsRequired ?? [])
        guard extensionSet.isSubset(of:optics ? ["KHR_materials_emissive_strength"] : []), d.buffers.count==1, d.buffers[0].uri==nil,
              (0...binLength).contains(d.buffers[0].byteLength), d.nodes.count<=2048 else { throw Issue.format }

        func at<T>(_ array: [T],_ index: Int) throws -> T {
            guard array.indices.contains(index) else { throw Issue.geometry }
            return array[index]
        }
        struct Slice { let start,stride,count,component: Int }
        func access(_ i: Int, type: String, dimensions: Int, kinds: [Int], normalized:Bool=false) throws -> Slice {
            let a=try at(d.accessors,i)
            guard a.type==type, kinds.contains(a.componentType),
                  (1...500_000).contains(a.count), a.sparse==nil, (a.normalized ?? false)==normalized,
                  let vi=a.bufferView else { throw Issue.geometry }
            let v=try at(d.bufferViews,vi)
            let width=(a.componentType==5121 ? 1 : (a.componentType==5123 ? 2 : 4))*dimensions
            let step=v.byteStride ?? width, offset=a.byteOffset ?? 0, base=v.byteOffset ?? 0
            let declared=d.buffers[0].byteLength
            guard v.buffer==0, (0...declared).contains(base), (0...(declared-base)).contains(v.byteLength),
                  (0...v.byteLength).contains(offset), step>=width, step<=252,
                  (a.count-1)*step+width<=v.byteLength-offset else { throw Issue.geometry }
            return Slice(start:bin+base+offset,stride:step,count:a.count,component:a.componentType)
        }
        func vector(_ s: Slice,_ i: Int) -> SIMD3<Double> {
            let p=s.start+s.stride*i
            return SIMD3(Double(Float(bitPattern:word(p))),Double(Float(bitPattern:word(p+4))),
                         Double(Float(bitPattern:word(p+8))))
        }
        let namedMaps:Set<String>=["Skin","Wing","Fin"]
        var dynamicMaps=[Int:String](),accents=Set<String>()
        if paintAirliner,(!optics || finish?.paintAirframe != .heavy || sealedPaint != nil) {
            throw AirframeLiveFinish.Issue.material
        }
        if cirrusAtlas != nil,(!optics || paintAirliner || inspectCirrus || finish != nil || sealedPaint != nil) {
            throw AirframeLiveFinish.Issue.material
        }
        var paints=cirrusAtlas?.paints ?? [],surfaces=[Surface](),paintIndices=[Int:Int](),paintBytes=0,finishAccents=0
        var authoredSurfaces=[Int:CirrusFlightAtlas.Part]()
        func texture(_ id:Int)throws -> Int {
            if let cached=paintIndices[id] {return cached}
            guard paints.count<16 else {throw Issue.limits}
            let t=try at(d.textures ?? [],id)
            guard let source=t.source else {throw Issue.format}
            let image=try at(d.images ?? [],source)
            guard image.uri==nil,let mime=image.mimeType,["image/png","image/jpeg"].contains(mime),
                  let view=image.bufferView else {throw Issue.format}
            let v=try at(d.bufferViews,view),offset=v.byteOffset ?? 0,declared=d.buffers[0].byteLength
            guard v.buffer==0,v.byteStride==nil,(0...declared).contains(offset),
                  (12...8*1024*1024).contains(v.byteLength),v.byteLength<=declared-offset,
                  paintBytes+v.byteLength<=16*1024*1024 else {throw Issue.limits}
            let sampler=try t.sampler.map {try at(d.samplers ?? [],$0)}
            let mag=sampler?.magFilter ?? 9729,min=sampler?.minFilter ?? 9987
            let wrapS=sampler?.wrapS ?? 10497,wrapT=sampler?.wrapT ?? 10497
            guard [9728,9729].contains(mag),[9728,9729,9984,9985,9986,9987].contains(min),
                  [33071,33648,10497].contains(wrapS),[33071,33648,10497].contains(wrapT) else {throw Issue.format}
            let bytes=Data(data[(bin+offset)..<(bin+offset+v.byteLength)])
            guard mime=="image/png" ? bytes.starts(with:[137,80,78,71,13,10,26,10]) : bytes.starts(with:[255,216,255])
            else {throw Issue.format}
            let index=paints.count
            paints.append(Paint(bytes:bytes,mime:mime,sampler:.init(mag:mag,min:min,wrapS:wrapS,wrapT:wrapT)))
            paintBytes+=v.byteLength;paintIndices[id]=index
            return index
        }
        if inspectCirrus {
            guard optics,!paintAirliner,finish==nil,sealedPaint==nil,
                  d.nodes.filter({$0.name=="Fuselage_Body"}).count==1,
                  !(d.materials ?? []).contains(where:{$0.name=="GitHub_livery" || $0.name=="X_livery"})
            else {throw AirframeLiveFinish.Issue.geometry}
        }
        var cirrusSurfaces=Set<Int>(),cirrusSpats=0
        var github=[Vertex](),xDecal=[Vertex]()
        let root=try at(d.scenes,d.scene ?? 0)
        var out=[Vertex]()
        var parents=[Int?](repeating:nil,count:d.nodes.count),order=[Int]()
        var restWorld=[AirframeAffine?](repeating:nil,count:d.nodes.count)
        var nodeTransforms=[Transform?](repeating:nil,count:d.nodes.count)
        var visited=Set<Int>()
        func visit(_ i: Int,_ ancestors: [Int],_ transforms: [Transform]) throws {
            guard ancestors.count<32 && visited.insert(i).inserted else { throw Issue.geometry }
            let node=try at(d.nodes,i), local=try Transform(node), chain=transforms+[local]
            parents[i]=ancestors.last;order.append(i);nodeTransforms[i]=local
            restWorld[i]=local.affine.followed(by:ancestors.last.flatMap {restWorld[$0]} ?? .identity)
            if let mesh=node.mesh {
                let m=try at(d.meshes,mesh)
                for part in m.primitives {
                    if part.extensions?["KHR_draco_mesh_compression"] != nil { throw Issue.compression }
                    guard part.mode ?? 4 == 4, part.targets==nil,
                          let a=part.attributes["POSITION"], let b=part.attributes["NORMAL"] else { throw Issue.geometry }
                    let positions=try access(a,type:"VEC3",dimensions:3,kinds:[5126])
                    let normals=try access(b,type:"VEC3",dimensions:3,kinds:[5126])
                    let index=try part.indices.map { try access($0,type:"SCALAR",dimensions:1,kinds:[5121,5123,5125]) }
                    let paint:(slice:Slice,dimensions:Int)?
                    if let color=part.attributes["COLOR_0"] {
                        let a=try at(d.accessors,color)
                        let dimensions=a.type=="VEC3" ? 3 : a.type=="VEC4" ? 4 : 0
                        guard dimensions>0 else {throw Issue.geometry}
                        let slice=try access(color,type:a.type,dimensions:dimensions,kinds:[5121,5123,5126],
                                             normalized:a.componentType != 5126)
                        guard slice.count==positions.count else {throw Issue.geometry}
                        paint=(slice,dimensions)
                    } else {paint=nil}
                    let count=index?.count ?? positions.count
                    guard positions.count==normals.count, count%3==0, out.count+count<=750_000 else { throw Issue.limits }
                    let material=try part.material.map {try at(d.materials ?? [],$0)}
                    let factor=material?.pbrMetallicRoughness?.baseColorFactor ?? [1,1,1,1]
                    guard factor.count==4,factor.allSatisfy({(0...1).contains($0)}) else {throw Issue.geometry}
                    let color:SIMD4<Float>
                    let liveMap=paintAirliner && namedMaps.contains(material?.name ?? "")
                    let partName=material?.name
                    let cockpitRole=optics ? AircraftCockpitRole.resolve(material:partName,node:node.name,
                        parent:ancestors.last.flatMap({d.nodes[$0].name})) : nil
                    let prop=optics ? AirframeOptics.prop(node:node.name,material:partName) : .none
                    let authored=cirrusAtlas == nil ? nil : CirrusFlightAtlas.Part.resolve(material:partName,prop:prop,cabin:cockpitRole)
                    let cirrusPaint=inspectCirrus && partName=="Mat_FuselagePaint"
                    let cirrusWing=cirrusPaint &&
                        (node.name=="Fuselage_Body" || ancestors.contains(where:{d.nodes[$0].name=="Fuselage_Body"}))
                    if liveMap || cirrusPaint || authored == .fuselage {
                        // The source bindPaint replaces the material factor with white.
                        color=SIMD4(repeating:1)
                    } else if let tint=finish?.accent(material?.name) {
                        if paintAirliner,let name=material?.name {accents.insert(name)}
                        color=SIMD4(tint,factor[3]);finishAccents+=1
                    } else {color=SIMD4(factor[0],factor[1],factor[2],factor[3])}
                    let groups=Set((ancestors+[i]).compactMap { d.nodes[$0].name }.filter { $0=="Airframe" || $0=="FlightDeck" })
                    let airbusGroup=optics && groups.count==1 ? (groups.contains("FlightDeck") ? 2:1):0
                    let airbusSpecial=AirframeOptics.airbusSpecial(material?.name,group:airbusGroup)
                    let alpha=material?.alphaMode ?? "OPAQUE"

                    let lamp=optics ? AirframeOptics.lamp(node:node.name,material:material?.name) : .none
                    let canopy=optics && AirframeOptics.canopy(node:node.name,material:material?.name)
                    let pfd=optics && (node.name=="MFD_PFD_Screen" || material?.name=="Mat_CockpitScreenPFD")
                    let mfd=optics && !pfd && (node.name=="MFD_Nav_Screen" || material?.name=="Mat_CockpitScreenMFD")
                    let readout=optics && material?.name=="Readout"
                    let panes=optics && material?.name=="Panes"
                    let cutoff=alpha=="MASK" ? (material?.alphaCutoff ?? 0.5) : nil
                    let decal=alpha=="BLEND" && ["GitHub_livery","X_livery"].contains(material?.name ?? "")
                    if decal {
                        guard factor[3]==Float(0.94),material?.pbrMetallicRoughness?.baseColorTexture != nil
                        else {throw Issue.geometry}
                    }
                    let airbusBlend=alpha=="BLEND" && airbusSpecial.doubleSided
                    guard alpha=="OPAQUE" || alpha=="MASK" || decal || (alpha=="BLEND" && (prop != .none || canopy || airbusBlend)),cutoff.map({(0...1).contains($0)}) ?? true
                    else {throw Issue.geometry}
                    var uv:Slice?,imageIndex:Int?,emissionIndex:Int?
                    if authored==nil,let info=material?.pbrMetallicRoughness?.baseColorTexture {
                        guard (info.texCoord ?? 0)==0,info.extensions?.isEmpty != false,
                              let index=part.attributes["TEXCOORD_0"] else {throw Issue.geometry}
                        let t=try at(d.accessors,index)
                        let slice=try access(index,type:"VEC2",dimensions:2,kinds:[5121,5123,5126],
                                             normalized:t.componentType != 5126)
                        guard slice.count==positions.count else {throw Issue.geometry}
                        uv=slice;imageIndex=try texture(info.index)
                    }
                    if liveMap,let name=material?.name {
                        guard airbusGroup==1,alpha=="OPAQUE",paint==nil,imageIndex==nil,
                              part.attributes["TEXCOORD_0"] != nil,count>0,dynamicMaps.count<256 else {throw AirframeLiveFinish.Issue.material}
                        dynamicMaps[surfaces.count]=name
                    }
                    if (liveMap || cirrusPaint || authored != nil || pfd || mfd || readout || panes || airbusSpecial == .plate),uv==nil,let index=part.attributes["TEXCOORD_0"] {
                        let t=try at(d.accessors,index)
                        let slice=try access(index,type:"VEC2",dimensions:2,kinds:[5121,5123,5126],normalized:t.componentType != 5126)
                        guard slice.count==positions.count else {throw Issue.geometry}
                        uv=slice
                    }
                    var binding=AirframeOptics.Binding.inert
                    if optics {
                        if let info=material?.emissiveTexture {
                            guard (info.texCoord ?? 0)==0,info.extensions?.isEmpty != false,
                                  let index=part.attributes["TEXCOORD_0"] else {throw Issue.geometry}
                            if uv==nil {
                                let t=try at(d.accessors,index)
                                let s=try access(index,type:"VEC2",dimensions:2,kinds:[5121,5123,5126],normalized:t.componentType != 5126)
                                guard s.count==positions.count else {throw Issue.geometry}
                                uv=s
                            }
                            emissionIndex=try texture(info.index)
                        }
                        let glow=material?.emissiveFactor ?? [0,0,0]
                        let strength=material?.extensions?.KHR_materials_emissive_strength?.emissiveStrength ?? 1
                        guard glow.count==3,glow.allSatisfy({(0...1).contains($0)}),(0...64).contains(strength) else {throw Issue.geometry}
                        binding=AirframeOptics.Binding(prop:prop,lamp:lamp,emission:SIMD3(glow[0],glow[1],glow[2]),
                            baseIntensity:strength,emissionMap:emissionIndex,canopy:canopy,backlight:material?.name=="Mat_CockpitBacklight",pfd:pfd && uv != nil,mfd:mfd && uv != nil,airbusReadout:readout && uv != nil,airbusPanes:panes && uv != nil)
                    }
                    var maps:AirframeOptics.SurfaceMaps?
                    if authored==nil && optics && !canopy && (material?.normalTexture != nil || material?.occlusionTexture != nil ||
                                                    material?.pbrMetallicRoughness?.metallicRoughnessTexture != nil) {
                        func admitted(_ textureID:Int,_ coordinate:Int?,_ extensions:[String:Document.Ignored]?) throws -> Int {
                            guard (coordinate ?? 0)==0, extensions?.isEmpty != false,
                                  let index=part.attributes["TEXCOORD_0"] else {throw Issue.geometry}
                            if uv==nil {
                                let t=try at(d.accessors,index)
                                let slice=try access(index,type:"VEC2",dimensions:2,kinds:[5121,5123,5126],
                                                     normalized:t.componentType != 5126)
                                guard slice.count==positions.count else {throw Issue.geometry}
                                uv=slice
                            }
                            return try texture(textureID)
                        }
                        let n=try material?.normalTexture.map {try admitted($0.index,$0.texCoord,$0.extensions)}
                        let mr=try material?.pbrMetallicRoughness?.metallicRoughnessTexture.map {try admitted($0.index,$0.texCoord,$0.extensions)}
                        let ao=try material?.occlusionTexture.map {try admitted($0.index,$0.texCoord,$0.extensions)}
                        maps=try AirframeOptics.SurfaceMaps(normal:n,arm:mr,ao:ao,
                            scale:material?.normalTexture?.scale ?? 1, strength:material?.occlusionTexture?.strength ?? 1,
                            roughness:material?.pbrMetallicRoughness?.roughnessFactor ?? 1,
                            metalness:material?.pbrMetallicRoughness?.metallicFactor ?? 1,
                            cirrusFuselage:material?.name=="Mat_FuselagePaint")
                    }
                    if let authored {
                        guard uv != nil,!decal,!canopy,count>0 else {throw AirframeLiveFinish.Issue.material}
                        imageIndex=authored.color.index
                        maps=try authored.maps()
                        authoredSurfaces[surfaces.count]=authored
                    }
                    let cockpit:CockpitSurface?
                    if let role=cockpitRole {
                        var metric=SIMD3<Double>.one
                        for t in chain {
                            if let basis=t.basis {
                                func length(_ x:SIMD3<Double>)->Double {(x.x*x.x+x.y*x.y+x.z*x.z).squareRoot()}
                                metric*=SIMD3(length(basis[0])*(t.flipped ? -1:1),length(basis[1]),length(basis[2]))
                            } else {metric*=t.scale}
                        }
                        guard [metric.x,metric.y,metric.z].allSatisfy({$0.isFinite && abs($0)<100_000}) else {throw Issue.geometry}
                        func named(_ id:Int?,_ role:String)->Bool {
                            guard let id,let textures=d.textures,textures.indices.contains(id),let index=textures[id].source,
                                  let images=d.images,images.indices.contains(index)
                            else {return false}
                            return images[index].name==role
                        }
                        let arm=material?.pbrMetallicRoughness?.metallicRoughnessTexture?.index
                        let atlas=authored == .cockpit || (role.canUseAtlas && maps != nil && arm==material?.occlusionTexture?.index
                            && named(material?.pbrMetallicRoughness?.baseColorTexture?.index,"cockpit_color")
                            && named(material?.normalTexture?.index,"cockpit_normal") && named(arm,"cockpit_arm"))
                        cockpit=CockpitSurface(role:role,metricScale:SIMD3<Float>(metric),atlas:atlas,
                                               vertexAO:part.attributes["COLOR_0"] != nil)
                    } else {cockpit=nil}
                    guard surfaces.count<4096 else {throw Issue.limits}
                    // GLTFLoader creates separate render meshes for each glTF primitive.
                    // This importer also emits a separate draw, regardless of the parent mesh's size.
                    let airbusCoating=airbusGroup==2 ? AirframeOptics.airbusCoating(material?.name):0
                    let airbusRoughness=material?.pbrMetallicRoughness?.roughnessFactor ?? 1
                    let airbusMetalness=material?.pbrMetallicRoughness?.metallicFactor ?? 1
                    guard airbusGroup != 1 || ((0...1).contains(airbusRoughness) && (0...1).contains(airbusMetalness)),
                          airbusCoating==0 || (0...1).contains(airbusRoughness) else {throw Issue.geometry}
                    var airbusClearcoat:SIMD2<Float>?
                    // The exterior original uses scalar KHR coat, including the
                    // windows, titanium, tail and livery. Browser replaces five
                    // deck roles outright; keep their existing exclusions.
                    let scalarAirbus = airbusGroup == 1 ||
                        (airbusGroup == 2 && airbusCoating == 0 && !readout && !panes && maps == nil)
                    if optics,scalarAirbus,!decal,alpha=="OPAQUE",
                       let coat=material?.extensions?.KHR_materials_clearcoat,
                       coat.clearcoatTexture==nil,coat.clearcoatRoughnessTexture==nil,coat.clearcoatNormalTexture==nil {
                        let strength=coat.clearcoatFactor ?? 0,roughness=coat.clearcoatRoughnessFactor ?? 0
                        guard (0...1).contains(strength),(0...1).contains(roughness),
                              (0...1).contains(airbusRoughness),(0...1).contains(airbusMetalness)
                        else {throw Issue.geometry}
                        if strength>0 {airbusClearcoat=SIMD2(strength,roughness)}
                    }
                    if cirrusPaint {
                        guard alpha=="OPAQUE",uv != nil,count>0 else {throw AirframeLiveFinish.Issue.material}
                        cirrusSurfaces.insert(surfaces.count)
                    }
                    surfaces.append(Surface(start:out.count,count:count,paint:imageIndex,cutoff:cutoff,decal:decal,
                                            optics:binding,maps:maps,cockpit:cockpit,airbusGroup:airbusGroup,airbusCoating:airbusCoating,airbusSpecial:airbusSpecial,airbusBlend:airbusBlend,airbusCarrier:airbusSpecial == .plate && imageIndex==nil && uv != nil,airbusRoughness:airbusRoughness,airbusMetalness:airbusMetalness,airbusClearcoat:airbusClearcoat,cirrusLayer:optics ? CirrusDrawOrder.layer(node:node.name):0,node:i,material:part.material,materialName:material?.name))
                    let authoredTangent:Slice?
                    if cockpit?.role == .metal,let id=part.attributes["TANGENT"] {
                        let accessor=try access(id,type:"VEC4",dimensions:4,kinds:[5126])
                        guard accessor.count==positions.count else {throw Issue.geometry}
                        authoredTangent=accessor
                    } else {authoredTangent=nil}
                    let mirrored=chain.reduce(false) { $0 != $1.flipped }
                    var decalFace=[CirrusInspectionPaint.Point]()
                    for vertex in 0..<count {
                        let slot=vertex%3
                        let j=mirrored && slot != 0 ? vertex+3-2*slot : vertex
                        let k = index.map { Int(word($0.start+$0.stride*j,$0.component==5121 ? 1 : ($0.component==5123 ? 2 : 4))) } ?? j
                        guard k<positions.count else { throw Issue.geometry }
                        var p=vector(positions,k), n=vector(normals,k)
                        let m=sqrt(n.x*n.x+n.y*n.y+n.z*n.z)
                        let localNormal=m>0 ? n/m:.zero
                        var brush=SIMD4<Double>.zero
                        if let authoredTangent {
                            let t=authoredTangent.start+authoredTangent.stride*k
                            brush=SIMD4(Double(Float(bitPattern:word(t))),Double(Float(bitPattern:word(t+4))),
                                        Double(Float(bitPattern:word(t+8))),Double(Float(bitPattern:word(t+12))))
                            guard [brush.x,brush.y,brush.z].allSatisfy({$0.isFinite && abs($0)<=1.001}),
                                  abs(brush.w)==1 else {throw Issue.geometry}
                        } else if cockpit?.role == .metal {brush=CirrusProceduralCabin.brushedTangent(n)}
                        let localY=Float(p.y)
                        let metric=SIMD3<Float>(p)*(cockpit?.metricScale ?? .one)
                        var vertexAO:Float=1
                        guard localY.isFinite else {throw Issue.geometry}
                        for transform in chain.reversed() { p=transform.position(p); n=transform.normal(n) }
                        if brush.w != 0 {
                            var direction=SIMD3(brush.x,brush.y,brush.z)
                            for transform in chain.reversed() { direction=transform.direction(direction) }
                            let width=sqrt(direction.x*direction.x+direction.y*direction.y+direction.z*direction.z)
                            brush=width.isFinite && width>1e-12 ? SIMD4(direction/width,mirrored ? -brush.w:brush.w):.zero
                        }
                        let length=sqrt(n.x*n.x+n.y*n.y+n.z*n.z)
                        guard length.isFinite, length>0, [p.x,p.y,p.z].allSatisfy({$0.isFinite && abs($0)<100_000})
                        else { throw Issue.geometry }
                        var shaded=color
                        if let paint {
                            let s=paint.slice,w=s.component==5121 ? 1 : s.component==5123 ? 2 : 4
                            let start=s.start+s.stride*k
                            for c in 0..<paint.dimensions {
                                let raw=word(start+c*w,w)
                                let component=w==4 ? Float(bitPattern:raw) : Float(raw)/(w==1 ? 255 : 65535)
                                guard (0...1).contains(component) else {throw Issue.geometry}
                                shaded[c]*=component
                                if c==0 {vertexAO=component}
                            }
                        }
                        var coordinate=SIMD2<Float>.zero
                        if let uv {
                            let w=uv.component==5121 ? 1 : uv.component==5123 ? 2 : 4
                            for axis in 0..<2 {
                                let raw=word(uv.start+k*uv.stride+axis*w,w)
                                let u=w==4 ? Float(bitPattern:raw) : Float(raw)/(w==1 ? 255 : 65535)
                                guard u.isFinite,abs(u)<=1024 else {throw Issue.geometry}
                                coordinate[axis]=u
                            }
                        }
                        if cirrusWing {
                            if (0.359...0.461).contains(Double(coordinate.x)),(0.2...0.29).contains(Double(coordinate.y)),p.y < -0.7 {
                                coordinate.x=Float(0.163+(Double(coordinate.x)-0.36)*0.109);cirrusSpats+=1
                            }
                            decalFace.append(.init(p:p,n:n/length))
                            if slot==2 {
                                if mirrored {decalFace.swapAt(1,2)} // projector visits the source triangle order
                                try CirrusInspectionPaint.append(decalFace,side:-1,to:&github)
                                try CirrusInspectionPaint.append(decalFace,side:1,to:&xDecal)
                                decalFace.removeAll(keepingCapacity:true)
                            }
                        }
                        out.append(Vertex(position:SIMD3<Float>(p),normal:SIMD3<Float>(n/length),color:shaded,uv:coordinate,localY:localY,cockpitLocal:SIMD4(metric,vertexAO),
                                          cockpitNormal:airbusCoating>0 ? SIMD4(factor[0],factor[1],factor[2],0):SIMD4(SIMD3<Float>(localNormal),0),cockpitTangent:SIMD4<Float>(brush)))
                    }
                }
            }
            for child in node.children ?? [] { try visit(child,ancestors+[i],chain) }
        }
        for i in root.nodes { try visit(i,[],[]) }
        guard !out.isEmpty else { throw Issue.geometry }
        if paintAirliner,Set(dynamicMaps.values) != namedMaps || accents != ["Nacelle","Gold"] {
            throw AirframeLiveFinish.Issue.material
        }
        if inspectCirrus {
            guard !cirrusSurfaces.isEmpty,!github.isEmpty,!xDecal.isEmpty,
                  out.count+github.count+xDecal.count<=750_000 else {throw AirframeLiveFinish.Issue.geometry}
            cirrusInspection=CirrusInspectionPaint(paintSurfaces:cirrusSurfaces,
                decals:[.init(service:.github,vertices:github),.init(service:.x,vertices:xDecal)],
                rewrittenOccurrences:cirrusSpats)
        } else {cirrusInspection=nil}
        if cirrusAtlas != nil,Set(authoredSurfaces.values) != Set(CirrusFlightAtlas.Part.allCases) {
            throw AirframeLiveFinish.Issue.material
        }
        cirrusAtlasSurfaces=authoredSurfaces
        self.airlinerMaps=dynamicMaps
        let identity=try Transform(Document.Node(name:nil,extras:nil,mesh:nil,children:nil,translation:nil,rotation:nil,scale:nil,matrix:nil,skin:nil))
        var parsed=[Clip](),known=Set<String>(),totalKeys=0
        func clip(_ spec:Document.Animation,_ index:Int)throws -> Clip {
            let name=spec.name ?? "Clip "+String(index+1)
            guard !name.isEmpty,name.utf8.count<=128,(1...128).contains(spec.channels.count) else {throw Issue.limits}
            var tracks=[Clip.Track](),keys=Set<String>(),length=0.0
            for channel in spec.channels {
                guard let node=channel.target.node,visited.contains(node),
                      let initial=nodeTransforms[node],initial.basis==nil,
                      let path=Clip.Track.Path(rawValue:channel.target.path),
                      keys.insert(String(node)+":"+path.rawValue).inserted else {throw Issue.geometry}
                let sampler=try at(spec.samplers,channel.sampler)
                let mode=sampler.interpolation ?? "LINEAR"
                guard mode=="LINEAR" || mode=="STEP" else {throw Issue.geometry}
                let n=path == .rotation ? 4 : 3
                let times=try access(sampler.input,type:"SCALAR",dimensions:1,kinds:[5126])
                let values=try access(sampler.output,type:"VEC"+String(n),dimensions:n,kinds:[5126])
                guard times.count==values.count,totalKeys+times.count<=65_536,
                      path != .scale || [initial.scale.x,initial.scale.y,initial.scale.z].allSatisfy({$0>0})
                else {throw Issue.limits}
                func scalar(_ slice:Slice,_ row:Int,_ col:Int=0)->Double {
                    Double(Float(bitPattern:word(slice.start+row*slice.stride+col*4)))
                }
                let t=(0..<times.count).map {scalar(times,$0)}
                guard (0...3600).contains(t[0]),(0...3600).contains(t[t.count-1]),
                      zip(t,t.dropFirst()).allSatisfy({$0<$1}) else {throw Issue.geometry}
                var vs=[SIMD4<Double>]()
                for i in 0..<values.count {
                    var v=SIMD4(scalar(values,i),scalar(values,i,1),scalar(values,i,2),n==4 ? scalar(values,i,3) : 0)
                    guard [v.x,v.y,v.z,v.w].allSatisfy({$0.isFinite && abs($0)<100_000}) else {throw Issue.geometry}
                    if path == .scale {
                        guard [v.x,v.y,v.z].allSatisfy({$0>1e-6}) else {throw Issue.geometry}
                    } else if path == .rotation {
                        let q=v*v, magnitude=sqrt(q.x+q.y+q.z+q.w)
                        guard abs(magnitude-1)<0.001 else {throw Issue.geometry}
                        v/=magnitude
                    }
                    vs.append(v)
                }
                totalKeys+=times.count
                length=max(length,t[t.count-1])
                tracks.append(.init(node:node,path:path,step:mode=="STEP",times:t,values:vs))
            }
            return Clip(name:name,duration:length,tracks:tracks)
        }
        // Invalid/unimplemented optional clips do not prevent static use.
        if let specs=d.animations,specs.count<=32 {
            for (i,spec) in specs.enumerated() {
                let before=totalKeys
                if let c=try? clip(spec,i),known.insert(c.name).inserted {parsed.append(c)}
                else {totalKeys=before}
            }
        }
        let anchors=order.filter {d.nodes[$0].name=="Pilot_Eye_Anchor"}
        if anchors.count==1,let point=restWorld[anchors[0]]?.origin,
           [point.x,point.y,point.z].allSatisfy({$0.isFinite && abs($0)<500}) {pilotEye=point}
        else {pilotEye=nil}
        if optics {
            var shared=[Int:AirframeOptics.Lamp]()
            for surface in surfaces {if let material=surface.material {
                let prior=shared[material] ?? .none
                if surface.optics.lamp.rawValue>prior.rawValue {shared[material]=surface.optics.lamp}
            }}
            for i in surfaces.indices {
                if let id=surfaces[i].material,let lamp=shared[id] {
                    let old=surfaces[i].optics
                    surfaces[i].optics=AirframeOptics.Binding(prop:old.prop,lamp:lamp,emission:old.emission,
                        baseIntensity:old.baseIntensity,emissionMap:old.emissionMap,canopy:old.canopy,backlight:old.backlight,pfd:old.pfd,mfd:old.mfd,airbusReadout:old.airbusReadout,airbusPanes:old.airbusPanes)
                }
            }
        }
        vertices=out;self.paints=paints;self.surfaces=surfaces;appliedFinishAccents=finishAccents
        clips=parsed;restNodes=nodeTransforms.map {$0 ?? identity}
        self.restWorld=restWorld;self.parents=parents;nodeOrder=order
        nodeNames=d.nodes.map { $0.name }
        hinges=d.nodes.map { node in
            guard let h=node.extras?.hinge,h.count==3,h.allSatisfy({$0.isFinite && abs($0)<100_000}),
                  hypot(hypot(h[0],h[1]),h[2])>1e-9 else {return nil}
            return SIMD3(h[0],h[1],h[2])
        }
    }
}
