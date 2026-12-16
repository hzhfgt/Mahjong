enum Difficulty: String, CaseIterable, Codable {
    case beginner, intermediate, expert

    var name: String {
        switch self {
        case .beginner: return "初级"
        case .intermediate: return "中级"
        case .expert: return "高手"
        }
    }
}

enum PlayStyle {
    case aggressive, technical, cautious

    var caution: Double {
        switch self {
        case .aggressive: return 0.72
        case .technical: return 1
        case .cautious: return 1.32
        }
    }
}

extension Game {
    func opponent(at seat: Int, level: Difficulty? = nil) -> Opponent {
        let style: PlayStyle = seat == 1 ? .aggressive : seat == 3 ? .cautious : .technical
        let level = level ?? difficulty
        let unseen = unseenCounts(for: seat)
        var danger = Array(repeating: 0.0, count: 34)
        if level != .beginner {
            let tiles = Set(players[seat].hand)
            for (index, player) in players.enumerated() where index != seat {
                let discards = player.river
                if level == .intermediate {
                    if player.melds.count >= 3 || wall.count <= 24 {
                        for discard in discards.suffix(4) { danger[discard.tile] -= 1 }
                    }
                    continue
                }
                // Approximate readiness and the cost of dealing in from public play only.
                let streak = discards.suffix(4).reversed().prefix { $0.fromDraw == true }.count
                let progress = discards.count + player.melds.count * 3 + max(0, streak - 1) * 2
                let pressure = min(1, max(0, Double(progress - 8) / 9))
                guard pressure > 0 else { continue }
                let cost = 1 + player.flowers.count + player.melds.filter(\.isKong).count
                var suits = [0, 0, 0, 0]
                for meld in player.melds { suits[meld.faces[0] / 9] += 2 }
                for discard in discards { suits[discard.tile / 9] -= 1 }
                for tile in tiles {
                    // A pair/triplet wait needs copies; a sequence needs both neighbours.
                    var risk = 0.12 * Double(unseen[tile])
                    if tile < 27 {
                        for start in max(tile - 2, tile / 9 * 9)...min(tile, tile / 9 * 9 + 6) {
                            let others = (start...start + 2).filter { $0 != tile }
                            risk += Double(unseen[others[0]] * unseen[others[1]]) / 58
                        }
                        risk *= 1 + 0.055 * Double(max(-5, suits[tile / 9]))
                    }
                    if discards.contains(where: { $0.tile == tile }) { risk *= 0.65 }
                    if discards.suffix(3).contains(where: { $0.tile == tile }) { risk *= 0.45 }
                    danger[tile] += risk * pressure * Double(cost + 1) / 3
                }
            }
            if level == .expert {
                // Everyone just passed on these discards. They are safer, not guaranteed safe.
                for player in players {
                    if let last = player.river.last, !last.taken { danger[last.tile] *= 0.30 }
                }
            }
        }
        return Opponent(player: players[seat], level: level, style: style, wildcard: wildcard,
            unseen: unseen, danger: danger, wallCount: wall.count)
    }
}

// One decision, with no access to the wall or anyone else's concealed hand.
final class Opponent {
    let player: Player
    let level: Difficulty
    let style: PlayStyle
    let wildcard: Tile?
    let unseen: [Int]
    let danger: [Double]
    let wallCount: Int

    init(player: Player, level: Difficulty, style: PlayStyle, wildcard: Tile?,
         unseen: [Int], danger: [Double], wallCount: Int) {
        self.player = player
        self.level = level
        self.style = style
        self.wildcard = wildcard
        self.unseen = unseen
        self.danger = danger
        self.wallCount = wallCount
    }

    private struct Plan {
        let hand: [Tile]
        let discard: Tile?
        let distance: Int
        var score: Double
        var draws: [Tile] = []
        var outs = 0
    }

    // All simulated hands here have 13 effective tiles, so their length also fixes the meld count.
    private let search = HandSearch.current
    private var improvements = [[Tile]: [Tile]]()

    private func plan(_ hand: [Tile], discarding tile: Tile? = nil) -> Plan {
        let distance = search.distance(.init(hand, wildcard: wildcard))
        return Plan(hand: hand, discard: tile, distance: distance, score: -100 * Double(distance))
    }

    private func evaluate(_ plan: inout Plan, drawn: Tile? = nil) {
        if let cached = improvements[plan.hand] {
            plan.draws = cached
        } else {
            plan.draws = search.improvingDraws(.init(plan.hand, wildcard: wildcard),
                distance: plan.distance, wildcard: wildcard, unseen: unseen)
            improvements[plan.hand] = plan.draws
        }
        for tile in plan.draws { plan.outs += unseen[tile] - (tile == drawn ? 1 : 0) }
        if plan.outs == 0 {
            plan.score -= 110 // A nominal wait with no live copies isn't really ready.
        } else {
            let weight = plan.distance == 0 ? 6.0 : plan.distance == 1 ? 2.0 : 1.0
            var effective = Double(plan.outs)
            if drawn == nil && level == .expert && plan.distance > 0 {
                // A pair can be completed by a discard from any seat, not just upstream.
                let counts = HandEvaluator.counts(plan.hand)
                for tile in plan.draws where tile != wildcard && counts[tile] == 2 {
                    effective += Double(unseen[tile]) * (style == .aggressive ? 1.1 : 0.75)
                }
            }
            let value = effective * weight
            // Diminishing returns, but distinguish very wide wildcard waits.
            plan.score += min(60, value) + min(30, max(0, value - 60) * 0.18)
        }
    }

    private func discards(_ hand: [Tile]) -> [Plan] {
        let counts = HandEvaluator.counts(hand)
        var plans = [Plan]()
        for index in hand.indices where index == 0 || hand[index - 1] != hand[index] {
            let tile = hand[index]
            var rest = hand
            rest.remove(at: index)
            var candidate = plan(rest, discarding: tile)
            var value = (style == .aggressive ? 11 : 8) * (counts[tile] - 1)
            if tile < 27 {
                value += min(tile % 9, 8 - tile % 9) + 1
                for delta in [-2, -1, 1, 2] {
                    let neighbor = tile + delta
                    if neighbor >= 0 && neighbor / 9 == tile / 9 && counts[neighbor] > 0 {
                        value += abs(delta) == 1 ? (style == .technical ? 6 : 5) : 2
                    }
                }
            }
            candidate.score -= Double(value) * (level == .beginner ? 1 : 0.08)
            if tile == wildcard { candidate.score -= 50 }
            plans.append(candidate)
        }
        return plans
    }

    // Look one draw and discard ahead. Compare ensuing waits, not just the number
    // of ways to get there. Only search close contenders and a bounded set of draws.
    private func continuation(_ candidate: Plan) -> Double {
        let draws = candidate.draws.sorted { unseen[$0] > unseen[$1] }.prefix(5)
        var total = 0, weight = 0
        for tile in draws {
            var best = 0
            for var next in discards((candidate.hand + [tile]).sorted()) where next.distance < candidate.distance {
                evaluate(&next, drawn: tile)
                best = max(best, next.outs)
            }
            total += best * unseen[tile]
            weight += unseen[tile]
        }
        return Double(total) / Double(max(1, weight))
    }

    private func bestPlan(_ hand: [Tile], forecast: Bool) -> Plan {
        var plans = discards(hand.sorted())
        let minimum = plans.map(\.distance).min()!
        if level == .beginner { return plans.max { $0.score < $1.score }! }
        for i in plans.indices where plans[i].distance == minimum { evaluate(&plans[i]) }
        let dead = !plans.contains { $0.outs > 0 }
        let stake = 1 + player.flowers.count + player.melds.filter(\.isKong).count
        for i in plans.indices {
            if dead && plans[i].distance == minimum + 1 { evaluate(&plans[i]) }
            let tile = plans[i].discard!
            var penalty = danger[tile] * style.caution
            if level == .expert {
                let urgency = wallCount <= 20 ? 1.6 : 1.0
                let exposure = minimum == 0 ? 2.5 : minimum == 1 ? 6.0 : 18.0
                penalty *= exposure * urgency * 4 / Double(3 + stake)
            }
            plans[i].score -= penalty
        }
        plans.sort { $0.score > $1.score }
        if forecast && level == .expert && (1...2).contains(minimum) {
            let margin = minimum == 1 ? 10.0 : 6.0
            let top = plans.indices.prefix(3).filter {
                plans[$0].distance == minimum && plans[$0].score >= plans[0].score - margin
            }
            if top.count > 1 {
                for i in top {
                    let scale = minimum == 1 ? 3.2 : 0.6
                    let value = continuation(plans[i])
                    plans[i].score += value * scale
                }
            }
        }
        return plans.max { $0.score < $1.score }!
    }

    func bestDiscard() -> Int {
        let tile = bestPlan(player.hand, forecast: true).discard!
        return player.hand.lastIndex(of: tile)!
    }

    func preferredChoice(_ options: [Choice]) -> Choice? {
        guard !options.isEmpty else { return nil }
        if options.contains(.win) { return .win }
        let drawing = player.hand.count + player.melds.count * 3 == 14
        var pass = drawing ? bestPlan(player.hand, forecast: false) : plan(player.hand)
        if !drawing && level != .beginner { evaluate(&pass) }
        var best: Choice?
        var threshold = pass.score
        for option in options {
            guard case .meld(let meld) = option else { continue }
            var candidate = player
            candidate.expose(meld)
            let score: Double
            if level == .beginner {
                let after = HandEvaluator.distance(candidate.hand, open: candidate.melds.count, wildcard: wildcard)
                // Beginners tend to keep the hand closed until a familiar call or a ready hand.
                if !meld.isKong && after > 0 && meld.represented == nil {
                    let likesPong = style == .aggressive && meld.kind == .pong
                    let likesChow = style == .technical && meld.kind == .chow && after == 1
                    if !likesPong && !likesChow { continue }
                }
                // Treat a wildcard as the missing tile in the first useful group,
                // without pricing the loss of flexible draws in the next turns.
                let fillsGap = meld.represented != nil && after > 0 &&
                    (meld.kind == .pong || (style == .technical && meld.kind == .chow))
                score = -100 * Double(after) + (meld.isKong ? 2 : fillsGap ? 1 : 0)
            } else if meld.isKong {
                var kong = plan(candidate.hand)
                evaluate(&kong)
                // A replacement draw and a higher payout compensate for some lost outs.
                let spendsWild = meld.kind == .addedKong ? meld.called == wildcard :
                    meld.tiles.filter { $0 == wildcard }.count > (meld.called == wildcard ? 1 : 0)
                let flexibility = level == .expert && spendsWild ? 16.0 : 0.0
                score = kong.score + (style == .aggressive ? 32 : 22) - flexibility
            } else {
                let after = bestPlan(candidate.hand, forecast: false)
                let cost = style == .aggressive ? 5.0 : style == .cautious ? 17.0 : 11.0
                var bonus = 0.0
                if level == .intermediate {
                    // At equal distance, trade a wildcard for a set only if enough draws survive.
                    guard after.distance <= pass.distance else { continue }
                    let retained = Double(after.outs) / Double(max(1, pass.outs))
                    if after.distance == pass.distance {
                        guard pass.distance > 0, meld.represented != nil,
                            retained >= 0.55 * style.caution else { continue }
                        bonus = 24
                    }
                    // Prefer flexibility over opening early for a narrow path.
                    if wallCount > 28 && after.distance > 0 && retained < 0.60 * style.caution { continue }
                    if wallCount > 40 && after.distance == 0 && after.outs <= 4 &&
                        Double(pass.outs) * style.caution > 3 * Double(after.outs) { continue }
                }
                score = after.score - cost + bonus
            }
            if score > threshold {
                threshold = score
                best = option
            }
        }
        return best
    }
}
