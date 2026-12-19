import UIKit

private final class HandButton: UIButton {
    static let markerFrame = CGRect(x: 23, y: 111, width: 39, height: 31)
    let face = UIImageView()
    var waits: [TileWait] = []
    var needsConfirmation = false

    var touchArea: CGRect {
        waits.isEmpty ? bounds : bounds.union(Self.markerFrame)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        touchArea.contains(point)
    }
}

final class GameController: UIViewController {
    private static let saveKey = "local.table.v1"
    let board = TableView(frame: CGRect(x: 0, y: 0, width: 1280, height: 960))
    let art = Artwork.shared
    let sounds = Sounds()
    var game: Game! =
        UserDefaults.standard.data(forKey: saveKey)
        .flatMap { try? Game(restoring: $0) }
    var paused = false
    private var active = false
    private var timer: Timer?
    private var selected: HandButton?
    private var preview: UIView?
    private weak var manualKongButton: UIButton?
    var stripExpanded = false

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(rgb: 0x0e2e35)
        board.backgroundColor = view.backgroundColor
        view.addSubview(board)
        showStart()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        board.center = CGPoint(x: size.width / 2, y: size.height / 2)
        let portrait = size.height > size.width
        let x = max(size.width, size.height) / 1280
        let y = min(size.width, size.height) / 960
        let scale = min(x, y)
        let scaleX = min(x, scale * 1.09)
        let scaleY = min(y, scale * 1.05)
        board.transform = CGAffineTransform(rotationAngle: portrait ? .pi / 2 : 0)
            .scaledBy(x: scaleX, y: scaleY)
        let pixelScale = view.traitCollection.displayScale * max(scaleX, scaleY)
        if board.contentScaleFactor != pixelScale { board.contentScaleFactor = pixelScale }
    }

    func suspend() {
        active = false
        timer?.invalidate()
        select(nil)
        sounds.stopVoice()
        save()
    }

    func resume() {
        active = true
        schedule()
    }

    private func save() {
        if let game, let data = try? JSONEncoder().encode(game) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }

    func setNextDifficulty(_ level: Difficulty) {
        game.pendingDifficulty = level == game.difficulty ? nil : level
        save()
    }

    private func schedule() {
        timer?.invalidate()
        guard active, board.game != nil, !paused, !game.needsInput, game.phase != .finished else { return }
        let delay = game.phase == .response ? 0.64 : (game.hasDrawn ? 0.41 : 0.84)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            let event = self.game.advance()
            self.refresh(event)
        }
    }

    func showStart() {
        timer?.invalidate()
        paused = false
        board.game = nil
        board.subviews.forEach { $0.removeFromSuperview() }
        let menu = StartView(frame: board.bounds, selected: game?.mode ?? .standard,
            level: game?.nextDifficulty ?? .intermediate)
        board.addSubview(menu)
        rulesButton(x: 1052, y: 69) { [weak self] in self?.showRules(menu.mode) }
        let start = CGRect(x: 445, y: 713, width: 390, height: 90)
        makeButton("开始游戏", rect: start, image: commandImage("开始游戏", size: start.size, primary: true)) {
            [weak self] in
            guard let self else { return }
            let level = menu.difficulty.selected
            self.game = self.game?.redeal(mode: menu.mode, difficulty: level)
                ?? Game(mode: menu.mode, difficulty: level)
            self.refresh(.drew(0))
        }
        if let game {
            let title = game.phase == .finished ? "下一局" : "继续上局"
            let detail = game.mode.name + (game.phase == .finished ? "" : " · " + game.difficulty.name)
            let label = title + " · " + detail
            let rect = CGRect(x: 403, y: 825, width: 474, height: 66)
            makeButton(title, rect: rect, image: commandImage(label, size: rect.size, primary: false)) {
                [weak self] in
                guard let self else { return }
                if game.phase == .finished {
                    self.game.pendingDifficulty = menu.difficulty.selected
                    self.game = self.game.nextHand()
                }
                self.refresh()
            }.accessibilityValue = detail
        }
    }

    func refresh(_ event: Event? = nil, confirmRestart: Bool = false) {
        board.subviews.forEach { $0.removeFromSuperview() }
        selected = nil
        preview = nil
        board.game = game
        board.muted = sounds.muted
        makeButton("取消选牌", rect: board.bounds) { [weak self] in self?.select(nil) }
            .isAccessibilityElement = false
        let speaker = makeButton(
            sounds.muted ? "打开声音" : "关闭声音",
            rect: CGRect(x: 1072, y: 17, width: 86, height: 86)
        ) { [weak self] in
            guard let self else { return }
            self.sounds.muted.toggle()
            self.board.muted = self.sounds.muted
            self.board.subviews.first { $0.accessibilityIdentifier == "sound" }?.accessibilityLabel =
                self.sounds.muted ? "打开声音" : "关闭声音"
            self.sounds.play(.select)
        }
        speaker.accessibilityIdentifier = "sound"
        makeButton("暂停对局", rect: CGRect(x: 1172, y: 17, width: 86, height: 86)) { [weak self] in
            self?.paused = true
            self?.sounds.stopVoice()
            self?.refresh()
        }.accessibilityIdentifier = "pause"
        if let wildcard = game.wildcard {
            let badge = UIImageView(image: art.piece(wildcard))
            badge.frame = CGRect(x: 450, y: 21, width: 54, height: 78)
            badge.isAccessibilityElement = true
            badge.accessibilityLabel = "本局癞子：" + Tiles.name(wildcard)
            badge.accessibilityIdentifier = "wildcard"
            board.addSubview(badge)
        }
        showHand()
        if let event { animate(event) }
        if let result = game.result {
            showResult(result)
        } else if paused {
            showPause(confirm: confirmRestart)
        } else if game.needsInput && !game.choices.isEmpty {
            showChoices()
        }
        if !paused && !game.manualKongs.isEmpty { manualKongButton = showManualKongs() }
        save()
        schedule()
    }

    @discardableResult
    func makeButton(
        _ label: String, rect: CGRect, image: UIImage? = nil,
        action: @escaping () -> Void
    ) -> UIButton {
        let button = UIButton(type: .custom)
        button.frame = rect
        button.setBackgroundImage(image, for: .normal)
        button.accessibilityLabel = label
        button.isExclusiveTouch = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        board.addSubview(button)
        return button
    }

    private func showHand() {
        let player = game.players[0]
        let canPlay = game.turn == 0 && game.phase == .discard && !paused
        let options = canPlay ? game.readyDiscards : [:]
        let best = options.filter { $0.key != game.wildcard }.values.map(\.total).max()
        let dense = player.hand.filter { options[$0] != nil }.count > 6
        if canPlay { stripExpanded = false }
        if !paused && !canPlay {
            let waits = game.winningTiles()
            if !waits.isUniversal { stripExpanded = false }
            if !waits.isEmpty { board.addSubview(waitStrip(waits)) }
        }
        // Sort only the presentation. The last physical index identifies a draw in the engine.
        let drawn = game.turn == 0 && game.hasDrawn ? player.hand.indices.last : nil
        let wilds = player.hand.indices.filter { player.hand[$0] == game.wildcard }
        let others = player.hand.indices.filter { player.hand[$0] != game.wildcard }
        let order = (drawn == wilds.last ? Array(wilds.reversed()) : wilds) + others
        for (position, index) in order.enumerated() {
            let tile = player.hand[index]
            let gap = drawn != nil && (drawn == wilds.last ? position > 0 : index == drawn)
            let x = board.handStart + CGFloat(position) * 85 + (gap ? 10 : 0)
            let frame = CGRect(x: x, y: 743, width: 85, height: 117)
            let button = HandButton(type: .custom)
            button.frame = frame
            button.tag = index
            button.needsConfirmation = tile == game.wildcard || game.choices.contains(.win) || options[tile] != nil
            button.accessibilityLabel = Tiles.name(tile)
            button.accessibilityIdentifier = "tile.\(index)"
            button.face.image = art.piece(tile, standing: true)
            button.face.frame = button.bounds
            button.addSubview(button.face)
            if tile == game.wildcard {
                button.accessibilityLabel = Tiles.name(tile) + "，癞子"
                let badge = UIImageView(image: art.wildTag)
                badge.frame = CGRect(x: 1, y: -9, width: 34, height: 32)
                button.face.addSubview(badge)
            }
            if let waits = options[tile] {
                button.waits = waits
                button.accessibilityValue = waitDescription(waits)
                let isBest = waits.total == best
                let secondary = dense ? art.compactWaitTag : art.otherWaitTag
                let tag = UIImageView(image: tile == game.wildcard ? art.wildWaitTag : (isBest ? art.readyTag : secondary))
                button.accessibilityHint = tile == game.wildcard ? "打出癞子后听牌" : (isBest ? "听牌剩余张数最多" : "听牌")
                tag.frame = HandButton.markerFrame
                button.face.addSubview(tag)
            }
            button.isUserInteractionEnabled = canPlay
            button.isExclusiveTouch = true
            button.addTarget(self, action: #selector(pressed(_:)), for: .touchDown)
            button.addTarget(self, action: #selector(released(_:event:)), for: [.touchUpInside, .touchUpOutside])
            button.addTarget(self, action: #selector(cancelPress), for: .touchCancel)
            board.addSubview(button)
        }
    }

    @objc private func pressed(_ button: HandButton) {
        select(button)
        if button.needsConfirmation { sounds.play(.select) }
    }

    @objc private func cancelPress() { select(nil) }

    @objc private func released(_ button: HandButton, event: UIEvent?) {
        // The face rises, but the hit area stays put. A swipe up also commits on release.
        if let point = event?.touches(for: button)?.first?.location(in: button) {
            let dx = abs(point.x - button.bounds.midX)
            let upwards = point.y < 0 && dx < button.bounds.width + abs(point.y) * 0.5
            guard button.touchArea.insetBy(dx: -8, dy: -12).contains(point) || upwards else {
                select(nil)
                return
            }
        }
        if !button.needsConfirmation {
            discard(button)
        } else if selected !== button {
            select(button)
        }
    }

    private func select(_ button: HandButton?) {
        guard selected !== button else { return }
        preview?.removeFromSuperview()
        preview = nil
        manualKongButton?.isHidden = false
        let previous = selected
        previous?.accessibilityTraits.remove(.selected)
        button?.accessibilityTraits.insert(.selected)
        let duration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.09
        UIView.animate(withDuration: duration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            previous?.face.transform = .identity
            button?.face.transform = CGAffineTransform(translationX: 0, y: -27)
        }
        selected = button
        guard let button, button.needsConfirmation else { return }
        previewWaits(button, expanded: false)
    }

    private func previewWaits(_ button: HandButton, expanded: Bool) {
        preview?.removeFromSuperview()
        let panel = waitPreview(discard: game.players[0].hand[button.tag], waits: button.waits,
            expanded: expanded, toggle: { [weak self, weak button] in
                guard let self, let button else { return }
                self.previewWaits(button, expanded: !expanded)
            }) {
            [weak self, weak button] confirm in
            guard let self, let button, self.selected === button else { return }
            if confirm { self.discard(button) } else { self.select(nil) }
        }
        board.addSubview(panel)
        if let manualKongButton { manualKongButton.isHidden = panel.frame.intersects(manualKongButton.frame) }
        preview = panel
    }

    private func discard(_ button: UIButton) {
        guard active, game.turn == 0, game.phase == .discard, button.superview == board, !paused else { return }
        let event = game.discard(button.tag)
        refresh(event)
    }

    private func animate(_ event: Event) {
        let motion = !UIAccessibility.isReduceMotionEnabled
        switch event {
        case .drew(let seat):
            sounds.play(.draw)
            guard seat == 0, motion, let button = board.subviews.compactMap({ $0 as? HandButton })
                .first(where: { $0.tag == game.players[0].hand.count - 1 }) else { return }
            button.face.transform = CGAffineTransform(translationX: 0, y: -26)
            UIView.animate(withDuration: 0.22, delay: 0, options: .allowUserInteraction) {
                button.face.transform = .identity
            }
        case .discarded(let seat, let tile):
            sounds.play(.discard)
            sounds.announce(tile, seat: seat)
            guard motion else { return }
            let rect = board.riverRect(seat: seat, index: game.players[seat].river.count - 1)
            let view = UIImageView(image: art.piece(tile, marked: tile == game.wildcard))
            let centers = [
                CGPoint(x: 640, y: 561), CGPoint(x: 846, y: 424),
                CGPoint(x: 640, y: 292), CGPoint(x: 434, y: 424),
            ]
            view.frame = CGRect(x: 0, y: 0, width: 91, height: 132)
            view.center = centers[seat]
            view.layer.shadowOpacity = 0.55
            board.addSubview(view)
            UIView.animate(withDuration: 0.24, delay: 0.24, options: .curveEaseIn) {
                view.center = CGPoint(x: rect.midX, y: rect.midY)
                view.transform = CGAffineTransform(rotationAngle: -CGFloat(seat) * .pi / 2).scaledBy(x: 0.65, y: 0.65)
                view.alpha = 0
            } completion: { _ in
                view.removeFromSuperview()
            }
        case .called(let seat, let meld):
            sounds.play(.call)
            let label = UILabel(frame: CGRect(x: 0, y: 0, width: 192, height: 86))
            label.text = meld.label
            label.font = .boldSystemFont(ofSize: 62)
            label.textColor = UIColor(rgb: 0xffec96)
            label.textAlignment = .center
            label.layer.shadowOpacity = 0.95
            label.center =
                [
                    CGPoint(x: 640, y: 543), CGPoint(x: 855, y: 427),
                    CGPoint(x: 640, y: 306), CGPoint(x: 425, y: 427),
                ][seat]
            board.addSubview(label)
            UIView.animate(withDuration: 0.25, delay: 0.44) {
                label.alpha = 0
            } completion: { _ in
                label.removeFromSuperview()
            }
        case .finished:
            sounds.play(game.result?.winner == nil ? .select : .win)
            if game.mode == .pingdingLaizi, let winner = game.result?.winner {
                sounds.announceWin(seat: winner)
            }
        }
    }
}
