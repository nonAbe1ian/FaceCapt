#if canImport(FaceCaptNative)
@_implementationOnly import FaceCaptNative
#endif
import Foundation
import CoreGraphics
import ImageIO

public enum FaceError: LocalizedError {
    case model, atlas, renderer, malformed
    public var errorDescription: String? {
        switch self {
        case .model: return "无法打开角色模型，请检查 Denia.moc3。"
        case .atlas: return "角色贴图缺失或损坏。"
        case .renderer: return "当前设备无法启动 Metal 绘制。"
        case .malformed: return "模型结构和此版本的面捕参数不匹配。"
        }
    }
}

private final class Storage {
    let address: UnsafeMutableRawPointer
    init(_ count: Int) {
        address = .allocate(byteCount:count,alignment:64)
    }
    deinit { address.deallocate() }
}

/// One private instance per rendering thread. Only the bundled rig is loaded.
final class DeniaModel {
    struct Manifest: Decodable {
        struct Files: Decodable {
            let Moc: String
            let Textures: [String]
        }
        let FileReferences: Files
    }

    let handle: OpaquePointer
    private let mocStorage, modelStorage: Storage
    private let bindings: [Axis]
    let textureURLs: [URL]
    let pages:[Int]
    let count: Int
    let order: [Int]
    let names: [String]
    let masks: [Int?]
    let masking: Set<Int>
    let vertexCounts: [Int]
    let indexCounts: [Int]
    let vStarts: [Int]
    let iStarts: [Int]
    let totalVertices: Int
    let totalIndices: Int
    let width, height, ppu: Float

    init(at path: URL) throws {
        let data = try Data(contentsOf:path.appendingPathComponent("Denia.model3.json"))
        let files = try JSONDecoder().decode(Manifest.self, from:data).FileReferences
        guard (1...2).contains(files.Textures.count) else { throw FaceError.atlas }
        textureURLs = files.Textures.map { path.appendingPathComponent($0) }
        let raw = try Data(contentsOf:path.appendingPathComponent(files.Moc),options:.mappedIfSafe)
        guard (1984..<16_777_216).contains(raw.count) else { throw FaceError.model }
        let size = UInt32(raw.count)
        let storage = Storage(raw.count)
        raw.copyBytes(to:storage.address.assumingMemoryBound(to:UInt8.self),count:raw.count)
        guard csmHasMocConsistency(storage.address,size) == 1,
              let moc = csmReviveMocInPlace(storage.address,size) else { throw FaceError.model }
        let need = csmGetSizeofModel(moc)
        guard need>0,need<16_777_216 else { throw FaceError.model }
        let memory=Storage(Int(need))
        guard let model = csmInitializeModelInPlace(moc,memory.address,need) else { throw FaceError.model }
        handle=model; mocStorage=storage; modelStorage=memory
        var dims=csmVector2(), origin=csmVector2(), pixelScale: Float=0
        csmReadCanvasInfo(model,&dims,&origin,&pixelScale)
        width=dims.X; height=dims.Y; ppu=pixelScale
        guard width>0,height>0,ppu>0 else { throw FaceError.model }
        var mapping=[Axis]()
        for i in 0..<Int(csmGetParameterCount(model)) {
            guard let id=csmGetParameterIds(model)?[i], let axis=Axis(rawValue:String(cString:id)) else {
                throw FaceError.malformed
            }
            mapping.append(axis)
        }
        // Version 1 rigs lack the separate tip and pendant physics channels.
        let required:[Axis]=[.yaw,.pitch,.roll,.eyeL,.eyeR,.eyeX,.eyeY,.browL,.browR,
                             .open,.form,.purse,.blush,.fringe,.curl,.rear,.ribbon]
        guard Set(required).isSubset(of:Set(mapping)), Set(mapping).count==mapping.count else { throw FaceError.malformed }
        bindings=mapping
        csmUpdateModel(model)
        let number=Int(csmGetDrawableCount(model))
        guard number>0,number<500 else { throw FaceError.model }
        count=number
        let indices = 0..<number
        pages=indices.map { Int(csmGetDrawableTextureIndices(model)[$0]) }
        guard pages.allSatisfy(files.Textures.indices.contains) else {throw FaceError.atlas}
        order=indices.sorted { csmGetRenderOrders(model)[$0]<csmGetRenderOrders(model)[$1] }
        names=indices.map { String(cString:csmGetDrawableIds(model)[$0]!) }
        let ma: [Int?] = indices.map {
            (csmGetDrawableMaskCounts(model)[$0] == 0) ? nil : Int(csmGetDrawableMasks(model)[$0]!.pointee)
        }
        masks=ma
        masking=Set(ma.compactMap { $0 })
        let vc = indices.map { Int(csmGetDrawableVertexCounts(model)[$0]) }
        let ic = indices.map { Int(csmGetDrawableIndexCounts(model)[$0]) }
        vertexCounts=vc; indexCounts=ic
        var v=0,i=0
        vStarts=vc.map { n in defer { v+=n }; return v }
        iStarts=ic.map { n in defer { i+=n }; return i }
        totalVertices=v; totalIndices=i
        guard v<65536, masking.allSatisfy({ indices.contains($0) }) else { throw FaceError.malformed }
    }

    func update(_ pose: Pose) {
        let values=csmGetParameterValues(handle)!
        for (i,key) in bindings.enumerated() { values[i]=Float(pose[key]) }
        csmResetDrawableDynamicFlags(handle)
        csmUpdateModel(handle)
    }

    func texturePixels(_ page:Int=0) throws -> CGContext {
        guard textureURLs.indices.contains(page),let source=CGImageSourceCreateWithURL(textureURLs[page] as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil),
              image.width==2048, image.height==2048,
              let pixels=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,
                     bytesPerRow:image.width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,
                     bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue)
        else { throw FaceError.atlas }
        pixels.setBlendMode(.copy)
        pixels.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        return pixels
    }
}
