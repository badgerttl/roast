import AppKit

func cupImage(steaming: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 22, height: 20), flipped: false) { _ in
        NSColor.black.set()
        let cup = NSBezierPath()
        cup.lineWidth = 1.55
        cup.lineJoinStyle = .round
        cup.lineCapStyle = .round
        cup.move(to: CGPoint(x: 3,y: 12))
        cup.line(to: CGPoint(x: 16,y: 12))
        cup.curve(to: CGPoint(x: 12,y: 4), controlPoint1: CGPoint(x: 16,y: 8), controlPoint2: CGPoint(x: 16,y: 5))
        cup.line(to: CGPoint(x: 7,y: 4))
        cup.curve(to: CGPoint(x: 3,y: 12), controlPoint1: CGPoint(x: 3,y: 5), controlPoint2: CGPoint(x: 3,y: 8))
        cup.close()
        if steaming { cup.fill() }
        cup.move(to: CGPoint(x: 16,y: 11))
        cup.curve(to: CGPoint(x: 15.5,y: 6.5), controlPoint1: CGPoint(x: 21,y: 12), controlPoint2: CGPoint(x: 21,y: 6.5))
        cup.move(to: CGPoint(x: 2,y: 1.5))
        cup.line(to: CGPoint(x: 18,y: 1.5))
        if steaming {
            for x: CGFloat in [6,10,14] {
                cup.move(to: CGPoint(x: x,y: 14.5))
                cup.curve(to: CGPoint(x: x,y: 18.5), controlPoint1: CGPoint(x: x+1.7,y: 16), controlPoint2: CGPoint(x: x-1.7,y: 17))
            }
        }
        cup.stroke()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Brew"
    return image
}
