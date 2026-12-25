import AppKit
import QuartzCore

// ================= 基本常量 =================
let kPetName = "毛毛"
// 走路素材（往左走 / 往右走）补充前，暂时关闭一切横向位移与自动散步
let kWalkEnabled = false
let kCanvasDesign = CGSize(width: 301, height: 320)   // 设计像素（2x）
let kDesignToPoint: CGFloat = 0.5

enum ClipID: String, CaseIterable {
    case lick = "舔爪子"
    case cute = "撒娇"
    case stretch = "伸懒腰"
    case hiss = "哈气"

    var fps: Double {
        switch self {
        case .lick: return 30
        case .cute: return 33
        case .stretch: return 36
        case .hiss: return 36
        }
    }
    var loops: Bool {
        switch self {
        case .lick, .cute: return true
        case .stretch, .hiss: return false
        }
    }
    var menuTitle: String {
        switch self {
        case .lick: return "舔爪子"
        case .cute: return "撒娇打滚"
        case .stretch: return "伸懒腰"
        case .hiss: return "哈气"
        }
    }
}

// ================= 帧存储 =================
final class FrameStore {
    private let root: URL
    private var cache = NSCache<NSString, NSImage>()
    private var counts: [String: Int] = [:]

    init(root: URL) {
        self.root = root
        cache.countLimit = 90
    }

    func count(_ clip: ClipID) -> Int {
        if let n = counts[clip.rawValue] { return n }
        let dir = root.appendingPathComponent(clip.rawValue)
        let n = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            .filter { $0.hasPrefix("f_") && $0.hasSuffix(".png") }.count
        counts[clip.rawValue] = n
        return n
    }

    func image(_ clip: ClipID, _ index: Int) -> NSImage? {
        let key = "\(clip.rawValue)/\(index)" as NSString
        if let img = cache.object(forKey: key) { return img }
        let url = root.appendingPathComponent(clip.rawValue)
            .appendingPathComponent(String(format: "f_%04d.png", index))
        guard let img = NSImage(contentsOf: url) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}

final class PetWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// ================= 视图 =================
final class PetView: NSView {
    weak var controller: PetController?
    var image: NSImage? { didSet { needsDisplay = true } }
    var mirrored: Bool = false {
        didSet { if oldValue != mirrored { needsDisplay = true } }
    }

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let img = image, img.size.height > 0, bounds.height > 0 else {
            NSColor.clear.setFill()
            dirtyRect.fill()
            return
        }
        let imgSize = img.size
        let scale = bounds.height / imgSize.height
        let w = imgSize.width * scale
        let dst = NSRect(x: (bounds.width - w) / 2, y: 0, width: w, height: bounds.height)
        let src = NSRect(origin: .zero, size: imgSize)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        if mirrored {
            ctx.translateBy(x: bounds.width, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        img.draw(in: dst, from: src, operation: .sourceOver, fraction: 1.0, respectFlipped: false,
                 hints: [.interpolation: NSImageInterpolation.high.rawValue])
        ctx.restoreGState()
    }

    override func mouseDown(with event: NSEvent) { controller?.leftMouseDown(event) }
    override func mouseDragged(with event: NSEvent) { controller?.leftMouseDragged(event) }
    override func mouseUp(with event: NSEvent) { controller?.leftMouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { controller?.rightMouseDown(event) }
}

// ================= 主控制器 =================
final class PetController: NSObject, NSMenuDelegate {
    let store: FrameStore
    var petWindow: PetWindow!
    var petView: PetView!
    var statusItem: NSStatusItem?

    var currentClip: ClipID = .lick
    var frameIndex = 0
    var oneShot = false
    var nextFrameTime: CFTimeInterval = 0
    var lastTick: CFTimeInterval = 0
    var walking = false
    var walkTargetX: CGFloat = 0
    var walkSpeed: CGFloat = 60
    var floorY: CGFloat = 0
    var sizeScale: CGFloat = 1.0
    var autoEnabled = true
    var dragging = false
    var dragStartMouse = NSPoint.zero
    var dragStartOrigin = NSPoint.zero
    var dragMoved = false
    var lastClickTime: CFTimeInterval = 0
    var rapidClicks = 0
    var tickTimer: Timer?
    var autoTimer: Timer?

    init(store: FrameStore) {
        self.store = store
        super.init()
    }

    // ---------- 启动 ----------
    func start() {
        let savedScale = UserDefaults.standard.object(forKey: "sizeScale") as? Double ?? 1.0
        sizeScale = CGFloat(savedScale)
        if UserDefaults.standard.object(forKey: "auto") != nil {
            autoEnabled = UserDefaults.standard.bool(forKey: "auto")
        }

        let w = kCanvasDesign.width * kDesignToPoint * sizeScale
        let h = kCanvasDesign.height * kDesignToPoint * sizeScale

        petWindow = PetWindow(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        petWindow.isOpaque = false
        petWindow.backgroundColor = .clear
        petWindow.hasShadow = false
        petWindow.isMovableByWindowBackground = false
        petWindow.acceptsMouseMovedEvents = false
        petWindow.isReleasedWhenClosed = false
        petWindow.hidesOnDeactivate = false
        petWindow.level = .floating
        petWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        petView = PetView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        petView.controller = self
        petView.wantsLayer = true
        petView.layer?.backgroundColor = NSColor.clear.cgColor
        petWindow.contentView = petView

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        floorY = vf.minY + 2
        petWindow.setFrameOrigin(NSPoint(x: vf.midX - w / 2, y: floorY))
        petWindow.orderFrontRegardless()

        setupStatusItem()
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)

        switchTo(.lick, oneShot: false)
        scheduleAutoBehavior()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.005
        RunLoop.main.add(t, forMode: .common)
        tickTimer = t
        lastTick = CACurrentMediaTime()

        if UserDefaults.standard.bool(forKey: "loginItem") {
            applyLoginItem(true, writeDefaults: false)
        }
        if ProcessInfo.processInfo.environment["MAOMAO_DEMO"] == "1" {
            demoSequence()
        }
    }

    func demoSequence() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            self?.play(.stretch, oneShot: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            self?.play(.hiss, oneShot: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            self?.play(.cute, oneShot: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 28) { [weak self] in
            self?.startWalk()
        }
    }

    func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let url = Bundle.main.url(forResource: "menu_icon", withExtension: "png"),
               let icon = NSImage(contentsOf: url) {
                icon.size = NSSize(width: 18, height: 18)
                button.image = icon
                button.imagePosition = .imageOnly
            } else {
                button.title = "🐱"
            }
        }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        populateMenu(menu)
    }

    // ---------- 菜单 ----------
    func populateMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false

        func add(_ title: String, _ action: Selector?, state: NSControl.StateValue = .off, rep: Any? = nil) {
            let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
            it.target = self
            it.state = state
            it.representedObject = rep
            menu.addItem(it)
        }

        add(petWindow.isVisible ? "隐藏毛毛" : "显示毛毛", #selector(toggleVisibility))
        menu.addItem(.separator())
        for c in ClipID.allCases {
            add(c.menuTitle, #selector(menuPlay(_:)), rep: c.rawValue)
        }
        menu.addItem(.separator())
        if kWalkEnabled { add(walking ? "停下来" : "去散步", #selector(menuWalk)) }
        add("自动活动", #selector(toggleAuto), state: autoEnabled ? .on : .off)
        menu.addItem(.separator())

        let sizeMenu = NSMenu()
        sizeMenu.autoenablesItems = false
        for (title, s) in [("小", 0.8), ("中", 1.0), ("大", 1.25)] {
            let it = NSMenuItem(title: title, action: #selector(menuSize(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = s
            it.state = abs(sizeScale - CGFloat(s)) < 0.01 ? .on : .off
            sizeMenu.addItem(it)
        }
        let sizeItem = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        add("登录时自动启动", #selector(toggleLogin), state: loginOn ? .on : .off)
        menu.addItem(.separator())
        add("关于毛毛", #selector(showAbout))
        add("退出毛毛", #selector(quitApp))
    }

    // ---------- 动画 ----------
    func switchTo(_ clip: ClipID, oneShot: Bool) {
        currentClip = clip
        self.oneShot = oneShot
        frameIndex = 0
        petView.image = store.image(clip, frameIndex)
        nextFrameTime = CACurrentMediaTime() + 1.0 / clip.fps
    }

    func play(_ clip: ClipID, oneShot: Bool) {
        switchTo(clip, oneShot: oneShot)
    }

    func advanceFrame() {
        let n = store.count(currentClip)
        guard n > 0 else { return }
        frameIndex += 1
        if frameIndex >= n {
            if oneShot {
                switchTo(.lick, oneShot: false)
                return
            }
            frameIndex = 0
        }
        petView.image = store.image(currentClip, frameIndex)
    }

    func tick() {
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastTick, 0), 0.1)
        lastTick = now

        if !dragging && now >= nextFrameTime {
            advanceFrame()
            nextFrameTime = now + 1.0 / currentClip.fps
        }

        if walking {
            let f = petWindow.frame
            let dir: CGFloat = walkTargetX >= f.midX ? 1 : -1
            petView.mirrored = dir < 0
            var newX = f.origin.x + dir * walkSpeed * CGFloat(dt)
            let targetOriginX = walkTargetX - f.width / 2
            if (dir > 0 && newX >= targetOriginX) || (dir < 0 && newX <= targetOriginX) {
                newX = targetOriginX
                petWindow.setFrameOrigin(NSPoint(x: newX, y: floorY))
                stopWalking()
            } else {
                let bob = abs(sin(now * 5.5)) * 3.0
                petWindow.setFrameOrigin(NSPoint(x: newX, y: floorY + bob))
            }
        }
    }

    // ---------- 互动 ----------
    func leftMouseDown(_ event: NSEvent) {
        if walking { stopWalking() }
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = petWindow.frame.origin
        dragMoved = false
        dragging = true
    }

    func leftMouseDragged(_ event: NSEvent) {
        guard dragging else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x
        let dy = now.y - dragStartMouse.y
        if abs(dx) + abs(dy) > 3 { dragMoved = true }
        petWindow.setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
    }

    func leftMouseUp(_ event: NSEvent) {
        guard dragging else { return }
        dragging = false
        if dragMoved {
            // 拖到哪就停在哪：不做吸底、不落回底部
            floorY = petWindow.frame.origin.y
            return
        }
        // 自己数连击次数（不依赖 event.clickCount，系统双击/三击会给 clickCount>=2）
        let now = CACurrentMediaTime()
        if now - lastClickTime > 0.75 { rapidClicks = 0 }
        rapidClicks += 1
        lastClickTime = now
        if rapidClicks >= 3 {
            rapidClicks = 0
            lastClickTime = 0
            play(.hiss, oneShot: true)
        } else if rapidClicks == 2 {
            play(.stretch, oneShot: true)
        } else {
            play(.cute, oneShot: true)
        }
    }

    func rightMouseDown(_ event: NSEvent) {
        let menu = NSMenu()
        populateMenu(menu)
        NSMenu.popUpContextMenu(menu, with: event, for: petView)
    }

    // ---------- 走路 ----------
    func startWalk() {
        guard kWalkEnabled, petWindow.isVisible else { return }
        let screen = petWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        floorY = vf.minY + 2
        var f = petWindow.frame
        f.origin.y = floorY
        petWindow.setFrameOrigin(f.origin)

        let half = f.width / 2
        let leftMid = vf.minX + 20 + half
        let rightMid = vf.maxX - 20 - half
        let mid = (leftMid + rightMid) / 2
        var target: CGFloat
        if f.midX < mid {
            let lo = min(max(f.midX + 120, mid), rightMid)
            target = CGFloat.random(in: lo...max(lo, rightMid))
        } else {
            let hi = max(min(f.midX - 120, mid), leftMid)
            target = CGFloat.random(in: min(hi, leftMid)...hi)
        }
        walkTargetX = max(leftMid, min(rightMid, target))
        walking = true
        walkSpeed = CGFloat.random(in: 50...72)
        play(.cute, oneShot: false)
    }

    func stopWalking() {
        guard walking else { return }
        walking = false
        petView.mirrored = false
        var f = petWindow.frame
        f.origin.y = floorY
        petWindow.setFrameOrigin(f.origin)
        play(.lick, oneShot: false)
    }

    // ---------- 定时自动行为 ----------
    func scheduleAutoBehavior() {
        autoTimer?.invalidate()
        let delay = Double.random(in: 8...22)
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.autoTick() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        autoTimer = t
    }

    func autoTick() {
        defer { scheduleAutoBehavior() }
        guard autoEnabled, !dragging, !walking, !oneShot else { return }
        let r = Double.random(in: 0..<1)
        if kWalkEnabled && r < 0.40 {
            startWalk()
        } else if r < 0.62 {
            play(.stretch, oneShot: true)
        } else if r < 0.74 {
            play(.hiss, oneShot: true)
        } else if r < 0.86 {
            play(.cute, oneShot: true)
        }
    }

    // ---------- 菜单动作 ----------
    @objc func toggleVisibility() {
        if petWindow.isVisible {
            petWindow.orderOut(nil)
        } else {
            petWindow.orderFrontRegardless()
        }
    }

    @objc func menuPlay(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let c = ClipID(rawValue: raw) else { return }
        if walking { stopWalking() }
        switch c {
        case .lick: play(.lick, oneShot: false)
        case .cute: play(.cute, oneShot: true)
        case .stretch: play(.stretch, oneShot: true)
        case .hiss: play(.hiss, oneShot: true)
        }
    }

    @objc func menuWalk() {
        guard kWalkEnabled else { return }
        if walking { stopWalking() } else { startWalk() }
    }

    @objc func toggleAuto() {
        autoEnabled.toggle()
        UserDefaults.standard.set(autoEnabled, forKey: "auto")
    }

    @objc func menuSize(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? Double else { return }
        applyScale(CGFloat(s))
    }

    func applyScale(_ s: CGFloat) {
        sizeScale = s
        UserDefaults.standard.set(Double(s), forKey: "sizeScale")
        var f = petWindow.frame
        let midX = f.midX
        f.size = NSSize(width: kCanvasDesign.width * kDesignToPoint * s,
                        height: kCanvasDesign.height * kDesignToPoint * s)
        f.origin.x = midX - f.width / 2
        petWindow.setFrame(f, display: true)
    }

    var loginOn: Bool { UserDefaults.standard.bool(forKey: "loginItem") }

    @objc func toggleLogin() {
        applyLoginItem(!loginOn)
    }

    func applyLoginItem(_ on: Bool, writeDefaults: Bool = true) {
        if writeDefaults { UserDefaults.standard.set(on, forKey: "loginItem") }
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        let plist = dir.appendingPathComponent("com.maomao.pet.plist")
        if on {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let exe = Bundle.main.executablePath ?? ""
            let dict: [String: Any] = [
                "Label": "com.maomao.pet",
                "ProgramArguments": [exe],
                "RunAtLoad": true
            ]
            (dict as NSDictionary).write(to: plist, atomically: true)
        } else {
            try? fm.removeItem(at: plist)
        }
    }

    @objc func showAbout() {
        let alert = NSAlert()
        alert.messageText = "毛毛"
        alert.informativeText = "毛毛永远陪着你。\n\n用毛毛的视频做的逐帧抠像桌面宠物。\n左键摸摸、双击伸懒腰、右键菜单。"
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }

    // ---------- 屏幕变化 ----------
    @objc func screenChanged() {
        let screen = petWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        var f = petWindow.frame
        if f.maxX > vf.maxX { f.origin.x = vf.maxX - f.width }
        if f.minX < vf.minX { f.origin.x = vf.minX }
        if f.minY < vf.minY + 2 { f.origin.y = vf.minY + 2 }
        if f.maxY > vf.maxY { f.origin.y = vf.maxY - f.height }
        petWindow.setFrameOrigin(f.origin)
        floorY = vf.minY + 2
    }
}

// ================= App =================
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PetController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let root = Bundle.main.resourceURL!.appendingPathComponent("frames")
        let store = FrameStore(root: root)
        let c = PetController(store: store)
        controller = c
        c.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
