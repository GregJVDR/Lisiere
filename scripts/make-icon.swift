// Dessine l'icône de Lisière et remplit Lisiere/App/Assets.xcassets.
//   swift scripts/make-icon.swift      (depuis la racine du projet)
import AppKit

let accent = NSColor(srgbRed: 0.42, green: 0.52, blue: 1, alpha: 1)

func rounded(_ rect: CGRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius) }

/// Coordonnées sur une grille de 1024, forme de 824 centrée comme le veut le gabarit macOS.
func draw() {
    let body = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 186)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = .black.withAlphaComponent(0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 24
    shadow.set()
    NSColor.black.setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.21, blue: 0.27, alpha: 1), ending: NSColor(srgbRed: 0.08, green: 0.08, blue: 0.11, alpha: 1))!.draw(in: body, angle: -90)

    // Le trackpad : barre du haut, bord gauche, centre et bord droit allumé.
    let soft = NSColor.white.withAlphaComponent(0.16)
    soft.setFill()
    for index in 0..<3 { rounded(CGRect(x: 196 + CGFloat(index) * 216, y: 706, width: 200, height: 106), 36).fill() }
    rounded(CGRect(x: 196, y: 212, width: 92, height: 478), 36).fill()
    let right = rounded(CGRect(x: 736, y: 212, width: 92, height: 478), 36)
    right.fill()
    NSGraphicsContext.saveGraphicsState()
    right.addClip()
    accent.setFill()
    CGRect(x: 736, y: 212, width: 92, height: 290).fill()
    NSGraphicsContext.restoreGraphicsState()

    let ring = NSBezierPath(ovalIn: CGRect(x: 362, y: 301, width: 300, height: 300))
    ring.lineWidth = 48
    accent.setStroke()
    ring.stroke()
}

let set = URL(fileURLWithPath: "Lisiere/App/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale, name = "icon_\(points)@\(scale)x.png"
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        NSGraphicsContext.current!.flushGraphics()
        try bitmap.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let info: [String: Any] = ["author": "xcode", "version": 1]
for (url, body) in [(set, ["images": images, "info": info] as [String: Any]), (set.deletingLastPathComponent(), ["info": info])] {
    try JSONSerialization.data(withJSONObject: body, options: [.prettyPrinted, .sortedKeys]).write(to: url.appendingPathComponent("Contents.json"))
}
