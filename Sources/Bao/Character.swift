import AppKit
import SceneKit

/// "Bao": a chubby mochi blob with a leaf sprout. Built entirely from SceneKit primitives.
final class Character {
    // Palette
    static let bodyColor = NSColor(hex: 0xFFEADF)
    static let footColor = NSColor(hex: 0xF6D3C2)
    static let cheekColor = NSColor(hex: 0xFF9DB0)
    static let inkColor = NSColor(hex: 0x3B2A2E)
    static let leafColor = NSColor(hex: 0x7CC96B)

    let scene = SCNScene()

    // Hierarchy: root (hop/spin) > tilt (look/drag lean) > breath (idle) > squash (reactions) > body parts
    let root = SCNNode()
    let tilt = SCNNode()
    let breath = SCNNode()
    let squash = SCNNode()
    let body: SCNNode
    let eyesGroup = SCNNode()
    var eyeHolders: [SCNNode] = []
    let mouth: SCNNode
    let openMouth: SCNNode
    let sprout = SCNNode()
    let leftArm: SCNNode
    let rightArm: SCNNode
    var feet: [SCNNode] = []
    let shadow: SCNNode

    let accessory = SCNNode()   // hats, glasses, umbrella (moves with Bao)
    let effects = SCNNode()     // rain, sun, clouds (fixed in the window)
    let flashLight = SCNNode()

    private(set) var weather: WeatherKind = .sunny
    private(set) var sleepy = false
    private var awakeUntil = Date.distantPast
    var busy = false
    var dragging = false

    // Look-at state
    private var look = CGPoint.zero
    private var lookOverride: (CGPoint, Date)?
    private var dragLean: CGFloat = 0

    private let rightArmRest = vec(1.0, 0.78, 0.15)
    private let leftArmRest = vec(-1.0, 0.78, 0.15)

    init() {
        scene.background.contents = NSColor.clear

        // Camera
        let cam = SCNCamera()
        cam.fieldOfView = 34
        cam.zNear = 0.1
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = vec(0, 0.45, 8.2)
        camNode.look(at: vec(0, 0.45, 0))
        scene.rootNode.addChildNode(camNode)

        // Lights: warm ambient, soft key, cool rim
        let ambient = SCNLight(); ambient.type = .ambient; ambient.intensity = 520
        ambient.color = NSColor(hex: 0xFFF4EA)
        let a = SCNNode(); a.light = ambient; scene.rootNode.addChildNode(a)

        let key = SCNLight(); key.type = .directional; key.intensity = 750
        let k = SCNNode(); k.light = key; k.eulerAngles = vec(-0.7, -0.5, 0)
        scene.rootNode.addChildNode(k)

        let rim = SCNLight(); rim.type = .directional; rim.intensity = 350
        rim.color = NSColor(hex: 0xCFE3FF)
        let r = SCNNode(); r.light = rim; r.eulerAngles = vec(-0.3, 2.6, 0)
        scene.rootNode.addChildNode(r)

        let flash = SCNLight(); flash.type = .omni; flash.intensity = 0
        flash.color = NSColor(hex: 0xE8F0FF)
        flashLight.light = flash
        flashLight.position = vec(0, 3, 3)
        scene.rootNode.addChildNode(flashLight)

        // Ground shadow (stays on the ground while Bao hops)
        let plane = SCNPlane(width: 2.4, height: 2.4)
        let sm = SCNMaterial()
        sm.diffuse.contents = radialDot(color: NSColor(white: 0, alpha: 0.28))
        sm.lightingModel = .constant
        sm.writesToDepthBuffer = false
        plane.firstMaterial = sm
        shadow = SCNNode(geometry: plane)
        shadow.eulerAngles.x = -.pi / 2
        shadow.position = vec(0, -1.0, 0)
        shadow.scale = vec(1, 0.55, 1)
        scene.rootNode.addChildNode(shadow)

        scene.rootNode.addChildNode(root)
        root.addChildNode(tilt)
        tilt.addChildNode(breath)
        breath.position = vec(0, -1, 0)      // pivot at the bottom so squash feels squishy
        breath.addChildNode(squash)

        // Body: squishy egg
        body = sphereNode(1, Character.bodyColor, shine: 0.3)
        (body.geometry as? SCNSphere)?.segmentCount = 72
        body.position = vec(0, 0.95, 0)
        body.scale = vec(1.05, 0.92, 1.0)
        squash.addChildNode(body)

        // Eyes (children of body so they sit on the surface)
        body.addChildNode(eyesGroup)
        for x in [-0.32, 0.32] as [CGFloat] {
            let holder = SCNNode()
            holder.position = vec(x, 0.13, 0.93)
            let eye = sphereNode(0.11, Character.inkColor, shine: 0.6)
            eye.scale = vec(0.95, 1.15, 0.45)
            let glint = sphereNode(0.035, .white, emission: .white)
            glint.position = vec(0.035, 0.045, 0.06)
            eye.addChildNode(glint)
            holder.addChildNode(eye)
            eyesGroup.addChildNode(holder)
            eyeHolders.append(holder)
        }

        // Cheeks
        for x in [-0.56, 0.56] as [CGFloat] {
            let cheek = sphereNode(0.13, Character.cheekColor, shine: 0)
            cheek.geometry?.firstMaterial?.transparency = 0.85
            cheek.scale = vec(1, 0.6, 0.3)
            cheek.position = vec(x, -0.08, 0.8)
            body.addChildNode(cheek)
        }

        // Mouth (smile) and an "o" mouth for surprise
        let smile = SCNShape(path: smilePath(), extrusionDepth: 0.03)
        smile.firstMaterial = toyMaterial(Character.inkColor)
        mouth = SCNNode(geometry: smile)
        mouth.position = vec(0, -0.04, 0.985)
        body.addChildNode(mouth)

        openMouth = sphereNode(0.07, NSColor(hex: 0x8A3B4A))
        openMouth.scale = vec(1, 1.2, 0.35)
        openMouth.position = vec(0, -0.1, 0.97)
        openMouth.isHidden = true
        body.addChildNode(openMouth)

        // Sprout
        sprout.position = vec(0, 1.83, 0)
        let stem = SCNNode(geometry: SCNCylinder(radius: 0.03, height: 0.3))
        stem.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x5FA552))
        stem.position = vec(0, 0.13, 0)
        sprout.addChildNode(stem)
        for side in [-1, 1] as [CGFloat] {
            let leaf = sphereNode(0.17, Character.leafColor, shine: 0.35)
            leaf.scale = vec(1, 0.28, 0.6)
            leaf.position = vec(side * 0.16, 0.3, 0)
            leaf.eulerAngles.z = side * 0.45
            sprout.addChildNode(leaf)
        }
        squash.addChildNode(sprout)

        // Arms (little nubs)
        leftArm = sphereNode(0.17, Character.bodyColor)
        leftArm.scale = vec(0.8, 1, 0.8)
        rightArm = sphereNode(0.17, Character.bodyColor)
        rightArm.scale = vec(0.8, 1, 0.8)
        leftArm.position = leftArmRest
        rightArm.position = rightArmRest
        squash.addChildNode(leftArm)
        squash.addChildNode(rightArm)

        // Feet
        for x in [-0.42, 0.42] as [CGFloat] {
            let foot = sphereNode(0.24, Character.footColor)
            foot.scale = vec(1, 0.55, 1.25)
            foot.position = vec(x, -0.95, 0.25)
            tilt.addChildNode(foot)
            feet.append(foot)
        }

        squash.addChildNode(accessory)
        scene.rootNode.addChildNode(effects)

        startIdleLoops()
    }

    // MARK: - Idle loops

    private func startIdleLoops() {
        let up = scaleAction(from: vec(1, 1, 1), to: vec(0.985, 1.03, 0.985), 1.4)
        let down = scaleAction(from: vec(0.985, 1.03, 0.985), to: vec(1, 1, 1), 1.4)
        breath.runAction(.repeatForever(.sequence([up, down])), forKey: "breath")

        let sway = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.14, duration: 1.3, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: -0.14, duration: 1.3, usesShortestUnitArc: true),
        ])
        sway.timingMode = .easeInEaseOut
        sprout.runAction(.repeatForever(sway), forKey: "sway")

        scheduleBlink()
    }

    private func scheduleBlink() {
        let delay = Double.random(in: 2.0...5.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            if !self.isSleepingNow { self.blink(double: Double.random(in: 0...1) < 0.2) }
            self.scheduleBlink()
        }
    }

    var isSleepingNow: Bool { sleepy && Date() > awakeUntil }

    func blink(double: Bool = false) {
        let once = SCNAction.sequence([
            scaleAction(from: vec(1, 1, 1), to: vec(1, 0.1, 1), 0.06),
            scaleAction(from: vec(1, 0.1, 1), to: vec(1, 1, 1), 0.09),
        ])
        let act = double ? SCNAction.sequence([once, .wait(duration: 0.1), once]) : once
        eyeHolders.forEach { $0.runAction(act, forKey: "eyes") }
    }

    /// Random little behaviours; called periodically by the controller.
    func idleTick() {
        guard !busy, !dragging else { return }
        if isSleepingNow {
            if Double.random(in: 0...1) < 0.3 { yawn() }
            return
        }
        switch Int.random(in: 0..<6) {
        case 0: hop()
        case 1: wave()
        case 2, 3: lookAround()
        case 4: wiggleSprout()
        default: dance()
        }
    }

    // MARK: - Per-frame update

    /// `target` is the cursor direction in [-1, 1]; called ~60 times per second.
    func update(lookTarget target: CGPoint) {
        var t = target
        if let o = lookOverride {
            if Date() < o.1 { t = o.0 } else { lookOverride = nil }
        }
        if isSleepingNow { t = CGPoint(x: 0, y: -0.4) }
        look.x += (t.x - look.x) * 0.12
        look.y += (t.y - look.y) * 0.12
        eyesGroup.position = vec(look.x * 0.09, look.y * 0.06, 0)
        dragLean *= 0.9
        tilt.eulerAngles = vec(-look.y * 0.16, look.x * 0.35, dragLean)

        // Shadow shrinks while Bao is in the air
        let h = max(0, root.presentation.position.y)
        let s = max(0.4, 1 - h * 0.5)
        shadow.scale = vec(s, 0.55 * s, 1)
        shadow.opacity = max(0.3, 1 - h * 0.6)
    }

    // MARK: - Reactions

    private func squashBounce() -> SCNAction {
        .sequence([
            scaleAction(from: vec(1, 1, 1), to: vec(1.2, 0.76, 1.2), 0.08),
            scaleAction(from: vec(1.2, 0.76, 1.2), to: vec(0.9, 1.13, 0.9), 0.11),
            scaleAction(from: vec(0.9, 1.13, 0.9), to: vec(1.05, 0.95, 1.05), 0.09),
            scaleAction(from: vec(1.05, 0.95, 1.05), to: vec(1, 1, 1), 0.09),
        ])
    }

    func hop(height: CGFloat = 0.5) {
        let up = SCNAction.moveBy(x: 0, y: height, z: 0, duration: 0.2); up.timingMode = .easeOut
        let down = SCNAction.moveBy(x: 0, y: -height, z: 0, duration: 0.2); down.timingMode = .easeIn
        squash.runAction(.sequence([
            scaleAction(from: vec(1, 1, 1), to: vec(1.12, 0.85, 1.12), 0.08),
            scaleAction(from: vec(1.12, 0.85, 1.12), to: vec(0.92, 1.1, 0.92), 0.1),
            .wait(duration: 0.22),
            squashBounce(),
        ]), forKey: "squash")
        root.runAction(.sequence([.wait(duration: 0.08), up, down]), forKey: "hop")
    }

    func poke() {
        wake(for: 4)
        squash.runAction(squashBounce(), forKey: "squash")
        happyEyes(0.8)
        mouth.isHidden = true
        openMouth.isHidden = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.mouth.isHidden = false
            self?.openMouth.isHidden = true
        }
        for i in 0..<Int.random(in: 1...3) {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.15) { [weak self] in
                self?.spawnHeart()
            }
        }
    }

    func spin() {
        wake(for: 4)
        busy = true
        hop(height: 0.7)
        let spin = SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 0.55)
        spin.timingMode = .easeInEaseOut
        root.runAction(spin) { [weak self] in self?.busy = false }
        happyEyes(0.9)
    }

    func happyEyes(_ duration: TimeInterval) {
        let act = SCNAction.sequence([
            scaleAction(from: vec(1, 1, 1), to: vec(1.15, 0.25, 1), 0.08),
            .wait(duration: duration),
            scaleAction(from: vec(1.15, 0.25, 1), to: vec(1, 1, 1), 0.12),
        ])
        eyeHolders.forEach { $0.runAction(act, forKey: "eyes") }
    }

    func wave() {
        busy = true
        let arm = rightArm
        let base = rightArmRest
        if weather == .rain { busy = false; return }   // holding the umbrella
        let upPos = vec(base.x + 0.15, base.y + 0.55, base.z)
        let wiggle = SCNAction.sequence([
            .move(to: vec(upPos.x + 0.12, upPos.y, upPos.z), duration: 0.14),
            .move(to: vec(upPos.x - 0.06, upPos.y + 0.05, upPos.z), duration: 0.14),
        ])
        arm.runAction(.sequence([
            .move(to: upPos, duration: 0.15),
            .repeat(wiggle, count: 3),
            .move(to: base, duration: 0.2),
        ])) { [weak self] in self?.busy = false }
        happyEyes(0.9)
    }

    func lookAround() {
        let p = CGPoint(x: CGFloat.random(in: -1...1), y: CGFloat.random(in: -0.6...0.8))
        lookOverride = (p, Date().addingTimeInterval(1.3))
    }

    func wiggleSprout() {
        sprout.removeAction(forKey: "sway")
        let w = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.35, duration: 0.08, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: -0.35, duration: 0.08, usesShortestUnitArc: true),
        ])
        sprout.runAction(.sequence([.repeat(w, count: 4), .rotateTo(x: 0, y: 0, z: 0, duration: 0.1, usesShortestUnitArc: true)])) { [weak self] in
            guard let self else { return }
            let sway = SCNAction.sequence([
                .rotateTo(x: 0, y: 0, z: 0.14, duration: 1.3, usesShortestUnitArc: true),
                .rotateTo(x: 0, y: 0, z: -0.14, duration: 1.3, usesShortestUnitArc: true),
            ])
            sway.timingMode = .easeInEaseOut
            self.sprout.runAction(.repeatForever(sway), forKey: "sway")
        }
    }

    func dance() {
        busy = true
        let step = SCNAction.sequence([
            .group([.moveBy(x: 0.18, y: 0, z: 0, duration: 0.18), .rotateTo(x: 0, y: 0, z: -0.12, duration: 0.18, usesShortestUnitArc: true)]),
            .group([.moveBy(x: -0.18, y: 0, z: 0, duration: 0.18), .rotateTo(x: 0, y: 0, z: 0, duration: 0.18, usesShortestUnitArc: true)]),
            .group([.moveBy(x: -0.18, y: 0, z: 0, duration: 0.18), .rotateTo(x: 0, y: 0, z: 0.12, duration: 0.18, usesShortestUnitArc: true)]),
            .group([.moveBy(x: 0.18, y: 0, z: 0, duration: 0.18), .rotateTo(x: 0, y: 0, z: 0, duration: 0.18, usesShortestUnitArc: true)]),
        ])
        root.runAction(.repeat(step, count: 2)) { [weak self] in self?.busy = false }
        happyEyes(1.3)
    }

    func yawn() {
        mouth.isHidden = true
        openMouth.isHidden = false
        openMouth.runAction(.sequence([
            scaleAction(from: vec(1, 1.2, 0.35), to: vec(1.3, 2.0, 0.35), 0.6),
            .wait(duration: 0.4),
            scaleAction(from: vec(1.3, 2.0, 0.35), to: vec(1, 1.2, 0.35), 0.4),
        ])) { [weak self] in
            self?.openMouth.isHidden = true
            self?.mouth.isHidden = false
        }
    }

    // MARK: - Dragging

    func beginDrag() {
        dragging = true
        wake(for: 5)
        squash.runAction(scaleAction(from: vec(1, 1, 1), to: vec(0.92, 1.1, 0.92), 0.12), forKey: "squash")
        mouth.isHidden = true
        openMouth.isHidden = false
        // Little legs dangle, arms go up "wheee"
        for f in feet { f.runAction(.moveBy(x: 0, y: -0.12, z: 0, duration: 0.15)) }
        leftArm.runAction(.move(to: vec(leftArmRest.x - 0.1, leftArmRest.y + 0.45, leftArmRest.z), duration: 0.15))
        if weather != .rain {
            rightArm.runAction(.move(to: vec(rightArmRest.x + 0.1, rightArmRest.y + 0.45, rightArmRest.z), duration: 0.15))
        }
    }

    func dragMoved(dx: CGFloat) {
        dragLean = max(-0.5, min(0.5, dragLean - dx * 0.02))
    }

    func endDrag() {
        dragging = false
        for f in feet { f.runAction(.moveBy(x: 0, y: 0.12, z: 0, duration: 0.12)) }
        leftArm.runAction(.move(to: leftArmRest, duration: 0.2))
        if weather != .rain { rightArm.runAction(.move(to: rightArmRest, duration: 0.2)) }
        squash.runAction(.sequence([
            scaleAction(from: vec(0.92, 1.1, 0.92), to: vec(1, 1, 1), 0.05),
            squashBounce(),
        ]), forKey: "squash")
        openMouth.isHidden = true
        mouth.isHidden = false
    }

    // MARK: - Sleep

    private func wake(for seconds: TimeInterval) {
        awakeUntil = Date().addingTimeInterval(seconds)
        applyEyeOpenness()
        if sleepy {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.05) { [weak self] in
                self?.applyEyeOpenness()
            }
        }
    }

    private func applyEyeOpenness() {
        let target: CGFloat = isSleepingNow ? 0.18 : 1
        eyesGroup.runAction(scaleAction(from: eyesGroup.scale, to: vec(1, target, 1), 0.3))
        let slow = isSleepingNow
        breath.speed = slow ? 0.55 : 1
    }

    // MARK: - Floating bits

    func spawnHeart() {
        let shape = SCNShape(path: heartPath(), extrusionDepth: 0.15)
        shape.chamferRadius = 0.04
        shape.firstMaterial = toyMaterial(NSColor(hex: 0xFF6F91), shine: 0.5, emission: NSColor(hex: 0x5A1020))
        let n = SCNNode(geometry: shape)
        n.scale = vec(0.4, 0.4, 0.4)
        let x = CGFloat.random(in: -0.8...0.8)
        n.position = vec(x, 1.0, 0.8)
        scene.rootNode.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .moveBy(x: x * 0.4, y: 1.3, z: 0, duration: 1.1),
                .sequence([.wait(duration: 0.6), .fadeOut(duration: 0.5)]),
                .rotateBy(x: 0, y: CGFloat.random(in: -1...1), z: 0, duration: 1.1),
            ]),
            .removeFromParentNode(),
        ]))
    }

    private func spawnZ() {
        let text = SCNText(string: "z", extrusionDepth: 1)
        text.font = NSFont.systemFont(ofSize: 10, weight: .heavy)
        text.flatness = 0.1
        text.firstMaterial = toyMaterial(NSColor(hex: 0x8FA2F0), emission: NSColor(hex: 0x223366))
        let n = SCNNode(geometry: text)
        n.scale = vec(0.035, 0.035, 0.035)
        n.position = vec(0.6, 1.0, 0.6)
        n.opacity = 0
        effects.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .moveBy(x: 0.5, y: 1.0, z: 0, duration: 2.2),
                .scale(to: 0.06, duration: 2.2),
                .sequence([.fadeIn(duration: 0.4), .wait(duration: 1.2), .fadeOut(duration: 0.6)]),
            ]),
            .removeFromParentNode(),
        ]))
    }

    // MARK: - Weather

    func setWeather(_ kind: WeatherKind, animated: Bool = true) {
        weather = kind
        accessory.childNodes.forEach { $0.removeFromParentNode() }
        effects.removeAllActions()
        effects.childNodes.forEach { $0.removeFromParentNode() }
        flashLight.light?.intensity = 0
        sprout.isHidden = false
        rightArm.removeAllActions()
        rightArm.position = rightArmRest
        sleepy = false

        switch kind {
        case .sunny: buildSunny()
        case .cloudy: buildCloud(dark: false)
        case .rain: buildRain()
        case .snow: buildSnow()
        case .storm: buildStorm()
        case .night: buildNight()
        }
        applyEyeOpenness()
        if animated && !dragging { hop(height: 0.35) }
    }

    private func buildSunny() {
        // Sunglasses
        let glasses = SCNNode()
        for x in [-0.33, 0.33] as [CGFloat] {
            let lens = SCNNode(geometry: SCNCylinder(radius: 0.2, height: 0.05))
            lens.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x1E1E2A), shine: 0.9)
            lens.eulerAngles.x = .pi / 2
            lens.scale = vec(1, 1, 0.85)
            lens.position = vec(x, 0.12, 0.97)
            glasses.addChildNode(lens)
        }
        let bridge = SCNNode(geometry: SCNBox(width: 0.28, height: 0.04, length: 0.04, chamferRadius: 0.02))
        bridge.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x1E1E2A))
        bridge.position = vec(0, 0.17, 1.0)
        glasses.addChildNode(bridge)
        glasses.position = body.position
        glasses.scale = body.scale
        accessory.addChildNode(glasses)

        // Spinning sun in the corner
        let sun = SCNNode()
        let core = sphereNode(0.3, NSColor(hex: 0xFFD54A), emission: NSColor(hex: 0xFFB300))
        sun.addChildNode(core)
        for i in 0..<8 {
            let ray = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.2))
            ray.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0xFFC83D), emission: NSColor(hex: 0xFFA000))
            let a = CGFloat(i) / 8 * .pi * 2
            ray.position = vec(cos(a) * 0.45, sin(a) * 0.45, 0)
            ray.eulerAngles.z = a - .pi / 2
            sun.addChildNode(ray)
        }
        sun.position = vec(1.35, 2.0, -0.6)
        sun.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -.pi * 2, duration: 12)))
        let pulse = SCNAction.sequence([.scale(to: 1.08, duration: 1.2), .scale(to: 1.0, duration: 1.2)])
        pulse.timingMode = .easeInEaseOut
        core.runAction(.repeatForever(pulse))
        effects.addChildNode(sun)
    }

    @discardableResult
    private func buildCloud(dark: Bool) -> SCNNode {
        let cloud = SCNNode()
        let color = dark ? NSColor(hex: 0x8C93A6) : NSColor(hex: 0xF7F9FC)
        let puffs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, 0, 0, 0.45), (-0.48, -0.1, 0, 0.34), (0.5, -0.08, 0, 0.36),
            (0.18, 0.26, -0.05, 0.32), (-0.22, 0.2, 0.05, 0.28),
        ]
        for (x, y, z, r) in puffs {
            let p = sphereNode(r, color, shine: 0.05)
            p.position = vec(x, y, z)
            cloud.addChildNode(p)
        }
        cloud.scale = vec(0.85, 0.75, 0.75)
        cloud.position = vec(0.15, 2.15, -0.2)
        let drift = SCNAction.sequence([
            .moveBy(x: 0.35, y: 0.05, z: 0, duration: 2.5),
            .moveBy(x: -0.35, y: -0.05, z: 0, duration: 2.5),
        ])
        drift.timingMode = .easeInEaseOut
        cloud.runAction(.repeatForever(drift))
        effects.addChildNode(cloud)
        return cloud
    }

    private func rainSystem(rate: CGFloat) -> SCNParticleSystem {
        let ps = SCNParticleSystem()
        ps.particleImage = radialDot(size: 32, hardness: 0.3)
        ps.particleColor = NSColor(srgbRed: 0.55, green: 0.72, blue: 1.0, alpha: 0.85)
        ps.particleSize = 0.035
        ps.stretchFactor = 0.06
        ps.birthRate = rate
        ps.particleLifeSpan = 0.75
        ps.particleVelocity = 5.5
        ps.emittingDirection = vec(0, -1, 0)
        ps.spreadingAngle = 3
        ps.emitterShape = SCNBox(width: 5, height: 0.01, length: 1.6, chamferRadius: 0)
        ps.blendMode = .alpha
        ps.warmupDuration = 1
        return ps
    }

    private func buildUmbrella() {
        let u = SCNNode()
        let handle = SCNNode(geometry: SCNCylinder(radius: 0.03, height: 1.75))
        handle.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x7A5A44))
        handle.position = vec(0, 0.85, 0)
        u.addChildNode(handle)
        let hook = SCNNode(geometry: SCNTorus(ringRadius: 0.08, pipeRadius: 0.03))
        hook.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x7A5A44))
        hook.eulerAngles.x = .pi / 2
        hook.position = vec(-0.08, 0.0, 0)
        u.addChildNode(hook)
        let canopyGeo = SCNCone(topRadius: 0, bottomRadius: 1.3, height: 0.5)
        canopyGeo.radialSegmentCount = 8     // 8 panels like a real umbrella
        let mats: [SCNMaterial] = [toyMaterial(NSColor(hex: 0xFFC94D), shine: 0.4)]
        mats[0].isDoubleSided = true
        canopyGeo.materials = mats
        let canopy = SCNNode(geometry: canopyGeo)
        canopy.position = vec(0, 1.85, 0)
        u.addChildNode(canopy)
        let tip = sphereNode(0.06, NSColor(hex: 0xFF8FA3))
        tip.position = vec(0, 2.13, 0)
        u.addChildNode(tip)
        u.position = vec(1.0, 0.7, 0.2)
        u.eulerAngles.z = 0.22
        accessory.addChildNode(u)
        let sway = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.28, duration: 1.4, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: 0.16, duration: 1.4, usesShortestUnitArc: true),
        ])
        sway.timingMode = .easeInEaseOut
        u.runAction(.repeatForever(sway))

        // Right arm holds the handle
        rightArm.position = vec(1.02, 0.85, 0.25)
    }

    private func buildRain() {
        buildUmbrella()
        let emitter = SCNNode()
        emitter.position = vec(0, 2.9, 0)
        emitter.addParticleSystem(rainSystem(rate: 160))
        effects.addChildNode(emitter)
    }

    private func buildSnow() {
        // Beanie with pompom
        let hat = SCNNode()
        let dome = sphereNode(0.8, NSColor(hex: 0xE5546C), shine: 0.05)
        dome.scale = vec(1.1, 0.78, 1.06)
        dome.position = vec(0, 1.48, 0)
        hat.addChildNode(dome)
        let brim = SCNNode(geometry: SCNTorus(ringRadius: 0.86, pipeRadius: 0.13))
        brim.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0xF6F1EA), shine: 0.05)
        brim.scale = vec(1.04, 1, 1.0)
        brim.position = vec(0, 1.45, 0)
        hat.addChildNode(brim)
        let pom = sphereNode(0.19, NSColor(hex: 0xF6F1EA), shine: 0.05)
        pom.position = vec(0, 2.15, 0)
        hat.addChildNode(pom)
        accessory.addChildNode(hat)
        sprout.isHidden = true

        let ps = SCNParticleSystem()
        ps.particleImage = radialDot(size: 32, hardness: 0.45)
        ps.particleColor = .white
        ps.particleSize = 0.07
        ps.particleSizeVariation = 0.04
        ps.birthRate = 22
        ps.particleLifeSpan = 6
        ps.particleVelocity = 0.55
        ps.particleVelocityVariation = 0.2
        ps.emittingDirection = vec(0, -1, 0)
        ps.spreadingAngle = 25
        ps.emitterShape = SCNBox(width: 5, height: 0.01, length: 1.6, chamferRadius: 0)
        ps.blendMode = .alpha
        ps.warmupDuration = 6
        let emitter = SCNNode()
        emitter.position = vec(0, 2.9, 0)
        emitter.addParticleSystem(ps)
        effects.addChildNode(emitter)
    }

    private func buildStorm() {
        buildUmbrella()
        let cloud = buildCloud(dark: true)
        cloud.position = vec(-0.4, 2.3, -0.6)
        let emitter = SCNNode()
        emitter.position = vec(0, 2.9, 0)
        emitter.addParticleSystem(rainSystem(rate: 260))
        effects.addChildNode(emitter)

        let bolt = SCNNode(geometry: SCNShape(path: boltPath(), extrusionDepth: 0.06))
        bolt.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0xFFE45C), emission: NSColor(hex: 0xFFD400))
        bolt.position = vec(-0.1, -0.15, 0.2)
        bolt.scale = vec(1.3, 1.3, 1.3)
        bolt.opacity = 0
        cloud.addChildNode(bolt)

        let flash = SCNAction.run { [weak self] _ in
            guard let self else { return }
            bolt.runAction(.sequence([.fadeIn(duration: 0.03), .wait(duration: 0.12), .fadeOut(duration: 0.05),
                                      .wait(duration: 0.08), .fadeIn(duration: 0.03), .wait(duration: 0.1), .fadeOut(duration: 0.2)]))
            let light = self.flashLight
            light.runAction(.sequence([
                .customAction(duration: 0.1) { n, _ in n.light?.intensity = 2200 },
                .customAction(duration: 0.08) { n, _ in n.light?.intensity = 0 },
                .customAction(duration: 0.1) { n, _ in n.light?.intensity = 1600 },
                .customAction(duration: 0.01) { n, _ in n.light?.intensity = 0 },
            ]))
            // Startled!
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                if !self.busy && !self.dragging {
                    self.squash.runAction(self.squashBounce(), forKey: "squash")
                    self.eyeHolders.forEach { $0.runAction(scaleAction(from: vec(1, 1, 1), to: vec(1.2, 1.25, 1), 0.08)) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        self.eyeHolders.forEach { $0.runAction(scaleAction(from: vec(1.2, 1.25, 1), to: vec(1, 1, 1), 0.2)) }
                    }
                }
            }
        }
        effects.runAction(.repeatForever(.sequence([
            .wait(duration: 4, withRange: 4),
            flash,
        ])))
    }

    private func buildNight() {
        sleepy = true
        // Nightcap
        let cap = SCNNode()
        let cone = SCNNode(geometry: SCNCone(topRadius: 0.02, bottomRadius: 0.78, height: 1.2))
        cone.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0x7C8CE0), shine: 0.05)
        cone.position = vec(0.15, 2.0, 0)
        cone.eulerAngles.z = -0.55
        let pom = sphereNode(0.16, NSColor(hex: 0xFFF3C4), shine: 0.05)
        pom.position = vec(0, 0.62, 0)
        cone.addChildNode(pom)
        cap.addChildNode(cone)
        let brim = SCNNode(geometry: SCNTorus(ringRadius: 0.84, pipeRadius: 0.12))
        brim.geometry?.firstMaterial = toyMaterial(NSColor(hex: 0xF6F1EA), shine: 0.05)
        brim.position = vec(0, 1.5, 0)
        brim.eulerAngles.z = -0.12
        cap.addChildNode(brim)
        accessory.addChildNode(cap)
        sprout.isHidden = true

        // Moon and twinkling stars
        let moon = sphereNode(0.26, NSColor(hex: 0xFFF1B0), emission: NSColor(hex: 0x9A8A40))
        moon.position = vec(-1.35, 2.0, -0.6)
        effects.addChildNode(moon)
        let stars: [(CGFloat, CGFloat)] = [(-0.7, 2.4), (1.2, 2.2), (1.55, 1.4), (-1.6, 1.2)]
        for (i, (x, y)) in stars.enumerated() {
            let s = sphereNode(0.045, NSColor(hex: 0xFFF6D0), emission: NSColor(hex: 0xFFF6D0))
            s.position = vec(x, y, -0.5)
            let tw = SCNAction.sequence([.fadeOpacity(to: 0.2, duration: 0.8 + Double(i) * 0.2),
                                         .fadeOpacity(to: 1, duration: 0.8 + Double(i) * 0.2)])
            s.runAction(.repeatForever(tw))
            effects.addChildNode(s)
        }
        effects.runAction(.repeatForever(.sequence([
            .wait(duration: 1.4),
            .run { [weak self] _ in
                DispatchQueue.main.async { if self?.isSleepingNow == true { self?.spawnZ() } }
            },
        ])))
    }
}
