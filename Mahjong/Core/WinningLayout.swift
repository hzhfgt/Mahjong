// Reconstruct one legal arrangement for display after the hand evaluator has awarded a win.
struct WinningLayout {
    struct Piece {
        let tile: Tile
        let face: Tile
    }

    let name: String
    let groups: [[Piece]]

    init(player: Player, wildcard: Tile?) {
        let hand = player.hand.sorted()
        let naturals = hand.filter { $0 != wildcard }
        let counts = HandEvaluator.counts(naturals)
        var groups = player.melds.map { meld in
            zip(meld.tiles, meld.faces).map { Piece(tile: $0, face: $1) }
        }
        let orphans = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]
        let pairs = counts.indices.flatMap { Array(repeating: [$0, $0], count: (counts[$0] + 1) / 2) }
        let targets: [[Tile]]
        if groups.isEmpty, naturals.allSatisfy(orphans.contains), naturals.count - Set(naturals).count <= 1 {
            name = "十三幺"
            let pair = orphans.first { counts[$0] == 2 } ?? orphans[0]
            targets = (0...3).map { suit in (orphans + [pair]).filter { $0 / 9 == suit }.sorted() }
        } else if groups.isEmpty, pairs.count <= 7 {
            name = "七对"
            targets = pairs + Array(repeating: [wildcard ?? 0, wildcard ?? 0], count: 7 - pairs.count)
        } else if let sets = Self.sets(naturals, wilds: hand.count - naturals.count, pair: true, filler: wildcard ?? 0) {
            name = "四组一对"
            targets = sets.sorted { $0.count > $1.count }
        } else {
            // Preserve the physical hand even if a legacy result has no matching arrangement.
            self.name = "胡牌"
            self.groups = groups + [hand.map { Piece(tile: $0, face: $0) }]
            return
        }
        var remaining = counts
        for target in targets {
            groups.append(target.map { face in
                if remaining[face] > 0 {
                    remaining[face] -= 1
                    return Piece(tile: face, face: face)
                }
                return Piece(tile: wildcard ?? face, face: face)
            })
        }
        self.groups = groups
    }

    private static func sets(_ tiles: [Tile], wilds: Int, pair: Bool, filler: Tile) -> [[Tile]]? {
        guard let first = tiles.first else {
            if pair && wilds == 2 { return [[filler, filler]] }
            if !pair && wilds == 3 { return [[filler, filler, filler]] }
            return !pair && wilds == 0 ? [] : nil
        }
        // A wild can precede the lowest remaining natural in a sequence.
        var candidates = [[first, first, first]]
        if pair { candidates.append([first, first]) }
        if first < 27 {
            let suit = first / 9 * 9
            for start in max(suit, first - 2)...min(first, suit + 6) {
                candidates.append([start, start + 1, start + 2])
            }
        }
        for group in candidates {
            var next = tiles
            var spare = wilds
            for face in group {
                if let index = next.firstIndex(of: face) { next.remove(at: index) }
                else { spare -= 1 }
            }
            if spare >= 0, let rest = sets(next, wilds: spare, pair: pair && group.count != 2, filler: filler) {
                return [group] + rest
            }
        }
        return nil
    }
}
