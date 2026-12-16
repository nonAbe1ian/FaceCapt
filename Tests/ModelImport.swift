import Foundation
import FaceCaptKit

@main enum ModelImport {
    static func main() throws {
        let fm=FileManager.default
        let temp=URL(fileURLWithPath:"Build").appendingPathComponent("ImportCheck-"+UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:temp)}
        func render(_ path:URL) throws {
            let renderer=try MetalRenderer(directory:path)
            let frame=try renderer.target(512,512)
            func pixels(_ pose:Pose) throws -> [UInt8] {
                let cmd=try renderer.render(pose,to:frame,framing:.upper(512,512))
                cmd.waitUntilCompleted()
                if let e=cmd.error {throw e}
                var data=[UInt8](repeating:0,count:512*512*4)
                data.withUnsafeMutableBytes{renderer.read(frame,into:$0.baseAddress!)}
                let visible=stride(from:3,to:data.count,by:4).filter{data[$0]>48}.count
                guard visible>100 else {throw FaceError.renderer}
                return data
            }
            var pose=Pose()
            let a=try pixels(pose)
            pose[.eyeL]=0;pose[.eyeR]=0;pose[.yaw]=25;pose[.open]=0.9
            let b=try pixels(pose)
            let changed=zip(a,b).filter{$0 != $1}.count
            print(path.lastPathComponent,renderer.layerNames.count,"meshes",renderer.mappedParameterCount,"bindings",changed,"changed channel values")
            if renderer.mappedParameterCount>0 {precondition(changed>50)}
            if renderer.layerNames.contains("CheekLockR") && renderer.layerNames.contains("OrbitEarL") {
                var y=Pose()
                y.bodyLift=1
                let high=try pixels(y)
                y.bodyLift = -1
                let low=try pixels(y)
                y.bodyLift=0
                y.hairBounce=1
                let lag=try pixels(y)
                let travel=zip(high,low).filter{$0 != $1}.count
                let trailing=zip(lag,a).filter{$0 != $1}.count
                print("Vertical travel and independent lag",travel,trailing)
                precondition(travel>10000 && trailing>2000)
                // Raise the shoulders while tilting and looking up and
                // down. Even the eartips must fit at both zoom settings.
                let wide=try renderer.target(1280,720)
                var bytes=[UInt8](repeating:0,count:1280*720*4)
                for z:Float in [1,1.39] {
                    var minGap=720
                    for k in 0..<128 {
                        var q=Pose()
                        q.bodyLift=1
                        q.companionTime=k&64==0 ? 0:2
                        q[.roll]=k&1==0 ? 30:-30
                        q[.yaw]=k&2==0 ? 30:-30
                        q[.pitch]=k&4==0 ? 27:-27
                        q[.antenna]=k&8==0 ? 1:-1
                        q[.antennaEnd]=k&16==0 ? 1:-1
                        q[.plume]=k&32==0 ? 1:-1
                        let cmd=try renderer.render(q,to:wide,framing:.upper(1280,720,zoom:z))
                        cmd.waitUntilCompleted()
                        if let e=cmd.error {throw e}
                        bytes.withUnsafeMutableBytes{renderer.read(wide,into:$0.baseAddress!)}
                        guard let i=stride(from:3,to:bytes.count,by:4).first(where:{bytes[$0]>46}) else {throw FaceError.renderer}
                        minGap=min(minGap,i/(4*1280))
                    }
                    print("720p minimum top clearance in 128 poses",minGap,"px at zoom",z)
                    precondition(minGap>=4)
                }
            }
        }
        let builtin=URL(fileURLWithPath:"Model/Denia")
        try render(builtin)
        for name in CommandLine.arguments.dropFirst() {
            let pack=try ModelPackage(manifest:URL(fileURLWithPath:name))
            let saved=try pack.store(in:temp)
            try render(saved)
        }
        try render(builtin)
        let bad=temp.appendingPathComponent("bad.model3.json")
        for name in ["../missing.moc3","https://example.com/remote.moc3","/abs/file.moc3","broken.moc3"] {
            let doc=["FileReferences":["Moc":name,"Textures":["missing.png"]] as [String:Any]]
            try JSONSerialization.data(withJSONObject:doc).write(to:bad)
            precondition((try? ModelPackage(manifest:bad)) == nil)
        }
        print("Render, local copy, restore and invalid manifest checks passed.")
    }
}
