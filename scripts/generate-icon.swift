import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Usage: swift generate-icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputICNS.deletingLastPathComponent(), withIntermediateDirectories: true)

func renderIcon(pixels: Int, scale: Int) -> Data? {
    let s = CGFloat(pixels)
    let pt = s / CGFloat(scale)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pt, height: pt)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: 1.0 / CGFloat(scale), y: 1.0 / CGFloat(scale))

    let inset = s * 0.08
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let outerPath = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

    // 1. Base icon drop shadow & dark vintage sage-charcoal enamel card
    NSGraphicsContext.saveGraphicsState()
    let outerShadow = NSShadow()
    outerShadow.shadowColor = NSColor(white: 0, alpha: 0.28)
    outerShadow.shadowOffset = NSSize(width: 0, height: -s * 0.02)
    outerShadow.shadowBlurRadius = s * 0.036
    outerShadow.set()

    let bgGradient = NSGradient(
        starting: NSColor(red: 0.25, green: 0.27, blue: 0.25, alpha: 1.0),
        ending: NSColor(red: 0.12, green: 0.13, blue: 0.12, alpha: 1.0)
    )!
    bgGradient.draw(in: outerPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Clip all interior artwork to the macOS icon squircle
    NSGraphicsContext.saveGraphicsState()
    outerPath.addClip()

    // Subtle warm top studio sheen inside the dark housing
    let sheenRect = NSRect(
        x: rect.minX,
        y: rect.minY + rect.height * 0.36,
        width: rect.width,
        height: rect.height * 0.64
    )
    let sheenGrad = NSGradient(
        starting: NSColor(red: 0.34, green: 0.36, blue: 0.33, alpha: 0.55),
        ending: NSColor(red: 0.14, green: 0.15, blue: 0.14, alpha: 0.0)
    )!
    sheenGrad.draw(in: sheenRect, angle: -90)

    // Key layout landmarks (AppKit origin is bottom-left)
    let platenCenterY = rect.minY + rect.height * 0.37
    let platenH = rect.height * 0.105

    // 2. Warm Cream Bond Paper Sheet emerging upward from the platen
    let paperW = rect.width * 0.72
    let paperX = rect.midX - paperW * 0.5
    let paperBottom = platenCenterY
    let paperTop = rect.maxY - rect.height * 0.085
    let paperRect = NSRect(x: paperX, y: paperBottom, width: paperW, height: paperTop - paperBottom)
    let paperCorner = rect.width * 0.045
    let paperPath = NSBezierPath(roundedRect: paperRect, xRadius: paperCorner, yRadius: paperCorner)

    NSGraphicsContext.saveGraphicsState()
    let paperShadow = NSShadow()
    paperShadow.shadowColor = NSColor(white: 0, alpha: 0.35)
    paperShadow.shadowOffset = NSSize(width: 0, height: s * 0.01)
    paperShadow.shadowBlurRadius = s * 0.03
    paperShadow.set()

    let paperGrad = NSGradient(
        starting: NSColor(red: 0.99, green: 0.975, blue: 0.94, alpha: 1.0),
        ending: NSColor(red: 0.93, green: 0.895, blue: 0.825, alpha: 1.0)
    )!
    paperGrad.draw(in: paperPath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Clipped paper details: faint ruled lines, vintage red margin rule, "T↓" emblem
    NSGraphicsContext.saveGraphicsState()
    paperPath.addClip()

    // Subtle horizontal typewriter lines
    NSColor(red: 0.25, green: 0.22, blue: 0.18, alpha: 0.07).setStroke()
    for i in 1...4 {
        let ly = paperRect.minY + paperRect.height * (0.18 * CGFloat(i))
        let line = NSBezierPath()
        line.move(to: NSPoint(x: paperRect.minX + paperW * 0.06, y: ly))
        line.line(to: NSPoint(x: paperRect.maxX - paperW * 0.06, y: ly))
        line.lineWidth = max(1, s * 0.004)
        line.stroke()
    }

    // Classic red vertical margin rule on left of bond paper
    let marginX = paperRect.minX + paperW * 0.11
    NSColor(red: 0.76, green: 0.24, blue: 0.21, alpha: 0.32).setStroke()
    let marginLine = NSBezierPath()
    marginLine.move(to: NSPoint(x: marginX, y: paperRect.minY))
    marginLine.line(to: NSPoint(x: marginX, y: paperRect.maxY))
    marginLine.lineWidth = max(1, s * 0.006)
    marginLine.stroke()

    // Bold Typewriter-Serif "T" in deep carbon ink
    let tFontSize = paperRect.height * 0.70
    let tFont = NSFont(name: "AmericanTypewriter-Bold", size: tFontSize)
        ?? NSFont(name: "Georgia-Bold", size: tFontSize)
        ?? NSFont.systemFont(ofSize: tFontSize, weight: .bold)
    let tAttrs: [NSAttributedString.Key: Any] = [
        .font: tFont,
        .foregroundColor: NSColor(red: 0.13, green: 0.12, blue: 0.11, alpha: 1.0),
    ]
    let tStr = NSAttributedString(string: "T", attributes: tAttrs)
    let tSize = tStr.size()
    let tOrigin = NSPoint(
        x: paperRect.minX + paperW * 0.19,
        y: paperRect.minY + (paperRect.height - tSize.height) * 0.50 + paperRect.height * 0.03
    )
    tStr.draw(at: tOrigin)

    // Crimson Ribbon Markdown Down-Arrow ("↓") on right side of paper
    let arrowColor = NSColor(red: 0.76, green: 0.21, blue: 0.18, alpha: 1.0)
    arrowColor.setStroke()
    let ax = paperRect.minX + paperW * 0.77
    let ayTop = paperRect.minY + paperRect.height * 0.74
    let ayBot = paperRect.minY + paperRect.height * 0.25
    let arrowStroke = max(1.5, rect.width * 0.048)

    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: ax, y: ayTop))
    shaft.line(to: NSPoint(x: ax, y: ayBot + paperRect.height * 0.08))
    shaft.lineWidth = arrowStroke
    shaft.lineCapStyle = .round
    shaft.stroke()

    let head = NSBezierPath()
    let headW = paperW * 0.125
    let headH = paperRect.height * 0.175
    head.move(to: NSPoint(x: ax - headW, y: ayBot + headH))
    head.line(to: NSPoint(x: ax, y: ayBot))
    head.line(to: NSPoint(x: ax + headW, y: ayBot + headH))
    head.lineWidth = arrowStroke
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    // Soft cast shadow along paper base where it enters the platen
    let creaseRect = NSRect(x: paperRect.minX, y: paperRect.minY, width: paperRect.width, height: paperRect.height * 0.14)
    let creaseGrad = NSGradient(
        starting: NSColor(white: 0.0, alpha: 0.22),
        ending: NSColor(white: 0.0, alpha: 0.0)
    )!
    creaseGrad.draw(in: creaseRect, angle: 90)
    NSGraphicsContext.restoreGraphicsState()

    // 3. Lower Sculpted Typewriter Chassis Body
    let bodyRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: platenCenterY - rect.minY)
    let bodyGrad = NSGradient(
        starting: NSColor(red: 0.27, green: 0.29, blue: 0.26, alpha: 1.0),
        ending: NSColor(red: 0.11, green: 0.12, blue: 0.11, alpha: 1.0)
    )!
    bodyGrad.draw(in: bodyRect, angle: -90)

    // 4. Cylindrical Black Rubber Platen Roller + Left/Right Knurled Knobs
    let knobW = rect.width * 0.06
    let knobH = platenH * 0.92
    let leftKnob = NSRect(x: rect.minX + rect.width * 0.035, y: platenCenterY - knobH * 0.5, width: knobW, height: knobH)
    let rightKnob = NSRect(x: rect.maxX - rect.width * 0.035 - knobW, y: platenCenterY - knobH * 0.5, width: knobW, height: knobH)
    let knobGrad = NSGradient(
        starting: NSColor(red: 0.36, green: 0.35, blue: 0.33, alpha: 1.0),
        ending: NSColor(red: 0.10, green: 0.10, blue: 0.10, alpha: 1.0)
    )!
    knobGrad.draw(in: NSBezierPath(roundedRect: leftKnob, xRadius: s * 0.012, yRadius: s * 0.012), angle: -90)
    knobGrad.draw(in: NSBezierPath(roundedRect: rightKnob, xRadius: s * 0.012, yRadius: s * 0.012), angle: -90)

    let platenRect = NSRect(
        x: rect.minX + rect.width * 0.085,
        y: platenCenterY - platenH * 0.5,
        width: rect.width * 0.83,
        height: platenH
    )
    let platenPath = NSBezierPath(roundedRect: platenRect, xRadius: platenH * 0.36, yRadius: platenH * 0.36)
    let platenGrad = NSGradient(
        starting: NSColor(red: 0.28, green: 0.27, blue: 0.26, alpha: 1.0),
        ending: NSColor(red: 0.06, green: 0.06, blue: 0.06, alpha: 1.0)
    )!
    platenGrad.draw(in: platenPath, angle: -90)

    // Chrome paper bail bar across platen
    let bailH = platenH * 0.26
    let bailRect = NSRect(
        x: paperRect.minX - rect.width * 0.01,
        y: platenCenterY - bailH * 0.5 + platenH * 0.10,
        width: paperRect.width + rect.width * 0.02,
        height: bailH
    )
    let bailGrad = NSGradient(
        starting: NSColor(red: 0.90, green: 0.89, blue: 0.86, alpha: 1.0),
        ending: NSColor(red: 0.45, green: 0.43, blue: 0.40, alpha: 1.0)
    )!
    bailGrad.draw(in: NSBezierPath(roundedRect: bailRect, xRadius: bailH * 0.4, yRadius: bailH * 0.4), angle: -90)

    // Tiny crimson center type-guide triangle pointing up at the paper
    let guideW = rect.width * 0.055
    let guideH = platenH * 0.42
    let guidePath = NSBezierPath()
    guidePath.move(to: NSPoint(x: rect.midX - guideW * 0.5, y: platenCenterY + platenH * 0.14))
    guidePath.line(to: NSPoint(x: rect.midX, y: platenCenterY + platenH * 0.14 + guideH))
    guidePath.line(to: NSPoint(x: rect.midX + guideW * 0.5, y: platenCenterY + platenH * 0.14))
    guidePath.close()
    arrowColor.setFill()
    guidePath.fill()

    // 5. Recessed Keyboard Well + Iconic Round Cream/Chrome Typewriter Keys
    let keyWellRect = NSRect(
        x: rect.minX + rect.width * 0.09,
        y: rect.minY + rect.height * 0.055,
        width: rect.width * 0.82,
        height: rect.height * 0.24
    )
    let keyWellPath = NSBezierPath(roundedRect: keyWellRect, xRadius: rect.width * 0.05, yRadius: rect.width * 0.05)
    NSColor(red: 0.08, green: 0.085, blue: 0.08, alpha: 0.88).setFill()
    keyWellPath.fill()

    let keyDiam = rect.width * 0.074
    let row1Y = keyWellRect.maxY - keyDiam * 0.70
    let row2Y = row1Y - keyDiam * 1.12

    func drawKeyRow(count: Int, centerY: CGFloat) {
        let spacing = keyDiam * 1.28
        let totalW = CGFloat(count - 1) * spacing
        let startX = rect.midX - totalW * 0.5
        for i in 0..<count {
            let cx = startX + CGFloat(i) * spacing
            let kr = NSRect(x: cx - keyDiam * 0.5, y: centerY - keyDiam * 0.5, width: keyDiam, height: keyDiam)
            let kPath = NSBezierPath(ovalIn: kr)

            // Chrome rim
            NSColor(red: 0.76, green: 0.74, blue: 0.70, alpha: 1.0).setFill()
            kPath.fill()

            // Inner cream keycap
            let innerR = kr.insetBy(dx: max(1, keyDiam * 0.13), dy: max(1, keyDiam * 0.13))
            let innerPath = NSBezierPath(ovalIn: innerR)
            let capGrad = NSGradient(
                starting: NSColor(red: 0.98, green: 0.95, blue: 0.88, alpha: 1.0),
                ending: NSColor(red: 0.82, green: 0.77, blue: 0.68, alpha: 1.0)
            )!
            capGrad.draw(in: innerPath, angle: -90)
        }
    }

    drawKeyRow(count: 7, centerY: row1Y)
    drawKeyRow(count: 6, centerY: row2Y)

    // Sculpted spacebar at bottom of keyboard well
    let spaceW = keyWellRect.width * 0.44
    let spaceH = rect.height * 0.032
    let spaceRect = NSRect(
        x: rect.midX - spaceW * 0.5,
        y: keyWellRect.minY + rect.height * 0.016,
        width: spaceW,
        height: spaceH
    )
    let spacePath = NSBezierPath(roundedRect: spaceRect, xRadius: spaceH * 0.5, yRadius: spaceH * 0.5)
    let spaceGrad = NSGradient(
        starting: NSColor(red: 0.42, green: 0.40, blue: 0.37, alpha: 1.0),
        ending: NSColor(red: 0.18, green: 0.17, blue: 0.16, alpha: 1.0)
    )!
    spaceGrad.draw(in: spacePath, angle: -90)

    NSGraphicsContext.restoreGraphicsState()

    // Crisp outer rim highlight
    NSColor(white: 1.0, alpha: 0.16).setStroke()
    outerPath.lineWidth = max(1, s * 0.006)
    outerPath.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

// Standard macOS ICNS PNG-embedded icon types
let specs: [(String, Int, Int)] = [
    ("icp4", 16, 1),    // 16x16
    ("ic11", 32, 2),    // 16x16@2x
    ("icp5", 32, 1),    // 32x32
    ("ic12", 64, 2),    // 32x32@2x
    ("ic07", 128, 1),   // 128x128
    ("ic13", 256, 2),   // 128x128@2x
    ("ic08", 256, 1),   // 256x256
    ("ic14", 512, 2),   // 256x256@2x
    ("ic09", 512, 1),   // 512x512
    ("ic10", 1024, 2),  // 512x512@2x
]

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

var body = Data()
for (osType, px, scale) in specs {
    guard let png = renderIcon(pixels: px, scale: scale) else { continue }
    body.append(contentsOf: osType.utf8)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)
try icns.write(to: outputICNS)
