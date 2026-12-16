import XCTest

@testable import MahjongCore

final class OpponentTests: XCTestCase {
    func testDifficultyPersistsOnlyAtHandBoundaries() throws {
        XCTAssertEqual(Game().difficulty, .intermediate)
        var game = Game(mode: .pingdingLaizi, difficulty: .expert)
        game.pendingDifficulty = .beginner
        let data = try JSONEncoder().encode(game)
        let restored = try JSONDecoder().decode(Game.self, from: data)
        XCTAssertEqual(restored.difficulty, .expert)
        XCTAssertEqual(restored.nextHand().difficulty, .beginner)
        XCTAssertEqual(restored.redeal(mode: game.mode).difficulty, .beginner)
        XCTAssertNil(restored.nextHand().pendingDifficulty)
        XCTAssertEqual(restored.redeal(mode: .standard, difficulty: .intermediate).difficulty, .intermediate)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "savedDifficulty")
        legacy.removeValue(forKey: "pendingDifficulty")
        let old = try JSONDecoder().decode(Game.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertEqual(old.difficulty, .beginner)
        XCTAssertEqual(old.players[0].hand, game.players[0].hand)
        XCTAssertEqual(old.wildcard, game.wildcard)
    }

    func testSearchMatchesGameSolver() {
        let search = HandSearch.current
        var rng = DealRandom(seed: 722)
        for i in 0..<400 {
            let open = i % 5
            let wild: Tile? = i % 4 == 0 ? nil : i % 34
            var deck = Tiles.wall.filter { $0 < 34 && $0 != wild }
            deck.shuffle(using: &rng)
            let jokers = min(13 - 3 * open, i % 4)
            let cards = Array(deck.prefix(13 - 3 * open - jokers)) + Array(repeating: i % 34, count: jokers)
            let hand = HandSearch.Hand(cards, wildcard: wild)
            let distance = HandEvaluator.distance(cards, open: open, wildcard: wild)
            XCTAssertEqual(search.distance(hand), distance, "\(cards) wild=\(String(describing: wild))")
            let counts = HandEvaluator.counts(cards)
            let unseen = counts.indices.map { ($0 == wild ? 3 : 4) - counts[$0] }
            let expected = unseen.indices.filter {
                unseen[$0] > 0 && HandEvaluator.distance(cards + [$0], open: open, wildcard: wild) < distance
            }
            XCTAssertEqual(search.improvingDraws(hand, distance: distance, wildcard: wild, unseen: unseen),
                expected, "\(cards) wild=\(String(describing: wild))")
        }
    }

    func testEveryLevelTakesWins() {
        for level in Difficulty.allCases {
            let game = Game(difficulty: level)
            for seat in 1...3 {
                let bot = game.opponent(at: seat)
                XCTAssertEqual(bot.level, level)
                XCTAssertEqual(bot.preferredChoice([.win]), .win)
            }
        }
    }

    func testLiveWaitBeatsExhaustedWait() {
        var game = Game()
        game.players[2].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 27, 30, 33]
        game.players[1].river = [Discard(tile: 33, taken: true)]
        game.players[3].melds = [Meld(kind: .pong, tiles: [33, 33, 33], called: 33)]
        XCTAssertEqual(game.unseenCounts(for: 2)[33], 0)
        for level in Difficulty.allCases {
            let bot = game.opponent(at: 2, level: level)
            XCTAssertEqual(bot.player.hand[bot.bestDiscard()], level == .beginner ? 30 : 33)
        }
    }

    func testOpponentCannotPeek() {
        var game = Game(mode: .pingdingLaizi, difficulty: .expert, using: DealRandom(seed: 84))
        let before = game.opponent(at: 0)
        for seat in 1...3 { game.players[seat].hand = Array(repeating: 0, count: 13) }
        game.wall.reverse()
        let after = game.opponent(at: 0)
        XCTAssertEqual(before.unseen, after.unseen)
        XCTAssertEqual(before.danger, after.danger)
        XCTAssertEqual(before.bestDiscard(), after.bestDiscard())
    }

    func testExpertReconsidersEqualWaitsUnderPressure() {
        var game = Game(difficulty: .expert)
        game.players[2].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 27, 30, 33]
        func discard(_ level: Difficulty) -> Tile {
            let bot = game.opponent(at: 2, level: level)
            return bot.player.hand[bot.bestDiscard()]
        }
        XCTAssertEqual(discard(.expert), 30)
        game.players[1].river = [30, 8, 16, 24, 4, 3, 6, 10, 12, 23, 11, 33].map {
            Discard(tile: $0, fromDraw: true)
        }
        XCTAssertEqual(discard(.intermediate), 30)
        XCTAssertEqual(discard(.expert), 33)
    }

    func testDifferentStylesRespondToSamePong() {
        var game = Game(difficulty: .beginner)
        let hand = [0, 0, 3, 5, 10, 12, 19, 21, 27, 27, 29, 31, 33]
        for seat in 1...3 { game.players[seat].hand = hand }
        let options = game.players[1].claims(for: 0, canChow: false, last: false)
        XCTAssertEqual(options.first?.label, "碰")
        XCTAssertEqual(game.opponent(at: 1).preferredChoice(options), options.first)
        XCTAssertNil(game.opponent(at: 3).preferredChoice(options))
        XCTAssertEqual(game.opponent(at: 2).style, .technical)
    }

    func testOnlyExposedWildcardCopiesAreCounted() {
        var game = Game()
        game.wildcard = 33
        game.players[0].hand = []
        game.players[1].melds = [Meld(kind: .hiddenKong, tiles: [4, 4, 33, 33], called: 4,
            represented: [4, 4, 4, 4])]
        let unseen = game.unseenCounts(for: 0)
        XCTAssertEqual(unseen[4], 3)
        XCTAssertEqual(unseen[33], 2)
        game.players[1].melds[0].tiles[2] = 4
        XCTAssertEqual(game.unseenCounts(for: 0), unseen)
    }
}
