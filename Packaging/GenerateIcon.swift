import AppKit
import Foundation

// Code-native artwork. No network assets or external tooling required.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
func drawIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 1024
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: scale, y: scale)
    let rect = NSRect(x: 76, y: 76, width: 872, height: 872)
    NSColor(calibratedRed: 0.08, green: 0.24, blue: 0.24, alpha: 1).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 198, yRadius: 198).fill()
    let paper = NSRect(x: 258, y: 230, width: 508, height: 582)
    NSColor(calibratedRed: 0.96, green: 0.96, blue: 0.91, alpha: 1).setFill()
    NSBezierPath(roundedRect: paper, xRadius: 42, yRadius: 42).fill()
    let stripe = NSBezierPath(roundedRect: NSRect(x: 303, y: 620, width: 251, height: 18), xRadius: 9, yRadius: 9)
    NSColor(calibratedRed: 0.67, green: 0.76, blue: 0.72, alpha: 1).setFill()
    stripe.fill()
    for y in [568, 516, 464] {
        NSBezierPath(roundedRect: NSRect(x: 303, y: CGFloat(y), width: y == 464 ? 240 : 350, height: 16), xRadius: 8, yRadius: 8).fill()
    }
    let text = "md" as NSString
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 156, weight: .bold),
        .foregroundColor: NSColor(calibratedRed: 0.08, green: 0.24, blue: 0.24, alpha: 1)
    ]
    text.draw(at: NSPoint(x: 306, y: 259), withAttributes: attributes)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let suffix = factor == 2 ? "@2x" : ""
        try drawIcon(pixels: points * factor).write(to: output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}

// ICNS is a big-endian chunk container. Modern icon representations carry PNG
// payloads, allowing a deterministic bundle without ImageIO/iconutil services.
if CommandLine.arguments.count > 2 {
    func bigEndian(_ value: Int) -> Data {
        var number = UInt32(value).bigEndian
        return withUnsafeBytes(of: &number) { Data($0) }
    }
    let representations: [(String, String)] = [
        ("icp4", "icon_16x16.png"), ("icp5", "icon_32x32.png"),
        ("icp6", "icon_32x32@2x.png"), ("ic07", "icon_128x128.png"),
        ("ic08", "icon_256x256.png"), ("ic09", "icon_512x512.png"),
        ("ic10", "icon_512x512@2x.png"), ("ic11", "icon_16x16@2x.png"),
        ("ic12", "icon_32x32@2x.png"), ("ic13", "icon_128x128@2x.png"),
        ("ic14", "icon_256x256@2x.png")
    ]
    var chunks = Data()
    for (type, filename) in representations {
        let payload = try Data(contentsOf: output.appendingPathComponent(filename))
        chunks.append(Data(type.utf8))
        chunks.append(bigEndian(payload.count + 8))
        chunks.append(payload)
    }
    var icon = Data("icns".utf8)
    icon.append(bigEndian(chunks.count + 8))
    icon.append(chunks)
    try icon.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
