import AppKit

// 生成 1024x1024 的应用图标：蓝青渐变圆角方块 + 白色电源符号
let size = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("无法创建位图") }
rep.size = NSSize(width: size, height: size)

guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("无法创建绘图上下文") }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
let cg = ctx.cgContext
cg.clear(CGRect(x: 0, y: 0, width: size, height: size))
cg.setAllowsAntialiasing(true)
cg.setShouldAntialias(true)

let inset: CGFloat = 100
let rect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
let rounded = NSBezierPath(roundedRect: rect, xRadius: 186, yRadius: 186)

// 阴影
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowBlurRadius = 36
shadow.shadowOffset = NSSize(width: 0, height: -18)
NSGraphicsContext.saveGraphicsState()
shadow.set()
NSColor(srgbRed: 0.15, green: 0.32, blue: 0.75, alpha: 1).setFill()
rounded.fill()
NSGraphicsContext.restoreGraphicsState()

// 渐变主体
let gradient = NSGradient(colors: [
    NSColor(srgbRed: 0.27, green: 0.53, blue: 0.98, alpha: 1),
    NSColor(srgbRed: 0.05, green: 0.67, blue: 0.80, alpha: 1),
])!
gradient.draw(in: rounded, angle: -58)

// 顶部高光
let highlight = NSBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 10), xRadius: 176, yRadius: 176)
let hlGradient = NSGradient(colors: [
    NSColor.white.withAlphaComponent(0.22),
    NSColor.white.withAlphaComponent(0.0),
])!
hlGradient.draw(in: highlight, angle: -90)

// 电源符号
let white = NSColor.white
let center = NSPoint(x: 512, y: 490)
let radius: CGFloat = 228
let gapHalf: CGFloat = 38
let lineWidth: CGFloat = 70

let arc = NSBezierPath()
arc.appendArc(withCenter: center, radius: radius,
              startAngle: 90 + gapHalf, endAngle: 90 - gapHalf + 360,
              clockwise: false)
arc.lineWidth = lineWidth
arc.lineCapStyle = .round
arc.lineJoinStyle = .round
// 符号轻微投影
NSGraphicsContext.saveGraphicsState()
let glyphShadow = NSShadow()
glyphShadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
glyphShadow.shadowBlurRadius = 18
glyphShadow.shadowOffset = NSSize(width: 0, height: -8)
glyphShadow.set()
white.setStroke()
arc.stroke()

let bar = NSBezierPath()
bar.move(to: NSPoint(x: 512, y: 520))
bar.line(to: NSPoint(x: 512, y: 808))
bar.lineWidth = lineWidth
bar.lineCapStyle = .round
bar.stroke()
NSGraphicsContext.restoreGraphicsState()

ctx.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG 编码失败") }
let outURL = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png")
try! png.write(to: outURL)
print("saved \(outURL.path)")
