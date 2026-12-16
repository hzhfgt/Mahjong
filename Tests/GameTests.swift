import XCTest

@testable import MahjongCore

final class GameTests: XCTestCase {
    func testWinningHands() {
        let wins = [
            [0, 1, 2, 12, 12, 12, 23, 24, 25, 30, 30, 30, 33, 33],
            [0, 0, 1, 1, 5, 5, 10, 10, 23, 23, 29, 29, 33, 33],
            [2, 2, 2, 2, 8, 8, 13, 13, 24, 24, 28, 28, 30, 30],
            [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33, 33],
        ]
        for hand in wins {
            XCTAssertTrue(Player(score: 0, hand: hand).canWin())
        }
        XCTAssertFalse(Player(score: 0, hand: [7, 8, 9, 11, 12, 13, 18, 19, 20, 28, 28, 28, 30, 30]).canWin())
    }

    func testChowChoicesAndPriority() {
        let player = Player(score: 0, hand: [1, 2, 4, 5, 7, 9, 10, 11, 12, 14, 16, 21, 22])
        XCTAssertTrue(player.claims(for: 3, canChow: false, last: false).isEmpty)
        XCTAssertEqual(player.claims(for: 3, canChow: true, last: false).count, 3)
        XCTAssertTrue(player.claims(for: 8, canChow: true, last: false).isEmpty)
        XCTAssertTrue(player.claims(for: 3, canChow: true, last: true).isEmpty)
        let pong = Bid(seat: 0, choice: .meld(Meld(kind: .pong, tiles: [4, 4, 4], called: 4)))
        let chow = Bid(seat: 3, choice: player.claims(for: 3, canChow: true, last: false)[0])
        XCTAssertTrue(pong.beats(chow, from: 2))
        XCTAssertTrue(Bid(seat: 1, choice: .win).beats(pong, from: 2))
        XCTAssertTrue(Bid(seat: 0, choice: .win).beats(Bid(seat: 1, choice: .win), from: 2))
    }

    func testReadyChoicesUseOnlyVisibleCopies() {
        var game = Game()
        game.players[0].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 4, 5, 7]
        game.players[1].river = [Discard(tile: 3, taken: true), Discard(tile: 6)]
        game.players[2].melds = [Meld(kind: .pong, tiles: [3, 3, 3], called: 3)]
        game.players[3].hand = [3, 6, 6]
        let expected = [
            4: [TileWait(tile: 6, remaining: 3)],
            7: [TileWait(tile: 3, remaining: 1), TileWait(tile: 6, remaining: 3)],
        ]
        XCTAssertEqual(game.readyDiscards, expected)
        game.players[3].hand = []
        game.wall = [3, 6, 6, 6]
        XCTAssertEqual(game.readyDiscards, expected)
        _ = game.discard(13)
        XCTAssertTrue(game.readyDiscards.isEmpty)
        XCTAssertEqual(game.winningTiles(), expected[7])
        game.players[3].river.append(Discard(tile: 3))
        XCTAssertEqual(game.winningTiles().first, TileWait(tile: 3, remaining: 0))
    }

    func testWaitsAfterMeldAndSpecialHands() {
        var game = Game()
        game.players[0].melds = [Meld(kind: .hiddenKong, tiles: [31, 31, 31, 31], called: 31)]
        game.players[0].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 33, 33]
        XCTAssertEqual(game.readyDiscards[33], [TileWait(tile: 33, remaining: 2)])
        game.players[0].melds = []
        game.players[0].hand = [2, 2, 2, 2, 8, 8, 13, 13, 24, 24, 28, 28, 30, 31]
        XCTAssertEqual(game.readyDiscards[31], [TileWait(tile: 30, remaining: 3)])
        let orphans = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]
        game.players[0].hand = orphans + [1]
        XCTAssertEqual(game.readyDiscards[1], orphans.map { TileWait(tile: $0, remaining: 3) })
        game.players[0].hand = [0, 0, 0, 0, 9, 10, 11, 18, 19, 20, 27, 27, 27, 31]
        XCTAssertNil(game.readyDiscards[31], "Cannot wait for a fifth copy")
    }

    func testKongsAndRepeatedFlowerReplacements() {
        for (kind, count) in [(Meld.Kind.openKong, 3), (.hiddenKong, 4), (.addedKong, 1)] {
            var game = Game()
            game.wall = [17, 34, 35, 36]
            game.players[0] = Player(score: 0, hand: Array(repeating: 1, count: count))
            if kind == .addedKong {
                game.players[0].melds = [Meld(kind: .pong, tiles: [1, 1, 1], called: 1)]
            }
            if kind == .openKong {
                game.phase = .response
                game.turn = 2
                game.players[2].river = [Discard(tile: 1)]
                game.choices = game.players[0].claims(for: 1, canChow: false, last: false)
            } else {
                game.choices = game.players[0].drawOptions(last: false)
            }
            _ = game.choose(.meld(Meld(kind: kind, tiles: [1, 1, 1, 1], called: 1)))
            XCTAssertEqual(game.players[0].flowers, [36, 35, 34])
            XCTAssertEqual(game.players[0].hand, [17])
            XCTAssertEqual(game.players[0].melds.map(\.kind), [kind])
            XCTAssertTrue(game.wall.isEmpty)
        }
    }

    func testExhaustionOnLastFlower() {
        var game = Game()
        game.wall = [34]
        _ = game.draw(for: 1)
        XCTAssertEqual(game.phase, .finished)
        XCTAssertNil(game.result?.winner)
        XCTAssertEqual(game.result?.changes, [0, 0, 0, 0])
    }

    func testWinPaymentsAndDealerRotation() {
        for selfDraw in [true, false] {
            var game = Game()
            game.dealer = 3
            game.players[0] = Player(score: 0, hand: [0, 1, 2, 4, 5, 6, 7, 7, 7, 12, 13, 14, 30], flowers: [34])
            if selfDraw {
                game.players[0].hand.append(30)
                game.choices = game.players[0].drawOptions(last: false)
            } else {
                game.turn = 1
                game.players[1].hand = [30]
                game.players[2].hand = []
                game.players[3].hand = []
                _ = game.discard(0)
            }
            _ = game.choose(.win)
            XCTAssertEqual(game.result?.changes, selfDraw ? [600, -200, -200, -200] : [200, -200, 0, 0])
            XCTAssertEqual(game.nextHand().dealer, 0)
            XCTAssertEqual(game.nextHand().round, 2)
        }
    }

    func testCompleteRandomHandsAndRestoration() throws {
        var game = Game()
        let initial = game.players[0].hand
        for _ in 0..<40 {
            var steps = 0
            while game.phase != .finished && steps < 400 {
                steps += 1
                if steps % 13 == 0 {
                    let data = try JSONEncoder().encode(game)
                    game = try JSONDecoder().decode(Game.self, from: data)
                }
                if game.needsInput {
                    if let first = game.choices.first {
                        _ = game.choose(first)
                    } else {
                        _ = game.discard(game.players[0].bestDiscard())
                    }
                } else {
                    _ = game.advance()
                }
                var tiles = game.wall
                for (seat, player) in game.players.enumerated() {
                    tiles += player.hand + player.flowers + player.melds.flatMap(\.tiles)
                    tiles += player.river.filter { !$0.taken }.map(\.tile)
                    if game.phase != .finished {
                        let extra = seat == game.turn && game.phase == .discard
                        XCTAssertEqual(player.hand.count + player.melds.count * 3, extra ? 14 : 13)
                    }
                }
                XCTAssertEqual(tiles.sorted(), Tiles.wall.sorted())
            }
            XCTAssertNotNil(game.result)
            XCTAssertEqual(game.result?.changes.reduce(0, +), 0)
            game = game.nextHand()
            XCTAssertNotEqual(game.players[0].hand, initial)
        }
    }
}
