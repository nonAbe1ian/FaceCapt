import Foundation

/// Narrow exporter for the v4.0 subset used here. All arrays are created from
/// our art meshes. No input moc, editor template or pre-existing rig is needed.
private struct Sections {
    var chunks = [Data]()
    mutating func ints(_ a: [Int]) { chunks.append(a.map(Int32.init).withUnsafeBytes { Data($0) }) }
    mutating func floats(_ a: [Double]) { chunks.append(a.map(Float.init).withUnsafeBytes { Data($0) }) }
    mutating func constant(_ n: Int, _ x: Int) { ints(Array(repeating:x,count:n)) }
    mutating func ptr(_ n: Int) { chunks.append(Data(count:8*n)) }
    mutating func ids(_ names: [String]) {
        var data = Data()
        for name in names {
            let bytes = name.utf8
            precondition(bytes.count < 64)
            data.append(contentsOf:bytes)
            data.append(Data(count:64-bytes.count))
        }
        chunks.append(data)
    }
    mutating func vectors(_ vs: [V]) {
        chunks.append(vs.map { SIMD2<Float>($0) }.withUnsafeBytes { Data($0) })
    }
    func bytes() -> Data {
        precondition(chunks.count == 102)
        var file = Data(count:1984)
        file.replaceSubrange(0..<5, with:[77,79,67,51,3])
        for (i,section) in chunks.enumerated() {
            var start = UInt32(file.count).littleEndian
            let offset = 64+4*i
            withUnsafeBytes(of:&start) { file.replaceSubrange(offset..<offset+4,with:$0) }
            file.append(section)
            file.append(Data(count:(64-file.count%64)%64))
        }
        file.append(Data(count:64))
        return file
    }
}

private func offsets(_ counts: [Int]) -> [Int] {
    var n = 0
    return counts.map { value in
        let result = value == 0 ? 0 : n
        n += value
        return result
    }
}

extension Puppet {
    func export(to dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let a = Axis.allCases, g = Group.allCases
        let n = meshes.count, p = g.count, w = warps.count, d = w+1
        let wk = warps.map { $0.frames.count }
        let mk = meshes.map { $0.frames.count }
        let r = tilt.keys.count
        let wp = warps.flatMap { $0.frames }
        let mp = meshes.flatMap { $0.frames }
        let points = wp+mp
        let frames = points.flatMap { $0 }
        let pointOffsets = offsets(points.map { $0.count*2 })
        let idx = meshes.flatMap { $0.indices }
        let uv = meshes.flatMap { $0.uv }
        let masks = meshes.compactMap { $0.mask }
        let bands = meshes.map { $0.keys.axes } + [tilt.axes] + warps.map { $0.keys.axes } + [[]]
        let bandSizes = bands.map { $0.count }
        let tables = bands.flatMap { $0 }.map { a.firstIndex(of:$0)! }
        let stops = a.flatMap { $0.keys }
        let counts = [p,d,w,1,n,a.count,p,wp.count,r,mp.count,frames.count*2,tables.count,
                      bands.count,a.count,stops.count,2*uv.count,idx.count,masks.count,1,n,0,0,0]
        precondition(!masks.isEmpty && Set(tables).count == a.count)
        var s = Sections()
        s.ints(counts+Array(repeating:0,count:32-counts.count))
        s.floats([pixelsPerUnit,center.x+Double(marginX),center.y+Double(marginY),canvasWidth,canvasHeight,0])
        // Parts
        s.ptr(p); s.ids(g.map { $0.rawValue })
        s.constant(p,bands.count-1); s.ints(Array(0..<p)); s.constant(p,1)
        s.constant(p,1); s.constant(p,1); s.constant(p,-1)
        // Deformers, beginning with a single rotation at the neck.
        s.ptr(d); s.ids(["Tilt"] + warps.map { $0.id })
        s.ints(Array(n..<(n+d))); s.constant(d,1); s.constant(d,1)
        s.constant(d,-1); s.ints([-1]+warps.map { $0.parent })
        s.ints([1]+Array(repeating:0,count:w)); s.ints([0]+Array(0..<w))
        s.ints(Array((n+1)..<(n+d))); s.ints(offsets(wk)); s.ints(wk)
        s.ints(warps.map { ($0.grid.cols+1)*($0.grid.rows+1) })
        s.ints(warps.map { $0.grid.rows }); s.ints(warps.map { $0.grid.cols })
        s.ints([n]); s.ints([0]); s.ints([r]); s.floats([0])
        // Art meshes
        for _ in 0..<4 { s.ptr(n) }
        s.ids(meshes.map { $0.id }); s.ints(Array(0..<n))
        s.ints(offsets(mk)); s.ints(mk); s.constant(n,1); s.constant(n,1)
        s.ints(meshes.map { g.firstIndex(of:$0.group)! })
        s.ints(meshes.map { $0.parent }); s.ints(meshes.map { $0.patch.page })
        s.chunks.append(Data(repeating:4,count:n)) // double sided
        s.ints(meshes.map { $0.uv.count })
        s.ints(offsets(meshes.map { $0.uv.count*2 }))
        let indexCounts = meshes.map { $0.indices.count }
        s.ints(offsets(indexCounts)); s.ints(indexCounts)
        let maskCounts = meshes.map { $0.mask == nil ? 0 : 1 }
        s.ints(offsets(maskCounts)); s.ints(maskCounts)
        // Parameters and keys
        s.ptr(a.count); s.ids(a.map { $0.rawValue })
        s.floats(a.map { $0.range.upperBound }); s.floats(a.map { $0.range.lowerBound })
        s.floats(a.map { $0.rest }); s.constant(a.count,0); s.constant(a.count,2)
        s.ints(Array(a.indices)); s.constant(a.count,1)
        s.floats(Array(repeating:500,count:p))
        s.floats(Array(repeating:1,count:wp.count)); s.ints(Array(pointOffsets.prefix(wp.count)))
        s.floats(Array(repeating:1,count:r))
        s.floats(tilt.keys.map { -0.52 * $0[.roll] })
        s.floats(Array(repeating:(pivot.x-center.x)/pixelsPerUnit,count:r))
        s.floats(Array(repeating:(pivot.y-center.y)/pixelsPerUnit,count:r))
        s.floats(Array(repeating:1,count:r)); s.constant(r,0); s.constant(r,0)
        s.floats(meshes.flatMap { $0.opacity })
        s.floats(meshes.indices.flatMap { Array(repeating:Double(100+10*$0),count:mk[$0]) })
        s.ints(Array(pointOffsets.dropFirst(wp.count))); s.vectors(frames)
        s.ints(tables); s.ints(offsets(bandSizes)); s.ints(bandSizes)
        let keySizes = a.map { $0.keys.count }
        s.ints(offsets(keySizes)); s.ints(keySizes); s.floats(stops)
        s.vectors(uv); s.chunks.append(idx.withUnsafeBytes { Data($0) }); s.ints(masks)
        // Single draw group. Empty glue sections, then the quadrilateral warp flags.
        s.ints([0]); s.ints([n]); s.ints([n]); s.ints([100+10*n]); s.ints([100])
        s.constant(n,0); s.ints(Array(0..<n)); s.constant(n,-1)
        for _ in 0..<12 { s.chunks.append(Data()) }
        s.constant(w,1)
        try s.bytes().write(to:dir.appendingPathComponent("Denia.moc3"),options:.atomic)
        print("Denia.moc3 · \(a.count) parameters, \(n) meshes, \(d) deformers, \(uv.count) vertices, \(idx.count/3) triangles, \(mp.count+wp.count+r) keys")
        try writeMetadata(to:dir)
    }

    private func writeMetadata(to dir: URL) throws {
        func save(_ name: String, _ object: [String:Any]) throws {
            let data = try JSONSerialization.data(withJSONObject:object, options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
            try data.write(to:dir.appendingPathComponent(name),options:.atomic)
        }
        try writeDisplay(using:save)
        let groups: [[String:Any]] = [
            ["Target":"Parameter", "Name":"EyeBlink", "Ids":[Axis.eyeL.rawValue,Axis.eyeR.rawValue]],
            ["Target":"Parameter","Name":"LipSync","Ids":[Axis.open.rawValue]]
        ]
        // Export the same native controls for hosts that read exp3. Use
        // multiplicative lids and leave mouth-opening to lip sync.
        try FileManager.default.createDirectory(at:dir.appendingPathComponent("expressions"),withIntermediateDirectories:true)
        var expressions=[[String:String]]()
        for mood in Mood.allCases.dropFirst() {
            let p=mood.apply(to:Pose(),live:true)
            let list:[[String:Any]]=Mood.channels.compactMap { axis in
                guard axis != .open,abs(p[axis]-axis.rest)>0.00001 else {return nil}
                let multiply=axis == .eyeL || axis == .eyeR
                return ["Id":axis.rawValue,"Value":p[axis],"Blend":multiply ? "Multiply":"Add"]
            }
            let path="expressions/"+String(describing:mood)+".exp3.json"
            try save(path,["Type":"Live2D Expression","FadeInTime":0.245,"FadeOutTime":0.245,"Parameters":list])
            expressions.append(["Name":mood.title,"File":path])
        }
        let files: [String:Any] = ["Moc":"Denia.moc3","Textures":(0...meshes.map(\.patch.page).max()!).map { "Denia.2048/texture_0\($0).png" },
                                   "DisplayInfo":"Denia.cdi3.json","Physics":"Denia.physics3.json","Expressions":expressions]
        try save("Denia.model3.json",["Version":3,"Groups":groups,"FileReferences":files,"HitAreas":[]])
        try writeDynamics(using:save)
    }
}
