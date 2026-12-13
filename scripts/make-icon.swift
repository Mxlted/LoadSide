import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else { fatalError("Provide an iconset output directory") }
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

func drawIcon(size: Int) throws -> Data {
    guard
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let graphics = NSGraphicsContext(bitmapImageRep: bitmap)
    else { fatalError("Unable to create a bitmap") }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let paper = NSColor(srgbRed: 0.98, green: 0.97, blue: 0.94, alpha: 1)
    let graphite = NSColor(srgbRed: 0.14, green: 0.14, blue: 0.12, alpha: 1)
    let orange = NSColor(srgbRed: 0.98, green: 0.31, blue: 0.11, alpha: 1)
    let rect = NSRect(x: 90, y: 90, width: 844, height: 844)
    let tile = NSBezierPath(roundedRect: rect, xRadius: 190, yRadius: 190)
    if size >= 64 {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.shadowBlurRadius = 26 * CGFloat(size) / 1024
        shadow.shadowOffset = NSSize(width: 0, height: -12 * CGFloat(size) / 1024)
        shadow.set()
    }
    paper.setFill()
    tile.fill()
    NSShadow().set()
    NSColor.black.withAlphaComponent(0.09).setStroke()
    tile.lineWidth = 5
    tile.stroke()

    func plate(_ y: CGFloat, fill: NSColor, edge: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 512, y: y + 139))
        path.line(to: NSPoint(x: 810, y: y))
        path.line(to: NSPoint(x: 512, y: y - 139))
        path.line(to: NSPoint(x: 214, y: y))
        path.close()
        path.lineJoinStyle = .round
        edge.setStroke()
        path.lineWidth = size <= 32 ? 88 : 68
        path.stroke()
        fill.setFill()
        fill.setStroke()
        path.lineWidth = 32
        path.fill()
        path.stroke()
    }
    // The tiny icon uses the same two-color silhouette as the titlebar.
    plate(353, fill: graphite, edge: graphite)
    plate(506, fill: size <= 32 ? graphite : .white, edge: size <= 32 ? paper : graphite)
    plate(666, fill: orange, edge: size <= 32 ? paper : graphite)
    if size > 32 {
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 598, y: 706))
        arrow.line(to: NSPoint(x: 428, y: 626))
        arrow.move(to: NSPoint(x: 428, y: 690))
        arrow.line(to: NSPoint(x: 428, y: 626))
        arrow.line(to: NSPoint(x: 558, y: 626))
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.lineWidth = 33
        NSColor.white.setStroke()
        arrow.stroke()
    }
    guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Unable to encode icon") }
    return png
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let data = try drawIcon(size: points * scale)
        try data.write(to: destination.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}
