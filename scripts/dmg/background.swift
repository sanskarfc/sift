// Draws the disk-image window background: a calm surface, a teal arrow from the app to Applications,
// and one line of instruction. Usage: swift background.swift <out.png> <scale>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let scale = CGFloat(Double(CommandLine.arguments[2]) ?? 1)
let size = CGSize(width: 640, height: 400)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Surface: soft vertical gradient.
let grad = NSGradient(starting: NSColor(srgbRed: 0.975, green: 0.98, blue: 0.98, alpha: 1),
                      ending: NSColor(srgbRed: 0.93, green: 0.945, blue: 0.95, alpha: 1))!
grad.draw(in: CGRect(origin: .zero, size: size), angle: -90)

// Arrow between the icons (icons sit at x 170 and 470, y 200 from the top).
let teal = NSColor(srgbRed: 0.031, green: 0.478, blue: 0.502, alpha: 1)
let y = size.height - 200
let path = NSBezierPath()
path.move(to: CGPoint(x: 262, y: y))
path.curve(to: CGPoint(x: 372, y: y), controlPoint1: CGPoint(x: 295, y: y + 22), controlPoint2: CGPoint(x: 340, y: y + 22))
path.lineWidth = 4
path.lineCapStyle = .round
teal.setStroke()
path.stroke()
let head = NSBezierPath()
head.move(to: CGPoint(x: 358, y: y + 12))
head.line(to: CGPoint(x: 374, y: y))
head.line(to: CGPoint(x: 356, y: y - 8))
head.lineWidth = 4
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.stroke()

// Instruction.
let para = NSMutableParagraphStyle(); para.alignment = .center
let title = NSAttributedString(string: "Drag Sift to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
    .foregroundColor: NSColor(white: 0.12, alpha: 1), .paragraphStyle: para])
title.draw(in: CGRect(x: 0, y: 58, width: size.width, height: 24))
let sub = NSAttributedString(string: "Then open Sift from Applications.", attributes: [
    .font: NSFont.systemFont(ofSize: 12.5),
    .foregroundColor: NSColor(white: 0.42, alpha: 1), .paragraphStyle: para])
sub.draw(in: CGRect(x: 0, y: 36, width: size.width, height: 20))
_ = ctx
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: out)
