import Foundation

private final class ResourceMarker:NSObject {}

public enum FaceCaptAssets {
    /// Models are loaded relative to the framework, independent of the host app.
    public static var directory:URL {
        let bundle=Bundle(for:ResourceMarker.self)
        return bundle.resourceURL ?? bundle.bundleURL
    }
}

public extension Camera {
    /// Retain the session while active. The callback is delivered on the main queue.
    convenience init(lens:Lens, rate:Rate = .balanced, mirror:Bool = true, hands:Bool=false, receive:@escaping (StreamEvent)->Void) {
        self.init(lens:lens,rate:rate,mirror:mirror,resources:FaceCaptAssets.directory,hands:hands,receive:receive)
    }
}

public extension Tracker {
    /// Create and use this on one worker queue. The caller owns the frame source.
    convenience init(full:Bool = true) throws {
        try self.init(directory:FaceCaptAssets.directory,full:full)
    }
}
