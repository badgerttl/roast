import AppKit

func drawSteep(_ box: NSBezierPath, pixels: Int) {
    NSColor(srgbRed: 0.015, green: 0.49, blue: 0.48, alpha: 1).setFill()
    box.fill()
    NSColor.white.setFill()
    NSColor.white.setStroke()
    for y: CGFloat in [202, 758] {
        NSBezierPath(roundedRect: NSRect(x: 258, y: y, width: 508, height: 64),
                     xRadius: 32, yRadius: 32).fill()
    }
    for sign: CGFloat in [-1, 1] {
        let edge = NSBezierPath()
        for (i, p) in [(192,774),(192,694),(35,526),(35,498),(192,330),(192,250)].enumerated() {
            let point = NSPoint(x: 512 + sign * CGFloat(p.0), y: CGFloat(p.1))
            if i == 0 { edge.move(to: point) } else { edge.line(to: point) }
        }
        edge.lineWidth = pixels <= 32 ? 64 : 54
        edge.lineJoinStyle = .round
        edge.stroke()
    }
    let sand = NSBezierPath()
    sand.move(to: NSPoint(x: 348, y: 256))
    sand.line(to: NSPoint(x: 512, y: 409))
    sand.line(to: NSPoint(x: 676, y: 256))
    sand.close()
    sand.fill()
}
