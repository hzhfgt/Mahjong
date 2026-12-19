import Foundation

struct Meld: Codable, Equatable {
    enum Kind: String, Codable { case chow, pong, openKong, hiddenKong, addedKong }
    var kind: Kind
    // tiles and called are physical copies. Substitutions only change the displayed faces.
    var tiles: [Tile]
    var called: Tile
    var represented: [Tile]?
    var faces: [Tile] { represented ?? tiles }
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
    var fromDraw: Bool?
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

    func canWin(adding tile: Tile? = nil, wildcard: Tile? = nil) -> Bool {
        let cards = hand + (tile.map { [$0] } ?? [])
        return cards.count + melds.count * 3 == 14
            && HandEvaluator.distance(cards, open: melds.count, wildcard: wildcard) == -1
    }

    func claims(for tile: Tile, canChow: Bool, last: Bool, wildcard: Tile? = nil) -> [Choice] {
        var options: [Choice] = canWin(adding: tile, wildcard: wildcard) ? [.win] : []
        // A discarded wildcard can complete a win, but never an exposed meld.
        guard !last, tile != wildcard else { return options }
        let available = HandEvaluator.counts(hand + [tile])
        for kind in [Meld.Kind.openKong, .pong] {
            let faces = Array(repeating: tile, count: kind == .openKong ? 4 : 3)
            options += meldChoices(kind, faces, available, nil, claiming: tile)
        }
        if wildcard == nil && canChow && tile < 27 {
            let suit = tile / 9 * 9
            for start in max(suit, tile - 2)...min(suit + 6, tile) {
                options += meldChoices(.chow, Array(start...start + 2), available, nil, claiming: tile)
            }
        }
        return options
    }

    func drawOptions(last: Bool, wildcard: Tile? = nil) -> [Choice] {
        var options: [Choice] = canWin(wildcard: wildcard) ? [.win] : []
        guard !last else { return options }
        let available = HandEvaluator.counts(hand)
        for tile in Set(hand).sorted() {
            options += meldChoices(.hiddenKong, Array(repeating: tile, count: 4), available, wildcard)
            for pong in melds where pong.kind == .pong && (pong.faces[0] == tile || tile == wildcard) {
                let faces = pong.faces + [pong.faces[0]]
                let tiles = pong.tiles + [tile]
                options.append(.meld(Meld(kind: .addedKong, tiles: tiles, called: tile,
                    represented: faces == tiles ? nil : faces)))
            }
        }
        return options
    }

    private func meldChoices(
        _ kind: Meld.Kind, _ faces: [Tile], _ counts: [Int], _ wildcard: Tile?, claiming discard: Tile? = nil
    ) -> [Choice] {
        var options: [Choice] = []
        var available = counts
        var tiles: [Tile] = []
        func fill() {
            let i = tiles.count
            if i == faces.count {
                if let discard, !tiles.contains(discard) { return }
                options.append(.meld(Meld(kind: kind, tiles: tiles, called: discard ?? faces[0],
                    represented: tiles == faces ? nil : faces)))
                return
            }
            let face = faces[i]
            // For repeated faces, use naturals before wildcards to avoid permutations.
            if available[face] > 0 && (i == 0 || face != faces[i - 1] || tiles[i - 1] == face) {
                tiles.append(face)
                available[face] -= 1
                fill()
                available[face] += 1
                tiles.removeLast()
            }
            if let wildcard, wildcard != face, available[wildcard] > 0 {
                tiles.append(wildcard)
                available[wildcard] -= 1
                fill()
                available[wildcard] += 1
                tiles.removeLast()
            }
        }
        fill()
        return options
    }

    mutating func expose(_ meld: Meld) {
        if meld.kind == .addedKong {
            let index = melds.firstIndex {
                $0.kind == .pong && $0.faces[0] == meld.faces[0] && meld.tiles.starts(with: $0.tiles)
            }!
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
    enum Mode: CaseIterable {
        case standard, pingdingLaizi

        var name: String { self == .standard ? "标准规则" : "平定癞子模式" }
    }

    enum Phase: String, Codable { case discard, response, finished }
    var players: [Player]
    var wall: [Tile]
    var wildcard: Tile?
    var mode: Mode { wildcard == nil ? .standard : .pingdingLaizi }
    // Saves from before the difficulty selector used the beginner policy.
    private var savedDifficulty: Difficulty?
    var difficulty: Difficulty { savedDifficulty ?? .beginner }
    var pendingDifficulty: Difficulty?
    var nextDifficulty: Difficulty { pendingDifficulty ?? difficulty }
    var round: Int
    var dealer: Int
    var turn: Int
    var phase: Phase = .discard
    var hasDrawn = false
    var choices: [Choice] = []
    var botBid: Bid?
    var result: Result?

    init(
        dealer: Int = 0, round: Int = 1, scores: [Int] = [136500, 126300, 58300, 78900],
        mode: Mode = .standard, difficulty: Difficulty = .intermediate,
        using random: some RandomNumberGenerator = SystemRandomNumberGenerator()
    ) {
        savedDifficulty = difficulty
        players = scores.map { Player(score: $0) }
        self.round = round
        self.dealer = dealer
        turn = dealer
        var random = random
        wall = Tiles.wall.shuffled(using: &random)
        for _ in 0..<13 {
            for seat in 0..<4 { deal(to: seat) }
        }
        for seat in players.indices { players[seat].hand.sort() }
        if mode == .pingdingLaizi {
            // Reveal one physical, non-flower tile after dealing, before the dealer's first draw.
            let index = wall.indices.filter { wall[$0] < 34 }.randomElement(using: &random)!
            wildcard = wall.remove(at: index)
        }
        _ = draw(for: dealer)
    }

    init(restoring data: Data) throws {
        self = try JSONDecoder().decode(Game.self, from: data)
        // Older saves can contain pending chows or wildcard bids for either side.
        if mode == .pingdingLaizi, phase == .response, let tile = players[turn].river.last?.tile {
            collectClaims(for: tile)
        }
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
            HandEvaluator.distance(player.hand, open: player.melds.count, wildcard: wildcard) == 0
        else { return [] }

        let unseen = unseenCounts(for: 0)
        let own = HandEvaluator.counts(player.hand + player.melds.flatMap(\.tiles))
        return unseen.indices.compactMap { tile in
            let copies = tile == wildcard ? 3 : 4
            guard own[tile] < copies, player.canWin(adding: tile, wildcard: wildcard) else { return nil }
            return TileWait(tile: tile, remaining: unseen[tile])
        }
    }

    // Moving a tile from hand to river, or from river to meld, never reveals a second copy.
    func unseenCounts(for seat: Int) -> [Int] {
        var counts = Array(repeating: 4, count: 34)
        if let wildcard { counts[wildcard] -= 1 }
        for tile in players[seat].hand { counts[tile] -= 1 }
        for (index, player) in players.enumerated() {
            for meld in player.melds {
                if index != seat && meld.kind == .hiddenKong && wildcard != nil {
                    // The two face-down tiles might be substitutions.
                    counts[meld.tiles[1]] -= 1
                    counts[meld.tiles[3]] -= 1
                } else {
                    for tile in meld.tiles { counts[tile] -= 1 }
                }
            }
            for discard in player.river where !discard.taken { counts[discard.tile] -= 1 }
        }
        return counts.map { max(0, $0) }
    }

    func redeal(mode: Mode, difficulty: Difficulty? = nil) -> Game {
        Game(round: round, scores: players.map(\.score), mode: mode, difficulty: difficulty ?? nextDifficulty)
    }

    func nextHand() -> Game {
        let stays = result?.winner == nil || result?.winner == dealer
        let next = stays ? dealer : (dealer + 1) % 4
        let wind = !stays && next == 0 ? (round + 1) % 4 : round
        return Game(dealer: next, round: wind, scores: players.map(\.score), mode: mode, difficulty: nextDifficulty)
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
        choices = players[seat].drawOptions(last: wall.isEmpty, wildcard: wildcard)
        return .drew(seat)
    }

    mutating func discard(_ index: Int) -> Event {
        precondition(phase == .discard)
        let fromDraw = hasDrawn && index == players[turn].hand.count - 1
        let tile = players[turn].hand.remove(at: index)
        players[turn].hand.sort()
        players[turn].river.append(Discard(tile: tile, fromDraw: fromDraw))
        hasDrawn = false
        phase = .response
        collectClaims(for: tile)
        return .discarded(turn, tile)
    }

    private mutating func collectClaims(for tile: Tile) {
        choices = []
        botBid = nil
        for offset in 1...3 {
            let seat = (turn + offset) % 4
            let options = players[seat].claims(for: tile, canChow: offset == 1, last: wall.isEmpty, wildcard: wildcard)
            if seat == 0 {
                choices = options
            } else if !options.isEmpty, let choice = opponent(at: seat).preferredChoice(options) {
                let bid = Bid(seat: seat, choice: choice)
                if botBid == nil || bid.beats(botBid!, from: turn) { botBid = bid }
            }
        }
        if let botBid {
            let source = turn
            choices.removeAll { !Bid(seat: 0, choice: $0).beats(botBid, from: source) }
        }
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
        let bot = opponent(at: turn)
        if let choice = bot.preferredChoice(choices) {
            return apply(Bid(seat: turn, choice: choice))
        }
        return discard(bot.bestDiscard())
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
