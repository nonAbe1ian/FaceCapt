import Foundation
import CoreML

let files = FileManager.default
for input in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath:input)
    let target = URL(fileURLWithPath:"Build").appendingPathComponent(url.deletingPathExtension().lastPathComponent+".mlmodelc")
    let model = try MLModel.compileModel(at:url)
    if files.fileExists(atPath:target.path) { try files.removeItem(at:target) }
    try files.moveItem(at:model,to:target)
    print(target.lastPathComponent)
}
