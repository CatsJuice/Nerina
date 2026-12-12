import AppKit
import MetalKit
import QuartzCore
import SwiftUI

// On-demand Metal layer. There is one clock per scene, including on multi-monitor setups.
final class AquariumView: NSView {
    private let metal = CAMetalLayer()
    weak var store: Store?
    private(set) var draws=0
    private var targets: FrameTargets?
    private var drag: (NSPoint, Double, Double)?
    var refresh: (() -> Void)?
    var size: (Int,Int) { (Int(metal.drawableSize.width), Int(metal.drawableSize.height)) }

    init(_ gpu: MTLDevice, store: Store? = nil) {
        self.store = store
        super.init(frame:NSRect(x:0,y:0,width:800,height:560))
        metal.device = gpu
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name:CGColorSpace.sRGB)
        metal.framebufferOnly = true
        metal.maximumDrawableCount = 2
        metal.contentsGravity = .resize
        metal.isOpaque = true
        metal.allowsNextDrawableTimeout = true
        layer=metal
        wantsLayer=true
    }
    required init?(coder:NSCoder) { fatalError() }
    override func setFrameSize(_ newSize:NSSize) {
        super.setFrameSize(newSize)
        refresh?()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); refresh?() }
    override func mouseDown(with event:NSEvent) {
        guard let s=store?.settings else { return }
        drag=(event.locationInWindow,s.yaw,s.pitch)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let (start, yaw, pitch)=drag, let store else { return }
        var s=store.settings
        s.yaw=min(45,max(-45,yaw-(event.locationInWindow.x-start.x)*0.08))
        s.pitch=min(23,max(-8,pitch-(event.locationInWindow.y-start.y)*0.068))
        store.settings=s
    }
    override func mouseUp(with event:NSEvent) { drag=nil }
    override func scrollWheel(with event:NSEvent) {
        guard let store else { return }
        let amount=event.scrollingDeltaY*(event.hasPreciseScrollingDeltas ? 0.002:0.05)
        store.settings.zoom=min(2.2,max(0.75,store.settings.zoom+amount))
    }
    override func magnify(with event:NSEvent) {
        guard let store else { return }
        store.settings.zoom=min(2.2,max(0.75,store.settings.zoom*(1+event.magnification)))
    }
    func releaseSurfaces() { targets=nil }

    func drawScene(_ renderer: Renderer,_ s:Settings, _ factor: Double) -> MTLCommandBuffer? {
        guard bounds.width>1, bounds.height>1 else { return nil }
        let cap=[1440.0,2304.0,3200.0,16384.0][s.quality]
        let scale=min(window?.backingScaleFactor ?? 1,cap/max(bounds.width,bounds.height))*factor
        let w=max(2,Int((bounds.width*scale).rounded()))
        let h=max(2,Int((bounds.height*scale).rounded()))
        if targets?.color.width != w || targets?.color.height != h || size != (w,h) {
            metal.drawableSize=CGSize(width:w,height:h)
            targets=FrameTargets(renderer.gpu,w,h)
        }
        guard let drawable=metal.nextDrawable(),let targets else { return nil }
        let cmd=renderer.encode(s,targets,drawable.texture)
        cmd.present(drawable)
        draws += 1
        return cmd
    }
}

private final class Desktop {
    let window: NSWindow
    let view: AquariumView
    init(_ screen:NSScreen,_ gpu:MTLDevice) {
        view=AquariumView(gpu)
        window=NSWindow(contentRect:screen.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        window.level=NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopWindow))+1)
        window.collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle]
        window.hasShadow=false
        window.isOpaque=true
        window.isReleasedWhenClosed=false
        window.ignoresMouseEvents=true
        window.animationBehavior = .none
        window.contentView=view
        window.setFrame(screen.frame,display:true)
        window.orderFrontRegardless()
    }
    deinit { window.orderOut(nil) }
}

final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store=Store()
    private var renderer: Renderer!
    private var status: NSStatusItem!
    private var studio:NSWindow!
    private var preview:AquariumView!
    private var desktops:[Desktop]=[]
    private var timer:Timer?
    private var displayLink:CADisplayLink?
    private weak var timingScreen:NSScreen?
    private var pausedItem:NSMenuItem!, wallItem:NSMenuItem!
    private var sleep=false, dirty=true
    private var last=0.0, measured=0.0, lastAdjustment=0.0
    private var frameCount=0, scheduledFPS=0
    private var averageMS=0.0, factor=1.0
    private let available=DispatchSemaphore(value:2)
    private var screensPending=false

    func applicationDidFinishLaunching(_ notification:Notification) {
        do { renderer=try Renderer(store.settings) }
        catch {
            let message=NSAlert(error:error)
            message.runModal(); NSApp.terminate(nil); return
        }
        NSApp.appearance=NSAppearance(named:.darkAqua)
        setupMenu()
        preview=AquariumView(renderer.gpu,store:store)
        let root=NSHostingView(rootView:Studio(store:store,preview:preview))
        studio=NSWindow(contentRect:NSRect(x:0,y:0,width:1140,height:710),
                        styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        studio.title="Nerina"
        studio.titlebarAppearsTransparent=true
        studio.titleVisibility = .hidden
        studio.backgroundColor=NSColor(white:0.07,alpha:1)
        studio.contentView=root
        studio.contentMinSize=NSSize(width:940,height:600)
        studio.setContentSize(NSSize(width:1140,height:710))
        studio.isReleasedWhenClosed=false
        studio.center()
        studio.setFrameAutosaveName("Nerina.Studio")
        studio.delegate=self
        preview.refresh={ [weak self] in self?.dirty=true }
        store.changed={ [weak self] old in self?.onChange(old) }
        store.takePhoto={ [weak self] url in
            guard let self else { return }
            let aspect=self.preview.bounds.width/max(1,self.preview.bounds.height)
            let h=Int(3840 / max(1.0,aspect))
            try self.renderer.renderPhoto(self.store.settings,width:Int(Double(h)*aspect),height:h,url:url)
        }
        let workspace=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self,selector:#selector(suspendDrawing),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self,selector:#selector(resumeDrawing),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(screenLayoutChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(visibilityChanged),name:NSWindow.didChangeOcclusionStateNotification,object:nil)
        rebuildScreens()
        openStudio()
        schedule(30)
        if CommandLine.arguments.contains("--smoke-test") { integrationCheck() }
    }
    // Exercise the real window layers without persisting any test settings.
    private func integrationCheck() {
        var failed=false
        func check(_ value:Bool,_ title:String) {
            print(value ? "PASS" : "FAIL",title)
            if !value { failed=true }
        }
        func after(_ t:Double,_ work:@escaping ()->Void) {
            DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:work)
        }
        var desktopFrames=0
        var frozen=0
        after(1.75) { [self] in
            print("Preview",store.stats,preview.draws,"draws")
            check(preview.draws>1 && averageMS>0,"Preview presented")
            store.settings.wallpaper=true
        }
        after(2.65) { [self] in
            check(!desktops.isEmpty && desktops.allSatisfy { $0.view.draws>0 && $0.window.ignoresMouseEvents }, "Desktop surfaces created")
            print("Monitor frame counts",desktops.map { $0.view.draws }, "occlusion",desktops.map { $0.window.occlusionState.rawValue })
            desktopFrames=desktops.first?.view.draws ?? 0
            studio.close()
        }
        after(3.65) { [self] in
            check((desktops.first?.view.draws ?? 0) > desktopFrames || desktops.first?.window.occlusionState.contains(.visible) == false,"Desktop lifecycle")
            openStudio()
            store.settings.paused=true
        }
        after(4.15) { [self] in frozen=preview.draws }
        after(4.85) { [self] in
            check(preview.draws==frozen,"Paused frame is static")
            store.settings.wallpaper=false
            check(desktops.isEmpty,"Wallpaper removed")
            store.preset(2)
            store.settings.zoom=1.4
        }
        after(5.55) { [self] in
            check(preview.draws>frozen,"Refresh while paused")
            frozen=preview.draws
            store.settings.paused=false
        }
        after(6.35) { [self] in
            check(preview.draws>frozen+2,"Resume")
            if failed { exit(2) }
            NSApp.terminate(nil)
        }
    }
    private func setupMenu() {
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"fish.fill",accessibilityDescription:"Nerina")
        status.button?.toolTip="Nerina"
        let menu=NSMenu()
        func item(_ title:String, _ action:Selector, _ key:String) -> NSMenuItem {
            let i=menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            i.target=self
            return i
        }
        _=item("打开水族箱…",#selector(openStudio),",")
        menu.addItem(.separator())
        wallItem=item("桌面壁纸",#selector(wallpaper),"")
        pausedItem=item("暂停游动",#selector(toggle),"")
        menu.addItem(.separator())
        _=item("退出 Nerina",#selector(quit),"q")
        status.menu=menu
        updateMenu()
        let main=NSMenu()
        let app=NSMenu()
        main.addItem(withTitle:"Nerina",action:nil,keyEquivalent:"").submenu=app
        app.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        app.addItem(withTitle:"退出 Nerina",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu=main
    }
    private func updateMenu() {
        wallItem.state=store.settings.wallpaper ? .on:.off
        pausedItem.title=store.settings.paused ? "继续游动":"暂停游动"
    }
    @objc private func toggle() { store.settings.paused.toggle() }
    @objc private func wallpaper() { store.settings.wallpaper.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func openStudio() {
        NSApp.activate(ignoringOtherApps:true)
        studio.makeKeyAndOrderFront(nil)
        dirty=true
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        openStudio(); return true
    }
    func windowWillClose(_ notification: Notification) { preview.releaseSurfaces() }
    @objc private func visibilityChanged() { dirty=true }
    @objc private func suspendDrawing() { sleep=true; stopClock() }
    @objc private func resumeDrawing() { sleep=false; dirty=true; last=0; schedule(30) }
    @objc private func screenLayoutChanged() {
        guard !screensPending else { return }
        screensPending=true
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [weak self] in
            self?.screensPending=false
            guard let self else { return }
            self.rebuildScreens()
            self.stopClock()
            if !self.sleep { self.schedule(self.store.settings.fps) }
        }
    }
    private func rebuildScreens() {
        desktops.removeAll()
        if store.settings.wallpaper {
            let screens=store.settings.allScreens ? NSScreen.screens:Array(NSScreen.screens.prefix(1))
            desktops=screens.map { Desktop($0,renderer.gpu) }
        }
        dirty=true
    }
    private func onChange(_ old: Settings) {
        let s=store.settings
        dirty=true
        if old.wallpaper != s.wallpaper || old.allScreens != s.allScreens { rebuildScreens() }
        if old.quality != s.quality || old.adaptive != s.adaptive { factor=1; averageMS=0 }
        if old.paused != s.paused || old.wallpaper != s.wallpaper { updateMenu() }
        if !sleep && scheduledFPS < 15 { schedule(s.fps) }
    }
    private func stopClock() {
        displayLink?.invalidate()
        displayLink=nil
        timer?.invalidate()
        timer=nil
        timingScreen=nil
        scheduledFPS=0
    }
    private func schedule(_ fps:Int) {
        let screen=studio.isVisible && studio.occlusionState.contains(.visible)
            ? studio.screen : desktops.first(where: { $0.window.occlusionState.contains(.visible) })?.window.screen
        guard scheduledFPS != fps || timingScreen !== screen else { return }
        stopClock()
        scheduledFPS=fps
        timingScreen=screen
        // Use presentation ticks when the panel can divide its native rate
        // evenly. Otherwise preserve the requested cap (e.g. 24 on 60 Hz).
        if fps>=15, let screen, screen.maximumFramesPerSecond>0, screen.maximumFramesPerSecond % fps == 0 {
            let link=screen.displayLink(target:self,selector:#selector(displayFrame(_:)))
            let hz=Float(fps)
            link.preferredFrameRateRange=CAFrameRateRange(minimum:hz,maximum:hz,preferred:hz)
            link.add(to:.main,forMode:.common)
            displayLink=link
        } else {
            let interval=1.0/Double(fps)
            let next=Timer(timeInterval:interval,repeats:true) { [weak self] _ in self?.tick(CACurrentMediaTime()) }
            next.tolerance=interval*(fps<10 ? 0.12:0.015)
            RunLoop.main.add(next,forMode:.common)
            timer=next
        }
    }
    @objc private func displayFrame(_ link:CADisplayLink) {
        guard link === displayLink else { return }
        // A system-selected cadence may exceed the requested range.
        if !dirty && link.timestamp-last < 0.83/Double(scheduledFPS) { return }
        tick(link.timestamp)
    }
    private func tick(_ now:Double) {
        let s=store.settings
        let thermal=ProcessInfo.processInfo.thermalState
        let saving=ProcessInfo.processInfo.isLowPowerModeEnabled
        let fps=min(s.fps,thermal == .critical ? 8:thermal == .serious || saving ? 15:60)
        var views = [AquariumView]()
        let studioVisible=studio.isVisible && studio.occlusionState.contains(.visible) && !studio.isMiniaturized
        if studioVisible { views.append(preview) }
        for d in desktops where dirty || d.window.occlusionState.contains(.visible) { views.append(d.view) }
        guard !sleep, !views.isEmpty, !s.paused || dirty else {
            last=0; frameCount=0; measured=now
            schedule(4)
            return
        }
        schedule(fps)
        guard available.wait(timeout:.now()) == .success else { return }
        let dt=(last==0 || s.paused) ? 0 : Float(max(0,min(0.10,now-last)))
        last=now
        dirty=false
        renderer.prepare(s,dt)
        let scale=s.adaptive ? min(factor, saving || thermal == .serious ? 0.76:1):1
        let commands=views.compactMap { $0.drawScene(renderer,s,scale) }
        guard let end=commands.last,let first=commands.first else {
            available.signal(); dirty=true; return
        }
        let gate=available
        end.addCompletedHandler { [weak self] buf in
            gate.signal()
            let ms=(buf.gpuEndTime-first.gpuStartTime)*1000
            DispatchQueue.main.async {
                guard let self, ms>0 else { return }
                self.averageMS = self.averageMS == 0 ? ms : self.averageMS*0.94+ms*0.06
            }
        }
        commands.forEach { $0.commit() }
        if now-lastAdjustment>1.5 && averageMS>0 && s.adaptive {
            let load=averageMS*Double(fps)/1000
            if load>0.45 { factor=max(0.55,factor-0.1) }
            else if load<0.22 { factor=min(1.0,factor+0.045) }
            lastAdjustment=now
        }
        if measured==0 { measured=now }
        frameCount+=1
        if now-measured>=1.0 {
            let dims=views[0].size
            if studioVisible {
                store.stats=String(format:"%.0f FPS   ·   GPU %.2f ms   ·   %d × %d",Double(frameCount)/(now-measured),averageMS,dims.0,dims.1)
            }
            frameCount=0; measured=now
        }
    }
}
