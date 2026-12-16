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
