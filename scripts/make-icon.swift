// Regenerates Resources/AppIcon.icns:  swift scripts/make-icon.swift
import AppKit

let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    let tile = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(srgbRed: 0.10, green: 0.16, blue: 0.30, alpha: 1), ending: NSColor(srgbRed: 0.15, green: 0.38, blue: 0.70, alpha: 1))!.draw(in: tile, angle: 70)
    let line = NSBezierPath()
    let points: [(CGFloat, CGFloat)] = [(230, 400), (370, 520), (500, 430), (640, 640), (790, 730)]
    line.move(to: NSPoint(x: points[0].0 * s, y: points[0].1 * s))
    points.dropFirst().forEach { line.line(to: NSPoint(x: $0.0 * s, y: $0.1 * s)) }
    line.lineWidth = 52 * s
    line.lineCapStyle = .round
    line.lineJoinStyle = .round
    NSColor.white.setStroke()
    line.stroke()
    NSColor.white.withAlphaComponent(0.45).setFill()
    for (y, width) in [(290, 560), (215, 360)] as [(CGFloat, CGFloat)] {
        NSBezierPath(roundedRect: NSRect(x: 230 * s, y: y * s, width: width * s, height: 34 * s), xRadius: 17 * s, yRadius: 17 * s).fill()
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: iconset.appending(path: "icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: iconset.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(filePath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
