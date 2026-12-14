import AppKit

// swift Tools/RenderIcon.swift (run from the project root)
let ctx = CGContext(
    data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let graphics = NSGraphicsContext(cgContext: ctx, flipped: false)
NSGraphicsContext.current = graphics

func color(_ rgb: Int) -> NSColor {
    NSColor(
        srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

func slab(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: CGFloat, _ colors: [Int]) {
    let rect = NSRect(x: x, y: y, width: w, height: h)
    let shape = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
    NSGradient(colors: colors.map(color))!.draw(in: shape, angle: 90)
}

slab(0, 0, 1024, 1024, 0, [0x072c32, 0x1a6a62, 0x229289])
ctx.translateBy(x: 512, y: 512)
ctx.rotate(by: 0.12)
ctx.translateBy(x: -512, y: -512)
ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 38, color: color(0x073733).cgColor)
slab(216, 123, 592, 751, 76, [0x3d651b, 0xb9e249, 0x58811c])
ctx.setShadow(offset: .zero, blur: 0, color: nil)
slab(216, 172, 592, 720, 74, [0xbdac84, 0xfffce4, 0xfffff8])
slab(225, 209, 574, 676, 68, [0xfff2d6, 0xfffffe])
slab(316, 415, 392, 262, 28, [0x850c0a, 0xd6210b, 0xae1208])
slab(385, 473, 254, 146, 6, [0xfffbed, 0xfffdf8])
slab(472, 297, 80, 484, 20, [0x850c0a, 0xd6210b, 0xae1208])
NSGraphicsContext.current = nil
let output = URL(fileURLWithPath: "Mahjong/Art.xcassets/AppIcon.appiconset/Icon.png")
let png = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(png, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(png))
