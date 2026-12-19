import UIKit

extension GameController {
    @discardableResult
    private func overlay(_ rect: CGRect, title: String, content: () -> Void = {}) -> UIView {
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
        panel.isAccessibilityElement = true
        panel.accessibilityLabel = title
        cover.addSubview(panel)
        sounds.play(.select)
        return cover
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

    @discardableResult
    func rulesButton(x: Int, y: Int, action: @escaping () -> Void) -> UIButton {
        let rect = CGRect(x: x, y: y, width: 178, height: 62)
        let image = render(rect.size) { _ in
            let gold = UIColor(rgb: 0xffdf87)
            let book = UIImage(systemName: "book", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24))
            book?.withTintColor(gold, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 17, y: 19, width: 32, height: 25))
            text("玩法规则", CGPoint(x: 111, y: 31), size: 24, color: gold)
        }
        return makeButton("玩法规则", rect: rect, image: image, action: action)
    }

    func showRules(_ mode: Game.Mode) {
        let rules = mode == .standard ? [
            ("吃牌", "只能吃上家的弃牌，组成同花色的顺子。"),
            ("碰与杠", "两张相同可碰，三张可明杠，四张可暗杠。"),
            ("补杠", "碰后手中有第四张同牌可补杠。杠后从牌墙尾补牌。"),
        ] : [
            ("癞子", "发牌后翻一张非花牌。其余三张同牌可代替任意牌胡牌。"),
            ("碰与杠", "不能吃牌。碰、明杠、暗杠和补杠都必须用真实同牌。"),
            ("打出癞子", "别家可以胡这张牌，但不能碰或杠。"),
        ]
        let lines = rules + [
            ("胡牌", "四组一对、七对（四张算两对）或十三幺。"),
            ("顺序", mode == .standard ? "胡优先于碰杠，碰杠优先于吃。多人可胡时按座次取近家。" :
                "胡优先于碰杠。多人可胡时按座次取近家。杠后从牌墙尾补牌。"),
            ("听牌", mode == .standard ? "金色为剩余张数最多的听牌选择，青色为其他选择。" :
                "不打癞子时，金色表示剩余张数最多，青色为其他。红色为打癞子。"),
            ("计分", "每份 100 ×（1 + 赢家花数 + 杠数），点炮付一份，自摸三家各付一份。"),
        ]
        let cover = overlay(CGRect(x: 124, y: 132, width: 1032, height: 696), title: mode.name + " · 玩法规则") {
            for (i, item) in lines.enumerated() {
                let y = 140 + 66 * i
                text(item.0, CGPoint(x: 104, y: y), size: 25, color: UIColor(rgb: 0xffdf87), bold: true)
                let line = item.1 as NSString
                line.draw(at: CGPoint(x: 190, y: y - 16), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 23), .foregroundColor: UIColor.white,
                ])
            }
        }
        cover.accessibilityViewIsModal = true
        cover.subviews.first?.accessibilityValue = lines.map { $0.0 + "：" + $0.1 }.joined(separator: " ")
        let rect = CGRect(x: 514, y: 714, width: 252, height: 70)
        let close = makeButton("返回", rect: rect, image: commandImage("返回", size: rect.size, primary: false)) {
            [weak cover] in cover?.removeFromSuperview()
        }
        cover.addSubview(close)
    }

    func waitDescription(_ waits: [TileWait]) -> String {
        "听" + waits.map { "\(Tiles.name($0.tile))剩\($0.remaining)张" }.joined(separator: "、")
    }

    private func waitToggle(in parent: UIView, center: CGPoint, expanded: Bool, action: @escaping () -> Void) {
        let button = UIButton(type: .system)
        button.frame.size = CGSize(width: 60, height: 60)
        button.center = center
        let symbol = expanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill"
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 27)), for: .normal)
        button.tintColor = UIColor(rgb: 0xffdb74)
        button.accessibilityLabel = expanded ? "收起听牌" : "展开听牌"
        button.isExclusiveTouch = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        parent.addSubview(button)
    }

    func waitStrip(_ waits: [TileWait]) -> UIView {
        let collapsed = waits.isUniversal && !stripExpanded
        let compact = waits.count > 13
        let columns = compact ? (waits.count + 1) / 2 : waits.count
        let step = compact ? 68 : 86
        let size = collapsed ? CGSize(width: 355, height: 68) :
            CGSize(width: 80 + columns * step, height: compact ? 86 : 68)
        let summary = "听任意牌 · 共 \(waits.total) 张"
        let image = render(size) { _ in
            rounded(CGRect(origin: .zero, size: size), 8, color: UIColor(rgb: 0x062a30, alpha: 0.8))
            if collapsed {
                text(summary, CGPoint(x: 153, y: 34), size: 26, color: UIColor(rgb: 0xffd266), bold: true)
                return
            }
            if !waits.isUniversal {
                text("听", CGPoint(x: 35, y: size.height / 2), size: 28, color: UIColor(rgb: 0xffd266), bold: true)
            }
            for (i, wait) in waits.enumerated() {
                let x = 68 + i % columns * step
                let y = compact ? 23 + i / columns * 41 : 34
                let rect = CGRect(x: x, y: y - (compact ? 19 : 26), width: compact ? 26 : 36, height: compact ? 38 : 52)
                art.piece(wait.tile, marked: wait.tile == game.wildcard).draw(in: rect)
                text("×\(wait.remaining)", CGPoint(x: x + (compact ? 43 : 56), y: y), size: compact ? 19 : 22)
            }
        }
        let strip = UIView(frame: CGRect(origin: .zero, size: size))
        strip.center = CGPoint(x: 640, y: 905)
        let view = UIImageView(image: image)
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "wait.strip"
        view.accessibilityLabel = collapsed ? summary : waitDescription(waits)
        strip.addSubview(view)
        if waits.isUniversal {
            waitToggle(in: strip, center: CGPoint(x: collapsed ? 317 : 34, y: size.height / 2), expanded: stripExpanded) {
                [weak self, weak strip] in
                guard let self, let strip, strip.superview != nil else { return }
                self.stripExpanded.toggle()
                self.board.insertSubview(self.waitStrip(waits), aboveSubview: strip)
                strip.removeFromSuperview()
            }
        }
        return strip
    }

    func waitPreview(discard: Tile, waits: [TileWait], expanded: Bool, toggle: @escaping () -> Void,
                     action: @escaping (Bool) -> Void) -> UIView {
        // A wildcard can make all 34 tiles winning draws. Keep the buttons clear of both hand and calls.
        let collapsed = waits.isUniversal && !expanded
        let summary = waits.isEmpty ? "打出" + Tiles.name(discard) + (discard == game.wildcard ? "（癞子）？" : "？")
            : "听任意牌 · 共 \(waits.total) 张"
        let rows = waits.count <= 14 || collapsed ? 1 : (waits.count + 11) / 12
        let columns = (waits.count + rows - 1) / rows
        let width = collapsed || waits.isEmpty ? 560 : 306 + (rows == 1 ? 66 : 77) * columns
        let height = max(146, rows * 60 + 16)
        let y = game.choices.isEmpty ? 430 - height / 2 : 503
        let panel = UIView(frame: CGRect(x: 640 - width / 2, y: y, width: width, height: height))
        let artboard = render(panel.bounds.size) { _ in
            gradient(panel.bounds, colors: [0xffeaa3, 0xa47c36, 0xd9b667], radius: 8)
            gradient(panel.bounds.insetBy(dx: 2, dy: 2), colors: [0x125557, 0x082d34], radius: 7)
            if collapsed || waits.isEmpty {
                text(summary, CGPoint(x: 172, y: waits.isEmpty ? 52 : 73), size: 28, color: UIColor(rgb: 0xffdb74), bold: true)
                if waits.isEmpty {
                    let warning = discard == game.wildcard ? "其他玩家可以胡这张牌" : "将放弃这次胡牌机会"
                    text(warning, CGPoint(x: 172, y: 98), size: 22)
                }
                return
            }
            if !waits.isUniversal {
                text("听", CGPoint(x: 57, y: height / 2 - 20), size: 40, color: UIColor(rgb: 0xffdb74), bold: true)
            }
            text("共 \(waits.total) 张", CGPoint(x: 57, y: height / 2 + 27), size: 21)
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
        view.accessibilityLabel = collapsed || waits.isEmpty ? summary : waitDescription(waits)
        panel.addSubview(view)
        if waits.isUniversal {
            waitToggle(in: panel, center: collapsed ? CGPoint(x: 344, y: 73) : CGPoint(x: 57, y: 69),
                expanded: expanded, action: toggle)
        }
        let target = discard == game.wildcard ? "癞子" : Tiles.name(discard)
        let discardLabel = (game.choices.contains(.win) ? "弃胡打" : "打出") + target
        let risky = discard == game.wildcard || game.choices.contains(.win)
        for confirm in [true, false] {
            let label = confirm ? discardLabel : "取消"
            let button = UIButton(type: .custom)
            button.frame = CGRect(x: width - 172, y: height / 2 + (confirm ? -60 : 4), width: 156, height: 56)
            button.setBackgroundImage(commandImage(label, size: button.bounds.size, primary: confirm != risky), for: .normal)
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
            overlay(CGRect(x: 336, y: 175, width: 608, height: 600), title: "对局暂停 · " + game.difficulty.name)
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
            rulesButton(x: 551, y: 680) { [weak self] in
                guard let self else { return }
                self.showRules(self.game.mode)
            }
        }
    }

    func showResult(_ result: Result) {
        var title = "流局"
        if let seat = result.winner {
            let type = result.from.map { "胡牌 · " + Player.names[$0] + "点炮" } ?? "自摸"
            title = Player.names[seat] + " " + type
        }
        var details = ""
        let sheet = overlay(CGRect(x: 160, y: 145, width: 960, height: 660), title: title) {
            if let seat = result.winner {
                let player = game.players[seat]
                let layout = WinningLayout(player: player, wildcard: game.wildcard)
                let pieces = layout.groups.flatMap { $0 }
                let gaps = CGFloat(layout.groups.count - 1) * 14
                let width = min(54, (884 - gaps) / CGFloat(pieces.count))
                var x = (960 - width * CGFloat(pieces.count) - gaps) / 2
                let winningIndex = pieces.lastIndex { $0.tile == player.hand.last }
                var index = 0
                for group in layout.groups {
                    for piece in group {
                        let rect = CGRect(x: x, y: 101, width: width, height: width * 1.45)
                        art.piece(piece.face, marked: piece.tile == game.wildcard).draw(in: rect)
                        if index == winningIndex {
                            rounded(CGRect(x: x + 1, y: rect.maxY + 3, width: width - 2, height: 5), 2, color: UIColor(rgb: 0xffda65))
                        }
                        x += width
                        index += 1
                    }
                    x += 14
                }
                var description = layout.name
                if let wild = game.wildcard {
                    let faces = pieces.filter { $0.tile == wild }.map { Tiles.name($0.face) }
                    if !faces.isEmpty {
                        description += "    癞子（" + Tiles.name(wild) + "）代替 " + faces.joined(separator: "、")
                    }
                }
                text(description, CGPoint(x: 480, y: 217), size: 25, color: UIColor(rgb: 0xffdf87), bold: true)
                let payment = "每份 100 ×（1 + \(player.flowers.count) 花 + \(player.kongCount) 杠）= \(player.payment)"
                let source = result.from == nil ? "自摸收三份" : "点炮收一份"
                details = description + "，" + payment + "，" + source
                text(payment + "    " + source, CGPoint(x: 480, y: 263), size: 24, color: UIColor(rgb: 0xc2e6dd))
            } else {
                text("牌墙已空，本局不计分", CGPoint(x: 480, y: 182), size: 27, color: UIColor(rgb: 0xc2e6dd))
            }
            let columns = [137, 319, 461, 630, 811]
            for (i, label) in ["玩家", "花", "杠", "本局", "总分"].enumerated() {
                text(label, CGPoint(x: columns[i], y: 320), size: 22, color: UIColor(rgb: 0xbde3df))
            }
            rounded(CGRect(x: 56, y: 343, width: 848, height: 1), 0, color: UIColor(rgb: 0x54958b))
            for (seat, delta) in result.changes.enumerated() {
                let y = 372 + seat * 48
                let color = UIColor(rgb: delta > 0 ? 0xffdb58 : 0xbde3df)
                let player = game.players[seat]
                text(Player.names[seat], CGPoint(x: columns[0], y: y), size: 26)
                text(String(player.flowers.count), CGPoint(x: columns[1], y: y), size: 24)
                text(String(player.kongCount), CGPoint(x: columns[2], y: y), size: 24)
                text((delta > 0 ? "+" : "") + String(delta), CGPoint(x: columns[3], y: y), size: 27, color: color, bold: true)
                text(String(player.score), CGPoint(x: columns[4], y: y), size: 26)
            }
        }
        sheet.subviews.first?.accessibilityIdentifier = "result"
        sheet.subviews.first?.accessibilityValue = details
        command("返回首页", x: 372, y: 703, primary: false) { [weak self] in self?.showStart() }
        command("下一局", x: 656, y: 703) { [weak self] in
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
        let responding = game.phase == .response
        var groups = [[Choice]]()
        for choice in game.choices {
            if responding, let i = groups.firstIndex(where: { $0.first?.label == choice.label }) {
                groups[i].append(choice)
            } else {
                groups.append([choice])
            }
        }
        groups.append([]) // Pass.
        let tiles = responding ? 1 : game.choices.filter { $0 != .win }.count
        let width = groups.count * 98 + tiles * 82
        var x = 640 - width / 2
        let panel = UIView(frame: CGRect(x: x - 6, y: 363, width: width + 12, height: 130))
        panel.backgroundColor = UIColor(rgb: 0x082f33, alpha: 0.96)
        panel.layer.borderColor = UIColor(rgb: 0x529993).cgColor
        panel.layer.borderWidth = 2
        panel.layer.cornerRadius = 8
        board.addSubview(panel)
        func show(_ tile: Tile) {
            let view = UIImageView(image: art.piece(tile, marked: tile == game.wildcard))
            view.frame = CGRect(x: x + 3, y: 375, width: 73, height: 106)
            board.addSubview(view)
            x += 82
        }
        if responding, let tile = game.players[game.turn].river.last?.tile { show(tile) }
        for options in groups {
            let name = options.first?.label ?? "过"
            var target: String?
            if case .meld(let meld) = options.first {
                if !responding {
                    if tiles > 1 {
                        let group = UIView(frame: CGRect(x: x, y: 370, width: 176, height: 116))
                        group.backgroundColor = UIColor(rgb: 0x286361)
                        group.layer.cornerRadius = 6
                        board.addSubview(group)
                    }
                    show(meld.called)
                }
                target = Tiles.name(meld.called)
            }
            let size = name == "胡" ? 98 : 86
            let rect = CGRect(x: x + (98 - size) / 2, y: 428 - size / 2, width: size, height: size)
            let button = makeButton(name, rect: rect, image: moveBadge(name)) { [weak self] in
                if options.count > 1 { self?.pickMeld(options) }
                else { self?.requestChoice(options.first) }
            }
            button.accessibilityValue = target
            x += 98
        }
    }

    func showManualKongs() -> UIButton {
        let options = game.manualKongs
        let rect = CGRect(x: 1138, y: 650, width: 128, height: 75)
        let image = render(rect.size) { _ in
            rounded(CGRect(origin: .zero, size: rect.size), 8, color: UIColor(rgb: 0x0c393e))
            let step = min(45, 78 / options.count)
            for (i, choice) in options.enumerated() {
                if case .meld(let meld) = choice {
                    let w = min(41, step - 2)
                    art.piece(meld.called).draw(in: CGRect(x: 11 + step * i, y: 37 - w * 73 / 100, width: w, height: w * 145 / 100))
                }
            }
            let single = options.count == 1
            text(single ? options[0].label : "杠", CGPoint(x: single ? 90 : 105, y: 37), size: 26,
                color: UIColor(rgb: 0xffdf87), bold: true)
        }
        let button = makeButton("可杠", rect: rect, image: image) { [weak self] in
            if options.count > 1 { self?.pickMeld(options) }
            else { self?.requestChoice(options.first) }
        }
        button.accessibilityValue = options.compactMap {
            if case .meld(let meld) = $0 { return meld.label + Tiles.name(meld.called) }
            return nil
        }.joined(separator: "、")
        return button
    }

    private func requestChoice(_ choice: Choice?) {
        let losesWin = choice != .win && game.choices.contains(.win)
        let breaksReady = !losesWin && (choice.map(game.breaksReady) ?? false)
        guard losesWin || breaksReady else {
            let event = game.choose(choice)
            refresh(event)
            return
        }
        let action: String
        if case .meld(let meld) = choice { action = meld.label + Tiles.name(meld.called) }
        else { action = "过" }
        let title = losesWin ? "放弃胡牌？" : action + "后将不再听牌"
        overlay(CGRect(x: 335, y: 295, width: 610, height: 340), title: title) {
            let message = losesWin ? "选择「" + action + "」会放弃这次胡牌机会。" : "之后无论打出哪张牌，都无法保持听牌。"
            text(message, CGPoint(x: 305, y: 145), size: 25)
        }
        command("取消", x: 368, y: 515) { [weak self] in self?.refresh() }
        command("确认" + action, x: 660, y: 515, primary: false) { [weak self] in
            guard let self else { return }
            let event = self.game.choose(choice)
            self.refresh(event)
        }
    }

    private func pickMeld(_ options: [Choice]) {
        let columns = min(options.count, 4)
        let width = columns * 220
        let height = ((options.count + columns - 1) / columns) * 120
        let visible = min(height, 450)
        let top = 330 - visible / 2
        let title = game.phase == .response ? "吃" : "选择杠牌"
        overlay(CGRect(x: 600 - width / 2, y: top, width: width + 80, height: visible + 227), title: title)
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
                    art.piece(tile).draw(in: CGRect(x: 2 + w * CGFloat(index), y: y, width: w, height: w * 1.45))
                }
                if meld.isKong {
                    text(meld.label, CGPoint(x: 100, y: 88), size: 22, color: UIColor(rgb: 0xffdf87), bold: true)
                }
            }
            let label = meld.isKong ? meld.label + Tiles.name(meld.called) : meld.tiles.map(Tiles.name).joined(separator: "、")
            let button = makeButton(label, rect: frame, image: image) { [weak self] in
                guard let self else { return }
                self.requestChoice(choice)
            }
            grid.addSubview(button)
        }
        command("返回", y: top + visible + 128, primary: false) { [weak self] in self?.refresh() }
    }
}
