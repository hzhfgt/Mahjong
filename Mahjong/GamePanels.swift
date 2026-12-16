import UIKit

extension GameController {
    private func overlay(_ rect: CGRect, title: String, content: () -> Void = {}) {
        let cover = UIView(frame: board.bounds)
        cover.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        board.addSubview(cover)
        let backdrop = render(rect.size) { _ in
            let area = CGRect(origin: .zero, size: rect.size)
            gradient(area, colors: [0xafd5b2, 0x346964, 0x87c0a6], radius: 8)
            gradient(area.insetBy(dx: 3, dy: 3), colors: [0x14595a, 0x0c333a], radius: 6)
            text(title, CGPoint(x: rect.width / 2, y: 59), size: 38, color: UIColor(rgb: 0xffe8a3), bold: true)
            content()
        }
        let panel = UIImageView(image: backdrop)
        panel.frame = rect
        board.addSubview(panel)
        sounds.play(.select)
    }

    private func command(
        _ name: String, x: Int = 514, y: Int, primary: Bool = true,
        action: @escaping () -> Void
    ) {
        let rect = CGRect(x: x, y: y, width: 252, height: 70)
        makeButton(name, rect: rect, image: commandImage(name, size: rect.size, primary: primary), action: action)
    }

    func commandImage(_ name: String, size: CGSize, primary: Bool) -> UIImage {
        render(size) { _ in
            let area = CGRect(origin: .zero, size: size)
            rounded(area, 8, color: UIColor(rgb: 0x062629))
            gradient(
                area.insetBy(dx: 2, dy: 2),
                colors: primary ? [0xffffd5, 0xffc342, 0xeb8604] : [0x478c89, 0x1a605f, 0x0e4a4b], radius: 7)
            let fontSize: CGFloat = area.height >= 90 ? 36 : (area.width > 200 ? 28 : 25)
            text(name, CGPoint(x: area.midX, y: area.midY - 1), size: fontSize,
                color: primary ? UIColor(rgb: 0x6e3300) : .white, bold: true)
        }
    }

    func waitDescription(_ waits: [TileWait]) -> String {
        "听" + waits.map { "\(Tiles.name($0.tile))剩\($0.remaining)张" }.joined(separator: "、")
    }

    func waitStrip(_ waits: [TileWait]) -> UIView {
        let compact = waits.count > 13
        let columns = compact ? (waits.count + 1) / 2 : waits.count
        let step = compact ? 68 : 86
        let size = CGSize(width: 80 + columns * step, height: compact ? 86 : 68)
        let image = render(size) { _ in
            rounded(CGRect(origin: .zero, size: size), 8, color: UIColor(rgb: 0x062a30, alpha: 0.8))
            text("听", CGPoint(x: 35, y: size.height / 2), size: 28, color: UIColor(rgb: 0xffd266), bold: true)
            for (i, wait) in waits.enumerated() {
                let x = 68 + i % columns * step
                let y = compact ? 23 + i / columns * 41 : 34
                let rect = CGRect(x: x, y: y - (compact ? 19 : 26), width: compact ? 26 : 36, height: compact ? 38 : 52)
                art.piece(wait.tile, marked: wait.tile == game.wildcard).draw(in: rect)
                text("×\(wait.remaining)", CGPoint(x: x + (compact ? 43 : 56), y: y), size: compact ? 19 : 22)
            }
        }
        let strip = UIImageView(image: image)
        strip.center = CGPoint(x: 640, y: 905)
        strip.isAccessibilityElement = true
        strip.accessibilityIdentifier = "wait.strip"
        strip.accessibilityLabel = waitDescription(waits)
        return strip
    }

    func waitPreview(discard: Tile, waits: [TileWait], action: @escaping (Bool) -> Void) -> UIView {
        // A wildcard can make all 34 tiles winning draws. Keep the buttons clear of both hand and calls.
        let rows = waits.count <= 14 ? 1 : (waits.count + 11) / 12
        let columns = (waits.count + rows - 1) / rows
        let width = 306 + (rows == 1 ? 66 : 77) * columns
        let height = max(146, rows * 60 + 16)
        let y = game.choices.isEmpty ? 430 - height / 2 : 503
        let panel = UIView(frame: CGRect(x: 640 - width / 2, y: y, width: width, height: height))
        let artboard = render(panel.bounds.size) { _ in
            gradient(panel.bounds, colors: [0xffeaa3, 0xa47c36, 0xd9b667], radius: 8)
            gradient(panel.bounds.insetBy(dx: 2, dy: 2), colors: [0x125557, 0x082d34], radius: 7)
            let total = waits.reduce(0) { $0 + $1.remaining }
            text("听", CGPoint(x: 57, y: height / 2 - 20), size: 40, color: UIColor(rgb: 0xffdb74), bold: true)
            text("共 \(total) 张", CGPoint(x: 57, y: height / 2 + 27), size: 21)
            for (i, wait) in waits.enumerated() {
                let x = rows == 1 ? 145 + i * 66 : 132 + i % columns * 77
                let y = height / 2 - (rows - 1) * 30 + i / columns * 60
                let left = wait.remaining
                let rect = rows == 1 ? CGRect(x: x - 28, y: 14, width: 56, height: 81)
                    : CGRect(x: x - 18, y: y - 26, width: 36, height: 52)
                art.piece(wait.tile, marked: wait.tile == game.wildcard).draw(in: rect,
                    blendMode: .normal, alpha: left > 0 ? 1 : 0.5)
                let center = rows == 1 ? CGPoint(x: x, y: 118) : CGPoint(x: x + 36, y: y)
                text(rows == 1 ? "\(left) 张" : "×\(left)", center, size: rows == 1 ? 23 : 20,
                    color: UIColor(rgb: left > 0 ? 0xffdf87 : 0xacbdb8), bold: true)
            }
        }
        let view = UIImageView(image: artboard)
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "wait.preview"
        view.accessibilityLabel = waitDescription(waits)
        panel.addSubview(view)
        for confirm in [true, false] {
            let label = confirm ? "打出" + Tiles.name(discard) : "取消"
            let button = UIButton(type: .custom)
            button.frame = CGRect(x: width - 172, y: height / 2 + (confirm ? -60 : 4), width: 156, height: 56)
            button.setBackgroundImage(commandImage(label, size: button.bounds.size, primary: confirm), for: .normal)
            button.accessibilityIdentifier = confirm ? "wait.confirm" : "wait.cancel"
            button.accessibilityLabel = label
            button.isExclusiveTouch = true
            button.addAction(UIAction { _ in action(confirm) }, for: .touchUpInside)
            panel.addSubview(button)
        }
        return panel
    }

    func showPause(confirm: Bool = false) {
        if confirm {
            overlay(CGRect(x: 385, y: 286, width: 510, height: 337), title: "放弃本局，重新发牌？")
        } else {
            overlay(CGRect(x: 336, y: 190, width: 608, height: 528), title: "对局暂停 · " + game.difficulty.name)
            let selector = DifficultySelector(frame: CGRect(x: 384, y: 300, width: 512, height: 62),
                title: "下局难度", selected: game.nextDifficulty)
            selector.onChange = { [weak self] level in self?.setNextDifficulty(level) }
            board.addSubview(selector)
        }
        command(confirm ? "重新发牌" : "继续对局", y: 401) { [weak self] in
            guard let self else { return }
            if confirm {
                self.game = self.game.redeal(mode: self.game.mode)
            }
            self.paused = false
            self.refresh()
        }
        command(confirm ? "取消" : "重新发牌", y: 495, primary: false) { [weak self] in
            guard let self else { return }
            self.refresh(confirmRestart: !confirm)
        }
        if !confirm {
            command("返回首页", y: 589, primary: false) { [weak self] in self?.showStart() }
        }
    }

    func showResult(_ result: Result) {
        var title = "流局"
        if let seat = result.winner {
            let type = result.from.map { "胡牌 · " + Player.names[$0] + "点炮" } ?? "自摸"
            title = Player.names[seat] + " " + type
        }
        overlay(CGRect(x: 214, y: 197, width: 852, height: 544), title: title) {
            if let seat = result.winner {
                let player = game.players[seat]
                let tiles = player.melds.flatMap(\.tiles) + player.hand
                let faces = player.melds.flatMap(\.faces) + player.hand
                let width = min(50, 755 / CGFloat(tiles.count))
                var x = (852 - width * CGFloat(tiles.count)) / 2 - 6
                for (index, tile) in tiles.enumerated() {
                    if index == tiles.count - 1 { x += 12 }
                    art.piece(faces[index], marked: tile == game.wildcard)
                        .draw(in: CGRect(x: x, y: 110, width: width, height: width * 1.45))
                    x += width
                }
            } else {
                text("牌墙已空", CGPoint(x: 426, y: 144), size: 27, color: UIColor(rgb: 0xc2e6dd))
            }
            for (seat, delta) in result.changes.enumerated() {
                let y = 230 + seat * 53
                let color = UIColor(rgb: delta > 0 ? 0xffdb58 : 0xbde3df)
                text(Player.names[seat], CGPoint(x: 151, y: y), size: 26)
                text(
                    "花 × \(game.players[seat].flowers.count)", CGPoint(x: 320, y: y), size: 24,
                    color: UIColor(rgb: 0xbde3df))
                text((delta > 0 ? "+" : "") + String(delta), CGPoint(x: 505, y: y), size: 27, color: color, bold: true)
                text(String(game.players[seat].score), CGPoint(x: 689, y: y), size: 26)
            }
        }
        command("返回首页", x: 372, y: 636, primary: false) { [weak self] in self?.showStart() }
        command("下一局", x: 656, y: 636) { [weak self] in
            guard let self else { return }
            self.game = self.game.nextHand()
            self.refresh()
        }
    }

    private func moveBadge(_ name: String) -> UIImage {
        render(CGSize(width: 90, height: 90)) { _ in
            let rect = CGRect(x: 1, y: 1, width: 88, height: 88)
            gradient(rect, colors: [0xe3eeeb, 0x193339, 0x90b4b4], radius: 44)
            rounded(rect.insetBy(dx: 3, dy: 3), 41, color: UIColor(rgb: 0x12272d))
            let colors: [Int]
            switch name {
            case "过": colors = [0xc0ebe0, 0x258384, 0x155360]
            case "胡": colors = [0xffbb57, 0xe64713, 0xab1b08]
            default: colors = [0xfffbb0, 0xffc247, 0xff8b00]
            }
            gradient(rect.insetBy(dx: 7, dy: 7), colors: colors, radius: 37)
            let fontSize: CGFloat = name.count > 1 ? 28 : 43
            let center = CGPoint(x: 45, y: 43)
            text(name, center, size: fontSize, color: UIColor(rgb: 0xfff8db), bold: true, stroke: 6)
            text(name, center, size: fontSize, color: UIColor(rgb: 0xfff8db), bold: true)
        }
    }

    func showChoices() {
        var names: [String] = []
        for choice in game.choices where !names.contains(choice.label) { names.append(choice.label) }
        names.append("过")
        let showTile = game.phase == .response
        let slots = names.count + (showTile ? 1 : 0)
        let spacing = min(95, 470 / slots)
        let width = slots * spacing
        let baseX = 640 - width / 2
        let panel = UIView(frame: CGRect(x: baseX - 6, y: 363, width: width + 12, height: 130))
        panel.backgroundColor = UIColor(rgb: 0x082f33, alpha: 0.96)
        panel.layer.borderColor = UIColor(rgb: 0x529993).cgColor
        panel.layer.borderWidth = 2
        panel.layer.cornerRadius = 8
        board.addSubview(panel)
        if showTile, let tile = game.players[game.turn].river.last?.tile {
            let view = UIImageView(image: art.piece(tile, marked: tile == game.wildcard))
            view.frame = CGRect(x: baseX + (spacing - 77) / 2, y: 372, width: 77, height: 112)
            board.addSubview(view)
        }
        for (index, name) in names.enumerated() {
            let size = spacing - 5
            let x = baseX + (showTile ? spacing : 0) + index * spacing + 2
            let rect = CGRect(x: x, y: 428 - size / 2, width: size, height: size)
            let options = game.choices.filter { $0.label == name }
            makeButton(name, rect: rect, image: moveBadge(name)) { [weak self] in
                guard let self else { return }
                if options.count > 1 {
                    self.pickMeld(options)
                } else {
                    let event = self.game.choose(options.first)
                    self.refresh(event)
                }
            }
        }
    }

    private func pickMeld(_ options: [Choice]) {
        let columns = min(options.count, 4)
        let width = columns * 220
        let height = ((options.count + columns - 1) / columns) * 120
        let visible = min(height, 450)
        let top = 330 - visible / 2
        overlay(CGRect(x: 600 - width / 2, y: top, width: width + 80, height: visible + 227), title: options[0].label)
        let grid = UIScrollView(frame: CGRect(x: 640 - width / 2, y: top + 110, width: width, height: visible))
        grid.contentSize = CGSize(width: width, height: height)
        grid.indicatorStyle = .white
        board.addSubview(grid)
        for (i, choice) in options.enumerated() {
            guard case .meld(let meld) = choice else { continue }
            let frame = CGRect(x: 10 + i % columns * 220, y: i / columns * 120, width: 200, height: 105)
            let image = render(frame.size) { _ in
                let w = 196 / CGFloat(meld.tiles.count)
                for (index, tile) in meld.tiles.enumerated() {
                    let y: CGFloat = tile == meld.called ? 0 : 9
                    art.piece(meld.faces[index], marked: tile == game.wildcard)
                        .draw(in: CGRect(x: 2 + w * CGFloat(index), y: y, width: w, height: w * 1.45))
                }
            }
            let label = meld.tiles.indices.map {
                (meld.tiles[$0] == game.wildcard ? "癞子作" : "") + Tiles.name(meld.faces[$0])
            }.joined(separator: "、")
            let button = makeButton(label, rect: frame, image: image) { [weak self] in
                guard let self else { return }
                let event = self.game.choose(choice)
                self.refresh(event)
            }
            grid.addSubview(button)
        }
        command("返回", y: top + visible + 128, primary: false) { [weak self] in self?.refresh() }
    }
}
