import SwiftUI
import AppKit

/// The app icon and menu bar glyph, drawn in code: loose dots above a line become ordered names below it.
enum SiftIcon {
    /// Draws the icon into a square context of `size` pixels. Coordinates below are on the 1024 canvas, origin top-left.
    static func draw(in ctx: CGContext, size: CGFloat) {
        let s = size / 1024
        ctx.saveGState()
        ctx.translateBy(x: 0, y: size)
        ctx.scaleBy(x: s, y: -s)
        let simple = size <= 32

        let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let plate = RoundedRectangle(cornerRadius: 185, style: .continuous).path(in: plateRect).cgPath
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { NSColor(hex: hex, alpha: a).cgColor }
        func white(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }

        // 1. Plate with shadow.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 20 * s, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
        ctx.addPath(plate); ctx.setFillColor(rgb(0x0A777D)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(plate); ctx.clip()
        let g = CGGradient(colorsSpace: space, colors: [rgb(0x0E9AA0), rgb(0x06565C)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
        // 2. Top sheen.
        let sheen = CGGradient(colorsSpace: space, colors: [white(0.28), white(0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(sheen, startCenter: CGPoint(x: 512, y: 120), startRadius: 0, endCenter: CGPoint(x: 512, y: 120), endRadius: 620, options: [])
        ctx.restoreGState()

        if simple {
            ctx.setFillColor(white(1))
            for (x, y, r) in [(330.0, 290.0, 62.0), (520, 250, 62), (700, 310, 62)] { ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            ctx.addPath(CGPath(roundedRect: CGRect(x: 200, y: 455, width: 624, height: 70), cornerWidth: 35, cornerHeight: 35, transform: nil)); ctx.setFillColor(white(0.6)); ctx.fillPath()
            ctx.setFillColor(white(1))
            for (y, w) in [(650.0, 560.0), (790, 400)] {
                ctx.addPath(CGPath(roundedRect: CGRect(x: 232, y: y - 48, width: w, height: 96), cornerWidth: 48, cornerHeight: 48, transform: nil)); ctx.fillPath()
            }
            ctx.restoreGState()
            return
        }

        // 3. Loose dots.
        ctx.setFillColor(white(0.7))
        for (x, y, r) in [(300.0, 250.0, 34.0), (430, 205, 22), (560, 275, 40), (700, 225, 26), (370, 365, 26), (505, 400, 18), (650, 375, 32)] {
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }

        // 4. The sieve: a glass bar with depth.
        let bar = CGRect(x: 190, y: 486, width: 644, height: 28)
        let barPath = CGPath(roundedRect: bar, cornerWidth: 14, cornerHeight: 14, transform: nil)
        ctx.saveGState()
        ctx.addPath(plate); ctx.clip()
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 14 * s, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.18 * 2))
        ctx.addPath(barPath); ctx.setFillColor(white(0.22)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(barPath); ctx.clip()
        ctx.setFillColor(white(0.55)); ctx.fill(CGRect(x: 190, y: 486, width: 644, height: 2.5))
        ctx.restoreGState()

        // 5. Ordered names.
        ctx.setFillColor(white(0.96))
        for (y, w) in [(610.0, 484.0), (700, 360), (790, 420)] {
            ctx.addPath(CGPath(roundedRect: CGRect(x: 270, y: y - 27, width: w, height: 54), cornerWidth: 27, cornerHeight: 27, transform: nil)); ctx.fillPath()
            ctx.fillEllipse(in: CGRect(x: 222 - 27, y: y - 27, width: 54, height: 54))
        }

        // 6. Inner edge.
        ctx.saveGState()
        ctx.addPath(plate)
        ctx.addPath(RoundedRectangle(cornerRadius: 183, style: .continuous).path(in: plateRect.insetBy(dx: 2, dy: 2)).cgPath)
        ctx.clip(using: .evenOdd)
        let edge = CGGradient(colorsSpace: space, colors: [white(0.25), white(0)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(edge, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 512), options: [])
        ctx.restoreGState()
        ctx.restoreGState()
    }

    static func cgImage(pixels: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        draw(in: ctx, size: CGFloat(pixels))
        return ctx.makeImage()
    }

    static func image(points: CGFloat) -> NSImage {
        let px = Int(points * 2)
        guard let cg = cgImage(pixels: px) else { return NSImage() }
        return NSImage(cgImage: cg, size: NSSize(width: points, height: points))
    }

    /// Writes an .iconset folder for `iconutil -c icns`.
    static func writeIconset(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                guard let cg = cgImage(pixels: base * scale) else { continue }
                let rep = NSBitmapImageRep(cgImage: cg)
                rep.size = NSSize(width: base, height: base)
                let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name))
            }
        }
    }

    /// 18 pt menu bar glyph. `phase` 0…1 moves the dots down through the bar while Sift is working.
    static func menuBar(phase: CGFloat? = nil, inboxDot: Bool = false) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let ink = NSColor.black
            ink.setFill()
            let dots: [(CGFloat, CGFloat)] = [(4.5, 3.5), (9, 4.5), (13.5, 3)]
            for (i, d) in dots.enumerated() {
                var y = d.1, alpha: CGFloat = 1
                if let phase {
                    let p = (phase + CGFloat(i) * 0.18).truncatingRemainder(dividingBy: 1)
                    y = d.1 + p * 7
                    alpha = 1 - max(0, (p - 0.45) / 0.55)
                }
                ink.withAlphaComponent(alpha).setFill()
                NSBezierPath(ovalIn: CGRect(x: d.0 - 1.4, y: y - 1.4, width: 2.8, height: 2.8)).fill()
            }
            ink.setFill()
            NSBezierPath(roundedRect: CGRect(x: 2, y: 7.25, width: 14, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
            NSBezierPath(roundedRect: CGRect(x: 3, y: 10.4, width: 12, height: 2.2), xRadius: 1.1, yRadius: 1.1).fill()
            NSBezierPath(roundedRect: CGRect(x: 3, y: 13.9, width: 8, height: 2.2), xRadius: 1.1, yRadius: 1.1).fill()
            return true
        }
        img.isTemplate = true
        guard inboxDot else { return img }
        // The dot is a separate, non-template layer so it keeps the accent colour.
        let out = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            let tint: NSColor = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white : .black
            let tinted = NSImage(size: img.size, flipped: true) { r in
                img.draw(in: r); tint.set(); r.fill(using: .sourceAtop); return true
            }
            tinted.draw(in: CGRect(x: 0, y: 0, width: 18, height: 18))
            Theme.accentNS.setFill()
            NSBezierPath(ovalIn: CGRect(x: 15, y: 0, width: 5, height: 5)).fill()
            return true
        }
        return out
    }
}

struct AppIconView: View {
    var size: CGFloat = 96
    var body: some View {
        Image(nsImage: SiftIcon.image(points: size)).resizable().interpolation(.high).frame(width: size, height: size).accessibilityLabel("Sift")
    }
}
