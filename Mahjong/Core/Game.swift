import Foundation

struct Meld: Codable, Equatable {
    enum Kind: String, Codable { case chow, pong, openKong, hiddenKong, addedKong }
    var kind: Kind
    var tiles: [Tile]
    var called: Tile
    var isKong: Bool { tiles.count == 4 }

    var label: String {
        switch kind {
        case .chow: return "吃"
        case .pong: return "碰"
        case .openKong: return "杠"
        case .hiddenKong: return "暗杠"
        case .addedKong: return "补杠"
        }
    }
}

struct Discard: Codable {
    let tile: Tile
    var taken = false
}

struct TileWait: Equatable {
    let tile: Tile
    let remaining: Int
}

struct Player: Codable {
    static let names = ["小白", "怪叔叔", "阿梅", "阿花"]
    var score: Int
    var hand = [Tile]()
    var melds = [Meld]()
    var river = [Discard]()
    var flowers = [Tile]()

    func canWin(adding tile: Tile? = nil) -> Bool {
        let cards = hand + (tile.map { [$0] } ?? [])
        return cards.count + melds.count * 3 == 14 && HandEvaluator.distance(cards, open: melds.count) == -1
    }

    func claims(for tile: Tile, canChow: Bool, last: Bool) -> [Choice] {
        var options: [Choice] = canWin(adding: tile) ? [.win] : []
        guard !last else { return options }
        let count = hand.filter { $0 == tile }.count
        if count == 3 {
            options.append(.meld(Meld(kind: .openKong, tiles: Array(repeating: tile, count: 4), called: tile)))
        }
        if count >= 2 {
            options.append(.meld(Meld(kind: .pong, tiles: [tile, tile, tile], called: tile)))
        }
        if canChow && tile < 27 {
            for start in (tile - 2)...tile where start >= 0 && start / 9 == (start + 2) / 9 {
                let sequence = Array(start...(start + 2))
                if sequence.allSatisfy({ $0 == tile || hand.contains($0) }) {
                    options.append(.meld(Meld(kind: .chow, tiles: sequence, called: tile)))
                }
            }
        }
        return options
    }

    func drawOptions(last: Bool) -> [Choice] {
        var options: [Choice] = canWin() ? [.win] : []
        guard !last else { return options }
        for tile in Set(hand).sorted() {
            let quad = Array(repeating: tile, count: 4)
            if hand.filter({ $0 == tile }).count == 4 {
                options.append(.meld(Meld(kind: .hiddenKong, tiles: quad, called: tile)))
            } else if melds.contains(where: { $0.kind == .pong && $0.called == tile }) {
                options.append(.meld(Meld(kind: .addedKong, tiles: quad, called: tile)))
            }
        }
        return options
    }

    mutating func expose(_ meld: Meld) {
        if meld.kind == .addedKong {
            let index = melds.firstIndex { $0.kind == .pong && $0.called == meld.called }!
            melds[index] = meld
            hand.remove(at: hand.firstIndex(of: meld.called)!)
        } else {
            var fromHand = meld.tiles
            if meld.kind != .hiddenKong { fromHand.remove(at: fromHand.firstIndex(of: meld.called)!) }
            for tile in fromHand { hand.remove(at: hand.firstIndex(of: tile)!) }
            melds.append(meld)
        }
        hand.sort()
    }
}

enum Choice: Codable, Equatable {
    case win
    case meld(Meld)

    var label: String {
        switch self {
        case .win: return "胡"
        case .meld(let meld): return meld.label
        }
    }

    var priority: Int {
        switch self {
        case .win: return 3
        case .meld(let meld): return meld.kind == .chow ? 1 : 2
        }
    }
}

struct Bid: Codable {
    let seat: Int
    let choice: Choice

    func beats(_ other: Bid, from: Int) -> Bool {
        if choice.priority != other.choice.priority { return choice.priority > other.choice.priority }
        return (seat - from + 4) % 4 < (other.seat - from + 4) % 4
    }
}

struct Result: Codable {
    let winner: Int?
    let from: Int?
    let changes: [Int]
}

enum Event {
    case discarded(Int, Tile)
    case drew(Int)
    case called(Int, Meld)
    case finished
}

struct Game: Codable {
    enum Phase: String, Codable { case discard, response, finished }
    var players: [Player]
    var wall: [Tile]
    var round: Int
    var dealer: Int
    var turn: Int
    var phase: Phase = .discard
    var hasDrawn = false
    var choices: [Choice] = []
    var botBid: Bid?
    var result: Result?

    init(dealer: Int = 0, round: Int = 1, scores: [Int] = [136500, 126300, 58300, 78900]) {
        players = scores.map { Player(score: $0) }
        self.round = round
        self.dealer = dealer
        turn = dealer
        wall = Tiles.wall.shuffled()
        for _ in 0..<13 {
            for seat in 0..<4 { deal(to: seat) }
        }
        for seat in players.indices { players[seat].hand.sort() }
        _ = draw(for: dealer)
    }

    var needsInput: Bool {
        phase == .discard && turn == 0 || phase == .response && !choices.isEmpty
    }

    var readyDiscards: [Tile: [TileWait]] {
        guard turn == 0, phase == .discard else { return [:] }
        var options: [Tile: [TileWait]] = [:]
        var seen = Set<Tile>()
        for (index, tile) in players[0].hand.enumerated() where seen.insert(tile).inserted {
            let waits = winningTiles(afterDiscarding: index)
            if !waits.isEmpty { options[tile] = waits }
        }
        return options
    }

    func winningTiles(afterDiscarding index: Int? = nil) -> [TileWait] {
        var player = players[0]
        if let index { player.hand.remove(at: index) }
        guard phase != .finished, player.hand.count + 3 * player.melds.count == 13,
            HandEvaluator.distance(player.hand, open: player.melds.count) == 0
        else { return [] }

        // A proposed discard moves from our hand to the river, so it stays visible.
        // A claimed discard is already counted in its meld. Never inspect hidden hands or the wall.
        var visible = HandEvaluator.counts(players[0].hand)
        for seat in players {
            for meld in seat.melds {
                for tile in meld.tiles { visible[tile] += 1 }
            }
            for discard in seat.river where !discard.taken { visible[discard.tile] += 1 }
        }
        let own = HandEvaluator.counts(player.hand + player.melds.flatMap(\.tiles))
        return visible.indices.compactMap { tile in
            guard own[tile] < 4, player.canWin(adding: tile) else { return nil }
            return TileWait(tile: tile, remaining: max(0, 4 - visible[tile]))
        }
    }

    func nextHand() -> Game {
        let stays = result?.winner == nil || result?.winner == dealer
        let next = stays ? dealer : (dealer + 1) % 4
        let wind = !stays && next == 0 ? (round + 1) % 4 : round
        return Game(dealer: next, round: wind, scores: players.map(\.score))
    }

    mutating func deal(to seat: Int, replacement: Bool = false) {
        var fromBack = replacement
        while !wall.isEmpty {
            let tile = fromBack ? wall.removeLast() : wall.removeFirst()
            if tile < 34 {
                players[seat].hand.append(tile)
                return
            }
            players[seat].flowers.append(tile)
            fromBack = true
        }
    }

    mutating func draw(for seat: Int, replacement: Bool = false) -> Event {
        turn = seat
        phase = .discard
        let before = players[seat].hand.count
        deal(to: seat, replacement: replacement)
        if players[seat].hand.count == before { return finish(winner: nil, from: nil) }
        hasDrawn = true
        choices = players[seat].drawOptions(last: wall.isEmpty)
        return .drew(seat)
    }

    mutating func discard(_ index: Int) -> Event {
        precondition(phase == .discard)
        let tile = players[turn].hand.remove(at: index)
        players[turn].hand.sort()
        players[turn].river.append(Discard(tile: tile))
        hasDrawn = false
        phase = .response
        choices = []
        botBid = nil
        for offset in 1...3 {
            let seat = (turn + offset) % 4
            let options = players[seat].claims(for: tile, canChow: offset == 1, last: wall.isEmpty)
            if seat == 0 {
                choices = options
            } else if let choice = players[seat].preferredChoice(options) {
                let bid = Bid(seat: seat, choice: choice)
                if botBid == nil || bid.beats(botBid!, from: turn) { botBid = bid }
            }
        }
        if let botBid {
            let source = turn
            choices.removeAll { !Bid(seat: 0, choice: $0).beats(botBid, from: source) }
        }
        return .discarded(turn, tile)
    }

    mutating func choose(_ choice: Choice?) -> Event? {
        guard needsInput, choice == nil || choices.contains(choice!) else { return nil }
        choices = []
        if let choice { return apply(Bid(seat: 0, choice: choice)) }
        return phase == .response ? advance() : nil
    }

    mutating func advance() -> Event {
        precondition(!needsInput && phase != .finished)
        if phase == .response {
            if let botBid { return apply(botBid) }
            return draw(for: (turn + 1) % 4)
        }
        if let choice = players[turn].preferredChoice(choices) {
            return apply(Bid(seat: turn, choice: choice))
        }
        return discard(players[turn].bestDiscard())
    }

    private mutating func apply(_ bid: Bid) -> Event {
        botBid = nil
        choices = []
        let seat = bid.seat
        switch bid.choice {
        case .win:
            return finish(winner: seat, from: phase == .response ? turn : nil)
        case .meld(let meld):
            if phase == .response {
                let last = players[turn].river.count - 1
                players[turn].river[last].taken = true
            }
            players[seat].expose(meld)
            turn = seat
            phase = .discard
            if meld.isKong {
                let event = draw(for: seat, replacement: true)
                if phase == .finished { return event }
            }
            return .called(seat, meld)
        }
    }

    private mutating func finish(winner: Int?, from: Int?) -> Event {
        var changes = [0, 0, 0, 0]
        if let winner {
            if let from {
                let last = players[from].river.count - 1
                let tile = players[from].river[last].tile
                players[from].river[last].taken = true
                players[winner].hand.append(tile)
            }
            let player = players[winner]
            let base = 100 * (1 + player.flowers.count + player.melds.filter(\.isKong).count)
            for seat in players.indices where seat != winner && (from == nil || from == seat) {
                changes[seat] -= base
                changes[winner] += base
            }
            for seat in players.indices { players[seat].score += changes[seat] }
        }
        phase = .finished
        result = Result(winner: winner, from: from, changes: changes)
        return .finished
    }
}
