// Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
// Reproducible 1024px opaque iOS icon, rendered from geometric paths.
import AppKit
import CoreGraphics
import ImageIO
let size = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                    bytesPerRow: size * 4, space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255,
            blue: CGFloat(hex & 255)/255, alpha: 1)
}
let bg = CGGradient(colorsSpace: colorSpace, colors: [color(0x183A40), color(0x08181E)] as CFArray, locations: [0,1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 200, y: 1024), end: CGPoint(x: 900, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let center = CGPoint(x: 512, y: 476)
func polar(_ degrees: CGFloat, _ radius: CGFloat) -> CGPoint {
    let a = degrees * .pi / 180
    return CGPoint(x: center.x + cos(a)*radius, y: center.y + sin(a)*radius)
}
func arc(_ from: CGFloat, _ to: CGFloat, radius: CGFloat, width: CGFloat, tint: UInt32) {
    ctx.beginPath()
    ctx.move(to: polar(from, radius))
    for i in 1...180 {
        ctx.addLine(to: polar(from + (to-from)*CGFloat(i)/180, radius))
    }
    ctx.setStrokeColor(color(tint)); ctx.setLineWidth(width); ctx.setLineCap(.round); ctx.strokePath()
}
arc(219, -39, radius: 306, width: 76, tint: 0x2D5558)
arc(219, 61, radius: 306, width: 76, tint: 0x83E6C4)
for angle in stride(from: 212, through: -32, by: -31) {
    ctx.beginPath()
    ctx.move(to: polar(CGFloat(angle), 226))
    ctx.addLine(to: polar(CGFloat(angle), 247))
    ctx.setStrokeColor(color(0xB0D6CE)); ctx.setLineWidth(10); ctx.setLineCap(.round); ctx.strokePath()
}
// A single rising telemetry trace in the center: no numbers or decorative lettering.
let trace: [CGPoint] = [(310,445),(390,445),(450,545),(513,408),(590,555),(690,555)].map{CGPoint(x:$0.0,y:$0.1)}
ctx.beginPath(); ctx.addLines(between: trace)
ctx.setLineJoin(.round); ctx.setLineCap(.round); ctx.setLineWidth(35)
ctx.setStrokeColor(color(0xF2FAEC)); ctx.strokePath()
ctx.setFillColor(color(0x83E6C4))
ctx.fillEllipse(in: CGRect(x: 672, y: 537, width: 36, height: 36))
ctx.setFillColor(color(0xD8F1E7))
ctx.fill(CGRect(x: 470, y: 217, width: 84, height: 15))
let target = URL(fileURLWithPath: CommandLine.arguments[1])
let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(target as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
precondition(CGImageDestinationFinalize(dest))
