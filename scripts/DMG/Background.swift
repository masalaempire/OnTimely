import AppKit

// Draw in Finder points. The two representations become one multi-resolution TIFF.
let size = NSSize(width: 640, height: 400)
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

let paper = color(0xFCFBF8)
let blue = color(0x456994)
let sage = color(0x387058)
let honey = color(0xD9A34A)

func label(_ text: String, top: CGFloat, points: CGFloat, weight: NSFont.Weight, ink: NSColor) {
    let base = NSFont.systemFont(ofSize: points, weight: weight)
    let rounded = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
    let line = NSAttributedString(string: text, attributes: [
        .font: NSFont(descriptor: rounded, size: points) ?? base, .foregroundColor: ink
    ])
    line.draw(at: NSPoint(x: ((size.width - line.size().width) / 2).rounded(), y: top))
}

func draw(in c: CGContext) {
    func stroke(_ ink: NSColor, _ width: CGFloat = 2) {
        c.setStrokeColor(ink.cgColor)
        c.setLineWidth(width)
        c.strokePath()
    }
    func line(_ ink: NSColor, _ a: CGPoint, _ b: CGPoint, width: CGFloat = 2) {
        c.move(to: a)
        c.addLine(to: b)
        stroke(ink, width)
    }
    func dot(_ ink: NSColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        c.setFillColor(ink.cgColor)
        c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func glint(_ ink: NSColor, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        line(ink, CGPoint(x: x, y: y - r), CGPoint(x: x, y: y + r))
        line(ink, CGPoint(x: x - r * 0.75, y: y), CGPoint(x: x + r * 0.75, y: y))
    }

    c.setLineJoin(.round)
    c.setLineCap(.round)
    c.setFillColor(paper.cgColor)
    c.fill(CGRect(origin: .zero, size: size))
    for x in stride(from: CGFloat(10), to: size.width, by: 20) {
        for y in stride(from: CGFloat(10), to: size.height, by: 20) {
            let distance = hypot(x - 320, y - 150)
            dot(color(0xA59680, min(0.26, max(0, (distance - 155) / 650))), x, y, 0.85)
        }
    }
    label("Install OnTimely", top: 32, points: 30, weight: .bold, ink: color(0x302D2A))
    label("Drag OnTimely to the Applications folder.", top: 76, points: 16,
          weight: .medium, ink: color(0x686159))

    // The paper airplane points from the actual app to Finder's Applications link.
    c.setLineDash(phase: 0, lengths: [4, 6])
    c.move(to: CGPoint(x: 235, y: 187))
    c.addCurve(to: CGPoint(x: 305, y: 185), control1: CGPoint(x: 255, y: 214),
               control2: CGPoint(x: 306, y: 221))
    c.addCurve(to: CGPoint(x: 284, y: 190), control1: CGPoint(x: 304, y: 160),
               control2: CGPoint(x: 273, y: 175))
    c.addCurve(to: CGPoint(x: 341, y: 190), control1: CGPoint(x: 293, y: 203),
               control2: CGPoint(x: 321, y: 191))
    stroke(blue, 2.2)
    c.setLineDash(phase: 0, lengths: [])
    let nose = CGPoint(x: 400, y: 164)
    let fold = CGPoint(x: 348, y: 188)
    let wing = CGPoint(x: 360, y: 195)
    let tail = CGPoint(x: 349, y: 204)
    c.addLines(between: [CGPoint(x: 328, y: 176), nose, CGPoint(x: 377, y: 213),
                         wing, tail, fold])
    c.closePath()
    c.setFillColor(color(0xDEE9F5).cgColor)
    c.setLineWidth(2.2)
    c.drawPath(using: .fillStroke)
    c.addLines(between: [fold, nose, wing, CGPoint(x: 355, y: 192), tail])
    stroke(blue)
    glint(honey, 320, 154, 5)
    glint(color(0xD96850), 397, 205, 4)

    // Keep the notebook landscape below both file names, including wrapped labels.
    dot(color(0xF3C870), 398, 350, 32)
    for index in 0...8 {
        let angle = CGFloat(index) * .pi / 8
        func ray(_ radius: CGFloat) -> CGPoint {
            CGPoint(x: 398 + radius * cos(angle), y: 350 - radius * sin(angle))
        }
        line(honey, ray(40), ray(49), width: 2.5)
    }
    for start in [CGPoint(x: 222, y: 310), CGPoint(x: 247, y: 298)] {
        c.move(to: start)
        for dx: CGFloat in [0, 9] {
            c.addQuadCurve(to: CGPoint(x: start.x + dx + 9, y: start.y + (dx == 0 ? 6 : 0)),
                           control: CGPoint(x: start.x + dx + (dx == 0 ? 6 : 3), y: start.y))
        }
        stroke(blue, 2.3)
    }
    func hill(_ fill: NSColor, _ outline: NSColor) {
        c.addLine(to: CGPoint(x: 650, y: 410))
        c.addLine(to: CGPoint(x: -10, y: 410))
        c.closePath()
        c.setFillColor(fill.cgColor)
        c.setStrokeColor(outline.cgColor)
        c.setLineWidth(2.4)
        c.drawPath(using: .fillStroke)
    }
    c.move(to: CGPoint(x: -10, y: 358))
    c.addCurve(to: CGPoint(x: 275, y: 353), control1: CGPoint(x: 119, y: 265),
               control2: CGPoint(x: 143, y: 369))
    c.addCurve(to: CGPoint(x: 650, y: 329), control1: CGPoint(x: 437, y: 327),
               control2: CGPoint(x: 482, y: 388))
    hill(color(0xDFE9F3), blue)
    c.move(to: CGPoint(x: -10, y: 372))
    c.addCurve(to: CGPoint(x: 335, y: 360), control1: CGPoint(x: 140, y: 407),
               control2: CGPoint(x: 179, y: 311))
    c.addCurve(to: CGPoint(x: 650, y: 342), control1: CGPoint(x: 499, y: 411),
               control2: CGPoint(x: 524, y: 294))
    hill(color(0xD7E8DC), sage)
    line(color(0x75A58A), CGPoint(x: 181, y: 379), CGPoint(x: 246, y: 379))
    line(color(0x75A58A), CGPoint(x: 257, y: 379), CGPoint(x: 271, y: 379))
    line(color(0x75A58A), CGPoint(x: 529, y: 371), CGPoint(x: 575, y: 371))
}

for scale in [1, 2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
                               pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let c = context.cgContext
    c.translateBy(x: 0, y: size.height)
    c.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw(in: c)
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
}
