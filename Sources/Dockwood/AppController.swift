import AppKit
import Carbon.HIToolbox
import SpriteKit

/// A transparent, click-through window that never takes focus
final class OverlayWindow: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Belongs to a single desktop space: it slides away with the desktop when moving to a full-screen app, so nothing flashes.
        // When switching to another desktop, AppController brings the windows along.
        collectionBehavior = [.moveToActiveSpace, .stationary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
}

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var weatherWindow: OverlayWindow!, stageWindow: OverlayWindow!
    private var skView: SKView!, scene: WeatherScene!
    private let surface = DockSurface()
    private var director: Director!
    private var link: CADisplayLink?
    private var last = 0.0
    private var ground = Ground(minX: 0, maxX: 0, y: 0, isDock: false)
    private var status: NSStatusItem!
    private var hidden = false, fullScreen = false
    private var asleep = false
    private var hotKey: EventHotKeyRef?

    private var screen: NSScreen { NSScreen.screens[0] }

    func applicationDidFinishLaunching(_ n: Notification) {
        guard !NSScreen.screens.isEmpty else { return NSApp.terminate(nil) }
        buildWindows()
        buildMenu()
        registerHotKey()
        relocate()
        director.snowHeight = { [unowned self] x in surface.snowHeight(at: x) }
        scene.snowDepth = { [unowned self] id, x in id.map { windowLedges.snowHeight(id: $0, x: x) } ?? surface.snowHeight(at: x) }
        director.ledgeSnow = { [unowned self] id, x in windowLedges.snowHeight(id: id, x: x) }
        director.onWater = { [unowned self] id, x in if let id { windowLedges.water(id: id, x: x) } else { surface.water(x: x) } }
        director.onLedgeStep = { [unowned self] id, x in windowLedges.press(id: id, x: x) }
        scene.onLedge = { [unowned self] kind, id, x in windowLedges.hit(kind, id: id, x: x) }
        director.onSweep = { [unowned self] x in surface.sweep(x: x) }
        director.snowFullness = { [unowned self] in surface.fullness }
        director.onStep = { [unowned self] x in surface.press(x: x) }
        director.onDeposit = { [unowned self] x in surface.hit(.snow, x: x) }
        scene.ambience.onThunder = { [unowned self] in director.startle() }
        scene.fireworks.onFlash = { [unowned self] x, c in surface.flash(x: x, color: c.cgColor) }
        scene.onZero = { [unowned self] in newYear() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(received), name: Self.eventName, object: nil, suspensionBehavior: .deliverImmediately)
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(self, selector: #selector(screenLocked), name: Notification.Name("com.apple.screenIsLocked"), object: nil, suspensionBehavior: .deliverImmediately)
        dn.addObserver(self, selector: #selector(screenUnlocked), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil, suspensionBehavior: .deliverImmediately)
        scene.onHit = { [unowned self] kind, x in surface.hit(kind, x: x) }
        fullScreen = FullScreen.isActive(on: screen)
        apply()

        if let p = UserDefaults.standard.string(forKey: "play") { // Debug: -play fight / build
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [unowned self] in p == "fight" ? director.startFight() : director.startBuild() }
        }

        if UserDefaults.standard.bool(forKey: "printMenu") { // Debug: -printMenu YES lists the menu and quits
            func list(_ m: NSMenu, _ indent: String) { for i in m.items { print(indent + (i.isSeparatorItem ? "----" : (i.state == .on ? "✓ " : "") + i.title)); i.submenu.map { list($0, indent + "    ") } } }
            menuNeedsUpdate(status.menu!); list(status.menu!, "")
            exit(0)
        }

        let testLock = UserDefaults.standard.double(forKey: "testLock") // debug: rehearse the lock-screen switch without locking
        if testLock > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [unowned self] in screenLocked() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3 + testLock) { [unowned self] in screenUnlocked() }
        }

        link = stageWindow.contentView!.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        if UserDefaults.standard.double(forKey: "fakeNewYear") > 0 { fakeMidnight = Date().addingTimeInterval(UserDefaults.standard.double(forKey: "fakeNewYear")) } // Debug
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkNewYear(); self?.playPending(); self?.changeWeather(); self?.checkFullScreen(); self?.relocate(); self?.updateRunning() }

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.relocate() }
        nc.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in self?.updateRunning() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.checkFullScreen() }
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = true; self?.updateRunning() }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = false; self?.updateRunning() }
    }

    // MARK: Windows

    private func buildWindows() {
        let f = screen.frame
        weatherWindow = OverlayWindow(frame: f)
        skView = SKView(frame: NSRect(origin: .zero, size: f.size))
        skView.allowsTransparency = true
        skView.ignoresSiblingOrder = true
        scene = WeatherScene(size: f.size)
        scene.backgroundColor = .clear
        weatherWindow.contentView = WeatherHolder(skView)
        skView.presentScene(scene)

        stageWindow = OverlayWindow(frame: NSRect(x: f.minX, y: f.minY, width: f.width, height: f.height))
        stageWindow.level = NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) + 2)
        let v = NSView()
        v.wantsLayer = true
        stageWindow.contentView = v
        let s = screen.backingScaleFactor
        Palette.space = screen.colorSpace?.cgColorSpace ?? Palette.space
        director = Director(scale: s)
        surface.layer.zPosition = 10 // Feet sink into the snow; seated characters sit in front of it
        surface.setScale(s)
        windowLedges = WindowLedges(scale: s)
        windowLedges.layer.zPosition = 10
        director.layer.addSublayer(windowLedges.layer)
        director.layer.addSublayer(surface.layer)
        surface.grove.layer.zPosition = 0.5 // behind everybody
        director.layer.addSublayer(surface.grove.layer)
        v.layer!.addSublayer(director.layer)
    }

    private func relocate() {
        guard !NSScreen.screens.isEmpty else { return }
        let f = screen.frame
        if !lockWindows.isEmpty { return relocateOnLockScreen(f) }
        if weatherWindow.frame != f { weatherWindow.setFrame(f, display: true) }
        let g = DockLocator.locate(on: screen)
        if stageWindow.frame != f { stageWindow.setFrame(f, display: true) }
        use(g)
    }

    private func use(_ g: Ground) {
        guard g != ground else { return }
        ground = g
        surface.setGround(g)
        scene.ground = g
        director.setGround(g)
    }

    /// Leave the windows alone in a full-screen space (they stay on their desktop); fade in on another desktop
    private func checkFullScreen() {
        guard !NSScreen.screens.isEmpty, lockWindows.isEmpty else { return }
        fullScreen = FullScreen.isActive(on: screen)
        placeWindows()
        updateRunning()
    }

    private func placeWindows() {
        guard lockWindows.isEmpty else { return }
        for w in [weatherWindow!, stageWindow!] {
            if hidden { w.orderOut(nil); continue }
            if fullScreen || (w.isVisible && w.isOnActiveSpace) { continue }
            w.orderOut(nil)
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.35; w.animator().alphaValue = 1 }
        }
    }

    private func apply() {
        let weather = Settings.weather
        scene.weather = weather
        status?.button?.image = NSImage(systemSymbolName: weather.symbol, accessibilityDescription: "Dockwood")
        scene.density = Settings.density
        surface.depth = Settings.snowDepth.scale
        surface.trees = Settings.trees; windowLedges.trees = Settings.trees
        director.setPets(Settings.pets)
        director.invite(Settings.cast, choice: Settings.crowd)
        director.weather = weather
        director.workerVisits = Settings.workerVisits
        weatherWindow.level = Settings.inFront
            ? NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) + 1)
            : NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        placeWindows()
        updateRunning()
    }

    /// Don't render when not visible; drop to 30 fps on battery
    private func updateRunning() {
        let fps = ProcessInfo.processInfo.isLowPowerModeEnabled || Power.onBattery ? 30 : 60
        func visible(_ w: NSWindow) -> Bool {
            // Occlusion state isn't reliable above the lock screen; the display being on is what counts
            if !lockWindows.isEmpty { return !hidden && !asleep }
            return !hidden && !fullScreen && !asleep && w.occlusionState.contains(.visible)
        }
        skView.isPaused = !visible(weatherWindow)
        // Everything but rain moves slowly, so 30 fps is smooth enough; it and fireworks use the full rate
        skView.preferredFramesPerSecond = following ? 60 : !Settings.weather.isWet && !scene.fireworks.isActive ? 30 : fps
        link?.isPaused = !visible(stageWindow)
        let most = Float(following ? max(60, screen.maximumFramesPerSecond) : fps)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: following ? 60 : 24, maximum: most, preferred: most)
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = min(max(l.timestamp - last, 1.0 / 240), 0.05)
        last = l.timestamp
        let m = NSEvent.mouseLocation, f = screen.frame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let cursor = lockWindows.isEmpty ? CGPoint(x: m.x - f.minX, y: m.y - f.minY) : nil
        surface.cursor = cursor; windowLedges.cursor = cursor
        surface.update(dt: dt, weather: Settings.weather, density: Settings.density)
        director.ceiling = screen.visibleFrame.maxY - f.minY
        windowLedges.ceiling = director.ceiling
        director.visiting = Settings.visits
        director.drawBudget = following ? 2 : 4
        updateLedges(dt, f, frame: l.targetTimestamp - l.timestamp)
        director.update(dt: dt, cursor: cursor)
        frames += 1
        scene.umbrellas = director.umbrellas
        CATransaction.commit()
        // While a window is on the move, keep up with the display even on battery
        let follow = windowLedges.isMoving || (!scene.ledges.isEmpty && NSEvent.pressedMouseButtons & 1 != 0)
        if follow != following { following = follow; updateRunning() }
    }

    // MARK: Weather on windows

    private var windowLedges: WindowLedges!
    private static let lead = (UserDefaults.standard.object(forKey: "lead") as? NSString)?.doubleValue // debug: -lead 0.016
    private var sinceRead = 1.0, following = false

    private func updateLedges(_ dt: Double, _ f: NSRect, frame: Double) {
        guard Settings.onWindows, Settings.inFront, lockWindows.isEmpty, !locked else {
            if !scene.ledges.isEmpty { windowLedges.clear(); scene.ledges = []; director.setLedges([]) }
            return
        }
        // Eight reads a second are plenty until something is being dragged
        sinceRead += dt
        let read = sinceRead > (windowLedges.isMoving || NSEvent.pressedMouseButtons != 0 ? 0 : 0.125)
        windowLedges.lead = Self.lead ?? max(1.0 / 120, min(1.0 / 30, frame))
        let windows = read ? WindowReader.read(screen: f) : nil
        windowLedges.update(dt: dt, windows: windows, elapsed: sinceRead, width: f.width, floor: ground.y + 30,
                            weather: Settings.weather, density: Settings.density, depth: min(1.3, Settings.snowDepth.scale) * 0.8)
        if windows != nil { sinceRead = 0; scene.ledges = windowLedges.ledges; director.setLedges(windowLedges.ledges) }
    }

    // MARK: Lock screen

    private var locked = false
    private var lockWindows: [OverlayWindow] = []
    private var frames = 0

    @objc private func screenLocked() {
        locked = true
        director.clearBubble() // messages may be private
        guard Settings.onLockScreen, !hidden, lockWindows.isEmpty, LockScreen.isAvailable, !NSScreen.screens.isEmpty else { return }
        let f = screen.frame
        // Move the content into separate windows; the desktop windows stay where they are
        for (from, frame) in [(weatherWindow!, f), (stageWindow!, NSRect(x: f.minX, y: f.minY, width: f.width, height: 280))] {
            let view = from.contentView!, w = OverlayWindow(frame: frame)
            w.collectionBehavior = [.stationary, .ignoresCycle]
            w.level = NSWindow.Level(Int(CGShieldingWindowLevel()) + 1 + lockWindows.count)
            from.contentView = NSView()
            w.contentView = view
            w.orderFrontRegardless()
            LockScreen.raise(w)
            from.orderOut(nil)
            lockWindows.append(w)
        }
        lockWindows[0].alphaValue = 0.6 // keep the clock and password field readable
        relocateOnLockScreen(f)
        updateRunning()
        frames = 0
        NSLog("Dockwood lock: shown, windows %@", lockWindows.map(\.windowNumber).description)
    }

    /// There is no Dock here: snow and characters use the bottom edge of the screen
    private func relocateOnLockScreen(_ f: NSRect) {
        if lockWindows[0].frame != f { lockWindows[0].setFrame(f, display: true) }
        use(Ground(minX: -24, maxX: f.width + 24, y: 3, isDock: true))
    }

    @objc private func screenUnlocked() {
        locked = false
        guard !lockWindows.isEmpty else { return }
        NSLog("Dockwood lock: restored after %d frames", frames)
        for (old, w) in zip(lockWindows, [weatherWindow!, stageWindow!]) {
            let view = old.contentView!
            old.contentView = NSView()
            w.contentView = view
            old.orderOut(nil)
        }
        lockWindows = []
        relocate()
        checkFullScreen()
    }

    // MARK: Changing weather

    private var cycle = WeatherCycle()

    /// Called every second
    private func changeWeather() {
        let visible = onStage || (!lockWindows.isEmpty && !hidden && !asleep)
        guard let w = cycle.advance(1, weather: Settings.weather, minutes: Settings.weatherMinutes, visible: visible,
                                    busy: scene.fireworks.isActive || scene.countdownTo != nil) else { return }
        Settings.weather = w
        apply()
    }

    // MARK: New Year

    private var fakeMidnight: Date?
    /// The user can actually see us right now (not hidden, full screen, locked or display asleep)
    private var onStage: Bool { !locked && !hidden && !fullScreen && !asleep && stageWindow.occlusionState.contains(.visible) }

    private func checkNewYear() {
        let now = Date(), cal = Calendar(identifier: .gregorian), year = cal.component(.year, from: now)
        let next = fakeMidnight ?? cal.date(from: DateComponents(year: year + 1, month: 1, day: 1))!
        // The greeting holds nothing private, so it may also play on the lock screen
        let onStage = onStage || (!lockWindows.isEmpty && !hidden && !asleep)
        if onStage, scene.countdownTo == nil, (0.5...11.5).contains(next.timeIntervalSince(now)) { scene.countdownTo = next }
        // If midnight passed while full screen or hidden: play it once if the desktop is back within ten minutes
        let start = cal.date(from: DateComponents(year: year, month: 1, day: 1))!
        if onStage, scene.countdownTo == nil, now.timeIntervalSince(start) < 600, UserDefaults.standard.integer(forKey: "celebratedYear") != year { newYear() }
    }

    private func newYear() {
        fakeMidnight = nil
        let cal = Calendar(identifier: .gregorian), now = Date(), month = cal.component(.month, from: now), y = cal.component(.year, from: now)
        let year = month == 12 ? y + 1 : y // A preview shows the upcoming year
        if month == 1 { UserDefaults.standard.set(year, forKey: "celebratedYear") }
        scene.fireworks.banner("Happy New Year \(year)", size: 76, y: ground.y + 240, hold: 6)
        fireworks(seconds: 45, gap: 0.95)
        director.celebrate(seconds: 45, message: "Happy New Year!")
    }

    private func fireworks(seconds: Double, gap: Double) {
        let w = Double(screen.frame.width)
        scene.fireworks.show(seconds: seconds, gap: gap, from: (w * 0.14)...(w * 0.86), base: ground.y + 4)
        updateRunning()
    }

    // MARK: Command-line events (dockwood ok / fail / fireworks)

    static let eventName = Notification.Name("local.dockwood.event")
    private var pending: (kind: String, text: String, at: Date)?

    @objc private func received(_ n: Notification) {
        guard let kind = n.userInfo?["kind"] as? String, ["ok", "fail", "fireworks"].contains(kind) else { return }
        let text = String((n.userInfo?["text"] as? String ?? "").replacingOccurrences(of: "\n", with: " ").prefix(46))
        pending = (kind, text, Date())
        playPending()
    }

    /// Hold events while full screen; play them if the desktop is back within ten minutes
    private func playPending() {
        guard onStage, let p = pending else { return }
        pending = nil
        guard Date().timeIntervalSince(p.at) < 600 else { return }
        switch p.kind {
        case "ok": fireworks(seconds: 2.6, gap: 0.8); director.celebrate(seconds: 6, message: p.text.isEmpty ? "It worked!" : "✓ " + p.text)
        case "fail": director.comfort(message: p.text.isEmpty ? "It's okay, try again" : "✗ " + p.text)
        default: fireworks(seconds: 12, gap: 0.9); director.celebrate(seconds: 12, message: p.text.isEmpty ? nil : p.text)
        }
    }

    // MARK: Menu

    private func buildMenu() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: Settings.weather.symbol, accessibilityDescription: "Dockwood")
        let m = NSMenu()
        m.delegate = self
        status.menu = m
    }

    /// Top level: what to look at, who is there, what they should do. Everything set once and forgotten is under Settings.
    /// Things that can't be done right now are left out instead of greyed out.
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ title: String, _ on: Bool? = nil, icon: String? = nil, to menu: NSMenu, _ run: @escaping () -> Void) {
            let i = ActionItem(title, run)
            i.state = on == true ? .on : .off
            if let icon { i.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
            menu.addItem(i)
        }
        func submenu(_ title: String, icon: String? = nil, to menu: NSMenu, _ build: (NSMenu) -> Void) {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""), s = NSMenu()
            if let icon { i.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
            build(s); i.submenu = s; menu.addItem(i)
        }
        func header(_ title: String, in menu: NSMenu) { if menu.numberOfItems > 0 { menu.addItem(.separator()) }; menu.addItem(.sectionHeader(title: title)) }
        func setting<T: Equatable>(_ title: String, _ now: T, _ value: T, to menu: NSMenu, _ set: @escaping (T) -> Void) {
            add(title, now == value, to: menu) { [unowned self] in set(value); apply() }
        }

        let hide = ActionItem(hidden ? "Show Effects" : "Hide Effects") { [unowned self] in toggleHidden() }
        hide.image = NSImage(systemSymbolName: hidden ? "eye" : "eye.slash", accessibilityDescription: nil)
        hide.keyEquivalent = "h"; hide.keyEquivalentModifierMask = [.control, .option, .command]
        m.addItem(hide)
        if hidden { m.addItem(.separator()); return add("Quit", to: m) { NSApp.terminate(nil) } }
        m.addItem(.separator())

        let weather = Settings.weather, cast = Settings.cast, pets = Settings.pets
        submenu("Weather: " + weather.title, icon: weather.symbol, to: m) { s in
            for w in Weather.allCases { add(w.title, weather == w, icon: w.symbol, to: s) { [unowned self] in Settings.weather = w; apply() } }
            header("Change Automatically", in: s)
            submenu(WeatherCycle.title(Settings.weatherMinutes), icon: "clock.arrow.circlepath", to: s) { c in
                for n in WeatherCycle.choices { setting(WeatherCycle.title(n), Settings.weatherMinutes, n, to: c) { Settings.weatherMinutes = $0 } }
            }
            add("Next Weather Now", to: s) { [unowned self] in Settings.weather = cycle.next(after: weather); apply() }
            if weather.amount > 0 {
                header("Amount", in: s)
                for d in Density.allCases { setting(d.title, Settings.density, d, to: s) { Settings.density = $0 } }
            }
            if weather == .snow {
                header("Snow Depth", in: s)
                for d in SnowDepth.allCases { setting(d.title, Settings.snowDepth, d, to: s) { Settings.snowDepth = $0 } }
            }
        }
        let crowd = Settings.crowd, size = min(cast.count, director.crowdSize(crowd))
        submenu(cast.isEmpty ? "Characters: None" : "Characters: \(size) at a Time", icon: "figure.2", to: m) { s in
            header("On Screen at a Time", in: s)
            for n in Director.crowdChoices {
                let title = n == 0 ? "Automatic (\(director.crowdSize(0)))" : n == Director.everyoneComes ? "Everyone (Uses More Energy)" : "\(n)"
                setting(title, crowd, n, to: s) { Settings.crowd = $0 }
            }
            header("Who May Come", in: s)
            func group(_ title: String, _ list: [Species]) {
                submenu("\(title): \(list.filter(cast.contains).count) of \(list.count)", to: s) { g in
                    add("Invite All", to: g) { [unowned self] in Settings.cast = cast + list; apply() }
                    add("Invite None", to: g) { [unowned self] in Settings.cast = cast.filter { !list.contains($0) }; apply() }
                    g.addItem(.separator())
                    for c in list {
                        let on = cast.contains(c)
                        add(c.title, on, to: g) { [unowned self] in Settings.cast = on ? cast.filter { $0 != c } : cast + [c]; apply() }
                    }
                }
            }
            group("Forest Friends", Species.residents.filter { !Species.zodiac.contains($0) })
            group("Chinese Zodiac", Species.zodiac)
            header("Pets", in: s)
            for p in PetKind.allCases {
                let on = pets.contains(p)
                add(p.title, on, to: s) { [unowned self] in Settings.pets = on ? pets.filter { $0 != p } : pets + [p]; apply() }
            }
        }
        m.addItem(.separator())

        let ideas = self.ideas
        if !ideas.isEmpty { add("Surprise Me", icon: "sparkles", to: m) { ideas.randomElement()?.run() } }
        submenu("Play", icon: "theatermasks", to: m) { s in
            for group in ["Weather", "Together", "On Windows", "Pets", "Celebrate"] {
                let list = ideas.filter { $0.group == group }
                guard !list.isEmpty else { continue }
                header(group, in: s)
                for i in list { add(i.title, to: s, i.run) }
            }
            guard !cast.isEmpty else { return }
            s.addItem(.separator())
            submenu("Everyone…", to: s) { e in
                for (n, a) in [("Dance", .dance), ("Cheer", .cheer), ("Wave", .wave), ("Jump", .jump), ("Run", .run), ("Sit Down", .sit), ("Take a Nap", .nap)] as [(String, Elf.Action)] {
                    add(n, to: e) { [unowned self] in director.everyone(a) }
                }
            }
        }
        m.addItem(.separator())

        submenu("Settings", icon: "gearshape", to: m) { s in
            header("Rain and Snow Fall", in: s)
            setting("In Front of Windows", Settings.inFront, true, to: s) { Settings.inFront = $0 }
            setting("Behind Windows", Settings.inFront, false, to: s) { Settings.inFront = $0 }
            header("Windows", in: s)
            if Settings.inFront {
                add("Snow and Leaves Gather on Windows", Settings.onWindows, to: s) { Settings.onWindows.toggle() }
                if Settings.onWindows { add("Characters Visit Windows", Settings.visits, to: s) { [unowned self] in Settings.visits.toggle(); if !Settings.visits { director.callHome() } } }
            } else {
                let i = NSMenuItem(title: "Needs “In Front of Windows”", action: nil, keyEquivalent: ""); i.isEnabled = false; s.addItem(i)
            }
            header("Trees", in: s)
            for t in Trees.allCases { setting(t.title, Settings.trees, t, to: s) { Settings.trees = $0 } }
            header("More", in: s)
            add("Snow Worker Drops By", Settings.workerVisits, to: s) { [unowned self] in Settings.workerVisits.toggle(); apply() }
            if LockScreen.isAvailable { add("Show on Lock Screen", Settings.onLockScreen, to: s) { Settings.onLockScreen.toggle() } }
            if !AXIsProcessTrusted() {
                add("Detect Exact Dock Edges (Needs Accessibility)…", to: s) {
                    _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
                }
            }
            submenu("Preview Events", to: s) { p in
                add("New Year Countdown", to: p) { [unowned self] in fakeMidnight = Date().addingTimeInterval(10.9); checkNewYear() }
                add("Command Succeeded", to: p) { [unowned self] in pending = ("ok", "", Date()); playPending() }
                add("Command Failed", to: p) { [unowned self] in pending = ("fail", "", Date()); playPending() }
            }
        }
        add("Quit", to: m) { NSApp.terminate(nil) }
    }

    private struct Idea { let group: String, title: String, run: () -> Void }

    /// Everything that makes sense right now
    private var ideas: [Idea] {
        let weather = Settings.weather, snowing = weather == .snow, company = director.home.count > 1
        var out: [Idea] = []
        func idea(_ group: String, _ title: String, _ possible: Bool, _ run: @escaping () -> Void) { if possible { out.append(Idea(group: group, title: title, run: run)) } }
        idea("Together", "Say Hello", company) { [unowned self] in director.startGreet(nil) }
        idea("Together", "High Five", company && !weather.isWet) { [unowned self] in director.startGreet(.highFive) }
        idea("Together", "Hug", company && !weather.isWet) { [unowned self] in director.startGreet(.hug) }
        idea("Together", "Snowball Fight", company && snowing) { [unowned self] in director.startFight() }
        idea("Together", "Build a Snowman", snowing && !director.home.isEmpty) { [unowned self] in director.startBuild() }
        idea("Together", "Call the Snow Worker", snowing && ground.isDock) { [unowned self] in director.callWorker() }
        idea("Weather", "React to the Weather", weather != .none && !director.present.isEmpty) { [unowned self] in director.reactToWeather() }
        idea("Weather", "Hatch an Egg", weather == .spring && ground.isDock && director.hatchling == nil) { [unowned self] in director.layEgg() }
        idea("On Windows", "Send Someone to a Window", director.canVisit) { [unowned self] in director.sendVisitor() }
        idea("On Windows", "Call Everyone Home", director.visitors > 0) { [unowned self] in director.callHome() }
        let here = director.pets.map(\.pet).filter { director.near($0) }
        idea("Pets", "Pet a Pet", !here.isEmpty) { [unowned self] in director.startCare(nil, fetch: false) }
        idea("Pets", "Play Fetch with the Puppy", !weather.isWet && here.contains { $0.kind == .dog }) { [unowned self] in director.startCare(.dog, fetch: true) }
        idea("Celebrate", "Fireworks", true) { [unowned self] in fireworks(seconds: 12, gap: 0.9); director.celebrate(seconds: 12, message: nil) }
        return out
    }

    fileprivate func toggleHidden() { hidden.toggle(); apply() }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, p in
            Unmanaged<AppController>.fromOpaque(p!).takeUnretainedValue().toggleHidden()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x41495343, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }
}

final class ActionItem: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { run() }
}
