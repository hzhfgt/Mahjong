import UIKit

final class DifficultySelector: UIView {
    private(set) var selected: Difficulty
    var onChange: ((Difficulty) -> Void)?

    init(frame: CGRect, title: String, selected: Difficulty) {
        self.selected = selected
        super.init(frame: frame)
        backgroundColor = .clear
        let label = UILabel(frame: CGRect(x: 0, y: 0, width: 128, height: frame.height))
        label.font = .systemFont(ofSize: 26, weight: .semibold)
        label.textColor = UIColor(rgb: 0xffe29a)
        label.text = title
        addSubview(label)
        let width = (frame.width - 128) / 3
        for (i, option) in Difficulty.allCases.enumerated() {
            let button = UIButton(type: .custom)
            button.frame = CGRect(x: 128 + CGFloat(i) * width, y: 0, width: width, height: frame.height)
            button.titleLabel?.font = .systemFont(ofSize: 26, weight: .bold)
            button.setTitle(option.name, for: .normal)
            button.setTitleColor(UIColor(rgb: 0xd3ebe4), for: .normal)
            button.setTitleColor(UIColor(rgb: 0x633008), for: .selected)
            let active = render(button.bounds.size) { _ in
                gradient(button.bounds.insetBy(dx: 3, dy: 3),
                    colors: [0xfff3b8, 0xffce64, 0xf3a62c], radius: 6)
            }
            button.setBackgroundImage(active, for: .selected)
            button.isSelected = selected == option
            button.isExclusiveTouch = true
            button.addAction(UIAction { [weak self, weak button] _ in
                guard let self else { return }
                self.selected = option
                for case let item as UIButton in self.subviews {
                    item.isSelected = item === button
                }
                self.onChange?(option)
            }, for: .touchUpInside)
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let area = CGRect(x: 128, y: 0, width: bounds.width - 128, height: bounds.height)
        rounded(area, 8, color: UIColor(rgb: 0x548781))
        rounded(area.insetBy(dx: 2, dy: 2), 6, color: UIColor(rgb: 0x082f34))
    }
}

final class StartView: UIView {
    private(set) var mode: Game.Mode
    let difficulty: DifficultySelector
    private var buttons: [Game.Mode: UIButton] = [:]

    init(frame: CGRect, selected: Game.Mode, level: Difficulty) {
        mode = selected
        difficulty = DifficultySelector(frame: CGRect(x: 320, y: 603, width: 640, height: 68),
            title: "对手难度", selected: level)
        super.init(frame: frame)
        backgroundColor = .clear
        addSubview(difficulty)
        for (index, option) in Game.Mode.allCases.enumerated() {
            let button = UIButton(type: .custom)
            button.frame = CGRect(x: 166 + index * 496, y: 200, width: 452, height: 368)
            button.accessibilityLabel = option.name
            let detail = option == .standard ? "四组一对、七对、十三幺" : "翻一张定癞子，另三张可代任意牌"
            button.accessibilityHint = detail
            button.isExclusiveTouch = true
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.buttons[self.mode]?.isSelected = false
                self.mode = option
                self.buttons[option]?.isSelected = true
            }, for: .touchUpInside)
            for selected in [false, true] {
                let image = modeImage(option, detail: detail, size: button.bounds.size, selected: selected)
                button.setBackgroundImage(image, for: selected ? .selected : .normal)
            }
            button.isSelected = mode == option
            buttons[option] = button
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let ctx = UIGraphicsGetCurrentContext()!
        let gold = UIColor(rgb: 0xffe29a)
        ctx.setStrokeColor(gold.withAlphaComponent(0.45).cgColor)
        ctx.setFillColor(gold.withAlphaComponent(0.65).cgColor)
        ctx.setLineWidth(1.5)
        ctx.stroke(bounds.insetBy(dx: 34, dy: 34))
        for sx: CGFloat in [-1, 1] {
            for sy: CGFloat in [-1, 1] {
                ctx.saveGState()
                ctx.translateBy(x: 640 - sx * 596, y: 480 - sy * 436)
                ctx.scaleBy(x: sx, y: sy)
                ctx.setLineWidth(3)
                ctx.addLines(between: [
                    CGPoint(x: 0, y: 88), CGPoint(x: 0, y: 20), CGPoint(x: 32, y: 20),
                    CGPoint(x: 32, y: 32), CGPoint(x: 20, y: 32), CGPoint(x: 20, y: 0),
                    CGPoint(x: 88, y: 0),
                ])
                ctx.strokePath()
                ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.translateBy(x: 640 + sx * 252, y: 118)
            ctx.scaleBy(x: sx, y: 1)
            ctx.setFillColor(gold.cgColor)
            ctx.fill(CGRect(x: 18, y: -1, width: 180, height: 2))
            ctx.fill(CGRect(x: 22, y: 5, width: 122, height: 1))
            ctx.rotate(by: .pi / 4)
            ctx.fill(CGRect(x: -7, y: -7, width: 14, height: 14))
            ctx.restoreGState()
        }
        ctx.setShadow(offset: CGSize(width: 0, height: 5), blur: 4, color: UIColor(rgb: 0x041d20).cgColor)
        let font = UIFont(name: "STSongti-SC-Black", size: 92) ?? .systemFont(ofSize: 92, weight: .heavy)
        let title = NSAttributedString(string: "大众麻将", attributes: [.font: font, .foregroundColor: gold])
        title.draw(at: CGPoint(x: 640 - title.size().width / 2, y: 116 - title.size().height / 2))
    }

    private func modeImage(_ mode: Game.Mode, detail: String, size: CGSize, selected: Bool) -> UIImage {
        render(size) { ctx in
            let area = CGRect(origin: .zero, size: size)
            let gold = UIColor(rgb: 0xffdd82)
            gradient(area, colors: selected ? [0xfff2bd, 0xe8a63b, 0xffdd88] : [0x649792, 0x447675], radius: 8)
            let inset: CGFloat = selected ? 4 : 2
            gradient(area.insetBy(dx: inset, dy: inset),
                colors: selected ? [0x398e7c, 0x125956, 0x0c3d40] : [0x1b5658, 0x0b3339], radius: 6)
            let config = UIImage.SymbolConfiguration(pointSize: 30, weight: .medium)
            let icon = UIImage(systemName: selected ? "checkmark.circle.fill" : "circle", withConfiguration: config)
            icon?.withTintColor(selected ? gold : UIColor(rgb: 0x80aaa3), renderingMode: .alwaysOriginal)
                .draw(at: CGPoint(x: 390, y: 23))

            let tiles = mode == .standard ? [9, 0, 18] : [20, 31, 22]
            for i in [0, 2, 1] {
                let offset = CGFloat(i - 1)
                ctx.saveGState()
                ctx.translateBy(x: area.midX + 86 * offset, y: i == 1 ? 118 : 140)
                ctx.rotate(by: offset * 0.21)
                ctx.setShadow(offset: CGSize(width: 0, height: 7), blur: 12, color: UIColor.black.withAlphaComponent(0.42).cgColor)
                Artwork.shared.piece(tiles[i]).draw(in: CGRect(x: -51, y: -74, width: 102, height: 148))
                if mode == .pingdingLaizi && i == 1 {
                    Artwork.shared.wildTag.draw(in: CGRect(x: -58, y: -82, width: 42, height: 40))
                }
                ctx.restoreGState()
            }
            text(mode.name, CGPoint(x: area.midX, y: 265), size: 38, color: selected ? gold : .white, bold: true)
            text(detail, CGPoint(x: area.midX, y: 318), size: 23, color: UIColor(rgb: 0xc4e6de))
        }
    }
}
