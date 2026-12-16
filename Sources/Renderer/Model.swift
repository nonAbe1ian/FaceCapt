#if canImport(FaceCaptNative)
@_implementationOnly import FaceCaptNative
#endif
import Foundation
import CoreGraphics
import ImageIO

public enum FaceError: LocalizedError {
    case model, atlas, renderer, malformed
    public var errorDescription:String? {
        switch self {
        case .model: return "找不到有效的 .moc3 文件，或模型版本不受支持。"
        case .atlas: return "模型贴图缺失、损坏或超出尺寸限制。请保留原文件夹结构。"
        case .renderer: return "当前设备无法启动 Metal 绘制。"
        case .malformed: return "请使用包含 .model3.json、.moc3 与 PNG 贴图的完整模型文件夹。"
        }
    }
}

/// Only resolve regular files below the selected manifest. Never load scripts,
/// motions, sounds or arbitrary referenced resources from a model directory.
public struct ModelPackage {
    struct Manifest:Decodable {
        struct Files:Decodable { let Moc:String; let Textures:[String] }
        struct Group:Decodable { let Name:String; let Ids:[String] }
        let FileReferences:Files
        let Groups:[Group]?
    }
    public let manifest:URL
    public var title:String { String(manifest.lastPathComponent.dropLast(".model3.json".count)) }
    let moc:URL, textures:[URL], groups:[Manifest.Group]
    static func file(_ url:URL, limit:Int) throws -> URL {
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,
              let n=info.fileSize,n>0,n<=limit else {throw FaceError.malformed}
        return url
    }
    public init(manifest url:URL) throws {
        guard url.lastPathComponent.lowercased().hasSuffix(".model3.json") else {throw FaceError.malformed}
        manifest=try Self.file(url,limit:2<<20)
        let json=try Data(contentsOf:manifest)
        guard let doc=try? JSONDecoder().decode(Manifest.self,from:json) else {throw FaceError.malformed}
        let root=url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        func resolve(_ name:String, suffix:String) throws -> URL {
            let path=name.replacingOccurrences(of:"\\",with:"/")
            let parts=path.split(separator:"/")
            guard path.utf8.count<1024,path.lowercased().hasSuffix(suffix),!path.hasPrefix("/"),
                  !path.contains(":"),!path.contains("\0"),!parts.contains("..") else {throw FaceError.malformed}
            var item=root
            for part in parts where part != "." {
                item.appendPathComponent(String(part))
                if try item.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == true {throw FaceError.malformed}
            }
            guard item.resolvingSymlinksInPath().path.hasPrefix(root.path+"/") else {throw FaceError.malformed}
            return try Self.file(item,limit:64<<20)
        }
        let ref=doc.FileReferences
        guard (1...16).contains(ref.Textures.count) else {throw FaceError.atlas}
        moc=try resolve(ref.Moc,suffix:".moc3")
        textures=try ref.Textures.map { try resolve($0,suffix:".png") }
        groups=doc.Groups ?? []
        var pixels=0
        for texture in textures {
            guard let src=CGImageSourceCreateWithURL(texture as CFURL,nil),
                  CGImageSourceGetType(src) as String? == "public.png",
                  let info=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any],
                  let w=info[kCGImagePropertyPixelWidth as String] as? Int,
                  let h=info[kCGImagePropertyPixelHeight as String] as? Int,
                  (1...8192).contains(w),(1...8192).contains(h) else {throw FaceError.atlas}
            pixels+=w*h
            guard pixels<=96<<20 else {throw FaceError.atlas}
        }
    }

    // Imported packages own their runtime files. A moved USB drive or a stale
    // folder permission therefore cannot break subsequent launches.
    public func store(in directory:URL) throws -> URL {
        let fm=FileManager.default, root=manifest.deletingLastPathComponent().resolvingSymlinksInPath()
        let target=directory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:target,withIntermediateDirectories:true)
        do {
            for u in Set([manifest,moc]+textures) {
                let src=u.resolvingSymlinksInPath()
                guard src.path.hasPrefix(root.path+"/") else {throw FaceError.malformed}
                let dst=target.appendingPathComponent(String(src.path.dropFirst(root.path.count+1)))
                try fm.createDirectory(at:dst.deletingLastPathComponent(),withIntermediateDirectories:true)
                try fm.copyItem(at:src,to:dst)
            }
            let local=target.appendingPathComponent(manifest.lastPathComponent)
            _=try ModelPackage(manifest:local)
            return local
        } catch {try? fm.removeItem(at:target); throw error}
    }
}

private final class Storage {
    let address:UnsafeMutableRawPointer
    init(_ count:Int) {address = .allocate(byteCount:count,alignment:64)}
    deinit {address.deallocate()}
}

private struct Binding {
    var mapped:Bool {axis != nil || mode=="hover" || mode=="starTail" || mode=="bodyLift" || mode=="hairBounce"}
    let axis:Axis?
    let low,high,rest:Float
    let mode:String
    init(_ id:String,_ index:Int,_ model:OpaquePointer,_ package:ModelPackage,_ builtin:Bool,_ hasCompanion:Bool) throws {
        low=csmGetParameterMinimumValues(model)[index]
        high=csmGetParameterMaximumValues(model)[index]
        rest=csmGetParameterDefaultValues(model)[index]
        guard low.isFinite,high.isFinite,rest.isFinite,low<=high else {throw FaceError.malformed}
        if builtin {axis=Axis(rawValue:id);mode="direct";return}
        let key=Axis.normalizedID(id)
        if hasCompanion && key=="parambreath" {axis=nil;mode="hover"}
        else if hasCompanion && key=="paramorbittail" {axis=nil;mode="starTail"}
        else if hasCompanion && key=="parambodylift" {axis=nil;mode="bodyLift"}
        else if hasCompanion && key=="paramhairbounce" {axis=nil;mode="hairBounce"}
        else if let rule=Axis.externalBindings[key] {axis=rule.0;mode=rule.1}
        else if let group=package.groups.first(where:{$0.Name=="EyeBlink" && $0.Ids.contains(id)}) {
            axis=group.Ids.count==1 ? .eyeL:(group.Ids.first==id ? .eyeL:.eyeR)
            mode=group.Ids.count==1 ? "both":"eye"
        } else if package.groups.contains(where:{$0.Name=="LipSync" && $0.Ids.contains(id)}) {
            axis = .open; mode="unit"
        } else { axis=nil; mode="" }
    }
    func value(_ pose:Pose) -> Float {
        guard let axis else {
            if mode=="bodyLift" || mode=="hairBounce" {
                let x=mode=="bodyLift" ? pose.bodyLift:pose.hairBounce
                if !x.isFinite {return rest}
                let u=Float(min(1,max(-1,x)))
                return rest+u*(u<0 ? rest-low:high-rest)
            }
            guard (mode=="hover" || mode=="starTail"),pose.companionTime.isFinite else {return rest}
            let phase=pose.companionTime.truncatingRemainder(dividingBy:8)*Double.pi/4
            let m:Double
            if mode=="hover" {m=0.5-0.5*cos(2*phase)}
            else {m=0.56*sin(3*phase)+0.25*sin(5*phase)}
            return rest + Float(m)*(m<0 ? rest-low:high-rest)
        }
        var x=Float(pose[axis])
        switch mode {
        case "direct": return min(high,max(low,x))
        case "both","eye":
            if mode=="both" {x=(x+Float(pose[.eyeR]))/2}
            let opened=rest>low ? rest:high
            return min(high,max(low,low+x*(opened-low)))
        case "unit":return low+min(1,max(0,x))*(high-low)
        case "smile":x=max(0,x)
        case "angle":x/=30
        case "body":x/=60
        case "mouth":x=Float(pose.cornerLift)
        default:break
        }
        return rest + min(1,max(-1,x))*(x<0 ? rest-low:high-rest)
    }
}

final class DeniaModel {
    let handle:OpaquePointer
    private let mocStorage, modelStorage:Storage
    private let bindings:[Binding]
    let textureURLs:[URL], pages:[Int], count:Int, names:[String]
    let clipGroups:[[Int]], flags:[Int], builtin:Bool
    var masks:[Int?] {clipGroups.map(\.first)}
    let masking:Set<Int>
    let vertexCounts:[Int], indexCounts:[Int], vStarts:[Int], iStarts:[Int]
    let totalVertices:Int, totalIndices:Int
    let width,height,ppu:Float
    let origin:SIMD2<Float>
    let mappedCount:Int
    let companionRestOpening:Double?
    let tracksBodyLift:Bool
    private(set) var order:[Int]

    convenience init(at path:URL) throws {
        let builtin = !path.lastPathComponent.lowercased().hasSuffix(".model3.json")
        try self.init(package:ModelPackage(manifest:builtin ? path.appendingPathComponent("Denia.model3.json"):path),builtin:builtin)
    }
    init(package:ModelPackage,builtin:Bool) throws {
        self.builtin=builtin
        textureURLs=package.textures
        let raw=try Data(contentsOf:package.moc)
        guard (1984...64<<20).contains(raw.count),raw.starts(with:[77,79,67,51]) else {throw FaceError.model}
        let size=UInt32(raw.count), storage=Storage(raw.count)
        raw.copyBytes(to:storage.address.assumingMemoryBound(to:UInt8.self),count:raw.count)
        guard csmHasMocConsistency(storage.address,size)==1,
              let moc=csmReviveMocInPlace(storage.address,size) else {throw FaceError.model}
        let need=csmGetSizeofModel(moc)
        guard need>0,need<=128<<20 else {throw FaceError.model}
        let memory=Storage(Int(need))
        guard let model=csmInitializeModelInPlace(moc,memory.address,need),
              csmGetOffscreenCount(model)==0 else {throw FaceError.model}
        handle=model; mocStorage=storage; modelStorage=memory
        var dims=csmVector2(), center=csmVector2(), pixelScale:Float=0
        csmReadCanvasInfo(model,&dims,&center,&pixelScale)
        width=dims.X; height=dims.Y; ppu=pixelScale;origin=SIMD2(center.X,center.Y)
        guard [width,height,ppu,center.X,center.Y].allSatisfy(\.isFinite),
              width>0,height>0,ppu>0 else {throw FaceError.model}
        let n=Int(csmGetParameterCount(model))
        guard (0...4096).contains(n) else {throw FaceError.malformed}
        let ids=try (0..<n).map{i -> String in
            guard let id=csmGetParameterIds(model)?[i] else {throw FaceError.malformed}
            return String(cString:id)
        }
        let keys=Set(ids.map(Axis.normalizedID))
        let hasCompanion = !builtin && keys.contains("paramorbittail") && keys.contains("parambreath")
        tracksBodyLift=hasCompanion && keys.contains("parambodylift")
        let mapping=try ids.enumerated().map{try Binding($0.element,$0.offset,model,package,builtin,hasCompanion)}
        bindings=mapping; mappedCount=mapping.filter{$0.mapped}.count
        if hasCompanion {
            let mouth=mapping.first{$0.axis == .open}
            companionRestOpening=mouth.map{Double(($0.rest-$0.low)/max(0.0001,$0.high-$0.low))} ?? 0
        } else {companionRestOpening=nil}
        csmUpdateModel(model)
        let number=Int(csmGetDrawableCount(model))
        guard (1...4096).contains(number),csmGetLastError(model)==0 else {throw FaceError.model}
        count=number
        let indices=0..<number
        pages=indices.map {Int(csmGetDrawableTextureIndices(model)[$0])}
        guard pages.allSatisfy(package.textures.indices.contains) else {throw FaceError.atlas}
        order=indices.sorted {csmGetRenderOrders(model)[$0]<csmGetRenderOrders(model)[$1]}
        names=indices.map {i in csmGetDrawableIds(model)[i].map{String(cString:$0)} ?? "Mesh\(i)"}
        flags=indices.map {Int(csmGetDrawableConstantFlags(model)[$0])}
        clipGroups=try indices.map {i in
            let k=Int(csmGetDrawableMaskCounts(model)[i])
            guard (0...64).contains(k) else {throw FaceError.malformed}
            if k==0 {return []}
            guard let p=csmGetDrawableMasks(model)[i] else {throw FaceError.malformed}
            return (0..<k).map{Int(p[$0])}
        }
        masking=Set(clipGroups.flatMap{$0})
        guard masking.allSatisfy(indices.contains) else {throw FaceError.malformed}
        let vc=indices.map{Int(csmGetDrawableVertexCounts(model)[$0])}
        let ic=indices.map{Int(csmGetDrawableIndexCounts(model)[$0])}
        vertexCounts=vc; indexCounts=ic
        guard vc.allSatisfy({(0...65535).contains($0)}),ic.allSatisfy({$0>=0 && $0%3==0}) else {throw FaceError.malformed}
        var v=0,i=0
        vStarts=vc.map {n in defer {v+=n};return v}
        iStarts=ic.map {n in defer {i+=n};return i}
        totalVertices=v; totalIndices=i
        guard (1...524288).contains(v),(3...3145728).contains(i) else {throw FaceError.malformed}
    }

    func update(_ pose:Pose) {
        if let values=csmGetParameterValues(handle) {
            for (i,b) in bindings.enumerated() {values[i]=b.value(pose)}
        }
        csmResetDrawableDynamicFlags(handle)
        csmUpdateModel(handle)
        if !builtin,let orders=csmGetRenderOrders(handle) {
            order.sort{orders[$0]<orders[$1]}
        }
    }

    func texturePixels(_ page:Int=0) throws -> CGContext {
        guard textureURLs.indices.contains(page),let source=CGImageSourceCreateWithURL(textureURLs[page] as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil),
              image.width<=8192,image.height<=8192,
              let pixels=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,
                     bytesPerRow:image.width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,
                     bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue)
        else {throw FaceError.atlas}
        pixels.setBlendMode(.copy)
        pixels.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        return pixels
    }
}
