import UIKit

final class TableView: UIView {
    let art = Artwork.shared
    var game: Game! { didSet { setNeedsDisplay() } }
    var muted = false { didSet { setNeedsDisplay() } }

    override func draw(_ rect: CGRect) {
        art.felt.draw(in: bounds)
        drawHUD()
        drawCompass()
        for seat in 1...3 { drawOpponent(seat) }
        for seat in 0..<4 { drawRiver(seat) }
        drawPlayerMelds()
    }

    private func drawHUD() {
        func stamp(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            art.sprite(x, y, w, h).draw(at: CGPoint(x: x, y: y))
        }
        stamp(99, 41, 131, 62)
        if game.round != 1 {
            rounded(CGRect(x: 121, y: 55, width: 76, height: 32), 4, color: UIColor(rgb: 0x102f32))
            text(
                Tiles.winds[game.round] + "风圈", CGPoint(x: 161, y: 70), size: 24, color: UIColor(rgb: 0xffdf87),
                bold: true)
        }
        rounded(CGRect(x: 260, y: 44, width: 100, height: 41), 10, color: UIColor.black.withAlphaComponent(0.25))
        stamp(257, 43, 32, 43)
        text(String(game.wall.count), CGPoint(x: 322, y: 65), size: 26)
        stamp(1073, 18, 84, 84)
        stamp(1173, 18, 84, 84)
        if muted {
            let slash = UIBezierPath()
            slash.move(to: CGPoint(x: 1092, y: 83))
            slash.addLine(to: CGPoint(x: 1138, y: 37))
            slash.lineCapStyle = .round
            for (width, color) in [(9, 0xffefb9), (6, 0xae2208)] {
                slash.lineWidth = CGFloat(width)
                UIColor(rgb: color).setStroke()
                slash.stroke()
            }
        }
        // Portraits and their nameplates have different anchors on each side.
        stamp(0, 645, 81, 96)
        stamp(98, 669, 59, 33)
        stamp(1133, 266, 64, 90)
        stamp(1133, 357, 74, 32)
        stamp(547, 10, 86, 99)
        stamp(662, 18, 57, 34)
        stamp(49, 268, 81, 88)
        stamp(62, 358, 60, 31)
        let coins = [(85, 705, 136), (1135, 393, 136), (659, 56, 137), (-3, 393, 136)]
        let flowers = [(958, 658), (1146, 221), (883, 21), (33, 221)]
        let badges = [(242, 661), (1199, 303), (808, 50), (4, 306)]
        for (seat, player) in game.players.enumerated() {
            let (x, y, w) = coins[seat]
            rounded(CGRect(x: x, y: y, width: w, height: 34), 10, color: UIColor.black.withAlphaComponent(0.32))
            stamp(max(x, 0), y, 39, 34)
            text(String(player.score), CGPoint(x: x + 84, y: y + 17), size: abs(player.score) < 1_000_000 ? 25 : 22)
            let (fx, fy) = flowers[seat]
            stamp(fx, fy + 3, 64, 51)
            let center = CGPoint(x: fx + 81, y: fy + 38)
            text(String(player.flowers.count), center, size: 25, color: UIColor(rgb: 0xffde36), stroke: 19)
            text(String(player.flowers.count), center, size: 25, color: UIColor(rgb: 0xffde36))
            if game.dealer == seat {
                let (bx, by) = badges[seat]
                let ctx = UIGraphicsGetCurrentContext()!
                ctx.saveGState()
                UIBezierPath(roundedRect: CGRect(x: bx + 3, y: by + 4, width: 41, height: 41), cornerRadius: 10)
                    .addClip()
                art.sprite(242, 661, 48, 48).draw(at: CGPoint(x: bx, y: by))
                ctx.restoreGState()
            }
        }
    }

    private func drawCompass() {
        // The original compass faces east at the bottom. Rotate its lit sector and
        // keep each seat wind attached to the dealer rather than the active player.
        guard game.turn != 0 || game.dealer != 0 else { return }
        let ctx = UIGraphicsGetCurrentContext()!
        ctx.saveGState()
        ctx.translateBy(x: 640, y: 422)
        ctx.rotate(by: -CGFloat(game.turn) * .pi / 2)
        UIBezierPath(roundedRect: CGRect(x: -65, y: -65, width: 130, height: 130), cornerRadius: 35).addClip()
        art.sprite(575, 357, 130, 130).draw(at: CGPoint(x: -65, y: -65))
        if game.turn != game.dealer {
            for relative in 0..<4 {
                let wind = (game.turn + relative - game.dealer + 4) % 4
                let lit = relative == 0
                let bg = [0x1bbec4, 0x0a4f51, 0x105456, 0x0a5051][relative]
                rounded(CGRect(x: -16, y: 29, width: 32, height: 31), 4, color: UIColor(rgb: bg))
                text(
                    wind == 0 ? "東" : Tiles.winds[wind], CGPoint(x: 0, y: 44), size: 27,
                    color: UIColor(rgb: lit ? 0x062d32 : 0xe0d49a), bold: true)
                ctx.rotate(by: -.pi / 2)
            }
        }
        ctx.restoreGState()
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
                let start = index == 0 ? 365 : (index == player.hand.count - 1 ? 636 : 455)
                let rect = CGRect(x: x, y: 160 - 46 * scale, width: 30.5 * scale, height: 46 * scale)
                art.sprite(start, 114, 30, 46).draw(in: rect)
                x += 30.1 * scale
            }
            for meld in player.melds {
                x += 12 * scale
                for (index, tile) in meld.tiles.prefix(3).enumerated() {
                    let sideways = meld.kind == .chow && tile == meld.called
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
                    let sourceY = left ? (last ? 517 : 336) : (last ? 472 : 247)
                    art.sprite(left ? 140 : 1108, sourceY, 24, Int(h))
                        .draw(in: CGRect(x: left ? 140 : 1108, y: y, width: 24, height: h * scale))
                    y += (last ? 58 : 22.5) * scale
                }
            }
            if !left { showBacks() }
            for meld in player.melds {
                for (index, tile) in meld.tiles.prefix(3).enumerated() {
                    let sideways = meld.kind == .chow && tile == meld.called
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
            art.piece(tile, facing: seat).draw(in: rect)
        }
        if index == 1 && meld.isKong {
            art.piece(tile, facing: seat).draw(in: rect.offsetBy(dx: 0, dy: -14))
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
            art.piece(discard.tile, facing: seat).draw(in: rect)
            if discard.taken {
                rounded(rect, 6, color: UIColor.black.withAlphaComponent(0.29))
            }
        }
    }
}
