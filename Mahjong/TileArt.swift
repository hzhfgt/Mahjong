import UIKit

enum TileArt {
    static let black = UIColor(rgb: 0x15191f)
    static let red = UIColor(rgb: 0xbd1316)
    static let green = UIColor(rgb: 0x006039)
    private static let ivory = UIColor(rgb: 0xfffdf5)
    private static let brush: CTFont = {
        let url = Bundle.main.url(forResource: "YujiSyuku-Tiles", withExtension: "ttf")!
        let font = CGFont(CGDataProvider(url: url as CFURL)!)!
        return CTFontCreateWithGraphicsFont(font, 100, nil, nil)
    }()

    // Fit the ink, rather than the font's em square, into the engraving.
    static func glyph(_ character: Character, in rect: CGRect, color: UIColor) {
        var code = character.utf16.first!
        var glyph: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(brush, &code, &glyph, 1),
            let path = CTFontCreatePathForGlyph(brush, glyph, nil)
        else {
            text(String(character), CGPoint(x: rect.midX, y: rect.midY), size: rect.height, color: color, bold: true)
            return
        }
        let ink = path.boundingBoxOfPath
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.saveGState()
        ctx.translateBy(x: rect.midX, y: rect.midY)
        ctx.scaleBy(x: rect.width / ink.width, y: -rect.height / ink.height)
        ctx.translateBy(x: -ink.midX, y: -ink.midY)
        ctx.addPath(path)
        color.setFill()
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func draw(_ tile: Tile, in ctx: CGContext) {
        switch tile {
        case 0...8:
            let h: CGFloat = [9, 21, 26, 27, 29, 30, 28, 26, 30][tile]
            glyph(Array("一二三四五六七八九")[tile], in: CGRect(x: 19, y: 26 - h / 2, width: 47, height: h), color: black)
            glyph("萬", in: CGRect(x: 19, y: 43, width: 47, height: 47), color: red)
        case 9: bird(ctx)
        case 10...17: bamboo(tile - 8, ctx)
        case 18...26: circles(tile - 17, ctx)
        case 27...32:
            let color = tile == 31 ? red : (tile == 32 ? green : black)
            let rect = CGRect(x: 11, y: 15, width: 63, height: 70).insetBy(dx: tile == 31 ? 6 : 0, dy: 0)
            glyph(Array("東南西北中發")[tile - 27], in: rect, color: color)
        default:
            let outer = CGRect(x: 18, y: 14, width: 49, height: 72)
            black.setStroke()
            for inset in [0, 6] {
                let border = UIBezierPath(roundedRect: outer.insetBy(dx: CGFloat(inset), dy: CGFloat(inset)),
                    cornerRadius: inset == 0 ? 4 : 10)
                border.lineWidth = inset == 0 ? 5 : 2
                border.stroke()
            }
        }
    }

    private static func disc(_ x: CGFloat, _ y: CGFloat, _ diameter: CGFloat, _ color: UIColor) {
        color.setFill()
        UIBezierPath(ovalIn: CGRect(x: x - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter)).fill()
    }

    private static func circles(_ rank: Int, _ ctx: CGContext) {
        func dot(_ x: CGFloat, _ y: CGFloat, _ color: UIColor, _ d: CGFloat = 23) {
            disc(x, y, d, color)
            disc(x, y, d * 0.73, ivory)
            disc(x, y, d * 0.62, color)
            disc(x, y, d * 0.37, ivory)
            disc(x, y, d * 0.21, color)
        }
        switch rank {
        case 1:
            disc(42.5, 50, 65, green)
            disc(42.5, 50, 58, ivory)
            disc(42.5, 50, 55, green)
            ctx.translateBy(x: 42.5, y: 50)
            for _ in 0..<12 {
                let petal = UIBezierPath(ovalIn: CGRect(x: -3.1, y: -25, width: 6.2, height: 12))
                ivory.setStroke()
                petal.lineWidth = 1.5
                petal.stroke()
                ctx.rotate(by: .pi / 6)
            }
            disc(0, 0, 30, ivory)
            dot(0, 0, red, 27)
        case 2:
            dot(42.5, 31, green, 32)
            dot(42.5, 69, green, 32)
        case 3:
            dot(22, 24, black)
            dot(42.5, 50, red, 25)
            dot(63, 76, green)
        case 4, 5:
            dot(26, 25, green)
            dot(59, 25, black)
            dot(26, 75, black)
            dot(59, 75, green)
            if rank == 5 { dot(42.5, 50, red) }
        case 6:
            for x: CGFloat in [30, 55] {
                dot(x, 23, green)
                dot(x, 53, red)
                dot(x, 78, red)
            }
        case 7:
            dot(21, 18, red, 19)
            dot(42.5, 28, red, 19)
            dot(64, 38, red, 19)
            for y: CGFloat in [57, 80] {
                dot(31, y, green, 21)
                dot(54, y, green, 21)
            }
        case 8:
            for y: CGFloat in [20, 40, 60, 80] {
                for x: CGFloat in [31, 54] { dot(x, y, black, 19) }
            }
        default:
            for y: CGFloat in [25, 50, 75] {
                dot(20, y, green, 21)
                dot(42.5, y, red, 21)
                dot(65, y, black, 21)
            }
        }
    }

    private static func bamboo(_ rank: Int, _ ctx: CGContext) {
        func stick(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat = 32, _ color: UIColor = green) {
            let width: CGFloat = height > 25 ? 11 : 9
            rounded(CGRect(x: x - width * 0.39, y: y - height / 2, width: width * 0.78, height: height),
                width / 3, color: color)
            for dy in [-(height - width) / 2, 0, (height - width) / 2] {
                disc(x, y + dy, width, color)
            }
            for i in [-1, 1] {
                rounded(CGRect(x: x - 1.4, y: y + CGFloat(i) * height / 4 - height * 0.18,
                    width: 2.8, height: height * 0.36), 1.4, color: ivory)
            }
        }
        switch rank {
        case 2, 3, 4, 6:
            let rows: [[CGFloat]] = [[42.5], [25, 60], [25, 42.5, 60]]
            let top = rank / 2
            for x in rows[top - 1] { stick(x, 31) }
            for x in rows[rank - top - 1] { stick(x, 69) }
        case 5:
            for x: CGFloat in [25, 60] {
                for y: CGFloat in [25, 75] { stick(x, y, 26) }
            }
            stick(42.5, 50, 28, red)
        case 7, 9:
            for y: CGFloat in [25, 50, 75] {
                for x: CGFloat in [23, 42.5, 62] {
                    if rank == 7 && y == 25 && x != 42.5 { continue }
                    stick(x, y, 23, x == 42.5 && (rank == 9 || y == 25) ? red : green)
                }
            }
        default:
            ctx.translateBy(x: 42.5, y: 50)
            for _ in 0..<2 {
                for x: CGFloat in [-19, 19] { stick(x, -20, 30) }
                for sign: CGFloat in [-1, 1] {
                    ctx.saveGState()
                    ctx.translateBy(x: 9 * sign, y: -15)
                    ctx.rotate(by: -sign * 0.78)
                    stick(0, 0, 29)
                    ctx.restoreGState()
                }
                ctx.rotate(by: .pi)
            }
        }
    }

    private static func bird(_ ctx: CGContext) {
        func feather(_ start: CGPoint, _ bend: CGPoint, _ end: CGPoint, _ width: CGFloat, _ color: UIColor) {
            ctx.move(to: start)
            ctx.addQuadCurve(to: end, control: bend)
            ctx.addQuadCurve(to: start, control: CGPoint(x: bend.x + width, y: bend.y + width / 2))
            ctx.setFillColor(color.cgColor)
            ctx.fillPath()
        }
        let body = CGPoint(x: 42, y: 54)
        for i: CGFloat in [-1, 0, 1] {
            feather(body, CGPoint(x: 32 + 7 * i, y: 69), CGPoint(x: 47 + 12 * i, y: 94 - 6 * abs(i)), 8, red)
        }
        rounded(CGRect(x: 21, y: 61, width: 51, height: 3), 1.5, color: green)
        disc(45, 44, 34, green)
        disc(45, 44, 27, ivory)
        disc(47, 44, 21, green)
        disc(55, 27, 20, green)
        disc(55, 27, 14, ivory)
        disc(58, 26, 6, black)
        feather(CGPoint(x: 62, y: 23), CGPoint(x: 69, y: 22), CGPoint(x: 77, y: 29), -8, red)
        feather(CGPoint(x: 55, y: 21), CGPoint(x: 45, y: 1), CGPoint(x: 32, y: 16), -11, red)
        feather(CGPoint(x: 48, y: 38), CGPoint(x: 30, y: 34), CGPoint(x: 9, y: 61), 22, green)
        feather(CGPoint(x: 46, y: 41), CGPoint(x: 31, y: 42), CGPoint(x: 18, y: 56), 7, ivory)
        disc(65, 56, 13, green)
        disc(65, 56, 7, ivory)
    }
}
