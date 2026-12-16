import UIKit

final class TableView: UIView {
    let art = Artwork.shared
    var game: Game! { didSet { setNeedsDisplay() } }
    var muted = false { didSet { setNeedsDisplay() } }

    override func draw(_ rect: CGRect) {
        art.felt.draw(in: bounds)
        guard game != nil else { return }
        UIGraphicsGetCurrentContext()?.interpolationQuality = .high
        drawHUD()
        drawCompass()
        for seat in 1...3 { drawOpponent(seat) }
        for seat in 0..<4 { drawRiver(seat) }
        drawPlayerMelds()
    }

    private func drawHUD() {
        let plaque = CGRect(x: 105, y: 45, width: 119, height: 51)
        gradient(plaque, colors: [0x397772, 0x165654, 0x418786], radius: 9)
        gradient(plaque.insetBy(dx: 2, dy: 2), colors: [0x0b3239, 0x09252c], radius: 8)
        text(Tiles.winds[game.round] + "风圈", CGPoint(x: 164, y: 70), size: 24,
            color: UIColor(rgb: 0xffdf87), bold: true)
        rounded(CGRect(x: 260, y: 44, width: 100, height: 41), 10, color: UIColor.black.withAlphaComponent(0.25))
        drawBack(in: CGRect(x: 262, y: 48, width: 22, height: 32))
        text(String(game.wall.count), CGPoint(x: 322, y: 65), size: 26)
        if game.wildcard != nil {
            rounded(CGRect(x: 377, y: 35, width: 133, height: 57), 8, color: UIColor(rgb: 0x08292c, alpha: 0.8))
            text("癞子", CGPoint(x: 414, y: 63), size: 24, color: UIColor(rgb: 0xffdb73), bold: true)
        }
        drawControl(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", x: 1075)
        drawControl("rectangle.portrait.and.arrow.right", x: 1175)

        let portraits = [(0, 645, 81, 96), (1133, 272, 72, 84), (547, 10, 86, 99), (49, 272, 81, 84)]
        let centers = [(44, 665), (1179, 313), (590, 58), (91, 313)]
        let names = [(127, 658), (1173, 373), (690, 35), (92, 374)]
        let coins = [(85, 678, 136), (1135, 393, 136), (659, 56, 137), (-3, 393, 136)]
        let flowers = [(958, 658), (1146, 209), (883, 21), (33, 209)]
        let badges = [(242, 661), (1212, 303), (808, 50), (0, 306)]
        for (seat, player) in game.players.enumerated() {
            let (px, py, pw, ph) = portraits[seat]
            let (cx, cy) = centers[seat]
            let rim = CGRect(x: cx - 43, y: cy - 43, width: 86, height: 86)
            gradient(rim, colors: [0xb4dbcc, 0x366862, 0x80b7ab], radius: 43)
            let ctx = UIGraphicsGetCurrentContext()!
            ctx.saveGState()
            UIBezierPath(ovalIn: rim.insetBy(dx: 2, dy: 2)).addClip()
            UIColor(rgb: 0x133b40).setFill()
            ctx.fill(rim)
            art.sprite(px, py, pw, ph).draw(at: CGPoint(x: cx - pw / 2, y: cy - ph / 2))
            ctx.restoreGState()
            let (nx, ny) = names[seat]
            text(Player.names[seat], CGPoint(x: nx, y: ny), size: 23)
            let (x, y, w) = coins[seat]
            rounded(CGRect(x: x, y: y, width: w, height: 34), 10, color: UIColor.black.withAlphaComponent(0.32))
            let coin = CGRect(x: x + 6, y: y + 2, width: 30, height: 30)
            gradient(coin, colors: [0xfff792, 0xf5ab0f, 0xbc5700], radius: 15)
            gradient(coin.insetBy(dx: 3, dy: 3), colors: [0xd86206, 0xffc432], radius: 12)
            text("¥", CGPoint(x: coin.midX, y: coin.midY), size: 21, color: UIColor(rgb: 0xffffbc), bold: true)
            text(String(player.score), CGPoint(x: x + 84, y: y + 17), size: abs(player.score) < 1_000_000 ? 25 : 22)
            let (fx, fy) = flowers[seat]
            let flower = CGRect(x: fx + 5, y: fy + 6, width: 31, height: 43)
            rounded(flower.insetBy(dx: -2, dy: -2), 5, color: UIColor(rgb: 0x122725))
            gradient(flower, colors: [0xffffff, 0xe4e4dc], radius: 3)
            text("花", CGPoint(x: flower.midX, y: flower.midY), size: 22, color: TileArt.red, bold: true)
            let count = "× \(player.flowers.count)"
            let center = CGPoint(x: fx + 68, y: fy + 36)
            text(count, center, size: 25, color: UIColor(rgb: 0xffdf53), bold: true, stroke: 12)
            text(count, center, size: 25, color: UIColor(rgb: 0xffdf53), bold: true)
            if game.dealer == seat {
                let (bx, by) = badges[seat]
                let rect = CGRect(x: bx + 4, y: by + 4, width: 40, height: 40)
                gradient(rect, colors: [0xfffac1, 0xffce31, 0xba5800], radius: 9)
                gradient(rect.insetBy(dx: 3, dy: 3), colors: [0x844308, 0xcd6805], radius: 7)
                text("庄", CGPoint(x: rect.midX, y: rect.midY), size: 26, color: UIColor(rgb: 0xfff0aa), bold: true)
            }
        }
    }

    private func drawControl(_ symbol: String, x: Int) {
        let rect = CGRect(x: x, y: 20, width: 80, height: 80)
        gradient(rect, colors: [0xe1ede2, 0x476162, 0xabc4bb], radius: 40)
        rounded(rect.insetBy(dx: 2, dy: 2), 38, color: UIColor(rgb: 0x14282c))
        gradient(rect.insetBy(dx: 6, dy: 6), colors: [0xfffaca, 0xffce43, 0xf3960d], radius: 34)
        let config = UIImage.SymbolConfiguration(pointSize: 34, weight: .bold)
        guard let icon = UIImage(systemName: symbol, withConfiguration: config) else { return }
        let p = CGPoint(x: rect.midX - icon.size.width / 2, y: rect.midY - icon.size.height / 2)
        icon.withTintColor(UIColor(rgb: 0x7c4206), renderingMode: .alwaysOriginal).draw(at: p)
    }

    private func drawCompass() {
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.saveGState()
        ctx.translateBy(x: 640, y: 422)
        for sign: CGFloat in [-1, 1] {
            ctx.saveGState()
            ctx.scaleBy(x: sign, y: 1)
            ctx.setStrokeColor(UIColor(rgb: 0x12474b, alpha: 0.16).cgColor)
            ctx.setLineWidth(7)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: 14, y: -126))
            ctx.addLine(to: CGPoint(x: 73, y: -126))
            ctx.addArc(center: .zero, radius: 162, startAngle: -0.82, endAngle: 0.82, clockwise: false)
            ctx.addLine(to: CGPoint(x: 73, y: 126))
            ctx.addLine(to: CGPoint(x: 14, y: 126))
            ctx.strokePath()
            ctx.restoreGState()
        }
        let title = game.mode == .standard ? "大众麻将" : game.mode.name
        text(title, CGPoint(x: 0, y: -82), size: 28, color: UIColor(rgb: 0x95d7c6), bold: true)
        let rim = CGRect(x: -65, y: -65, width: 130, height: 130)
        rounded(rim, 34, color: UIColor(rgb: 0x07393b))
        gradient(rim.insetBy(dx: 3, dy: 3), colors: [0x136869, 0x0b4748], radius: 31)
        for seat in 0..<4 {
            let wind = (seat - game.dealer + 4) % 4
            let lit = game.turn == seat
            ctx.saveGState()
            UIBezierPath(roundedRect: rim.insetBy(dx: 3, dy: 3), cornerRadius: 31).addClip()
            ctx.move(to: .zero)
            ctx.addLine(to: CGPoint(x: -65, y: 65))
            ctx.addLine(to: CGPoint(x: 65, y: 65))
            ctx.closePath()
            ctx.setLineWidth(2)
            ctx.setStrokeColor(UIColor(rgb: 0x07393b).cgColor)
            ctx.setFillColor(UIColor(rgb: 0x41dcd5).cgColor)
            ctx.drawPath(using: lit ? .fillStroke : .stroke)
            ctx.restoreGState()
            TileArt.glyph(Array("東南西北")[wind], in: CGRect(x: -13, y: 32, width: 26, height: 26),
                color: UIColor(rgb: lit ? 0x062d32 : 0xf8e4a3))
            ctx.rotate(by: -.pi / 2)
        }
        rounded(CGRect(x: -27, y: -27, width: 54, height: 54), 13, color: UIColor(rgb: 0x4cb7a7))
        gradient(CGRect(x: -24, y: -24, width: 48, height: 48), colors: [0x0a3236, 0x1e5550], radius: 10)
        ctx.restoreGState()
    }

    private func drawBack(in rect: CGRect) {
        gradient(rect, colors: [0xeaebd8, 0x918e78], radius: 3)
        let back = rect.insetBy(dx: 0.4, dy: rect.height * 0.06).offsetBy(dx: 0, dy: rect.height * 0.06)
        gradient(back, colors: [0x9ec327, 0x638605, 0x365701], radius: 3)
    }

    private func drawOpponent(_ seat: Int) {
        let player = game.players[seat]
        let gap = game.turn == seat && game.hasDrawn
        if seat == 2 {
            let meldWidth = CGFloat(player.melds.count) * 206
            let width = CGFloat(player.hand.count) * 30.1 + meldWidth + (gap ? 10 : 0)
            let scale = min(1, 520 / width)
            var x: CGFloat = 365
            for index in player.hand.indices {
                if gap && index == player.hand.count - 1 { x += 10 * scale }
                let rect = CGRect(x: x, y: 160 - 46 * scale, width: 29.8 * scale, height: 46 * scale)
                drawBack(in: rect)
                x += 30.1 * scale
            }
            for meld in player.melds {
                x += 12 * scale
                for (index, tile) in meld.tiles.prefix(3).enumerated() {
                    let sideways = meld.kind == .chow && index == meld.tiles.firstIndex(of: meld.called)
                    let w: CGFloat = sideways ? 74 : 60
                    let h: CGFloat = sideways ? 65 : 87
                    let rect = CGRect(x: x, y: 173 - (h - 7) * scale, width: w * scale, height: h * scale)
                    drawMeldTile(meld, index: index, tile: tile, seat: sideways ? 1 : seat, rect: rect)
                    x += w * scale
                }
            }
        } else {
            let left = seat == 3
            let base = (left ? CGFloat(157) : 202)
            let length = CGFloat(player.melds.count) * 156 + CGFloat(player.hand.count) * 22.5 + 35
            let scale = min(1, 466 / length)
            var y = base
            func showBacks() {
                for i in player.hand.indices {
                    let last = i == player.hand.count - 1
                    let h: CGFloat = (last ? 58 : 23)
                    let rect = CGRect(x: left ? 140 : 1108, y: y, width: 24, height: h * scale)
                    gradient(rect, colors: [0x91b724, 0x405e07], radius: 2)
                    let face = rect.insetBy(dx: 2.6, dy: 0).offsetBy(dx: left ? -2.6 : 2.6, dy: 0)
                    gradient(face, colors: [0xfffffa, last ? 0x9faaa3 : 0xd6d9d1], radius: 2)
                    y += (last ? 58 : 22.5) * scale
                }
            }
            if !left { showBacks() }
            for meld in player.melds {
                for (index, tile) in meld.tiles.prefix(3).enumerated() {
                    let sideways = meld.kind == .chow && index == meld.tiles.firstIndex(of: meld.called)
                    let w: CGFloat = sideways ? 52 : 67
                    let h: CGFloat = sideways ? 70 : 57
                    let rect = CGRect(x: left ? 140 + (67 - w) : 1066, y: y, width: w, height: h * scale)
                    drawMeldTile(meld, index: index, tile: tile, seat: sideways ? 0 : seat, rect: rect)
                    y += (sideways ? 60 : 45) * scale
                }
                y += 6 * scale
            }
            if left { showBacks() }
        }
    }

    private func drawMeldTile(_ meld: Meld, index: Int, tile: Tile, seat: Int, rect: CGRect) {
        if meld.kind == .hiddenKong && index != 1 {
            gradient(rect, colors: [0xc8cfb2, 0x739409, 0x345803], radius: 6)
        } else {
            art.piece(meld.faces[index], facing: seat, marked: tile == game.wildcard).draw(in: rect)
        }
        if index == 1 && meld.isKong {
            art.piece(meld.faces[3], facing: seat, marked: meld.tiles[3] == game.wildcard)
                .draw(in: rect.offsetBy(dx: 0, dy: -14))
        }
    }

    var handStart: CGFloat { 40 + CGFloat(game.players[0].melds.count) * 255 }

    private func drawPlayerMelds() {
        for (group, meld) in game.players[0].melds.enumerated() {
            let x = 40 + group * 255
            for (i, tile) in meld.tiles.prefix(3).enumerated() {
                let rect = CGRect(x: x + i * 78, y: 748, width: 78, height: 111)
                drawMeldTile(meld, index: i, tile: tile, seat: 0, rect: rect)
            }
        }
    }

    func riverRect(seat: Int, index: Int) -> CGRect {
        let row = CGFloat(index / 8)
        let col = CGFloat(index % 8)
        let count = game.players[seat].river.count
        let rows = CGFloat((count + 7) / 8)
        // Keep the first eight discards at the reference coordinates. For longer
        // rivers, reflow into the free space between the adjacent players' columns.
        if seat % 2 == 0 {
            let scale = min(1, (seat == 2 ? 151 : 174) / (max(1, rows) * 80 + 7))
            let w = 60 * scale
            let h = 87 * scale
            let x: CGFloat
            let y: CGFloat
            if seat == 0 {
                let start: CGFloat = rows == 1 ? 303 : 640 - 4 * w
                x = start + col * w
                y = 697 - h - row * 80 * scale
            } else {
                let start: CGFloat = rows == 1 ? 950 : 640 + 4 * w
                x = start - (col + 1) * w
                y = 173 + row * 80 * scale
            }
            return CGRect(x: x, y: y, width: w, height: h)
        }
        let scale = min(1, 180 / (max(1, rows) * 75))
        let w = 75 * scale
        let h = 65 * scale
        let x = seat == 3 ? 215 + row * w : 1065 - (row + 1) * w
        let step: CGFloat = rows == 1 ? 45 : 47
        let y = seat == 3 ? (row == 0 ? 245 : 214) + col * step * scale : 660 - h - col * step * scale
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func drawRiver(_ seat: Int) {
        let river = game.players[seat].river
        let indices = [1, 2].contains(seat) ? Array(river.indices.reversed()) : Array(river.indices)
        for index in indices {
            let discard = river[index]
            let rect = riverRect(seat: seat, index: index)
            art.piece(discard.tile, facing: seat, marked: discard.tile == game.wildcard).draw(in: rect)
            if discard.taken {
                rounded(rect, 6, color: UIColor.black.withAlphaComponent(0.29))
            }
        }
    }
}
