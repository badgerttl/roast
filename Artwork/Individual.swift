import AppKit

let styles: [String:(String,CGFloat)] = [
    "Grove": ("folder.fill",0.43), "Pulse": ("waveform.path.ecg",0.95),
    "Beacon": ("antenna.radiowaves.left.and.right",0.56),
    "Scratch": ("square.and.pencil",0.13), "Chord": ("keyboard",0.735), "Brew": ("cup.and.saucer.fill",0.035)
]
for app in CommandLine.arguments.dropFirst() {
    let style = styles[app]
    let folder = URL(fileURLWithPath: ".build/\(app).iconset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let glyph = style.map { NSImage(systemSymbolName: $0.0, accessibilityDescription: nil)!
        .withSymbolConfiguration(.init(pointSize: 510, weight: .semibold))!
        .withSymbolConfiguration(.init(paletteColors: [.white]))! }
    for size in [16,32,128,256,512] {
        for scale in [1,2] {
            let px = size * scale
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            let context = NSGraphicsContext(bitmapImageRep: rep)!
            NSGraphicsContext.current = context
            context.cgContext.scaleBy(x: CGFloat(px)/1024, y: CGFloat(px)/1024)
            let box = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 206, yRadius: 206)
            if app == "Steep" {
                drawSteep(box, pixels: px)
            } else if let (_, hue) = style, let glyph {
                let factor = min(540/glyph.size.width, 500/glyph.size.height)
                let w = glyph.size.width * factor, h = glyph.size.height * factor
                let light = NSColor(hue: hue, saturation: 0.76, brightness: 0.9, alpha: 1)
                let dark = NSColor(hue: hue+0.035, saturation: 0.88, brightness: 0.38, alpha: 1)
                NSGradient(starting: dark, ending: light)!.draw(in: box, angle: 65)
                box.lineWidth = 8
                NSColor.white.withAlphaComponent(0.25).setStroke()
                box.stroke()
                glyph.draw(in: NSRect(x: 512-w/2, y: 512-h/2, width: w, height: h))
            }
            NSGraphicsContext.restoreGraphicsState()
            let file = "icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
            try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(file))
        }
    }
}
