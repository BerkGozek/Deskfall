// Draws the app icon. Run from apps/Deskfall: swift tools/make-icon.swift
import AppKit

let set = "Deskfall/Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)

func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)

    let plate = NSBezierPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    plate.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.98, green: 0.55, blue: 0.42, alpha: 1),
        NSColor(srgbRed: 0.55, green: 0.30, blue: 0.68, alpha: 1),
        NSColor(srgbRed: 0.12, green: 0.16, blue: 0.42, alpha: 1),
    ])!.draw(in: plate, angle: 90)

    // Hills, so it reads as a wallpaper
    let hills = NSBezierPath()
    hills.move(to: CGPoint(x: 100, y: 100))
    hills.line(to: CGPoint(x: 100, y: 330))
    hills.curve(to: CGPoint(x: 924, y: 290), controlPoint1: CGPoint(x: 400, y: 520), controlPoint2: CGPoint(x: 600, y: 140))
    hills.line(to: CGPoint(x: 924, y: 100))
    NSColor(srgbRed: 0.10, green: 0.10, blue: 0.28, alpha: 0.75).setFill()
    hills.fill()

    // T piece
    for (x, y) in [(0, 0), (1, 0), (2, 0), (1, 1)] {
        let s: CGFloat = 180
        let r = CGRect(x: 242 + CGFloat(x) * s, y: 350 + CGFloat(y) * s, width: s, height: s)
            .insetBy(dx: 8, dy: 8)
        let block = NSBezierPath(roundedRect: r, xRadius: 30, yRadius: 30)
        NSColor.white.withAlphaComponent(0.82).setFill()
        block.fill()
        NSColor.white.setStroke()
        block.lineWidth = 8
        block.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)@\(scale)x.png"
        try render(size * scale).write(to: URL(fileURLWithPath: "\(set)/\(name)"))
        images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x", "filename": name])
    }
}
let info = ["author": "xcode", "version": 1] as [String: Any]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: .prettyPrinted)
    .write(to: URL(fileURLWithPath: "\(set)/Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": info], options: .prettyPrinted)
    .write(to: URL(fileURLWithPath: "Deskfall/Assets.xcassets/Contents.json"))
