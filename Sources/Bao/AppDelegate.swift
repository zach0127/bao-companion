import AppKit
import SceneKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: BaoPanel!
    private var view: CompanionView!
    private var label: NSTextField!
    private let character = Character()
    private let weather = WeatherService()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var tickTimer: Timer?
    private var latest: WeatherInfo?
    private var labelVisible = false

    private enum Size: String, CaseIterable {
        case small, medium, large
        var dims: NSSize {
            switch self {
            case .small: return NSSize(width: 190, height: 212)
            case .medium: return NSSize(width: 260, height: 290)
            case .large: return NSSize(width: 340, height: 380)
            }
        }
    }

    /// "auto" = follow live weather, otherwise a WeatherKind raw value.
    private var mode: String {
        get { UserDefaults.standard.string(forKey: "mode") ?? "auto" }
        set { UserDefaults.standard.set(newValue, forKey: "mode") }
    }
    private var size: Size {
        get { Size(rawValue: UserDefaults.standard.string(forKey: "size") ?? "") ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "size") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildWindow()
        buildMenu()
        character.setWeather(.sunny, animated: false)
        if mode != "auto", let k = WeatherKind(rawValue: mode) { character.setWeather(k, animated: false) }

        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(tickTimer!, forMode: .common)
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            if Double.random(in: 0...1) < 0.55 { self?.character.idleTick() }
        }
        Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in self?.refreshWeather() }
        refreshWeather()
    }

    // MARK: Window

    private func buildWindow() {
        let dims = size.dims
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = NSRect(x: screen.maxX - dims.width - 40, y: screen.minY + 40, width: dims.width, height: dims.height)

        panel = BaoPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false            // we move it ourselves so clicks still work
        panel.hidesOnDeactivate = false
        panel.setFrameUsingName("BaoWindow")
        panel.setContentSize(dims)

        let container = NSView(frame: NSRect(origin: .zero, size: dims))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        view = CompanionView(frame: container.bounds, options: nil)
        view.autoresizingMask = [.width, .height]
        view.scene = character.scene
        view.backgroundColor = .clear
        view.wantsLayer = true
        view.layer?.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.isPlaying = true
        view.rendersContinuously = true
        view.preferredFramesPerSecond = 60
        view.character = character
        view.contextMenu = menu
        view.onDragEnded = { [weak self] in self?.snapToEdge(animated: true) }
        container.addSubview(view)

        label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.wantsLayer = true
        label.drawsBackground = true
        label.backgroundColor = NSColor(white: 0.1, alpha: 0.6)
        label.layer?.cornerRadius = 9
        label.layer?.masksToBounds = true
        label.alphaValue = 0
        container.addSubview(label)

        panel.contentView = container
        panel.orderFrontRegardless()

        if let raw = UserDefaults.standard.string(forKey: "cling"), let edge = ScreenEdge(rawValue: raw) {
            character.cling(to: edge, animated: false)
        }
    }

    // MARK: Edge clinging

    /// Projects a scene point to screen coordinates (y up).
    private func screenPoint(ofWorld p: SCNVector3) -> NSPoint {
        var v = view.projectPoint(p)
        // Guard against a flipped projection: a point higher in the scene must be higher on screen.
        let o = view.projectPoint(vec(0, 0, 0)), up = view.projectPoint(vec(0, 1, 0))
        if up.y < o.y { v.y = view.bounds.height - v.y }
        let f = panel.frame
        return NSPoint(x: f.minX + v.x, y: f.minY + v.y)
    }

    private func pointsPerUnit() -> CGFloat {
        let a = view.projectPoint(vec(0, 0, 0)), b = view.projectPoint(vec(1, 0, 0))
        return max(1, abs(b.x - a.x))
    }

    /// After a drop: if Bao is near a screen edge, grip that edge, facing in from it.
    private func snapToEdge(animated: Bool) {
        let c = screenPoint(ofWorld: character.pose.presentation.convertPosition(vec(0, 0.45, 0), to: nil))
        let screen = NSScreen.screens.first { $0.frame.contains(c) } ?? panel.screen ?? NSScreen.main
        guard let screen else { return }
        let vf = screen.visibleFrame
        let ppu = pointsPerUnit()
        let dists: [(ScreenEdge, CGFloat)] = [
            (.left, c.x - vf.minX), (.right, vf.maxX - c.x),
            (.bottom, c.y - vf.minY), (.top, vf.maxY - c.y),
        ]
        let best = dists.min { $0.1 < $1.1 }!
        guard best.1 < 0.95 * ppu else {
            if character.clingEdge != nil { character.cling(to: nil) }
            UserDefaults.standard.removeObject(forKey: "cling")
            panel.saveFrame(usingName: "BaoWindow")
            return
        }
        let edge = best.0
        character.cling(to: edge, animated: animated)
        UserDefaults.standard.set(edge.rawValue, forKey: "cling")

        // Where the paws will be once rotated, in window coordinates.
        let a = Character.poseAngle(edge)
        let g = Character.gripPoint
        let gw = vec(g.x * cos(a) - g.y * sin(a), g.x * sin(a) + g.y * cos(a), g.z)
        let gs = screenPoint(ofWorld: gw)
        let gp = NSPoint(x: gs.x - panel.frame.minX, y: gs.y - panel.frame.minY)

        let m = 1.1 * ppu
        var f = panel.frame
        switch edge {
        case .left, .right:
            let x = edge == .left ? vf.minX : vf.maxX
            let y = min(max(c.y, vf.minY + m), vf.maxY - m)
            f.origin = NSPoint(x: x - gp.x, y: y - gp.y)
        case .top, .bottom:
            let y = edge == .bottom ? vf.minY : vf.maxY
            let x = min(max(c.x, vf.minX + m), vf.maxX - m)
            f.origin = NSPoint(x: x - gp.x, y: y - gp.y)
        }
        if animated {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(f, display: true)
            }, completionHandler: { [weak self] in self?.panel.saveFrame(usingName: "BaoWindow") })
        } else {
            panel.setFrame(f, display: true)
            panel.saveFrame(usingName: "BaoWindow")
        }
    }

    private func layoutLabel() {
        label.sizeToFit()
        let w = label.frame.width + 16, h: CGFloat = 18
        let b = panel.contentView!.bounds
        label.frame = NSRect(x: (b.width - w) / 2, y: 4, width: w, height: h)
    }

    // MARK: Per frame

    private func tick() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let f = panel.frame
        let eye = NSPoint(x: f.midX, y: f.minY + f.height * 0.5)
        let range: CGFloat = 350
        let target = CGPoint(x: max(-1, min(1, (mouse.x - eye.x) / range)),
                             y: max(-1, min(1, (mouse.y - eye.y) / range)))
        character.update(lookTarget: target)

        // Let clicks pass through the empty, transparent parts of the window.
        let over = view.isDragging || view.isOverCharacter(screenPoint: mouse)
        if panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }

        if over != labelVisible && !view.isDragging {
            labelVisible = over
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                label.animator().alphaValue = over && !(label.stringValue.isEmpty) ? 1 : 0
            }
        }
    }

    // MARK: Weather

    private func refreshWeather() {
        Task { [weak self] in
            guard let self else { return }
            do {
                let info = try await self.weather.fetch()
                await MainActor.run { self.apply(info) }
            } catch {
                await MainActor.run {
                    self.label.stringValue = "Couldn't get weather"
                    self.layoutLabel()
                    self.updateMenuState()
                }
            }
        }
    }

    private func apply(_ info: WeatherInfo) {
        latest = info
        label.stringValue = "\(info.kind.emoji) \(Int(info.temperature.rounded()))\(info.unit) · \(info.place)"
        layoutLabel()
        if mode == "auto" && info.kind != character.weather { character.setWeather(info.kind) }
        updateMenuState()
    }

    // MARK: Menu

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: "Bao")
            button.image?.isTemplate = true
        }
        statusItem.menu = menu
        updateMenuState()
    }

    private func item(_ title: String, _ action: Selector?, _ key: String = "", rep: Any? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        i.representedObject = rep
        return i
    }

    private func updateMenuState() {
        menu.removeAllItems()
        let header: String
        if let w = latest {
            header = "\(w.kind.emoji) \(w.kind.title), \(Int(w.temperature.rounded()))\(w.unit) in \(w.place)"
        } else {
            header = "Checking the weather…"
        }
        let h = NSMenuItem(title: header, action: nil, keyEquivalent: "")
        h.isEnabled = false
        menu.addItem(h)
        menu.addItem(.separator())

        let auto = item("Live Weather", #selector(setMode(_:)), rep: "auto")
        auto.state = mode == "auto" ? .on : .off
        menu.addItem(auto)
        let preview = NSMenuItem(title: "Preview Weather", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for k in WeatherKind.allCases {
            let i = item("\(k.emoji)  \(k.title)", #selector(setMode(_:)), rep: k.rawValue)
            i.state = mode == k.rawValue ? .on : .off
            sub.addItem(i)
        }
        preview.submenu = sub
        menu.addItem(preview)
        menu.addItem(item("Set City…", #selector(setCity)))
        menu.addItem(item("Refresh Weather", #selector(refreshNow), "r"))
        menu.addItem(.separator())

        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        let sizes = NSMenu()
        for s in Size.allCases {
            let i = item(s.rawValue.capitalized, #selector(setSize(_:)), rep: s.rawValue)
            i.state = size == s ? .on : .off
            sizes.addItem(i)
        }
        sizeItem.submenu = sizes
        menu.addItem(sizeItem)
        menu.addItem(item(panel?.isVisible == false ? "Show Bao" : "Hide Bao", #selector(toggleVisible)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Bao", #selector(quit), "q"))
    }

    @objc private func setMode(_ sender: NSMenuItem) {
        guard let m = sender.representedObject as? String else { return }
        mode = m
        if m == "auto" {
            if let w = latest { character.setWeather(w.kind) }
            refreshWeather()
        } else if let k = WeatherKind(rawValue: m) {
            character.setWeather(k)
        }
        updateMenuState()
    }

    @objc private func setCity() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Where does Bao live?"
        alert.informativeText = "Type a city name, or leave it empty to detect your location automatically."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = weather.city ?? ""
        field.placeholderString = "e.g. Seattle"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let v = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            weather.city = v.isEmpty ? nil : v
            refreshWeather()
        }
    }

    @objc private func refreshNow() { refreshWeather() }

    @objc private func setSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let s = Size(rawValue: raw) else { return }
        size = s
        var f = panel.frame
        let d = s.dims
        f.origin.x += (f.width - d.width) / 2
        f.size = d
        panel.setFrame(f, display: true)
        layoutLabel()
        panel.saveFrame(usingName: "BaoWindow")
        if character.clingEdge != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.snapToEdge(animated: false) }
        }
        updateMenuState()
    }

    @objc private func toggleVisible() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        updateMenuState()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
