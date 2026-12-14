import AVFoundation
import Foundation
import QuartzCore

/// Owned by VideoAnalysis.samples. A second serial queue admits a single
/// read-only capture buffer. No backlog and no camera images in callbacks.
final class HandLane {
    private let owner:DispatchQueue
    private let queue=DispatchQueue(label:"local.facecapt.signs",qos:.userInitiated,autoreleaseFrequency:.workItem)
    private let interval,trackingInterval:Double
    private var solver=HandSolver()
    private var binding:HandBinding?
    private var epoch=0
    private var busy=false
    private var due=0.0
    private var mirror:Bool
    private var enabled:Bool
    private var previousSide=true
    private(set) var feedback:HandDiagnostics
    private var completed:UInt64=0
    private var received=0.0
    // Accessed only on 'queue'. Released when switching back to face-only.
    private var worker:HandTracker?
    private struct ReadOnly:@unchecked Sendable {let image:CVPixelBuffer}

    init(_ owner:DispatchQueue,rate:Rate,mirror:Bool,enabled:Bool) {
        self.owner=owner
        interval=1.0/Double(rate == .economy ? 5:(rate == .balanced ? 8:10))
        trackingInterval=1.0/Double(rate == .economy ? 10:(rate == .balanced ? 15:20))
        self.enabled=enabled;self.mirror=mirror
        feedback=HandDiagnostics(state:enabled ? .loading:.off)
    }
    func setInput(_ value:Bool,binding:HandBinding?) {
        dispatchPrecondition(condition:.onQueue(owner))
        if self.binding != binding {
            // A delayed result from the previous mode must never establish
            // the new arm's horizontal reference point.
            epoch &+= 1;due=0
            self.binding=binding
        }
        configure(enabled:value)
        solver.bind(binding)
    }
    func configure(enabled:Bool?=nil,mirror:Bool?=nil) {
        dispatchPrecondition(condition:.onQueue(owner))
        let on=enabled ?? self.enabled,m=mirror ?? self.mirror
        guard on != self.enabled || m != self.mirror else {return}
        self.enabled=on;self.mirror=m;epoch &+= 1
        due=0;solver=HandSolver(binding:binding);previousSide=true;received=0
        feedback=HandDiagnostics(state:on ? .loading:.off)
        if !on {queue.async { [weak self] in self?.worker=nil }}
    }
    func submit(_ frame:CVPixelBuffer,now:Double) {
        dispatchPrecondition(condition:.onQueue(owner))
        guard enabled && !busy && now>=due-0.006 else {return}
        let delta=feedback.state == .detected ? trackingInterval:interval
        due=(now-due>delta ? now:due)+delta
        busy=true
        let buffer=ReadOnly(image:frame)
        let stamp=epoch,flip=mirror,right=previousSide
        queue.async { [weak self] in
            guard let self else {return}
            let detector=self.worker ?? HandTracker()
            self.worker=detector
            let hands:[HandFrame]
            let errorCode:Int?
            do {
                let found=try detector.analyze(buffer.image)
                hands=flip ? found.map { $0.reflected() }:found
                errorCode=nil
            } catch {
                hands=[];errorCode=(error as NSError).code
                self.worker=nil
            }
            let result=HandSolver.read(hands,wasRight:right)
            let end=CACurrentMediaTime()
            self.owner.async { [weak self] in
                guard let self else {return}
                self.busy=false
                guard self.enabled,self.epoch==stamp else {return}
                self.completed &+= 1;self.received=end
                let state:HandDiagnostics.State=errorCode != nil ? .failure:(hands.isEmpty ? .looking:.detected)
                self.feedback=HandDiagnostics(state:state,traces:hands,errorCode:errorCode,
                        latencyMS:(end-now)*1000,sequence:self.completed)
                guard end-now<0.36 else {return}
                if (result.a == .zero) != (result.b == .zero) {self.previousSide=result.a != .zero}
                self.solver.observe(result,now:now)
            }
        }
    }
    func apply(_ pose:inout Pose,now:Double) {
        dispatchPrecondition(condition:.onQueue(owner))
        if enabled {
            if feedback.state == .detected && now-received>0.42 {
                feedback=HandDiagnostics(state:.looking,sequence:completed)
            }
            solver.apply(&pose,now:now)
        }
    }
}
