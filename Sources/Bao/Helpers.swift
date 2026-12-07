import AppKit
import SceneKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Soft, toy-like material.
func toyMaterial(_ color: NSColor, shine: CGFloat = 0.25, emission: NSColor? = nil) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .blinn
    m.diffuse.contents = color
    m.specular.contents = NSColor(white: shine, alpha: 1)
    m.shininess = 0.35
    if let emission { m.emission.contents = emission }
    return m
}

func sphereNode(_ r: CGFloat, _ color: NSColor, shine: CGFloat = 0.25, emission: NSColor? = nil) -> SCNNode {
    let s = SCNSphere(radius: r)
    s.segmentCount = 48
    s.firstMaterial = toyMaterial(color, shine: shine, emission: emission)
    return SCNNode(geometry: s)
}

func vec(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNVector3 { SCNVector3(x, y, z) }

/// Smooth non-uniform scale animation (SCNAction.scale is uniform only).
func scaleAction(from a: SCNVector3, to b: SCNVector3, _ d: TimeInterval) -> SCNAction {
    .customAction(duration: d) { node, t in
        var p = d > 0 ? Double(t) / d : 1
        p = min(1, max(0, p))
        p = p * p * (3 - 2 * p)
        let k = CGFloat(p)
        node.scale = SCNVector3(a.x + (b.x - a.x) * k,
                                a.y + (b.y - a.y) * k,
                                a.z + (b.z - a.z) * k)
    }
}

/// Fade-in/fade-out radial dot used for particles and the ground shadow.
func radialDot(size: Int = 64, color: NSColor = .white, hardness: CGFloat = 0.0) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    if let ctx = NSGraphicsContext.current?.cgContext {
        let c = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
        let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                              locations: [hardness, 1]) {
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c,
                                   endRadius: CGFloat(size) / 2, options: [])
        }
    }
    img.unlockFocus()
    return img
}

func heartPath() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: 0, y: -0.35))
    p.curve(to: NSPoint(x: -0.5, y: 0.15), controlPoint1: NSPoint(x: -0.2, y: -0.15), controlPoint2: NSPoint(x: -0.5, y: -0.1))
    p.curve(to: NSPoint(x: 0, y: 0.3), controlPoint1: NSPoint(x: -0.5, y: 0.45), controlPoint2: NSPoint(x: -0.1, y: 0.5))
    p.curve(to: NSPoint(x: 0.5, y: 0.15), controlPoint1: NSPoint(x: 0.1, y: 0.5), controlPoint2: NSPoint(x: 0.5, y: 0.45))
    p.curve(to: NSPoint(x: 0, y: -0.35), controlPoint1: NSPoint(x: 0.5, y: -0.1), controlPoint2: NSPoint(x: 0.2, y: -0.15))
    p.close()
    p.flatness = 0.005
    return p
}

func smilePath() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: -0.11, y: 0))
    p.curve(to: NSPoint(x: 0.11, y: 0), controlPoint1: NSPoint(x: -0.07, y: -0.11), controlPoint2: NSPoint(x: 0.07, y: -0.11))
    p.curve(to: NSPoint(x: -0.11, y: 0), controlPoint1: NSPoint(x: 0.06, y: -0.055), controlPoint2: NSPoint(x: -0.06, y: -0.055))
    p.close()
    p.flatness = 0.002
    return p
}

func boltPath() -> NSBezierPath {
    let pts: [NSPoint] = [
        .init(x: 0.02, y: 0), .init(x: 0.2, y: 0), .init(x: 0.08, y: -0.3),
        .init(x: 0.22, y: -0.3), .init(x: -0.1, y: -0.8), .init(x: 0.0, y: -0.4),
        .init(x: -0.13, y: -0.4)
    ]
    let p = NSBezierPath()
    p.move(to: pts[0])
    for pt in pts.dropFirst() { p.line(to: pt) }
    p.close()
    p.flatness = 0.01
    return p
}
