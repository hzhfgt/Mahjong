import UIKit

extension UIColor {
    convenience init(rgb: Int, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }
}

func render(_ size: CGSize, scale: CGFloat = 2, _ paint: (CGContext) -> Void) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    return UIGraphicsImageRenderer(size: size, format: format).image { paint($0.cgContext) }
}

func text(
    _ value: String, _ center: CGPoint, size: CGFloat, color: UIColor = .white,
    bold: Bool = false, stroke: CGFloat = 0
) {
    let name = bold ? "HelveticaNeue-Bold" : "HelveticaNeue"
    let font = UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size)
    var style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    if stroke > 0 {
        style[.strokeWidth] = -stroke
        style[.strokeColor] = UIColor(rgb: 0x140f0b)
    }
    let dimensions = value.size(withAttributes: style)
    let pos = CGPoint(x: center.x - dimensions.width / 2, y: center.y - dimensions.height / 2)
    value.draw(at: pos, withAttributes: style)
}

func rounded(_ rect: CGRect, _ radius: CGFloat, color: UIColor) {
    color.setFill()
    UIBezierPath(roundedRect: rect, cornerRadius: radius).fill()
}

func gradient(_ rect: CGRect, colors: [Int], radius: CGFloat) {
    let context = UIGraphicsGetCurrentContext()!
    context.saveGState()
    UIBezierPath(roundedRect: rect, cornerRadius: radius).addClip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors.map { UIColor(rgb: $0).cgColor } as CFArray, locations: nil)!
    context.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
    context.restoreGState()
}

final class Artwork {
    static let shared = Artwork()
    private let atlas = UIImage(named: "TableAtlas.jpg")!.cgImage!
    private var sprites: [NSValue: UIImage] = [:]
    private var faces: [Tile: UIImage] = [:]
    private var tiles: [Int: UIImage] = [:]

    // The supplied 1280 x 960 artwork is used as a sprite atlas, never a board state.
    func sprite(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> UIImage {
        let rect = CGRect(x: x, y: y, width: w, height: h)
        let key = NSValue(cgRect: rect)
        if let image = sprites[key] { return image }
        let image = UIImage(cgImage: atlas.cropping(to: rect)!)
        sprites[key] = image
        return image
    }

    lazy var felt: UIImage = {
        // Measured weave colors on a half-table grid, mirrored around the centerline.
        let grid = [
            [0x0e2c34, 0x0e3037, 0x10353c, 0x143b42, 0x144146, 0x154247],
            [0x0e2f36, 0x12373d, 0x154247, 0x1a4e4f, 0x1e5555, 0x205757],
            [0x103239, 0x154147, 0x1b5454, 0x226361, 0x266965, 0x276b67],
            [0x11383f, 0x1c504f, 0x216665, 0x29736e, 0x2b7870, 0x2b7a72],
            [0x123a40, 0x1b5153, 0x236b67, 0x2b7a72, 0x2e7f77, 0x30817a],
            [0x12383f, 0x1c5052, 0x216665, 0x29736f, 0x2b7971, 0x2b7a72],
            [0x103239, 0x154147, 0x1c5354, 0x236361, 0x266965, 0x276b67],
            [0x0d2e35, 0x11343b, 0x143e42, 0x17484b, 0x194d4f, 0x1b4e4f],
            [0x0c2d34, 0x0d2e35, 0x103139, 0x11383f, 0x133c42, 0x153d44],
        ]
        let rows = [0, 110, 220, 325, 450, 580, 700, 854, 960]
        let bitmap = CGContext(
            data: nil, width: 1280, height: 960, bitsPerComponent: 8, bytesPerRow: 5120,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let pixels = bitmap.data!.assumingMemoryBound(to: UInt8.self)
        var seed: UInt32 = 7
        for y in 0..<960 {
            let r = rows.lastIndex { $0 <= y }!
            let v = (y - rows[r]) * 256 / (rows[r + 1] - rows[r])
            for x in 0..<1280 {
                let u = min(x, 1279 - x)
                let i = u / 128
                let a = u % 128
                seed = 1_664_525 &* seed &+ 1_013_904_223
                let noise = Int(seed >> 30) - 1
                for channel in 0..<3 {
                    let shift = 16 - 8 * channel
                    func component(_ row: Int) -> Int {
                        let left = grid[row][i] >> shift & 255
                        let right = grid[row][i + 1] >> shift & 255
                        return (128 - a) * left + a * right
                    }
                    let c = (component(r) * (256 - v) + component(r + 1) * v) >> 15
                    pixels[5120 * y + x * 4 + channel] = UInt8(c + noise)
                }
            }
        }
        return render(CGSize(width: 1280, height: 960), scale: 1) { context in
            UIImage(cgImage: bitmap.makeImage()!).draw(at: .zero)
            let relief = sprite(400, 265, 480, 340)
            for inset in stride(from: 0, to: 20, by: 2) {
                context.saveGState()
                context.clip(
                    to: CGRect(x: 400 + inset, y: 265 + inset, width: 480 - 2 * inset, height: 340 - 2 * inset))
                relief.draw(at: CGPoint(x: 400, y: 265), blendMode: .normal, alpha: 1 / CGFloat(10 - inset / 2))
                context.restoreGState()
            }
        }
    }()

    // Normalize a printed design against the local ivory level before stamping it on
    // other faces. The hand's original ivory darkens towards the bottom bevel.
    private func printMask(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> UIImage {
        let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(sprite(x, y, w, h).cgImage!, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = context.data!.assumingMemoryBound(to: UInt8.self)
        for row in 0..<h {
            let ivory = max(178, 233 - max(0, y + row - 793))
            for col in 0..<w {
                let k = (row * w + col) * 4
                for c in 0...2 { p[k + c] = UInt8(min(255, Int(p[k + c]) * 255 / (ivory - 6))) }
            }
        }
        return UIImage(cgImage: context.makeImage()!)
    }

    private let handOrigins: [Tile: Int] = [
        2: 40, 4: 125, 5: 210, 7: 295, 8: 380, 9: 465, 11: 550, 12: 635,
        16: 720, 20: 805, 21: 890, 23: 975, 25: 1060, 14: 1155,
    ]

    private func design(_ tile: Tile) -> UIImage {
        if let image = faces[tile] { return image }
        let image = render(CGSize(width: 85, height: 100)) { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 85, height: 100))
            if let x = handOrigins[tile] {
                printMask(x + 6, 767, 73, 83).draw(at: CGPoint(x: 6, y: 8))
                return
            }
            let prints: [Tile: (Int, Int, Bool)] = [
                0: (543, 610, false), 3: (678, 93, true), 18: (723, 610, false),
                27: (363, 610, false), 28: (663, 610, false), 29: (423, 610, false),
                30: (483, 610, false), 31: (303, 610, false), 32: (710, 173, true), 33: (650, 173, true),
            ]
            if let (x, y, flip) = prints[tile] {
                if flip {
                    ctx.translateBy(x: 85, y: 100)
                    ctx.rotate(by: .pi)
                }
                printMask(x + 5, y + 6, 50, 60).draw(in: CGRect(x: 7, y: 9, width: 71, height: 83))
            } else if tile < 9 {
                printMask(54, 799, 57, 49).draw(at: CGPoint(x: 14, y: 40))
                drawNumeral(tile == 1, in: ctx)
            } else if tile < 18 {
                bamboo(tile - 8)
            } else {
                circles(tile - 17)
            }
        }
        faces[tile] = image
        return image
    }

    private func drawNumeral(_ two: Bool, in ctx: CGContext) {
        func brush(_ points: [(CGFloat, CGFloat)]) {
            ctx.beginPath()
            for (index, point) in points.enumerated() {
                let p = CGPoint(x: point.0, y: point.1)
                if index == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
            }
            ctx.closePath()
            ctx.fillPath()
        }
        UIColor(rgb: 0x101010).setFill()
        if two {
            brush([(29, 21), (38, 20), (51, 16), (56, 18), (57, 21), (49, 22), (34, 25)])
            brush([(20, 34), (29, 34), (58, 29), (64, 31), (66, 35), (52, 34), (35, 36), (26, 39)])
        } else {
            brush([(22, 29), (33, 27), (56, 20), (63, 21), (65, 24), (52, 25), (27, 33)])
            brush([
                (34, 15), (38, 14), (42, 17), (40, 30), (41, 34), (48, 35), (55, 33), (58, 28),
                (62, 36), (57, 39), (42, 39), (36, 36), (36, 19),
            ])
        }
    }

    private func bamboo(_ rank: Int) {
        let stick = printMask(658, 773, 15, 36)
        let red = printMask(178, 210, 9, 16)
        func mark(_ x: Int, _ y: Int, special: Bool = false) {
            let tall = rank == 2
            let height = tall ? 34 : 23
            (special ? red : stick).draw(in: CGRect(x: x - 7, y: y - height / 2, width: 14, height: height))
        }
        switch rank {
        case 2:
            mark(43, 32)
            mark(43, 69)
        case 5:
            for y in [23, 76] {
                mark(24, y)
                mark(61, y)
            }
            mark(43, 50, special: true)
        case 7:
            mark(43, 25, special: true)
            for y in [50, 75] { for x in [23, 43, 63] { mark(x, y) } }
        default:
            for y in [25, 50, 75] { for x in [23, 43, 63] { mark(x, y, special: x == 43) } }
        }
    }

    private func circles(_ rank: Int) {
        let marks = [printMask(906, 772, 25, 25), printMask(835, 795, 26, 26), printMask(933, 772, 26, 25)]
        func dot(_ index: Int, _ x: Int, _ y: Int, _ d: Int = 24) {
            let rect = CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)
            let ctx = UIGraphicsGetCurrentContext()!
            ctx.saveGState()
            UIBezierPath(ovalIn: rect).addClip()
            marks[index].draw(in: rect)
            ctx.restoreGState()
        }
        switch rank {
        case 2:
            dot(0, 43, 31, 32)
            dot(0, 43, 69, 32)
        case 5:
            dot(0, 24, 24)
            dot(2, 61, 24)
            dot(1, 43, 50)
            dot(2, 24, 76)
            dot(0, 61, 76)
        case 7:
            dot(1, 23, 18, 19)
            dot(1, 43, 28, 19)
            dot(1, 63, 38, 19)
            for y in [57, 78] {
                dot(0, 31, y, 21)
                dot(0, 54, y, 21)
            }
        default:
            for y in [25, 50, 75] {
                dot(0, 21, y, 21)
                dot(1, 43, y, 21)
                dot(2, 65, y, 21)
            }
        }
    }

    func piece(_ tile: Tile, facing seat: Int = 0, standing: Bool = false) -> UIImage {
        let key = tile + (standing ? 4 : seat) * 34
        if let image = tiles[key] { return image }
        let side = seat % 2 == 1
        let size =
            standing
            ? CGSize(width: 85, height: 117) : (side ? CGSize(width: 75, height: 65) : CGSize(width: 60, height: 87))
        let image = render(size) { ctx in
            let rect = CGRect(origin: .zero, size: size)
            UIBezierPath(roundedRect: rect, cornerRadius: standing ? 9 : 6).addClip()
            if standing, let x = handOrigins[tile] {
                sprite(x, 743, 85, 117).draw(in: rect)
                return
            }
            let blank = standing ? sprite(40, 743, 85, 117) : sprite(303, 610, 60, 87)
            let edge: CGFloat = standing ? 10 : 6
            blank.draw(in: rect)
            // Replace the printing area with the clean vertical strip while retaining both edges.
            let strip = standing ? sprite(50, 743, 2, 117) : sprite(309, 610, 2, 87)
            strip.draw(in: rect.insetBy(dx: edge - 1, dy: 0))
            ctx.translateBy(x: size.width / 2, y: standing ? 66 : (side ? 27 : 36))
            ctx.rotate(by: -CGFloat(seat) * .pi / 2)
            let width: CGFloat = standing ? 85 : 60
            let height: CGFloat = standing ? 100 : 72
            design(tile).draw(
                in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                blendMode: .multiply, alpha: 1)
        }
        tiles[key] = image
        return image
    }
}
