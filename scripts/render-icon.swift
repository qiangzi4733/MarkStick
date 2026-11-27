#!/usr/bin/env swift
// Renders the layers of MarkStick's Liquid Glass app icon (MarkStick/AppIcon.icon).
// The background gradient lives in AppIcon.icon/icon.json; this draws the foreground layers.
//
// Usage: swift scripts/render-icon.swift

import AppKit

let canvas = CGSize(width: 1024, height: 1024)
let center = CGPoint(x: 512, y: 512)
let tilt: CGFloat = -6 * .pi / 180
let outputDir = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("MarkStick/AppIcon.icon/Assets", isDirectory: true)

func render(_ name: String, draw: (CGContext) -> Void) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8,
                              bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("context") }
    ctx.setShouldAntialias(true)
    // Every layer shares the same slight tilt, like a note stuck on a desk.
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: tilt)
    ctx.translateBy(x: -center.x, y: -center.y)
    draw(ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let url = outputDir.appendingPathComponent(name)
    try rep.representation(using: .png, properties: [:])!.write(to: url)
    print("wrote", url.path)
}

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

// Layer 1: the sticky note, with a folded bottom-right corner.
let note = CGRect(x: 212, y: 212, width: 600, height: 600)
let fold: CGFloat = 150
let radius: CGFloat = 72

try render("note.png") { ctx in
    let path = CGMutablePath()
    path.move(to: CGPoint(x: note.minX + radius, y: note.maxY))
    path.addArc(tangent1End: CGPoint(x: note.maxX, y: note.maxY), tangent2End: CGPoint(x: note.maxX, y: note.minY),
                radius: radius)
    path.addLine(to: CGPoint(x: note.maxX, y: note.minY + fold))
    path.addLine(to: CGPoint(x: note.maxX - fold, y: note.minY))
    path.addArc(tangent1End: CGPoint(x: note.minX, y: note.minY), tangent2End: CGPoint(x: note.minX, y: note.maxY),
                radius: radius)
    path.addArc(tangent1End: CGPoint(x: note.minX, y: note.maxY), tangent2End: CGPoint(x: note.maxX, y: note.maxY),
                radius: radius)
    path.closeSubpath()
    ctx.addPath(path)
    ctx.setFillColor(rgb(255, 252, 240))
    ctx.fillPath()
}

// Layer 2: the folded corner flap.
try render("fold.png") { ctx in
    let path = CGMutablePath()
    path.move(to: CGPoint(x: note.maxX, y: note.minY + fold))
    path.addLine(to: CGPoint(x: note.maxX - fold, y: note.minY))
    path.addQuadCurve(to: CGPoint(x: note.maxX - fold * 0.92, y: note.minY + fold * 0.92),
                      control: CGPoint(x: note.maxX - fold * 1.02, y: note.minY + fold * 0.55))
    path.addQuadCurve(to: CGPoint(x: note.maxX, y: note.minY + fold),
                      control: CGPoint(x: note.maxX - fold * 0.55, y: note.minY + fold * 1.02))
    path.closeSubpath()
    ctx.addPath(path)
    ctx.setFillColor(rgb(255, 214, 102))
    ctx.fillPath()
}

// Layer 3: the Markdown mark "M↓".
try render("mark.png") { ctx in
    let ink = rgb(44, 44, 52)
    let line: CGFloat = 58
    let bottom: CGFloat = 400, top: CGFloat = 640
    ctx.setStrokeColor(ink)
    ctx.setLineWidth(line)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // M
    ctx.move(to: CGPoint(x: 318, y: bottom))
    ctx.addLine(to: CGPoint(x: 318, y: top))
    ctx.addLine(to: CGPoint(x: 425, y: 520))
    ctx.addLine(to: CGPoint(x: 532, y: top))
    ctx.addLine(to: CGPoint(x: 532, y: bottom))
    ctx.strokePath()

    // ↓
    let arrowX: CGFloat = 668
    ctx.move(to: CGPoint(x: arrowX, y: top))
    ctx.addLine(to: CGPoint(x: arrowX, y: bottom + 90))
    ctx.strokePath()
    ctx.setFillColor(ink)
    let head = CGMutablePath()
    head.move(to: CGPoint(x: arrowX - 92, y: bottom + 120))
    head.addLine(to: CGPoint(x: arrowX + 92, y: bottom + 120))
    head.addLine(to: CGPoint(x: arrowX, y: bottom - 6))
    head.closeSubpath()
    ctx.addPath(head)
    ctx.setLineWidth(22)
    ctx.drawPath(using: .fillStroke)
}
