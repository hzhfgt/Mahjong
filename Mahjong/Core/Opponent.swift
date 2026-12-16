extension Player {
    func preferredChoice(_ options: [Choice], wildcard: Tile? = nil) -> Choice? {
        guard !options.isEmpty else { return nil }
        if options.contains(.win) { return .win }
        let before = HandEvaluator.distance(hand, open: melds.count, wildcard: wildcard)
        var best: Choice?
        var threshold = before
        for option in options {
            guard case .meld(let meld) = option else { continue }
            var candidate = self
            candidate.expose(meld)
            let after = HandEvaluator.distance(candidate.hand, open: candidate.melds.count, wildcard: wildcard)
            if after < threshold || (meld.isKong && after == threshold && best == nil) {
                threshold = after
                best = option
            }
        }
        return best
    }

    func bestDiscard(wildcard: Tile? = nil) -> Int {
        let counts = HandEvaluator.counts(hand)
        var seen = Set<Tile>()
        var worst = 0
        var bestCost = Int.max
        for (index, tile) in hand.enumerated() where seen.insert(tile).inserted {
            var rest = hand
            rest.remove(at: index)
            let distance = HandEvaluator.distance(rest, open: melds.count, wildcard: wildcard)
            // Prefer keeping connected tiles when two discards have the same distance.
            var value = 8 * (counts[tile] - 1)
            if tile < 27 {
                value += min(tile % 9, 8 - tile % 9) + 1
                for delta in [-2, -1, 1, 2] {
                    let neighbor = tile + delta
                    if neighbor >= 0 && neighbor / 9 == tile / 9 && counts[neighbor] > 0 {
                        value += abs(delta) == 1 ? 5 : 2
                    }
                }
            }
            let cost = 100 * distance + value + (tile == wildcard ? 50 : 0)
            if cost < bestCost {
                bestCost = cost
                worst = index
            }
        }
        return worst
    }
}
