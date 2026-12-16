#if canImport(FaceCaptKit)
import FaceCaptKit
#endif
import AppKit
import AVFoundation
import QuartzCore

final class Scene: NSObject, NSWindowDelegate, NSMenuItemValidation {
    let window:NSWindow
    let workspace:Workspace
    let resources:URL
    private var panel: Inspector { workspace.controls }
    private var modelURL:URL?
    private var camera:Camera?
    private var animation:Timer?
    private var switchTimer:Timer?
    private var moodTimer:Timer?
    private var companionTimer:Timer?
    private var companionEpoch=0.0
    private var blend=ArmMotion()
    private var blendStart=0.0,blendTime=0.0
    private var handTransition:Pose?
    private var poses=[Pose]()
    private var demoFrame=0
    private var demoStart:Double=0
    private var observers=[NSObjectProtocol]()
    private var lastMeters=0.0
    private var lastRender:Pose?
    private var lastInput:Pose?
    private(set) var output:MeetingOutput?

    init(resources:URL) throws {
        self.resources=resources
        let renderer=try MetalRenderer(directory:resources.appendingPathComponent("Denia"))
        workspace=Workspace(renderer:renderer)
        workspace.moods.previewFile=resources.appendingPathComponent("MoodStrip.png")
        let area=NSScreen.main?.visibleFrame ?? CGRect(x:0,y:0,width:1200,height:800)
        let height=min(780,max(650,min(area.height-32,area.height*0.914)))
        let width=min(max(882,round(height*1.405)),area.width-26)
        window=NSWindow(contentRect:CGRect(x:0,y:0,width:width,height:floor(height)),
                        styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                        backing:.buffered,defer:false)
        super.init()
        window.delegate=self; window.title="FaceCapt · 达妮娅"
        window.minSize=CGSize(width:875,height:650)
        window.isReleasedWhenClosed=false
        window.titlebarAppearsTransparent=true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground=true
        window.contentView=workspace
        window.backgroundColor=InkColor.paper
        window.center()

        panel.primary.onPress={ [weak self] in self?.toggleCapture() }
        panel.demo.onPress={ [weak self] in self?.toggleDemo() }
        panel.mirror.onPress={ [weak self] in self?.toggleMirror() }
        panel.picker.onPress={ [weak self] in self?.chooseDevice() }
        panel.calibrate.onPress={ [weak self] in self?.calibrate() }
        panel.settings.onPress={
            if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                NSWorkspace.shared.open(url)
            }
        }
        panel.selectRate={ [weak self] rate in self?.setRate(rate) }
        workspace.transport.previous.onPress={ [weak self] in self?.previousFrame() }
        workspace.transport.next.onPress={ [weak self] in self?.nextFrame() }
        workspace.transport.play.onPress={ [weak self] in self?.pauseDemo() }
        workspace.transport.seek={ [weak self] i in self?.seek(to:i) }
        workspace.isolationChanged={ [weak self] in self?.showDemoFrame(force:true) }
        workspace.output.onPress={ [weak self] in self?.showMeeting() }
        workspace.meeting.start.onPress={ [weak self] in self?.toggleOutput() }
        workspace.meeting.query={ [weak self] in self?.refreshOutput() }
        workspace.framingChanged={ [weak self] in self?.feedOutput() }
        workspace.moods.changed={ [weak self] animate in
            guard let self else {return}
            self.panel.mood=self.workspace.moods.motion.selected
            self.workspace.expression.mark(self.panel.mood != .natural)
            self.reapply(self.lastInput ?? Pose())
            guard animate else {return}
            self.moodTimer?.invalidate()
            let timer=Timer(timeInterval:1/30,repeats:true) { [weak self] tick in
                guard let self else {tick.invalidate();return}
                self.reapply(self.lastInput ?? Pose())
                if !self.workspace.moods.motion.changing(CACurrentMediaTime()) {
                    tick.invalidate();self.moodTimer=nil
                }
            }
            self.moodTimer=timer
            RunLoop.main.add(timer,forMode:.common)
        }
        workspace.gestures.changed={ [weak self] in
            guard let self else {return}
            let panel=self.workspace.gestures
            self.camera?.setHandsEnabled(panel.isAutomatic,binding:panel.binding)
            let wasStatic=self.panel.trace.overrideSign
            self.panel.trace.overrideSign=panel.isStatic
            // The live solver animates binding changes itself. Applying a
            // second preview timer here would cause a double dip.
            if self.camera != nil && !panel.isStatic && !wasStatic {return}
            var p=self.lastInput ?? Pose()
            if self.camera != nil {p.lowerHands();self.lastInput=p}
            self.transitionHands(p)
        }
        workspace.settings.changed={ [weak self] mix in
            guard let self else {return}
            self.workspace.motion.glyph=mix.enabled ? "slider.horizontal.3":"pause.circle"
            self.reapply(self.lastInput ?? Pose())
        }
        workspace.portrait.failure={ [weak self] _ in
            self?.stop()
            self?.panel.mode = .error(FaceError.renderer.localizedDescription)
        }
        let defaults=UserDefaults.standard
        workspace.moods.setSensitivity((defaults.object(forKey:"expressionSensitivity") as? Double) ?? 1)
        workspace.moods.sensitivityChanged={value in defaults.set(value,forKey:"expressionSensitivity")}
        panel.rate=Rate(rawValue:defaults.integer(forKey:"rate")) ?? .balanced
        panel.mirrored=(defaults.object(forKey:"mirror") as? Bool) ?? true
        workspace.models.onPress={ [weak self] in self?.showModels() }
        if let saved=defaults.string(forKey:"activeModel"), let url=library.first(where:{$0.deletingLastPathComponent().lastPathComponent==saved}) {
            do {try useModel(url)} catch {defaults.removeObject(forKey:"activeModel")}
        }
        updateLenses()
        for event in [AVCaptureDevice.wasConnectedNotification,AVCaptureDevice.wasDisconnectedNotification] {
            let token=NotificationCenter.default.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in
                self?.updateLenses()
            }
            observers.append(token)
        }
    }

    deinit {
        animation?.invalidate();switchTimer?.invalidate();moodTimer?.invalidate();companionTimer?.invalidate()
        camera?.stop()
        output?.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func show() { window.makeKeyAndOrderFront(nil) }
    func windowWillMiniaturize(_ notification:Notification) { stop() }
    func windowWillClose(_ notification:Notification) { stop() }

    private func updateLenses() {
        let previous=panel.selectedLens
        let list=Lens.devices()
        let virtual=list.contains { $0.id.uppercased()==MeetingOutput.deviceID || $0.name==MeetingOutput.name }
        panel.cameras=list.filter { $0.id.uppercased() != MeetingOutput.deviceID && $0.name != MeetingOutput.name }
        if output != nil && !virtual {stopOutput(MeetingError.disconnected)}
        else {workspace.meeting.update(active:output != nil,available:virtual,error:nil)}
        let current=panel.cameras.first { $0.id==previous?.id }
        if camera != nil && current==nil {
            stop()
            panel.mode = .error(TrackingError.disconnected.localizedDescription)
        }
        panel.selectedLens=current ?? panel.cameras.first
    }

    private func chooseDevice() {
        updateLenses()
        let menu=NSMenu()
        if panel.cameras.isEmpty { menu.addItem(withTitle:"未发现摄像头",action:nil,keyEquivalent:"") }
        for lens in panel.cameras {
            let item=NSMenuItem(title:lens.name,action:#selector(selectDevice(_:)),keyEquivalent:"")
            item.representedObject=lens.id
            item.target=self
            let kind=lens.builtIn ? "laptopcomputer":"web.camera"
            item.image=NSImage(systemSymbolName:kind,accessibilityDescription:lens.builtIn ? "内置":"外接")
            item.state=panel.selectedLens?.id==lens.id ? .on:.off
            menu.addItem(item)
        }
        menu.minimumWidth=panel.picker.bounds.width
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:panel.picker.frame.height+3),in:panel.picker)
    }

    @objc private func selectDevice(_ menu:NSMenuItem) {
        guard let id=menu.representedObject as? String, let lens=panel.cameras.first(where:{$0.id==id}),
              id != panel.selectedLens?.id else {return}
        panel.selectedLens=lens
        if camera != nil { beginCapture() }
        else if case .error = panel.mode { panel.mode = .idle }
    }

    func setRate(_ rate:Rate) {
        guard rate != panel.rate else { return }
        panel.rate=rate
        UserDefaults.standard.set(rate.rawValue,forKey:"rate")
        if camera != nil { beginCapture() }
        else if panel.mode == .demo && animation != nil { startTimer() }
    }

    @objc func toggleMirror() {
        panel.mirrored.toggle()
        camera?.reflect(panel.mirrored)
        showDemoFrame(force:true)
        UserDefaults.standard.set(panel.mirrored,forKey:"mirror")
    }

    @objc func toggleDemo() {
        let start=panel.mode != .demo
        stopSource()
        guard start && !window.isMiniaturized else {return}
        poses=Demo.sequence()
        demoFrame=0
        panel.mode = .demo
        workspace.demoVisible=true
        startTimer()
    }

    func validateMenuItem(_ menuItem:NSMenuItem) -> Bool {
        if [#selector(pauseDemo),#selector(previousFrame),#selector(nextFrame)].contains(menuItem.action) {
            return panel.mode == .demo
        }
        return true
    }
    @objc func pauseDemo() {
        guard panel.mode == .demo else {return}
        if animation==nil {startTimer()} else {seek(to:demoFrame)}
    }
    @objc func previousFrame() {seek(to:demoFrame-1)}
    @objc func nextFrame() {seek(to:demoFrame+1)}

    func seek(to i:Int) {
        guard panel.mode == .demo else {return}
        animation?.invalidate(); animation=nil
        workspace.transport.running=false
        demoFrame=(i%Demo.frameCount+Demo.frameCount)%Demo.frameCount
        showDemoFrame(force:true)
    }
    private func showDemoFrame(force:Bool) {
        guard panel.mode == .demo && !poses.isEmpty else {return}
        let p=poses[demoFrame]
        workspace.transport.index=demoFrame
        if force {lastMeters=0; lastRender=nil}
        display(panel.mirrored ? p:p.reflected(),dots:[],fps:animation==nil ? 0:panel.rate.rawValue,ms:0)
    }
    private func startTimer() {
        animation?.invalidate()
        workspace.transport.running=true
        demoStart=CACurrentMediaTime()-Double(demoFrame)/Double(Demo.framesPerSecond)
        let step=1/Double(panel.rate.rawValue)
        let timer=Timer(timeInterval:step,repeats:true) { [weak self] _ in
            guard let self else {return}
            let elapsed=CACurrentMediaTime()-self.demoStart
            let index=Int((elapsed*Double(Demo.framesPerSecond)).rounded())%Demo.frameCount
            if self.demoFrame==index {return}
            self.demoFrame=index
            self.showDemoFrame(force:false)
        }
        timer.tolerance=step*0.065
        RunLoop.main.add(timer,forMode:.common)
        animation=timer
        showDemoFrame(force:true)
    }

    @objc func toggleCapture() {
        if camera != nil { stopSource() } else { beginCapture() }
    }
    @objc func calibrate() { if panel.mode == .tracking { camera?.calibrate() } }
    @objc func toggleSidebar() { workspace.isolated.toggle() }
    @objc func toggleZoom() { workspace.toggleZoom() }
    @objc func showMoods() {workspace.showMoods()}
    @objc func moodSelected(_ item:NSMenuItem) {
        if let m=Mood(rawValue:item.tag) {workspace.moods.choose(m)}
    }
    @objc func showHands() {workspace.showHands()}
    @objc func showPhysics() { workspace.showPhysics() }
    @objc func togglePhysics() { workspace.settings.toggle() }

    @objc func showMeeting() {
        refreshOutput()
        workspace.showMeeting()
    }
    private func refreshOutput(_ error:Error?=nil) {
        workspace.output.live=output != nil
        workspace.meeting.update(active:output != nil,available:MeetingOutput.isAvailable(),
                                 error:error?.localizedDescription)
    }
    private func feedOutput() {
        output?.update(workspace.portrait.pose,zoom:workspace.portrait.zoom)
    }
    private func stopOutput(_ error:Error?=nil) {
        output?.stop()
        output=nil
        refreshOutput(error)
    }
    @objc func toggleOutput() {
        if output != nil {stopOutput();return}
        do {
            let link=try MeetingOutput(renderer:workspace.portrait.engine,
                                       background:StageArt.meetingBackground())
            link.onFailure={ [weak self] error in self?.stopOutput(error) }
            output=link
            refreshOutput()
            feedOutput()
        } catch {stopOutput(error)}
    }

    private func beginCapture() {
        // An idle expression preview should never mask the first camera
        // frame. Deliberate live overlays survive rate and device changes.
        if camera == nil && workspace.moods.motion.selected != .natural {workspace.moods.choose(.natural)}
        let selected=workspace.gestures.binding
        stopSource(preserveBinding:selected != nil)
        guard !window.isMiniaturized else {return}
        updateLenses()
        guard let lens=panel.selectedLens else {
            panel.mode = .error(TrackingError.disconnected.localizedDescription)
            workspace.isolated=false
            return
        }
        panel.mode = .loading
        let cam=Camera(lens:lens,rate:panel.rate,mirror:panel.mirrored,hands:workspace.gestures.isAutomatic) { [weak self] event in
            self?.receive(event)
        }
        camera=cam
        workspace.gestures.live=true
        if let selected {cam.setHandsEnabled(true,binding:selected)}
        cam.start()
    }

    private func receive(_ event:StreamEvent) {
        switch event {
        case .permission: panel.mode = .permission
        case .loading: panel.mode = .loading
        case .running:
            if panel.mode == .loading || panel.mode == .permission { panel.mode = .searching }
        case .frame(let packet):
            if packet.hands.sequence != panel.trace.hands.sequence || packet.hands.state != panel.trace.hands.state {
                panel.trace.hands=packet.hands
                workspace.gestures.diagnostic=packet.hands
            }
            let status:Activity=packet.skeleton.isEmpty ? .searching:(packet.calibrating ? .calibrating:.tracking)
            if status != panel.mode { panel.mode=status; lastMeters=0 }
            display(packet.pose,dots:packet.skeleton,fps:packet.fps,ms:packet.inferenceMS)
        case .failure(let error):
            stop(); workspace.isolated=false
            panel.mode = .error(error.localizedDescription)
            updateLenses()
        @unknown default:
            stop()
        }
    }

    private func transitionHands(_ raw:Pose) {
        switchTimer?.invalidate()
        blend=ArmMotion(from:workspace.portrait.pose)
        blendStart=CACurrentMediaTime();blendTime=blendStart
        handTransition=workspace.portrait.pose
        let timer=Timer(timeInterval:1/30,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            let now=CACurrentMediaTime()
            let input=self.lastInput ?? raw
            var target=self.workspace.gestures.apply(input,live:self.camera != nil)
            if now-self.blendStart>=0.86 {
                timer.invalidate();self.switchTimer=nil;self.handTransition=nil
            } else {
                self.blend.apply(&target,dt:now-self.blendTime,matchHeight:true)
                self.blendTime=now
                self.handTransition=target
            }
            self.reapply(input)
        }
        switchTimer=timer
        RunLoop.main.add(timer,forMode:.common)
    }
    private func inputPose(_ raw:Pose) -> Pose {
        panel.mode == .tracking ? raw.adjustingExpressionSensitivity(workspace.moods.sensitivity):raw
    }
    private func configureCompanion() {
        companionTimer?.invalidate();companionTimer=nil
        companionEpoch=CACurrentMediaTime()
        guard workspace.portrait.engine.companionRestOpening != nil else {return}
        let timer=Timer(timeInterval:1.0/24,repeats:true) { [weak self] tick in
            guard let self else {tick.invalidate();return}
            guard self.camera==nil,self.panel.mode == .idle,self.moodTimer==nil,
                  self.switchTimer==nil,!self.window.isMiniaturized,
                  self.output != nil || self.window.occlusionState.contains(.visible) else {return}
            self.reapply(Pose())
        }
        timer.tolerance=0.002
        companionTimer=timer
        RunLoop.main.add(timer,forMode:.common)
    }
    private func outputPose(_ raw:Pose) -> Pose {
        var base=inputPose(raw)
        if let open=workspace.portrait.engine.companionRestOpening {
            let time=max(0,CACurrentMediaTime()-companionEpoch)
            if camera==nil && panel.mode == .idle {
                base=Pose.companionStandby(seconds:time,restOpening:open)
            } else {
                // A paused demo must remain frame-exact, including the pet.
                base.companionTime=panel.mode == .demo ? Double(demoFrame)/Double(Demo.framesPerSecond):time
            }
        }
        var p=workspace.gestures.apply(workspace.settings.mix.apply(to:base),live:camera != nil)
        if let t=handTransition {for a in Axis.hands {p[a]=t[a]}}
        return workspace.moods.motion.apply(to:p,now:CACurrentMediaTime(),live:camera != nil)
    }
    private func reapply(_ raw:Pose) {render(outputPose(raw))}
    private func render(_ pose:Pose) {
        workspace.gestures.show(pose)
        workspace.hands.update(pose)
        workspace.portrait.pose=pose
        lastRender=pose
        feedOutput()
    }
    private func display(_ raw:Pose,dots:[SIMD2<Float>],fps:Int,ms:Double) {
        lastInput=raw
        let pose=outputPose(raw)
        let shouldDraw:Bool
        if let prev=lastRender {
            let vertical=abs(pose.bodyLift-prev.bodyLift)>0.002 || abs(pose.hairBounce-prev.hairBounce)>0.002
            shouldDraw=vertical || pose.companionTime != prev.companionTime || Axis.allCases.contains { a in
                let tolerance:Double
                switch a {
                case .yaw,.pitch,.roll: tolerance=0.045
                default: tolerance=0.002
                }
                return abs(pose[a]-prev[a])>tolerance
            }
        } else {shouldDraw=true}
        if shouldDraw {render(pose)}
        let t=CACurrentMediaTime()
        if !workspace.isolated && t-lastMeters>0.062 {
            // The meters describe the tracked input, even with a manual
            // expression layered on top of the outgoing character.
            panel.update(pose:camera == nil ? pose:inputPose(raw),dots:dots,fps:fps,ms:ms)
            lastMeters=t
        }
    }

    @objc func stop() {
        if output != nil {stopOutput()}
        stopSource()
    }
    private func stopSource(preserveBinding:Bool=false) {
        camera?.stop(); camera=nil
        animation?.invalidate(); animation=nil
        poses.removeAll(keepingCapacity:false)
        workspace.demoVisible=false
        switchTimer?.invalidate();switchTimer=nil;handTransition=nil
        panel.trace.overrideSign=false;workspace.gestures.diagnostic=HandDiagnostics()
        workspace.gestures.live=false
        if !preserveBinding {workspace.gestures.clear()}
        panel.mode = .idle
        if workspace.portrait.engine.companionRestOpening != nil {reapply(Pose())}
        else {render(workspace.moods.motion.apply(to:Pose(),now:CACurrentMediaTime()))}
        lastRender=nil; lastInput=nil; lastMeters=0
    }
}

extension Scene {
    private var modelDirectory:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("FaceCapt/Models",isDirectory:true)
    }
    private func manifests(_ folder:URL) -> [URL] {
        var list=[URL]()
        let keys:Set<URLResourceKey>=[.isSymbolicLinkKey,.isRegularFileKey]
        guard let e=FileManager.default.enumerator(at:folder,includingPropertiesForKeys:Array(keys),
          options:[.skipsHiddenFiles,.skipsPackageDescendants]) else {return []}
        for case let f as URL in e {
            if e.level>8 {e.skipDescendants();continue}
            guard f.lastPathComponent.lowercased().hasSuffix(".model3.json"),
                  let info=try? f.resourceValues(forKeys:keys),info.isRegularFile==true,info.isSymbolicLink != true else {continue}
            list.append(f)
            if list.count==100 {break}
        }
        return list.sorted{$0.path.localizedStandardCompare($1.path) == .orderedAscending}
    }
    private var library:[URL] {manifests(modelDirectory).filter {UUID(uuidString:$0.deletingLastPathComponent().lastPathComponent) != nil}}
    private func reportModelError(_ error:Error) {
        let alert=NSAlert()
        alert.messageText="无法载入模型，已保留当前角色"
        alert.informativeText=error.localizedDescription
        alert.beginSheetModal(for:window)
    }
    @objc func importModel() {
        let panel=NSOpenPanel()
        panel.title="导入 Live2D 模型"
        panel.message="请选择已解压、包含 .model3.json、.moc3 和 PNG 贴图的可信文件夹。只将这三类文件复制到本机。"
        panel.prompt="选择文件夹"
        panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.allowsMultipleSelection=false
        panel.beginSheetModal(for:window) { [weak self] response in
            guard response == .OK,let root=panel.url,let self else {return}
            let access=root.startAccessingSecurityScopedResource()
            defer {if access {root.stopAccessingSecurityScopedResource()}}
            do {
                let candidates=self.manifests(root)
                guard var chosen=candidates.first else {throw FaceError.malformed}
                if candidates.count>1 {
                    let picker=NSPopUpButton(frame:CGRect(x:0,y:0,width:340,height:28))
                    for item in candidates {picker.menu?.addItem(withTitle:String(item.path.dropFirst(root.path.count+1)),action:nil,keyEquivalent:"")}
                    picker.selectItem(at:0)
                    let alert=NSAlert()
                    alert.messageText="选择要导入的模型";alert.accessoryView=picker
                    alert.addButton(withTitle:"导入");alert.addButton(withTitle:"取消")
                    guard alert.runModal() == .alertFirstButtonReturn,candidates.indices.contains(picker.indexOfSelectedItem) else {return}
                    chosen=candidates[picker.indexOfSelectedItem]
                }
                try self.useModel(chosen,copy:true)
                if self.workspace.portrait.engine.mappedParameterCount==0 {
                    let alert=NSAlert()
                    alert.messageText="模型已导入，未找到标准面捕参数"
                    alert.informativeText="可以预览静态角色。请在制作工具中检查标准参数 ID 或 EyeBlink、LipSync 分组。"
                    alert.beginSheetModal(for:self.window)
                }
            } catch {self.reportModelError(error)}
        }
    }
    @objc func showModels() {
        let menu=NSMenu()
        func item(_ title:String, _ sel:Selector) -> NSMenuItem {
            let i=menu.addItem(withTitle:title,action:sel,keyEquivalent:""); i.target=self;return i
        }
        _=item("导入 Live2D 模型文件夹…",#selector(importModel))
        menu.addItem(.separator())
        item("达妮娅 · 内置",#selector(restoreModel)).state=modelURL==nil ? .on:.off
        for url in library {
            let i=item(String(url.lastPathComponent.dropLast(".model3.json".count)),#selector(pickModel(_:)))
            i.representedObject=url
            i.state=url==modelURL ? .on:.off
        }
        if modelURL != nil {
            menu.addItem(.separator())
            menu.addItem(withTitle:"已绑定 \(workspace.portrait.engine.mappedParameterCount) 个参数",action:nil,keyEquivalent:"")
            _=item("移除当前模型的本机副本…",#selector(removeModel))
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:38),in:workspace.models)
    }
    @objc private func pickModel(_ item:NSMenuItem) {
        guard let file=item.representedObject as? URL else {return}
        do {try useModel(file)} catch {reportModelError(error)}
    }
    @objc func restoreModel() {
        do {try useModel(nil)} catch {reportModelError(error)}
    }
    @objc private func removeModel() {
        guard let old=modelURL,library.contains(old) else {return}
        let alert=NSAlert();alert.messageText="移除 \(old.lastPathComponent) 的本机副本？"
        alert.informativeText="会恢复内置角色。导入时选择的原文件夹将保留。"
        alert.addButton(withTitle:"取消");alert.addButton(withTitle:"移除")
        guard alert.runModal() == .alertSecondButtonReturn else {return}
        do {
            try useModel(nil)
            try FileManager.default.removeItem(at:old.deletingLastPathComponent())
        } catch {reportModelError(error)}
    }

    func useModel(_ file:URL?,copy:Bool=false) throws {
        let candidate=try MetalRenderer(directory:file ?? resources.appendingPathComponent("Denia"))
        let local=try file.map {url in
            try copy ? ModelPackage(manifest:url).store(in:modelDirectory):url
        }
        let title=local.map{String($0.lastPathComponent.dropLast(".model3.json".count))}
        let restart=output != nil
        if restart {stopOutput()}
        let previousCompanion=workspace.portrait.engine.companionRestOpening != nil
        workspace.portrait.engine=candidate
        configureCompanion()
        if previousCompanion || candidate.companionRestOpening != nil {reapply(lastInput ?? Pose())}
        modelURL=local
        window.title="FaceCapt · "+(title ?? "达妮娅")
        workspace.portrait.setAccessibilityLabel((title ?? "达妮娅")+"，二维角色画面")
        workspace.signature.imported=title
        UserDefaults.standard.set(local?.deletingLastPathComponent().lastPathComponent,forKey:"activeModel")
        if restart {toggleOutput()}
    }
}
