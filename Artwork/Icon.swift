import AppKit

let folder = URL(fileURLWithPath: ".build/Roast.iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let px = size * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    func color(_ hex: Int) -> NSColor {
      NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
              blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    let tile = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:188,yRadius:188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.shadowBlurRadius = 25
    shadow.shadowOffset = NSSize(width:0,height:-16)
    shadow.set()
    color(0x091f20).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors:[color(0x071e22),color(0x0b3937),color(0x246256)])!.draw(in:tile,angle:111)
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    let edge = NSGradient(starting:NSColor.white.withAlphaComponent(0.025),ending:NSColor.white.withAlphaComponent(0.38))!
    let rim = tile.copy() as! NSBezierPath
    rim.append(NSBezierPath(roundedRect:NSRect(x:106,y:106,width:812,height:812),xRadius:182,yRadius:182))
    rim.windingRule = .evenOdd
    edge.draw(in:rim,angle:90)
    NSGraphicsContext.restoreGraphicsState()

    // Two continuous lobes leave an S-shaped cutout at small sizes.
    ctx.cgContext.translateBy(x:512,y:512)
    ctx.cgContext.rotate(by:-0.65)
    let gap: CGFloat = px <= 32 ? 27 : 16
    let lobe = NSBezierPath()
    lobe.move(to:NSPoint(x:-gap-13,y:301))
    lobe.curve(to:NSPoint(x:-226,y:-12),controlPoint1:NSPoint(x:-151,y:292),controlPoint2:NSPoint(x:-237,y:146))
    lobe.curve(to:NSPoint(x:6-gap,y:-304),controlPoint1:NSPoint(x:-216,y:-169),controlPoint2:NSPoint(x:-123,y:-303))
    lobe.curve(to:NSPoint(x:-gap+4,y:-14),controlPoint1:NSPoint(x:80-gap,y:-211),controlPoint2:NSPoint(x:78-gap,y:-126))
    lobe.curve(to:NSPoint(x:-gap-13,y:301),controlPoint1:NSPoint(x:-75-gap,y:103),controlPoint2:NSPoint(x:-75-gap,y:181))
    lobe.close()
    for side in 0...1 {
      if side == 1 { ctx.cgContext.rotate(by:.pi) }
      NSGraphicsContext.saveGraphicsState()
      let depth = NSShadow()
      depth.shadowColor = NSColor.black.withAlphaComponent(0.35)
      depth.shadowOffset = NSSize(width:0,height:-14)
      depth.shadowBlurRadius = 18
      depth.set()
      color(0x9b522d).setFill()
      lobe.fill()
      NSGraphicsContext.restoreGraphicsState()
      let colors = side == 0 ? [0xd88c48,0xffca83,0xffedc6] : [0xffd99b,0xe9a05e,0xbd6734]
      NSGradient(colors:colors.map(color))!.draw(in:lobe,angle:120)
      if px >= 64 {
        NSGraphicsContext.saveGraphicsState()
        lobe.addClip()
        lobe.lineWidth = 6
        NSColor.white.withAlphaComponent(0.26).setStroke()
        lobe.stroke()
        NSGraphicsContext.restoreGraphicsState()
      }
    }
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(name))
  }
}
