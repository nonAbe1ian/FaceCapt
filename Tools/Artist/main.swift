import Foundation

let dir=URL(fileURLWithPath:"Model/Denia")
let puppet=Puppet()
makeRig(puppet)
let art=Art()
cutFace(art)
art.separateLayers()
art.extendPortrait()
art.cutArms()
let arguments=CommandLine.arguments
if let idx=arguments.firstIndex(of:"--edits") {
    guard idx+1<arguments.count else {throw CocoaError(.fileReadNoSuchFile)}
    try puppet.applyEdits(art,directory:URL(fileURLWithPath:arguments[idx+1]))
}
if let idx=arguments.firstIndex(of:"--layers") {
    let custom=idx+1<arguments.count && !arguments[idx+1].hasPrefix("--")
    try puppet.layerArchive(art,at:URL(fileURLWithPath:custom ? arguments[idx+1]:"Editable"))
}
let texture=try puppet.compact(art)
let url=dir.appendingPathComponent("Denia.2048/texture_00.png")
try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
try puppet.export(to:dir)
for (i,page) in texture.enumerated() {
    try savePNG(page.makeImage()!,to:dir.appendingPathComponent("Denia.2048/texture_0\(i).png"))
}

