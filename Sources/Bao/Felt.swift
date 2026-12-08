import AppKit
import SceneKit

/// Procedural needle-felted wool: a tileable fibre height field turned into a colour texture and a
/// normal map, plus a soft "fuzzy halo" rim light.
enum Felt {
    static let size = 256

    /// Random short wool fibres, accumulated and softened. Values in 0...1, tileable.
    static let heights: [Float] = {
        let n = size
        var h = [Float](repeating: 0, count: n * n)
        for _ in 0..<11000 {
            var x = Float.random(in: 0..<Float(n))
            var y = Float.random(in: 0..<Float(n))
            let a = Float.random(in: 0..<(2 * .pi))
            let len = Int.random(in: 3...14)
            let v = Float.random(in: 0.08...0.3)
            let dx = cos(a), dy = sin(a)
            for _ in 0..<len {
                let ix = ((Int(x) % n) + n) % n
                let iy = ((Int(y) % n) + n) % n
                h[iy * n + ix] += v
                x += dx; y += dy
            }
        }
        var b = h
        for y in 0..<n {
            for x in 0..<n {
                var s: Float = 0
                for oy in -1...1 {
                    for ox in -1...1 { s += h[((y + oy + n) % n) * n + (x + ox + n) % n] }
                }
                b[y * n + x] = s / 9
            }
        }
        let mean = b.reduce(0, +) / Float(b.count)
        return b.map { min(1, $0 / max(0.0001, mean * 2)) }
    }()

    private static func makeImage(_ pixel: (Int) -> (Float, Float, Float)) -> CGImage {
        let n = size
        var data = [UInt8](repeating: 255, count: n * n * 4)
        for i in 0..<(n * n) {
            let p = pixel(i)
            data[i * 4] = UInt8(max(0, min(255, p.0 * 255)))
            data[i * 4 + 1] = UInt8(max(0, min(255, p.1 * 255)))
            data[i * 4 + 2] = UInt8(max(0, min(255, p.2 * 255)))
        }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    static let normalMap: CGImage = {
        let n = size
        let h = heights
        return makeImage { i in
            let x = i % n, y = i / n
            let hx = h[y * n + (x + 1) % n] - h[y * n + (x - 1 + n) % n]
            let hy = h[((y + 1) % n) * n + x] - h[((y - 1 + n) % n) * n + x]
            let s: Float = 1.6
            var nx = -hx * s, ny = -hy * s, nz: Float = 1
            let l = (nx * nx + ny * ny + nz * nz).squareRoot()
            nx /= l; ny /= l; nz /= l
            return (nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5)
        }
    }()

    private static var cache: [UInt32: CGImage] = [:]

    static func diffuse(_ hex: UInt32) -> CGImage {
        if let img = cache[hex] { return img }
        let r = Float((hex >> 16) & 0xFF) / 255
        let g = Float((hex >> 8) & 0xFF) / 255
        let b = Float(hex & 0xFF) / 255
        let h = heights
        let img = makeImage { i in
            let k = 0.86 + 0.22 * h[i] + Float.random(in: -0.02...0.02)
            return (r * k, g * k, b * k)
        }
        cache[hex] = img
        return img
    }

    /// Light catching the loose fibres at the silhouette makes it read as fuzzy wool.
    static let rimShader = """
    #pragma body
    float3 fn = normalize(_surface.normal);
    float3 fv = normalize(_surface.view);
    float rim = 1.0 - saturate(dot(fn, fv));
    _output.color.rgb += pow(rim, 2.2) * float3(0.30, 0.25, 0.19);
    """

    static func material(_ hex: UInt32, tiling: CGFloat = 3, bumpiness: CGFloat = 0.9) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = diffuse(hex)
        m.normal.contents = normalMap
        m.normal.intensity = bumpiness
        for p in [m.diffuse, m.normal] {
            p.wrapS = .repeat
            p.wrapT = .repeat
            p.mipFilter = .linear
            p.contentsTransform = SCNMatrix4MakeScale(tiling, tiling, 1)
        }
        m.shaderModifiers = [.fragment: rimShader]
        return m
    }
}

/// A felted wool ball (ellipsoid when scaled).
func feltBall(_ r: CGFloat, _ hex: UInt32, tiling: CGFloat = 3) -> SCNNode {
    let s = SCNSphere(radius: r)
    s.segmentCount = 56
    s.firstMaterial = Felt.material(hex, tiling: tiling)
    return SCNNode(geometry: s)
}
