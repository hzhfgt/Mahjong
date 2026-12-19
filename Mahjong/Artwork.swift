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
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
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
                pixels[5120 * y + x * 4 + 3] = 255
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
        return UIImage(cgImage: bitmap.makeImage()!)
    }()

    lazy var readyTag = waitTag([0xffedac, 0xffbd36], ink: 0x643002)
    lazy var otherWaitTag = waitTag([0x347c77, 0x185552], ink: 0xc7e9dc)
    lazy var wildWaitTag = waitTag([0xd7482e, 0x9a1d14], ink: 0xfff3ca)
    lazy var compactWaitTag = render(CGSize(width: 39, height: 31)) { _ in
        rounded(CGRect(x: 4, y: 11, width: 31, height: 8), 4, color: UIColor(rgb: 0x72c9bb))
    }

    private func waitTag(_ colors: [Int], ink: Int) -> UIImage {
        render(CGSize(width: 39, height: 31)) { _ in
            let box = CGRect(x: 0, y: 0, width: 39, height: 31)
            rounded(box, 6, color: UIColor(rgb: 0x122c2d))
            gradient(box.insetBy(dx: 1, dy: 1), colors: colors, radius: 5)
            text("听", CGPoint(x: 19.5, y: 15), size: 22, color: UIColor(rgb: ink), bold: true)
        }
    }

    lazy var wildTag = render(CGSize(width: 34, height: 32), scale: 3) { _ in
        let box = CGRect(x: 0, y: 0, width: 34, height: 32)
        gradient(box, colors: [0xffedac, 0xffbd36], radius: 6)
        gradient(box.insetBy(dx: 1.5, dy: 1.5), colors: [0xe64624, 0xa5130b], radius: 5)
        text("癞", CGPoint(x: 17, y: 15.5), size: 23, color: UIColor(rgb: 0xfff6ca), bold: true)
    }

    func piece(_ tile: Tile, facing seat: Int = 0, standing: Bool = false, marked: Bool = false) -> UIImage {
        let orientation = standing ? 4 : seat
        let key = tile + (orientation + (marked ? 5 : 0)) * 34
        if let image = tiles[key] { return image }
        if marked {
            let base = piece(tile, facing: seat, standing: standing)
            let image = render(base.size, scale: 3) { _ in
                base.draw(at: .zero)
                wildTag.draw(in: CGRect(x: 0, y: base.size.height - 19, width: 20, height: 19))
            }
            tiles[key] = image
            return image
        }
        let side = seat % 2 == 1
        let size = standing ? CGSize(width: 85, height: 117)
            : (side ? CGSize(width: 75, height: 65) : CGSize(width: 60, height: 87))
        let image = render(size, scale: 3) { ctx in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.45, dy: 0.3)
            let r: CGFloat = standing ? 8 : 5
            let face = standing ? rect.insetBy(dx: 0, dy: 8).offsetBy(dx: 0, dy: 8)
                : CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: side ? 52 : 73)
            let bevel = standing ? rect.offsetBy(dx: 0, dy: 6) : rect.insetBy(dx: 0, dy: 3.5).offsetBy(dx: 0, dy: -3.5)
            gradient(rect, colors: [0x4a7120, 0x88b620, 0x35560b], radius: r)
            UIBezierPath(roundedRect: rect, cornerRadius: r).addClip()
            gradient(bevel, colors: [0xa5ad96, 0xe5e6d8, 0x989988], radius: r)
            gradient(face, colors: [0xdadbd5, 0xa2a59d, 0x777d76], radius: r)
            let paper = face.insetBy(dx: 1.2, dy: 1.35)
            gradient(paper, colors: standing ? [0xfffffc, 0xf7f8f3, 0xd4d6d4] : [0xfffffc, 0xf2f2ed], radius: r - 1)

            // The print is laid out once in an 85 x 100 space, then inked directly at target resolution.
            ctx.translateBy(x: face.midX, y: face.midY)
            ctx.rotate(by: -CGFloat(seat) * .pi / 2)
            ctx.scaleBy(x: (side ? face.height : face.width) / 85, y: (side ? face.width : face.height) / 100)
            ctx.translateBy(x: -42.5, y: -50)
            TileArt.draw(tile, in: ctx)
        }
        tiles[key] = image
        return image
    }
}
