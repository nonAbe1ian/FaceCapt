import AppKit
#if canImport(FaceCaptKit)
import FaceCaptKit
#endif

final class Application: NSObject, NSApplicationDelegate {
    var scene:Scene?
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {
            guard let resources=Bundle.main.resourceURL else { throw FaceError.model }
            let scene=try Scene(resources:resources)
            self.scene=scene
            menu(scene)
            scene.show()
            NSApp.activate()
            if CommandLine.arguments.contains("--demo") { scene.toggleDemo() }
        } catch {
            let alert=NSAlert(error:error)
            alert.messageText="FaceCapt 无法启动"
            alert.informativeText=error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationDidHide(_ notification:Notification) { scene?.stop() }
    func applicationWillTerminate(_ notification:Notification) { scene?.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool {true}

    func menu(_ scene:Scene) {
        let main=NSMenu()
        func group(_ caption:String) -> NSMenu {
            let item=NSMenuItem(title:caption,action:nil,keyEquivalent:"")
            let menu=NSMenu(title:caption)
            main.addItem(item); item.submenu=menu
            return menu
        }
        let app=group("FaceCapt")
        app.addItem(withTitle:"关于 FaceCapt",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator())
        app.addItem(withTitle:"隐藏 FaceCapt",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"退出 FaceCapt",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let controls=group("面捕")
        func action(_ title:String,_ selector:Selector,_ key:String) {
            let item=controls.addItem(withTitle:title,action:selector,keyEquivalent:key)
            item.target=scene
        }
        action("导入 Live2D 模型文件夹…",#selector(Scene.importModel),"o")
        action("切换角色…",#selector(Scene.showModels),"")
        action("恢复内置达妮娅",#selector(Scene.restoreModel),"")
        controls.addItem(.separator())
        action("启动或停止面捕",#selector(Scene.toggleCapture),"r")
        action("演示动作",#selector(Scene.toggleDemo),"d")
        action("重新校准",#selector(Scene.calibrate),"k")
        action("镜像",#selector(Scene.toggleMirror),"m")
        action("表情…",#selector(Scene.showMoods),"e")
        let expressions=group("表情")
        for mood in Mood.allCases {
            let item=expressions.addItem(withTitle:mood == .natural ? "取消预设并恢复跟随":mood.title,
                 action:#selector(Scene.moodSelected(_:)),keyEquivalent:String(mood.rawValue))
            item.target=scene;item.tag=mood.rawValue
        }
        action("手势与手臂…",#selector(Scene.showHands),"g")
        action("调节物理摆动",#selector(Scene.showPhysics),"p")
        action("开关全部物理摆动",#selector(Scene.togglePhysics),"i")
        controls.addItem(.separator())
        action("虚拟摄像头…",#selector(Scene.showMeeting),"v")
        controls.items.last?.keyEquivalentModifierMask=[.command,.shift]
        controls.addItem(.separator())
        action("切换近景",#selector(Scene.toggleZoom),"=")
        action("显示或收起面板",#selector(Scene.toggleSidebar),"\\")
        controls.addItem(.separator())
        for (label,selector,key) in [
            ("暂停或继续演示",#selector(Scene.pauseDemo)," "),
            ("上一帧",#selector(Scene.previousFrame),"\u{F702}"),
            ("下一帧",#selector(Scene.nextFrame),"\u{F703}")
        ] {
            let jump=controls.addItem(withTitle:label,action:selector,keyEquivalent:key)
            jump.keyEquivalentModifierMask=[]
            jump.target=scene
        }
        let window=group("窗口")
        window.addItem(withTitle:"最小化",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"")
        window.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.windowsMenu=window
        NSApp.mainMenu=main
    }
}

let app=NSApplication.shared
let controller=Application()
app.setActivationPolicy(.regular)
app.appearance=NSAppearance(named:.aqua)
app.delegate=controller
app.run()
