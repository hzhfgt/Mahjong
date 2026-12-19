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

extension Array where Element == TileWait {
    var total: Int { reduce(0) { $0 + $1.remaining } }
    var isUniversal: Bool { count == 34 }
}

struct Player: Codable {
    static let names = ["小白", "怪叔叔", "阿梅", "阿花"]
    var score: Int
    var hand = [Tile]()
    var melds = [Meld]()
    var river = [Discard]()
    var flowers = [Tile]()
    var kongCount: Int { melds.filter(\.isKong).count }
    var payment: Int { 100 * (1 + flowers.count + kongCount) }

    func canWin(adding tile: Tile? = nil, wildcard: Tile? = nil) -> Bool {
        let cards = hand + (tile.map { [$0] } ?? [])
        return cards.count + melds.count * 3 == 14
            && HandEvaluator.distance(cards, open: melds.count, wildcard: wildcard) == -1
    }

    func claims(for tile: Tile, canChow: Bool, last: Bool, wildcard: Tile? = nil) -> [Choice] {
        var options: [Choice] = canWin(adding: tile, wildcard: wildcard) ? [.win] : []
        // A discarded wildcard can complete a win, but never an exposed meld.
        guard !last, tile != wildcard else { return options }
        let available = HandEvaluator.counts(hand)
        if available[tile] >= 3 {
            options.append(.meld(Meld(kind: .openKong, tiles: Array(repeating: tile, count: 4), called: tile)))
        }
        if available[tile] >= 2 {
            options.append(.meld(Meld(kind: .pong, tiles: Array(repeating: tile, count: 3), called: tile)))
        }
        if wildcard == nil && canChow && tile < 27 {
            let suit = tile / 9 * 9
            for start in max(suit, tile - 2)...min(suit + 6, tile) {
                let run = Array(start...start + 2)
                if run.allSatisfy({ $0 == tile || available[$0] > 0 }) {
                    options.append(.meld(Meld(kind: .chow, tiles: run, called: tile)))
                }
            }
        }
        return options
    }

    func drawOptions(last: Bool, wildcard: Tile? = nil) -> [Choice] {
        var options: [Choice] = canWin(wildcard: wildcard) ? [.win] : []
        guard !last else { return options }
        let counts = HandEvaluator.counts(hand)
        for tile in counts.indices where counts[tile] > 0 && tile != wildcard {
            let four = Array(repeating: tile, count: 4)
            if counts[tile] == 4 {
                options.append(.meld(Meld(kind: .hiddenKong, tiles: four, called: tile)))
            } else if melds.contains(where: { $0.kind == .pong && $0.tiles == [tile, tile, tile] }) {
                options.append(.meld(Meld(kind: .addedKong, tiles: four, called: tile)))
            }
        }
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
    // Human draw kongs dismissed without changing the underlying four tiles.
    private var deferredKongs: [Choice]?
    var manualKongs: [Choice] {
        guard phase == .discard, turn == 0, hasDrawn, !wall.isEmpty else { return [] }
        return deferredKongs ?? []
    }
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
        } else if phase == .discard && hasDrawn {
            // Filter rather than regenerating prompts: a saved pass must stay a pass.
            let legal = players[turn].drawOptions(last: wall.isEmpty, wildcard: wildcard)
            choices.removeAll { !legal.contains($0) }
            if turn == 0 { reconcileKongs(legal) }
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
        let waits: [TileWait] = unseen.indices.compactMap { tile in
            let copies = tile == wildcard ? 3 : 4
            guard own[tile] < copies, player.canWin(adding: tile, wildcard: wildcard) else { return nil }
            return TileWait(tile: tile, remaining: unseen[tile])
        }
        return waits.total > 0 ? waits : []
    }

    func breaksReady(_ choice: Choice) -> Bool {
        guard phase == .response, case .meld(let meld) = choice, !meld.isKong,
              choices.contains(choice), !winningTiles().isEmpty else { return false }
        // A pong or chow is followed by a discard, not a draw. Never inspect the wall.
        var after = self
        _ = after.choose(choice)
        return after.readyDiscards.isEmpty
    }

    // Moving a tile from hand to river, or from river to meld, never reveals a second copy.
    func unseenCounts(for seat: Int) -> [Int] {
        var counts = Array(repeating: 4, count: 34)
        if let wildcard { counts[wildcard] -= 1 }
        for tile in players[seat].hand { counts[tile] -= 1 }
        for (index, player) in players.enumerated() {
            for meld in player.melds {
                if index != seat && meld.kind == .hiddenKong && meld.represented != nil {
                    // Only legacy substituted kongs can conceal different tiles.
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
        if seat == 0 { reconcileKongs(choices) }
        return .drew(seat)
    }

    private mutating func reconcileKongs(_ legal: [Choice]) {
        guard var deferred = deferredKongs else { return }
        deferred.removeAll { $0 == .win || !legal.contains($0) }
        deferredKongs = deferred
        choices.removeAll { deferred.contains($0) }
    }

    private mutating func deferKongs() {
        guard turn == 0, phase == .discard, hasDrawn else { return }
        let pending = choices.filter { $0 != .win }
        if !pending.isEmpty { deferredKongs = manualKongs + pending }
    }

    mutating func discard(_ index: Int) -> Event {
        precondition(phase == .discard)
        deferKongs()
        let fromDraw = hasDrawn && index == players[turn].hand.count - 1
        let tile = players[turn].hand.remove(at: index)
        if turn == 0 {
            deferredKongs?.removeAll {
                if case .meld(let meld) = $0 { return meld.called == tile }
                return false
            }
        }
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
        guard needsInput else { return nil }
        if let choice, !choices.contains(choice) && !manualKongs.contains(choice) { return nil }
        if choice == nil { deferKongs() }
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
            let base = player.payment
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
