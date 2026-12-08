import AppKit
import Metal
import SceneKit

func renderSnapshots(to dir: String) {
    let url = URL(fileURLWithPath: dir, isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    let c = Character()
    c.scene.background.contents = NSColor(hex: 0x86604F)   // warm backdrop so the bear is easy to judge
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    r.scene = c.scene
    r.pointOfView = c.scene.rootNode.childNodes.first { $0.camera != nil }
    var t: TimeInterval = 0
    func shot(_ name: String) {
        // Step through 10 s at 30 fps like the live view, so particles and actions are simulated.
        for _ in 0..<300 {
            t += 1.0 / 30
            _ = r.snapshot(atTime: t, with: CGSize(width: 64, height: 64), antialiasingMode: .none)
        }
        let img = r.snapshot(atTime: t, with: CGSize(width: 520, height: 580), antialiasingMode: .multisampling4X)
        if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url.appendingPathComponent(name + ".png"))
            print("wrote \(name).png")
        }
    }
    for k in WeatherKind.allCases {
        c.setWeather(k, animated: false)
        shot("weather-\(k.rawValue)")
    }
    // Shade what would be off-screen (beyond the gripped edge) so the cling pose can be judged.
    let offscreen = SCNNode(geometry: SCNPlane(width: 12, height: 6))
    offscreen.geometry?.firstMaterial?.diffuse.contents = NSColor(white: 0.1, alpha: 0.6)
    offscreen.geometry?.firstMaterial?.lightingModel = .constant
    offscreen.position = vec(0, Character.gripPoint.y - 3, 1.6)
    c.pose.addChildNode(offscreen)
    for e in [ScreenEdge.bottom, .left, .right, .top] {
        for k in [WeatherKind.sunny, .night] {
            c.cling(to: e, animated: false)
            c.setWeather(k, animated: false)
            shot("cling-\(e.rawValue)-\(k.rawValue)")
        }
    }
}
