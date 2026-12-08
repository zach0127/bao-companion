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
        t += 2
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
    c.setWeather(.cloudy, animated: false)
    for e in [ScreenEdge.bottom, .left, .right, .top] {
        c.cling(to: e, animated: false)
        shot("cling-\(e.rawValue)")
    }
}
