// Renders the Petal app icon into an .iconset folder. Usage: swift make-icon.swift <out.iconset>
// A flower of disk-map rings, each petal a slice of the disk, around a glassy center on a deep night gradient.
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a).cgColor
}

func hsb(_ h: CGFloat, _ s: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    NSColor(hue: h.truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: a).usingColorSpace(.sRGB)!.cgColor
}

/// An arc between two radii, angles as fractions of a turn clockwise from the top.
func arc(_ c: CGPoint, _ r0: CGFloat, _ r1: CGFloat, _ f0: CGFloat, _ f1: CGFloat) -> CGPath {
    let a0 = CGFloat.pi / 2 - f0 * 2 * .pi
    let a1 = CGFloat.pi / 2 - f1 * 2 * .pi
    let p = CGMutablePath()
    p.addArc(center: c, radius: r1, startAngle: a0, endAngle: a1, clockwise: true)
    p.addArc(center: c, radius: r0, startAngle: a1, endAngle: a0, clockwise: false)
    p.closeSubpath()
    return p
}

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let space = CGColorSpaceCreateDeviceRGB()

    // macOS icon grid: 824/1024 body with ~22.5% corner radius
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = body.width * 0.225
    let shape = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.03, color: color(0, 0, 0, 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(color(0, 0, 0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [
        color(0.10, 0.11, 0.30), color(0.16, 0.10, 0.36), color(0.05, 0.05, 0.16),
    ] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])
    // A soft glow behind the flower.
    let glow = CGGradient(colorsSpace: space, colors: [color(0.55, 0.45, 1, 0.45), color(0.55, 0.45, 1, 0)] as CFArray,
                          locations: [0, 1])!
    let c = CGPoint(x: body.midX, y: body.midY)
    ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: body.width * 0.55, options: [])
    ctx.restoreGState()

    // Three rings of petals, largest slices first, like a disk map: hue follows the angle.
    let outer = body.width * 0.40
    let hole = body.width * 0.135
    let ring = (outer - hole) / 3
    let gap = s * 0.006
    let rings: [[CGFloat]] = [
        [0.30, 0.22, 0.18, 0.14, 0.10, 0.06],
        [0.20, 0.08, 0.13, 0.06, 0.12, 0.05, 0.09, 0.04, 0.07, 0.05, 0.06, 0.05],
        [0.12, 0.06, 0.05, 0.09, 0.03, 0.05, 0.04, 0.06, 0.08, 0.03, 0.05, 0.04, 0.06, 0.03, 0.05, 0.04, 0.05, 0.03],
    ]
    for (depth, slices) in rings.enumerated() {
        let total = slices.reduce(0, +)
        var f: CGFloat = 0
        let r0 = hole + CGFloat(depth) * ring + gap
        let r1 = hole + CGFloat(depth + 1) * ring - gap
        for (i, slice) in slices.enumerated() {
            let w = slice / total
            // Outer rings leave a few slices empty, as real folders don't fill every ring.
            let skip = depth == 2 && (i % 5 == 3) || depth == 1 && i == 9
            defer { f += w }
            if skip { continue }
            let mid = f + w / 2
            let hue = 0.56 + mid * 0.92
            let petal = arc(c, r0, r1, f + gap / (2 * .pi * r1), f + w - gap / (2 * .pi * r1))
            ctx.saveGState()
            ctx.addPath(petal)
            ctx.clip()
            let sat = 0.62 - CGFloat(depth) * 0.12
            let shade = CGGradient(colorsSpace: space, colors: [
                hsb(hue, sat * 0.75, 1.0), hsb(hue, sat, 0.92),
            ] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(shade, startCenter: c, startRadius: r0, endCenter: c, endRadius: r1, options: [])
            ctx.restoreGState()
        }
    }

    // The glass center.
    let center = CGRect(x: c.x - hole + gap, y: c.y - hole + gap, width: (hole - gap) * 2, height: (hole - gap) * 2)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.006), blur: s * 0.02, color: color(0, 0, 0, 0.4))
    ctx.addEllipse(in: center)
    ctx.setFillColor(color(1, 1, 1, 0.92))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: center)
    ctx.clip()
    let sheen = CGGradient(colorsSpace: space, colors: [color(1, 1, 1, 1), color(0.86, 0.88, 1, 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: c.x, y: center.maxY), end: CGPoint(x: c.x, y: center.minY), options: [])
    ctx.restoreGState()

    // Light catching the top of the body.
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let top = CGGradient(colorsSpace: space, colors: [color(1, 1, 1, 0.16), color(1, 1, 1, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(top, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY + body.height * 0.15), options: [])
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: out.appendingPathComponent("icon_\(name).png"))
}
