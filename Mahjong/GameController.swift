import UIKit

final class GameController: UIViewController {
    private static let saveKey = "local.table.v1"
    let board = TableView(frame: CGRect(x: 0, y: 0, width: 1280, height: 960))
    let art = Artwork.shared
    let sounds = Sounds()
    var game =
        UserDefaults.standard.data(forKey: saveKey)
        .flatMap { try? JSONDecoder().decode(Game.self, from: $0) } ?? Game()
    var paused = false
    private var active = false
    private var timer: Timer?
    private var selected: UIButton?

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(rgb: 0x0e2e35)
        board.backgroundColor = view.backgroundColor
        view.addSubview(board)
        refresh()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        board.center = CGPoint(x: size.width / 2, y: size.height / 2)
        let portrait = size.height > size.width
        let x = max(size.width, size.height) / 1280
        let y = min(size.width, size.height) / 960
        let scale = min(x, y)
        board.transform = CGAffineTransform(rotationAngle: portrait ? .pi / 2 : 0)
            .scaledBy(x: min(x, scale * 1.09), y: min(y, scale * 1.05))
    }

    func suspend() {
        active = false
        timer?.invalidate()
        save()
    }

    func resume() {
        active = true
        schedule()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(game) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }

    private func schedule() {
        timer?.invalidate()
        guard active, !paused, !game.needsInput, game.phase != .finished else { return }
        let delay = game.phase == .response ? 0.64 : (game.hasDrawn ? 0.41 : 0.84)
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            let event = self.game.advance()
            self.refresh(event)
        }
    }

    func refresh(_ event: Event? = nil, confirmRestart: Bool = false) {
        board.subviews.forEach { $0.removeFromSuperview() }
        selected = nil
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
            self?.refresh()
        }.accessibilityIdentifier = "pause"
        showHand()
        if let event { animate(event) }
        if let result = game.result {
            showResult(result)
        } else if paused {
            showPause(confirm: confirmRestart)
        } else if game.needsInput && !game.choices.isEmpty {
            showChoices()
        }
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
        for (index, tile) in player.hand.enumerated() {
            let gap = game.turn == 0 && game.hasDrawn && index == player.hand.count - 1
            let x = board.handStart + CGFloat(index) * 85 + (gap ? 10 : 0)
            let frame = CGRect(x: x, y: 743, width: 85, height: 117)
            let button = UIButton(type: .custom)
            button.frame = frame
            button.tag = index
            button.accessibilityLabel = Tiles.name(tile)
            button.accessibilityIdentifier = "tile.\(index)"
            button.setBackgroundImage(art.piece(tile, standing: true), for: .normal)
            button.isUserInteractionEnabled = canPlay
            button.isExclusiveTouch = true
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
            swipe.direction = .up
            button.addGestureRecognizer(swipe)
            board.addSubview(button)
        }
    }

    @objc private func swiped(_ gesture: UISwipeGestureRecognizer) {
        guard let button = gesture.view as? UIButton else { return }
        discard(button)
    }

    @objc private func tapped(_ button: UIButton) {
        if button === selected {
            discard(button)
        } else {
            select(button)
            sounds.play(.select)
        }
    }

    private func select(_ button: UIButton?) {
        let previous = selected
        previous?.accessibilityTraits.remove(.selected)
        button?.accessibilityTraits.insert(.selected)
        UIView.animate(withDuration: 0.1) {
            previous?.transform = .identity
            button?.transform = CGAffineTransform(translationX: 0, y: -27)
        }
        selected = button
    }

    private func discard(_ button: UIButton) {
        guard game.turn == 0, game.phase == .discard, button.superview == board, !paused else { return }
        let event = game.discard(button.tag)
        refresh(event)
    }

    private func animate(_ event: Event) {
        let motion = !UIAccessibility.isReduceMotionEnabled
        switch event {
        case .drew(let seat):
            sounds.play(.draw)
            guard seat == 0, motion, let button = board.subviews.last else { return }
            button.transform = CGAffineTransform(translationX: 0, y: -26)
            UIView.animate(withDuration: 0.22) { button.transform = .identity }
        case .discarded(let seat, let tile):
            sounds.play(.discard)
            guard motion else { return }
            let rect = board.riverRect(seat: seat, index: game.players[seat].river.count - 1)
            let view = UIImageView(image: art.piece(tile))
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
        }
    }
}
