import AppKit

// Generates the app icon: dark plate, radar-green sweep disc with a thin ring, white top-down airliner.
// Run from the repo root (these are the defaults):
//   swift scripts/icon/make_icon.swift Resources/Assets.xcassets/AppIcon.appiconset scripts/icon/plane.svg

func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}
let space = CGColorSpaceCreateDeviceRGB()
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func lerp(_ a: [CGFloat], _ b: [CGFloat], _ t: CGFloat) -> [CGFloat] { zip(a, b).map { $0 + ($1 - $0) * t } }

/// Sweep colour: t = 0 at the bright leading edge, 1 at the far end of the trail.
func sweep(_ t: CGFloat) -> [CGFloat] {
    let head: [CGFloat] = [0.22, 1.00, 0.42], mid: [CGFloat] = [0.02, 0.58, 0.20], tail: [CGFloat] = [0.0, 0.15, 0.06]
    return t < 0.45 ? lerp(head, mid, t / 0.45) : lerp(mid, tail, (t - 0.45) / 0.55)
}

/// The airliner comes from an SVG silhouette (nose up). Its alpha is tinted with a soft white gradient.
let planeSVGPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "scripts/icon/plane.svg"
let planeImage: NSImage = {
    guard let img = NSImage(contentsOfFile: planeSVGPath) else { fatalError("cannot load \(planeSVGPath)") }
    return img
}()

func airliner(_ ctx: CGContext) {
    let aspect = planeImage.size.height / planeImage.size.width
    let w: CGFloat = 540, h = w * aspect
    let rect = CGRect(x: -w / 2, y: -h / 2 - 4, width: w, height: h)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 10, height: -16), blur: 26, color: col(0, 0.06, 0.02, 0.65))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    planeImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    ctx.setBlendMode(.sourceIn)
    ctx.setFillColor(col(0.97, 0.98, 0.98)); ctx.fill(rect)
    ctx.setBlendMode(.sourceAtop)
    // Rounded look: a little darker toward the left and right edges, brightest on the axis.
    let round = CGGradient(colorsSpace: space,
                           colors: [col(0.70, 0.74, 0.76), col(1, 1, 1), col(0.70, 0.74, 0.76)] as CFArray,
                           locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(round, start: P(rect.minX, 0), end: P(rect.maxX, 0), options: [])
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    let gc = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gc
    let ctx = gc.cgContext
    let k = CGFloat(px) / 1024
    ctx.scaleBy(x: k, y: k)

    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    let path = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Drop shadow under the plate.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: col(0, 0, 0, 0.4))
    ctx.addPath(path); ctx.setFillColor(col(0.06, 0.07, 0.07)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path); ctx.clip()

    // Dark plate.
    let bg = CGGradient(colorsSpace: space, colors: [col(0.13, 0.14, 0.15), col(0.03, 0.04, 0.04)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: P(512, 924), end: P(512, 100), options: [])

    // Radar sweep disc, drawn as thin wedges. Head at -25 degrees, trail fading counter-clockwise.
    let center = P(512, 512), radius: CGFloat = 340
    let head: CGFloat = -25 * .pi / 180, span: CGFloat = 290 * .pi / 180
    let n = 580, step = 2 * CGFloat.pi / CGFloat(n)
    let base = col(0.0, 0.07, 0.035)
    ctx.saveGState()
    ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.clip()
    ctx.setFillColor(base); ctx.fill(CGRect(x: 100, y: 100, width: 824, height: 824))
    for i in 0..<n {
        let a = head + CGFloat(i) * step                    // counter-clockwise from the head
        let t = CGFloat(i) * step / span
        guard t <= 1 else { break }
        let c = sweep(t)
        ctx.setFillColor(col(c[0], c[1], c[2]))
        ctx.move(to: center)
        ctx.addArc(center: center, radius: radius + 4, startAngle: a - step * 0.2, endAngle: a + step * 1.2, clockwise: false)
        ctx.closePath(); ctx.fillPath()
    }
    // Faint range rings.
    ctx.setStrokeColor(col(0.6, 1, 0.7, 0.16)); ctx.setLineWidth(3)
    for r in [CGFloat(113), CGFloat(226)] {
        ctx.addArc(center: center, radius: r, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.strokePath()
    }
    ctx.restoreGState()

    // Thin outer ring following the sweep.
    ctx.setLineWidth(7)
    for i in 0..<n {
        let a = head + CGFloat(i) * step
        let t = min(1, CGFloat(i) * step / span)
        let c = sweep(t)
        let alpha: CGFloat = (CGFloat(i) * step <= span) ? 0.95 : 0.28
        ctx.setStrokeColor(col(c[0], c[1], c[2], alpha))
        ctx.addArc(center: center, radius: radius + 22, startAngle: a - step * 0.2, endAngle: a + step * 1.2, clockwise: false)
        ctx.strokePath()
    }

    // Plane.
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 0.98, y: 0.98)
    airliner(ctx)
    ctx.restoreGState()

    ctx.restoreGState()

    // Light rim.
    ctx.addPath(path)
    ctx.setStrokeColor(col(1, 1, 1, 0.14)); ctx.setLineWidth(3); ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

let specs: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [String] = []
for (pt, scale) in specs {
    let name = "icon_\(pt)x\(pt)" + (scale == 2 ? "@2x" : "") + ".png"
    try render(pt * scale).write(to: URL(fileURLWithPath: out + "/" + name))
    images.append("    { \"filename\" : \"\(name)\", \"idiom\" : \"mac\", \"scale\" : \"\(scale)x\", \"size\" : \"\(pt)x\(pt)\" }")
}
let contents = "{\n  \"images\" : [\n" + images.joined(separator: ",\n") + "\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try contents.write(toFile: out + "/Contents.json", atomically: true, encoding: .utf8)
print("wrote \(specs.count) icons to \(out)")
