import AppKit
import SceneKit

enum ScreenEdge: String { case left, right, top, bottom }

/// "Bao": a chubby needle-felted teddy bear, built from SceneKit shapes with a procedural wool texture.
final class Character {
    // Felt palette
    static let fur: UInt32 = 0xDDAC7C
    static let belly: UInt32 = 0xF0D6A8
    static let muzzle: UInt32 = 0xE9C094
    static let innerEar: UInt32 = 0xEDC29A
    static let blush: UInt32 = 0xDC8B6E
    static let brow: UInt32 = 0x8C6246
    static let ink = NSColor(hex: 0x2A1A15)

    let scene = SCNScene()

    // Hierarchy: pose (edge cling) > root (hop/spin) > tilt (look/drag lean) > breath (idle) > squash (reactions)
    let pose = SCNNode()
    let root = SCNNode()
    let tilt = SCNNode()
    let breath = SCNNode()
    let squash = SCNNode()
    let head = SCNNode()
    let eyesGroup = SCNNode()
    var eyeHolders: [SCNNode] = []
    var ears: [SCNNode] = []
    let mouth: SCNNode
    let openMouth: SCNNode
    let leftArm = SCNNode()     // shoulder pivots
    let rightArm = SCNNode()
    var legs: [SCNNode] = []
    let shadow: SCNNode

    let headWear = SCNNode()    // hats, glasses (follow the head)
    let accessory = SCNNode()   // umbrella (held in the right paw)
    let effects = SCNNode()     // rain, sun, clouds (fixed in the window)
    let flashLight = SCNNode()

    private(set) var weather: WeatherKind = .sunny
    private(set) var sleepy = false
    private(set) var clingEdge: ScreenEdge?
    private var awakeUntil = Date.distantPast
    var busy = false
    var dragging = false

    private var look = CGPoint.zero
    /// Sun, moon, clouds and stars, with their positions for Bao standing upright.
    private var sky: [(holder: SCNNode, home: SCNVector3)] = []
    private var lookOverride: (CGPoint, Date)?
    private var dragLean: CGFloat = 0

    /// Where the paws grip the screen edge, in `pose` space before rotation.
    static let gripPoint = SCNVector3(0, 0.25, 0.5)

    static func poseAngle(_ edge: ScreenEdge?) -> CGFloat {
        switch edge {
        case .left: return -.pi / 2      // feet off-screen to the left, face peeking in
        case .right: return .pi / 2
        case .top: return .pi           // upside down, peeking down from the top
        case .bottom, .none: return 0   // peeking up over the bottom edge
        }
    }

    init() {
        scene.background.contents = NSColor.clear

        let cam = SCNCamera()
        cam.fieldOfView = 34
        cam.zNear = 0.1
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = vec(0, 0.5, 9.4)
        camNode.look(at: vec(0, 0.5, 0))
        scene.rootNode.addChildNode(camNode)

        // Soft studio lighting for a plush toy
        let ambient = SCNLight(); ambient.type = .ambient; ambient.intensity = 430
        ambient.color = NSColor(hex: 0xFFF1E4)
        let a = SCNNode(); a.light = ambient; scene.rootNode.addChildNode(a)
        let key = SCNLight(); key.type = .directional; key.intensity = 820
        key.color = NSColor(hex: 0xFFF6EC)
        let k = SCNNode(); k.light = key; k.eulerAngles = vec(-0.65, -0.45, 0)
        scene.rootNode.addChildNode(k)
        let fill = SCNLight(); fill.type = .directional; fill.intensity = 260
        fill.color = NSColor(hex: 0xFFE2CC)
        let f = SCNNode(); f.light = fill; f.eulerAngles = vec(-0.2, 0.8, 0)
        scene.rootNode.addChildNode(f)

        let flash = SCNLight(); flash.type = .omni; flash.intensity = 0
        flash.color = NSColor(hex: 0xE8F0FF)
        flashLight.light = flash
        flashLight.position = vec(0, 3, 3)
        scene.rootNode.addChildNode(flashLight)

        // Ground shadow
        let plane = SCNPlane(width: 2.4, height: 2.4)
        let sm = SCNMaterial()
        sm.diffuse.contents = radialDot(color: NSColor(white: 0, alpha: 0.25))
        sm.lightingModel = .constant
        sm.writesToDepthBuffer = false
        plane.firstMaterial = sm
        shadow = SCNNode(geometry: plane)
        shadow.eulerAngles.x = -.pi / 2
        shadow.position = vec(0, -1.02, 0)
        shadow.scale = vec(1, 0.55, 1)
        scene.rootNode.addChildNode(shadow)

        scene.rootNode.addChildNode(pose)
        pose.addChildNode(root)
        root.addChildNode(tilt)
        tilt.addChildNode(breath)
        breath.position = vec(0, -1, 0)    // squash from the feet
        breath.addChildNode(squash)

        // Legs (short and stubby, don't squash)
        for x in [-0.27, 0.27] as [CGFloat] {
            let leg = feltBall(0.24, Character.fur, tiling: 2)
            leg.scale = vec(1, 1.3, 1.05)
            leg.position = vec(x, -0.72, 0.02)
            tilt.addChildNode(leg)
            legs.append(leg)
        }

        // Body + lighter round belly
        let body = feltBall(0.62, Character.fur, tiling: 3)
        body.scale = vec(1, 1.1, 0.88)
        body.position = vec(0, 0.78, 0)
        squash.addChildNode(body)
        let tummy = feltBall(0.47, Character.belly, tiling: 2.5)
        tummy.scale = vec(1, 1.12, 0.42)
        tummy.position = vec(0, 0.72, 0.42)
        squash.addChildNode(tummy)

        // Arms stick out to the sides
        for (pivot, side) in [(leftArm, -1.0), (rightArm, 1.0)] as [(SCNNode, CGFloat)] {
            pivot.position = vec(side * 0.5, 1.22, 0.05)
            let arm = feltBall(0.21, Character.fur, tiling: 2)
            arm.scale = vec(1.55, 0.88, 0.88)
            arm.position = vec(side * 0.3, 0, 0)
            pivot.addChildNode(arm)
            squash.addChildNode(pivot)
        }

        // Big round head
        head.position = vec(0, 1.95, 0)
        squash.addChildNode(head)
        let skull = feltBall(0.85, Character.fur, tiling: 4)
        skull.scale = vec(1.1, 0.95, 0.9)
        head.addChildNode(skull)

        // Ears
        for side in [-1.0, 1.0] as [CGFloat] {
            let ear = SCNNode()
            ear.position = vec(side * 0.68, 0.62, -0.08)
            ear.eulerAngles.z = -side * 0.35
            let outer = feltBall(0.3, Character.fur, tiling: 2)
            outer.scale = vec(1, 0.95, 0.62)
            ear.addChildNode(outer)
            let inner = feltBall(0.18, Character.innerEar, tiling: 1.5)
            inner.scale = vec(1, 1, 0.35)
            inner.position = vec(-side * 0.02, -0.02, 0.14)
            ear.addChildNode(inner)
            head.addChildNode(ear)
            ears.append(ear)
        }

        // Face: surface of the head ellipsoid (semi-axes 0.935, 0.8075, 0.765)
        func faceZ(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            0.765 * sqrt(max(0, 1 - pow(x / 0.935, 2) - pow(y / 0.8075, 2)))
        }

        // Tiny shiny eyes (followed by the cursor)
        head.addChildNode(eyesGroup)
        for x in [-0.3, 0.3] as [CGFloat] {
            let holder = SCNNode()
            holder.position = vec(x, -0.02, faceZ(x, -0.02))
            let eye = sphereNode(0.072, Character.ink, shine: 0.9)
            eye.geometry?.firstMaterial?.shininess = 0.8
            eye.scale = vec(1, 1.08, 0.55)
            let glint = sphereNode(0.024, .white, emission: .white)
            glint.position = vec(0.025, 0.03, 0.04)
            eye.addChildNode(glint)
            holder.addChildNode(eye)
            eyesGroup.addChildNode(holder)
            eyeHolders.append(holder)
        }

        // Little bump eyebrows
        for x in [-0.32, 0.32] as [CGFloat] {
            let b = feltBall(0.07, Character.brow, tiling: 1)
            b.scale = vec(1.1, 0.85, 0.6)
            b.position = vec(x, 0.28, faceZ(x, 0.28) - 0.005)
            head.addChildNode(b)
        }

        // Muzzle, nose, mouth
        let snout = feltBall(0.24, Character.muzzle, tiling: 1.5)
        snout.scale = vec(1.15, 0.8, 0.45)
        snout.position = vec(0, -0.17, 0.66)
        head.addChildNode(snout)
        let nose = sphereNode(0.055, Character.ink, shine: 0.7)
        nose.scale = vec(1.35, 0.85, 0.6)
        nose.position = vec(0, -0.07, 0.765)
        head.addChildNode(nose)

        let smile = SCNShape(path: smilePath(), extrusionDepth: 0.02)
        smile.firstMaterial = toyMaterial(Character.ink)
        mouth = SCNNode(geometry: smile)
        mouth.scale = vec(0.55, 0.55, 1)
        mouth.position = vec(0, -0.17, 0.77)
        head.addChildNode(mouth)
        openMouth = sphereNode(0.05, NSColor(hex: 0x7A3440))
        openMouth.scale = vec(1, 1.2, 0.35)
        openMouth.position = vec(0, -0.21, 0.765)
        openMouth.isHidden = true
        head.addChildNode(openMouth)

        // Big rosy felt cheeks
        for x in [-0.5, 0.5] as [CGFloat] {
            let c = feltBall(0.25, Character.blush, tiling: 1.5)
            c.scale = vec(1, 0.9, 0.55)
            c.position = vec(x, -0.24, faceZ(x, -0.24) - 0.075)
            head.addChildNode(c)
        }

        head.addChildNode(headWear)
        squash.addChildNode(accessory)
        scene.rootNode.addChildNode(effects)

        applyArmPose(animated: false)
        startBreathing(slow: false)
        scheduleBlink()
    }

    // MARK: - Idle

    private func startBreathing(slow: Bool) {
        let d: TimeInterval = slow ? 2.4 : 1.4
        let up = scaleAction(from: vec(1, 1, 1), to: vec(0.985, 1.03, 0.985), d)
        let down = scaleAction(from: vec(0.985, 1.03, 0.985), to: vec(1, 1, 1), d)
        breath.removeAction(forKey: "breath")
        breath.scale = vec(1, 1, 1)
        breath.runAction(.repeatForever(.sequence([up, down])), forKey: "breath")
    }

    private func scheduleBlink() {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double.random(in: 2.0...5.5)) { [weak self] in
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

    func idleTick() {
        guard !busy, !dragging else { return }
        if isSleepingNow {
            if Double.random(in: 0...1) < 0.3 { yawn() }
            return
        }
        if clingEdge != nil {
            switch Int.random(in: 0..<4) {
            case 0: lookAround()
            case 1: earWiggle()
            case 2: headTilt()
            default: peekBob()
            }
            return
        }
        switch Int.random(in: 0..<7) {
        case 0: hop()
        case 1: wave()
        case 2, 3: lookAround()
        case 4: earWiggle()
        case 5: headTilt()
        default: dance()
        }
    }

    // MARK: - Per frame

    func update(lookTarget target: CGPoint) {
        var t = target
        if let o = lookOverride {
            if Date() < o.1 { t = o.0 } else { lookOverride = nil }
        }
        if clingEdge != nil {
            // Rotate the screen-space direction into Bao's own (rotated) frame.
            let a = -Character.poseAngle(clingEdge)
            t = CGPoint(x: t.x * cos(a) - t.y * sin(a), y: t.x * sin(a) + t.y * cos(a))
        }
        if isSleepingNow { t = CGPoint(x: 0, y: -0.4) }
        look.x += (t.x - look.x) * 0.12
        look.y += (t.y - look.y) * 0.12
        eyesGroup.position = vec(look.x * 0.07, look.y * 0.05, 0)
        dragLean *= 0.9
        let k: CGFloat = clingEdge == nil ? 1 : 0.5
        tilt.eulerAngles = vec(-look.y * 0.14 * k, look.x * 0.32 * k, dragLean)

        if clingEdge == nil {
            let h = max(0, root.presentation.position.y)
            let s = max(0.4, 1 - h * 0.5)
            shadow.scale = vec(s, 0.55 * s, 1)
            shadow.opacity = max(0.3, 1 - h * 0.6)
        } else {
            shadow.opacity = 0
        }
    }

    // MARK: - Arms

    private var holdsUmbrella: Bool { (weather == .rain || weather == .storm) && clingEdge == nil }

    private func applyArmPose(animated: Bool) {
        let left: SCNVector3, right: SCNVector3
        if clingEdge != nil {
            left = vec(0, 0.9, -0.3); right = vec(0, -0.9, 0.3)        // paws forward, gripping the edge
        } else if dragging {
            left = vec(0, 0, -0.8); right = holdsUmbrella ? vec(0, 0, 0.55) : vec(0, 0, 0.8)   // "wheee"
        } else {
            left = vec(0, 0, 0.2); right = holdsUmbrella ? vec(0, 0, 0.55) : vec(0, 0, -0.2)
        }
        for (arm, e) in [(leftArm, left), (rightArm, right)] {
            arm.removeAllActions()
            if animated {
                arm.runAction(.rotateTo(x: e.x, y: e.y, z: e.z, duration: 0.18, usesShortestUnitArc: true))
            } else {
                arm.eulerAngles = e
            }
        }
        accessory.childNode(withName: "umbrella", recursively: false)?.isHidden = clingEdge != nil
    }

    // MARK: - Reactions

    private func squashBounce() -> SCNAction {
        .sequence([
            scaleAction(from: vec(1, 1, 1), to: vec(1.2, 0.78, 1.2), 0.08),
            scaleAction(from: vec(1.2, 0.78, 1.2), to: vec(0.9, 1.12, 0.9), 0.11),
            scaleAction(from: vec(0.9, 1.12, 0.9), to: vec(1.05, 0.95, 1.05), 0.09),
            scaleAction(from: vec(1.05, 0.95, 1.05), to: vec(1, 1, 1), 0.09),
        ])
    }

    func hop(height: CGFloat = 0.5) {
        guard clingEdge == nil else { return }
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
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.15) { [weak self] in self?.spawnHeart() }
        }
    }

    func spin() {
        guard clingEdge == nil else { poke(); return }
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
            scaleAction(from: vec(1, 1, 1), to: vec(1.2, 0.22, 1), 0.08),
            .wait(duration: duration),
            scaleAction(from: vec(1.2, 0.22, 1), to: vec(1, 1, 1), 0.12),
        ])
        eyeHolders.forEach { $0.runAction(act, forKey: "eyes") }
    }

    func wave() {
        guard !holdsUmbrella, clingEdge == nil else { return }
        busy = true
        let w = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 1.25, duration: 0.14, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: 0.8, duration: 0.14, usesShortestUnitArc: true),
        ])
        rightArm.runAction(.sequence([
            .rotateTo(x: 0, y: 0, z: 1.0, duration: 0.15, usesShortestUnitArc: true),
            .repeat(w, count: 3),
            .rotateTo(x: 0, y: 0, z: -0.2, duration: 0.2, usesShortestUnitArc: true),
        ])) { [weak self] in self?.busy = false }
        happyEyes(0.9)
    }

    func lookAround() {
        let p = CGPoint(x: CGFloat.random(in: -1...1), y: CGFloat.random(in: -0.6...0.8))
        lookOverride = (p, Date().addingTimeInterval(1.3))
    }

    func earWiggle() {
        for (i, ear) in ears.enumerated() {
            let side: CGFloat = i == 0 ? -1 : 1
            let base = -side * 0.35
            let w = SCNAction.sequence([
                .rotateTo(x: 0, y: 0, z: base - side * 0.25, duration: 0.07, usesShortestUnitArc: true),
                .rotateTo(x: 0, y: 0, z: base + side * 0.1, duration: 0.07, usesShortestUnitArc: true),
            ])
            ear.runAction(.sequence([.wait(duration: Double(i) * 0.05), .repeat(w, count: 3),
                                     .rotateTo(x: 0, y: 0, z: base, duration: 0.1, usesShortestUnitArc: true)]))
        }
    }

    func headTilt() {
        let side: CGFloat = Bool.random() ? 1 : -1
        let t = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.2 * side, duration: 0.3, usesShortestUnitArc: true),
            .wait(duration: 1.0),
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.35, usesShortestUnitArc: true),
        ])
        t.timingMode = .easeInEaseOut
        head.runAction(t, forKey: "tilt")
    }

    /// While clinging: duck down a little and pop back up.
    func peekBob() {
        let b = SCNAction.sequence([
            .moveBy(x: 0, y: -0.12, z: 0, duration: 0.25),
            .wait(duration: 0.4),
            .moveBy(x: 0, y: 0.12, z: 0, duration: 0.2),
        ])
        b.timingMode = .easeInEaseOut
        head.runAction(b, forKey: "bob")
    }

    func dance() {
        guard clingEdge == nil else { return }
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

    // MARK: - Dragging and edge clinging

    func beginDrag() {
        dragging = true
        wake(for: 5)
        if clingEdge != nil { cling(to: nil) }
        squash.runAction(scaleAction(from: vec(1, 1, 1), to: vec(0.92, 1.1, 0.92), 0.12), forKey: "squash")
        mouth.isHidden = true
        openMouth.isHidden = false
        for l in legs { l.runAction(.moveBy(x: 0, y: -0.1, z: 0, duration: 0.15)) }
        applyArmPose(animated: true)
    }

    func dragMoved(dx: CGFloat) {
        dragLean = max(-0.5, min(0.5, dragLean - dx * 0.02))
    }

    func endDrag() {
        dragging = false
        for l in legs { l.runAction(.moveBy(x: 0, y: 0.1, z: 0, duration: 0.12)) }
        applyArmPose(animated: true)
        squash.runAction(.sequence([
            scaleAction(from: vec(0.92, 1.1, 0.92), to: vec(1, 1, 1), 0.05),
            squashBounce(),
        ]), forKey: "squash")
        openMouth.isHidden = true
        mouth.isHidden = false
    }

    /// Rotate so the feet point off-screen through `edge` and the paws grip it. `nil` stands up again.
    func cling(to edge: ScreenEdge?, animated: Bool = true) {
        clingEdge = edge
        root.removeAction(forKey: "hop")
        root.position = vec(0, 0, 0)
        root.eulerAngles = vec(0, 0, 0)
        head.position = vec(0, 1.95, 0)
        let a = Character.poseAngle(edge)
        if animated {
            let r = SCNAction.rotateTo(x: 0, y: 0, z: a, duration: 0.28, usesShortestUnitArc: true)
            r.timingMode = .easeOut
            pose.runAction(r, forKey: "pose")
        } else {
            pose.eulerAngles = vec(0, 0, a)
        }
        applyArmPose(animated: animated)
        layoutSky(animated: animated)
        if edge != nil && animated {
            squash.runAction(squashBounce(), forKey: "squash")
            happyEyes(0.5)
        }
    }

    /// Direction pointing away from the gripped edge, into the screen.
    private var inward: CGPoint {
        switch clingEdge {
        case .left: return CGPoint(x: 1, y: 0)
        case .right: return CGPoint(x: -1, y: 0)
        case .top: return CGPoint(x: 0, y: -1)
        case .bottom, .none: return CGPoint(x: 0, y: 1)
        }
    }

    private func addSky(_ node: SCNNode, at home: SCNVector3) {
        let holder = SCNNode()
        holder.position = Character.skyPosition(home, clingEdge)
        holder.addChildNode(node)
        effects.addChildNode(holder)
        sky.append((holder, home))
    }

    /// Keeps the sun, moon, clouds and stars on the visible side of the screen edge Bao is gripping.
    static func skyPosition(_ p: SCNVector3, _ edge: ScreenEdge?) -> SCNVector3 {
        switch edge {
        case .bottom, .none:
            return p
        case .left:
            return vec(0.6 + (p.x + 1.8) * 0.45, p.y - 0.3, p.z)
        case .right:
            return vec(-(0.6 + (p.x + 1.8) * 0.45), p.y - 0.3, p.z)
        case .top:
            let side: CGFloat = p.x >= 0 ? 1 : -1
            return vec(side * (1.75 + abs(p.x) * 0.3), -0.7 - (p.y - 1.6) * 0.6, p.z)
        }
    }

    private func layoutSky(animated: Bool) {
        for (holder, home) in sky {
            let target = Character.skyPosition(home, clingEdge)
            if animated {
                let m = SCNAction.move(to: target, duration: 0.35)
                m.timingMode = .easeInEaseOut
                holder.runAction(m)
            } else {
                holder.position = target
            }
        }
    }

    // MARK: - Sleep

    private func wake(for seconds: TimeInterval) {
        awakeUntil = Date().addingTimeInterval(seconds)
        applyEyeOpenness()
        if sleepy {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.05) { [weak self] in self?.applyEyeOpenness() }
        }
    }

    private var breathingSlow = false
    private func applyEyeOpenness() {
        let target: CGFloat = isSleepingNow ? 0.15 : 1
        eyesGroup.runAction(scaleAction(from: eyesGroup.scale, to: vec(1, target, 1), 0.3))
        if breathingSlow != isSleepingNow {
            breathingSlow = isSleepingNow
            startBreathing(slow: breathingSlow)
        }
    }

    // MARK: - Floating bits

    func spawnHeart() {
        let shape = SCNShape(path: heartPath(), extrusionDepth: 0.15)
        shape.chamferRadius = 0.04
        shape.firstMaterial = Felt.material(0xF07C93, tiling: 0.6)
        let n = SCNNode(geometry: shape)
        n.scale = vec(0.4, 0.4, 0.4)
        let hp = head.presentation.worldPosition
        let d = inward
        let spread = CGFloat.random(in: -0.8...0.8)
        n.position = vec(hp.x + d.x * 0.2 + d.y * spread, hp.y + d.y * 0.2 + d.x * spread, 1.0)
        scene.rootNode.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .moveBy(x: d.x * 1.2 + d.y * spread * 0.4, y: d.y * 1.2 + d.x * spread * 0.4, z: 0, duration: 1.1),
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
        let hp = head.presentation.worldPosition
        n.scale = vec(0.035, 0.035, 0.035)
        let d = inward
        n.position = vec(hp.x + d.y * 0.6 + d.x * 0.2, hp.y + d.x * 0.6 + d.y * 0.2, 0.8)
        n.opacity = 0
        effects.addChildNode(n)
        n.runAction(.sequence([
            .group([
                .moveBy(x: d.x * 1.0 + d.y * 0.5, y: d.y * 1.0 + d.x * 0.5, z: 0, duration: 2.2),
                .scale(to: 0.06, duration: 2.2),
                .sequence([.fadeIn(duration: 0.4), .wait(duration: 1.2), .fadeOut(duration: 0.6)]),
            ]),
            .removeFromParentNode(),
        ]))
    }

    // MARK: - Weather outfits

    func setWeather(_ kind: WeatherKind, animated: Bool = true) {
        weather = kind
        headWear.childNodes.forEach { $0.removeFromParentNode() }
        accessory.childNodes.forEach { $0.removeFromParentNode() }
        effects.removeAllActions()
        effects.childNodes.forEach { $0.removeFromParentNode() }
        flashLight.light?.intensity = 0
        sleepy = false
        sky.removeAll()

        switch kind {
        case .sunny: buildSunny()
        case .cloudy: buildCloud(dark: false)
        case .rain: buildRain()
        case .snow: buildSnow()
        case .storm: buildStorm()
        case .night: buildNight()
        }
        applyArmPose(animated: animated)
        applyEyeOpenness()
        if animated && !dragging { hop(height: 0.35) }
    }

    private func brim(_ hex: UInt32) -> SCNNode {
        let t = SCNTorus(ringRadius: 0.7, pipeRadius: 0.1)
        t.ringSegmentCount = 64
        t.firstMaterial = Felt.material(hex, tiling: 6)
        let n = SCNNode(geometry: t)
        n.scale = vec(1.0, 1, 0.82)
        n.position = vec(0, 0.5, -0.02)
        return n
    }

    private func buildSunny() {
        let glasses = SCNNode()
        let dark = toyMaterial(NSColor(hex: 0x1E1E2A), shine: 0.9)
        for x in [-0.3, 0.3] as [CGFloat] {
            let lens = SCNNode(geometry: SCNCylinder(radius: 0.15, height: 0.04))
            lens.geometry?.firstMaterial = dark
            lens.eulerAngles.x = .pi / 2
            lens.position = vec(x, -0.02, 0.775)
            lens.eulerAngles.y = x > 0 ? 0.3 : -0.3
            glasses.addChildNode(lens)
        }
        let bridge = SCNNode(geometry: SCNBox(width: 0.3, height: 0.035, length: 0.035, chamferRadius: 0.015))
        bridge.geometry?.firstMaterial = dark
        bridge.position = vec(0, 0.02, 0.8)
        glasses.addChildNode(bridge)
        headWear.addChildNode(glasses)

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
        sun.position = vec(1.55, 2.6, -0.8)
        sun.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -.pi * 2, duration: 12)))
        let pulse = SCNAction.sequence([.scale(to: 1.08, duration: 1.2), .scale(to: 1.0, duration: 1.2)])
        pulse.timingMode = .easeInEaseOut
        core.runAction(.repeatForever(pulse))
        addSky(sun, at: vec(1.55, 2.6, -0.8))
    }

    @discardableResult
    private func buildCloud(dark: Bool, at home: SCNVector3 = vec(0.1, 2.75, -0.4)) -> SCNNode {
        let cloud = SCNNode()
        let hex: UInt32 = dark ? 0x8C93A6 : 0xF4F5F8
        let puffs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, 0, 0, 0.45), (-0.48, -0.1, 0, 0.34), (0.5, -0.08, 0, 0.36),
            (0.18, 0.26, -0.05, 0.32), (-0.22, 0.2, 0.05, 0.28),
        ]
        for (x, y, z, r) in puffs {
            let p = feltBall(r, hex, tiling: 1.5)
            p.position = vec(x, y, z)
            cloud.addChildNode(p)
        }
        cloud.scale = vec(0.85, 0.75, 0.75)
        let drift = SCNAction.sequence([
            .moveBy(x: 0.35, y: 0.05, z: 0, duration: 2.5),
            .moveBy(x: -0.35, y: -0.05, z: 0, duration: 2.5),
        ])
        drift.timingMode = .easeInEaseOut
        cloud.runAction(.repeatForever(drift))
        addSky(cloud, at: home)
        return cloud
    }

    private func rainSystem(rate: CGFloat) -> SCNParticleSystem {
        let ps = SCNParticleSystem()
        ps.particleImage = radialDot(size: 32, hardness: 0.3)
        ps.particleColor = NSColor(srgbRed: 0.55, green: 0.72, blue: 1.0, alpha: 0.85)
        ps.particleSize = 0.035
        ps.stretchFactor = 0.06
        ps.birthRate = rate
        ps.particleLifeSpan = 0.95
        ps.particleVelocity = 6
        ps.emittingDirection = vec(0, -1, 0)
        ps.spreadingAngle = 3
        ps.emitterShape = SCNBox(width: 5.5, height: 0.01, length: 1.6, chamferRadius: 0)
        ps.blendMode = .alpha
        ps.warmupDuration = 1
        return ps
    }

    private func buildUmbrella() {
        let u = SCNNode()
        u.name = "umbrella"
        let wood = toyMaterial(NSColor(hex: 0x7A5A44))
        let handle = SCNNode(geometry: SCNCylinder(radius: 0.03, height: 2.0))
        handle.geometry?.firstMaterial = wood
        handle.position = vec(0, 1.0, 0)
        u.addChildNode(handle)
        let hook = SCNNode(geometry: SCNTorus(ringRadius: 0.08, pipeRadius: 0.03))
        hook.geometry?.firstMaterial = wood
        hook.eulerAngles.x = .pi / 2
        hook.position = vec(-0.08, 0.0, 0)
        u.addChildNode(hook)
        let canopyGeo = SCNCone(topRadius: 0, bottomRadius: 1.3, height: 0.5)
        canopyGeo.radialSegmentCount = 8
        let cm = Felt.material(0xF3C54E, tiling: 3)
        cm.isDoubleSided = true
        canopyGeo.materials = [cm]
        let canopy = SCNNode(geometry: canopyGeo)
        canopy.position = vec(0, 2.05, 0)
        u.addChildNode(canopy)
        let tip = feltBall(0.07, 0xF08FA0, tiling: 1)
        tip.position = vec(0, 2.33, 0)
        u.addChildNode(tip)
        u.position = vec(1.0, 1.5, 0.2)
        u.eulerAngles.z = 0.22
        u.isHidden = clingEdge != nil
        accessory.addChildNode(u)
        let sway = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0.28, duration: 1.4, usesShortestUnitArc: true),
            .rotateTo(x: 0, y: 0, z: 0.16, duration: 1.4, usesShortestUnitArc: true),
        ])
        sway.timingMode = .easeInEaseOut
        u.runAction(.repeatForever(sway))
    }

    private func addRain(rate: CGFloat) {
        let emitter = SCNNode()
        emitter.position = vec(0, 3.5, -0.6)   // mostly behind Bao, so drops don't fall across the face
        emitter.addParticleSystem(rainSystem(rate: rate))
        effects.addChildNode(emitter)
    }

    private func buildRain() {
        buildUmbrella()
        addRain(rate: 160)
    }

    private func buildSnow() {
        let hat = SCNNode()
        let dome = feltBall(0.8, 0xD9505E, tiling: 4)
        dome.scale = vec(1.04, 0.72, 0.9)
        dome.position = vec(0, 0.52, -0.03)
        hat.addChildNode(dome)
        hat.addChildNode(brim(0xF4EEE6))
        let pom = feltBall(0.17, 0xF4EEE6, tiling: 1.5)
        pom.position = vec(0, 1.12, -0.03)
        hat.addChildNode(pom)
        headWear.addChildNode(hat)

        let ps = SCNParticleSystem()
        ps.particleImage = radialDot(size: 32, hardness: 0.45)
        ps.particleColor = .white
        ps.particleSize = 0.07
        ps.particleSizeVariation = 0.04
        ps.birthRate = 22
        ps.particleLifeSpan = 9
        ps.particleVelocity = 0.55
        ps.particleVelocityVariation = 0.2
        ps.emittingDirection = vec(0, -1, 0)
        ps.spreadingAngle = 25
        ps.emitterShape = SCNBox(width: 5.5, height: 0.01, length: 1.6, chamferRadius: 0)
        ps.blendMode = .alpha
        ps.warmupDuration = 9
        let emitter = SCNNode()
        emitter.position = vec(0, 3.5, 0)
        emitter.addParticleSystem(ps)
        effects.addChildNode(emitter)
    }

    private func buildStorm() {
        buildUmbrella()
        let cloud = buildCloud(dark: true, at: vec(-0.5, 2.9, -1.0))
        addRain(rate: 260)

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
            self.flashLight.runAction(.sequence([
                .customAction(duration: 0.1) { n, _ in n.light?.intensity = 2200 },
                .customAction(duration: 0.08) { n, _ in n.light?.intensity = 0 },
                .customAction(duration: 0.1) { n, _ in n.light?.intensity = 1600 },
                .customAction(duration: 0.01) { n, _ in n.light?.intensity = 0 },
            ]))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                guard !self.busy, !self.dragging else { return }
                self.squash.runAction(self.squashBounce(), forKey: "squash")
                self.eyeHolders.forEach { $0.runAction(scaleAction(from: vec(1, 1, 1), to: vec(1.25, 1.3, 1), 0.08)) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    self.eyeHolders.forEach { $0.runAction(scaleAction(from: vec(1.25, 1.3, 1), to: vec(1, 1, 1), 0.2)) }
                }
            }
        }
        effects.runAction(.repeatForever(.sequence([.wait(duration: 4, withRange: 4), flash])))
    }

    private func buildNight() {
        sleepy = true
        let cap = SCNNode()
        let coneGeo = SCNCone(topRadius: 0.02, bottomRadius: 0.74, height: 1.1)
        coneGeo.firstMaterial = Felt.material(0x7C8CE0, tiling: 3)
        let cone = SCNNode(geometry: coneGeo)
        cone.position = vec(0.15, 0.98, -0.03)
        cone.eulerAngles.z = -0.5
        let pom = feltBall(0.15, 0xFFF0C0, tiling: 1)
        pom.position = vec(0, 0.57, 0)
        cone.addChildNode(pom)
        cap.addChildNode(cone)
        cap.addChildNode(brim(0xF4EEE6))
        headWear.addChildNode(cap)

        let moon = sphereNode(0.26, NSColor(hex: 0xFFF1B0), emission: NSColor(hex: 0x9A8A40))
        moon.position = vec(-1.55, 2.6, -0.8)
        addSky(moon, at: vec(-1.55, 2.6, -0.8))
        let stars: [(CGFloat, CGFloat)] = [(-0.8, 3.0), (1.3, 2.8), (1.7, 1.9), (-1.8, 1.6)]
        for (i, (x, y)) in stars.enumerated() {
            let s = sphereNode(0.045, NSColor(hex: 0xFFF6D0), emission: NSColor(hex: 0xFFF6D0))
            let tw = SCNAction.sequence([.fadeOpacity(to: 0.2, duration: 0.8 + Double(i) * 0.2),
                                         .fadeOpacity(to: 1, duration: 0.8 + Double(i) * 0.2)])
            s.runAction(.repeatForever(tw))
            addSky(s, at: vec(x, y, -0.5))
        }
        effects.runAction(.repeatForever(.sequence([
            .wait(duration: 1.4),
            .run { [weak self] _ in
                DispatchQueue.main.async { if self?.isSleepingNow == true { self?.spawnZ() } }
            },
        ])))
    }
}
