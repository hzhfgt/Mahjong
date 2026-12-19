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

    func testWildcardDealAndSave() throws {
        let standard = Game()
        let oldSave = try JSONEncoder().encode(standard)
        XCTAssertEqual(try JSONDecoder().decode(Game.self, from: oldSave).mode, .standard)
        XCTAssertNil(standard.wildcard)
        var game = Game(mode: .pingdingLaizi)
        for _ in 0..<50 {
            let wildcard = try XCTUnwrap(game.wildcard)
            XCTAssertTrue((0..<34).contains(wildcard))
            let inPlay = game.wall + game.players.flatMap { $0.hand + $0.flowers }
            XCTAssertEqual(inPlay.filter { $0 == wildcard }.count, 3)
            XCTAssertEqual((inPlay + [wildcard]).sorted(), Tiles.wall.sorted())
            XCTAssertEqual(game.players.map(\.hand.count), [14, 13, 13, 13])
            let restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
            XCTAssertEqual(restored.wildcard, wildcard)
            XCTAssertEqual(restored.wall, game.wall)
            XCTAssertEqual(restored.choices, game.choices)
            game = restored.nextHand()
        }
    }

    func testWildcardWins() {
        let hands = [
            [0, 1, 33, 12, 12, 12, 23, 24, 25, 30, 30, 30, 32, 32],
            [0, 2, 33, 12, 12, 33, 23, 24, 25, 30, 30, 30, 32, 33],
            [0, 0, 0, 0, 6, 6, 9, 9, 12, 12, 27, 29, 33, 33],
            [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 31, 33, 33],
            [27, 27, 27, 27, 28, 28, 28, 28, 0, 1, 2, 33, 33, 33],
        ]
        for hand in hands {
            let player = Player(score: 0, hand: hand)
            XCTAssertFalse(player.canWin())
            XCTAssertTrue(player.canWin(wildcard: 33))
            XCTAssertTrue(player.drawOptions(last: true, wildcard: 33).contains(.win))
        }
        let player = Player(score: 0, hand: [0, 3, 33, 9, 10, 11, 18, 19, 20, 28, 28, 28, 30, 30])
        XCTAssertFalse(player.canWin(wildcard: 33))
    }

    func testWildcardWaitsAndClaimedWin() {
        var game = Game()
        game.wildcard = 33
        game.players[0].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 4, 5, 7]
        game.players[1].river = [Discard(tile: 33)]
        XCTAssertEqual(game.readyDiscards[7], [
            TileWait(tile: 3, remaining: 4), TileWait(tile: 6, remaining: 4), TileWait(tile: 33, remaining: 2),
        ])
        game.players[0].hand[13] = 33
        XCTAssertEqual(game.readyDiscards[33]?.last, TileWait(tile: 33, remaining: 1))
        game.players[0].hand.removeLast()
        game.turn = 3
        game.players[3].hand = [33]
        _ = game.discard(0)
        XCTAssertTrue(game.choices.contains(.win))
        _ = game.choose(.win)
        XCTAssertEqual(game.result?.winner, 0)
        XCTAssertEqual(game.result?.from, 3)
        XCTAssertTrue(game.players[0].canWin(wildcard: 33))
    }

    func testPingdingOnlyClaimsNaturalPongsAndOpenKongs() {
        let player = Player(score: 0, hand: [0, 1, 7, 9, 9, 27, 27, 27, 33, 33])
        func claims(_ tile: Tile) -> [Choice] {
            player.claims(for: tile, canChow: true, last: false, wildcard: 33)
        }
        XCTAssertTrue(claims(2).isEmpty, "No chow even with both neighbours in hand")
        XCTAssertTrue(claims(7).isEmpty, "One matching tile and wildcards cannot make a pong")
        XCTAssertTrue(claims(33).isEmpty, "Even three actual wildcards cannot form a pong")
        XCTAssertEqual(claims(9), [.meld(Meld(kind: .pong, tiles: [9, 9, 9], called: 9))])
        XCTAssertEqual(claims(27), [
            .meld(Meld(kind: .openKong, tiles: [27, 27, 27, 27], called: 27)),
            .meld(Meld(kind: .pong, tiles: [27, 27, 27], called: 27)),
        ])
        XCTAssertTrue(player.claims(for: 27, canChow: true, last: true, wildcard: 33).isEmpty)
    }

    func testOnlyNaturalDrawKongs() {
        let pong = Meld(kind: .pong, tiles: [27, 27, 27], called: 27)
        for n in 1...3 {
            var player = Player(score: 0, hand: [1, 1, 1, 2, 2, 3] + Array(repeating: 33, count: n), melds: [pong])
            XCTAssertTrue(player.drawOptions(last: false, wildcard: 33).isEmpty)
            player.hand += [1, 27]
            XCTAssertEqual(player.drawOptions(last: false, wildcard: 33).filter { $0 != .win }, [
                .meld(Meld(kind: .hiddenKong, tiles: [1, 1, 1, 1], called: 1)),
                .meld(Meld(kind: .addedKong, tiles: [27, 27, 27, 27], called: 27)),
            ])
        }
    }

    func testKongPassAndImplicitPassPersistButCanBeReopened() throws {
        for explicit in [true, false] {
            var game = Game()
            game.players[0] = Player(score: 0, hand: [1, 1, 1, 1, 2, 2, 2, 27, 29, 31],
                melds: [Meld(kind: .pong, tiles: [27, 27, 27], called: 27)])
            game.wall = [7, 2, 3, 4, 5]
            _ = game.draw(for: 0)
            let old = game.choices
            XCTAssertEqual(old.map(\.label), ["暗杠", "补杠"])
            if explicit { _ = game.choose(nil) }
            _ = game.discard(10)
            XCTAssertTrue(game.manualKongs.isEmpty)
            game = try Game(restoring: JSONEncoder().encode(game))
            _ = game.draw(for: 0)
            XCTAssertEqual(game.choices, [.meld(Meld(kind: .hiddenKong, tiles: [2, 2, 2, 2], called: 2))])
            XCTAssertEqual(game.manualKongs, old)
            game = try Game(restoring: JSONEncoder().encode(game))
            XCTAssertEqual(game.manualKongs, old)
            _ = game.choose(old[1])
            XCTAssertEqual(game.players[0].melds.first?.kind, .addedKong)
            XCTAssertEqual(game.manualKongs, [old[0]])
            _ = game.discard(0)
            _ = game.draw(for: 0)
            XCTAssertEqual(game.manualKongs, [.meld(Meld(kind: .hiddenKong, tiles: [2, 2, 2, 2], called: 2))])
        }
    }

    func testPongWithWildcardOnlyPromptsOnNaturalFourth() {
        var game = Game()
        game.wildcard = 33
        game.players[0] = Player(score: 0, hand: [0, 1, 5, 7, 9, 11, 13, 15, 19, 33],
            melds: [Meld(kind: .pong, tiles: [27, 27, 27], called: 27)])
        game.wall = [20, 22, 27, 30, 31]
        for _ in 0..<2 {
            _ = game.draw(for: 0)
            XCTAssertTrue(game.choices.isEmpty)
            _ = game.discard(10)
        }
        _ = game.draw(for: 0)
        XCTAssertEqual(game.choices.map(\.label), ["补杠"])
        _ = game.choose(game.choices.first)
        XCTAssertTrue(game.players[0].hand.contains(33))
        XCTAssertEqual(game.players[0].melds.first?.tiles, [27, 27, 27, 27])
    }

    func testKongPaymentsAndVisibleCounts() {
        var game = Game()
        game.wildcard = 33
        let kong = Meld(kind: .hiddenKong, tiles: [27, 27, 27, 27], called: 27)
        game.players[0] = Player(score: 0, hand: [0, 1, 2, 9, 10, 11, 18, 19, 20, 31, 33],
            melds: [kong], flowers: [34])
        game.players[1].hand = []
        XCTAssertEqual(game.unseenCounts(for: 1)[27], 0)
        let layout = WinningLayout(player: game.players[0], wildcard: 33)
        XCTAssertEqual(layout.groups.map(\.count), [4, 3, 3, 3, 2])
        XCTAssertEqual(layout.groups.last?.map(\.face), [31, 31])
        game.choices = [.win]
        _ = game.choose(.win)
        XCTAssertEqual(game.result?.changes, [900, -300, -300, -300])
    }

    func testExhaustedWaitAndSevenPairsPongWarning() {
        var game = Game()
        game.wildcard = 33
        game.players[0].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 27, 31, 30]
        game.players[1].melds = [Meld(kind: .pong, tiles: [31, 31, 31], called: 31)]
        game.players[2].river = [33, 33, 33].map { Discard(tile: $0) }
        XCTAssertNil(game.readyDiscards[30])
        game.players[0].hand = [0, 0, 8, 8, 9, 9, 17, 17, 18, 18, 27, 31, 33]
        game.players[1] = Player(score: 0, hand: [0])
        game.players[2] = Player(score: 0)
        game.players[3] = Player(score: 0)
        game.turn = 1
        _ = game.discard(0)
        let pong = Choice.meld(Meld(kind: .pong, tiles: [0, 0, 0], called: 0))
        XCTAssertTrue(game.breaksReady(pong))
        XCTAssertEqual(game.phase, .response)
    }

    func testWinningGroupsUsePhysicalWildcards() {
        let samples = [
            ("四组一对", [7, 8, 33, 12, 12, 12, 23, 24, 25, 30, 30, 30, 32, 32]),
            ("七对", [0, 0, 0, 0, 6, 6, 9, 9, 12, 12, 27, 29, 33, 33]),
            ("十三幺", [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 31, 33, 33]),
        ]
        for (name, hand) in samples {
            let layout = WinningLayout(player: Player(score: 0, hand: hand), wildcard: 33)
            XCTAssertEqual(layout.name, name)
            XCTAssertEqual(layout.groups.flatMap { $0.map(\.tile) }.sorted(), hand.sorted())
            let faces = layout.groups.flatMap { $0.map(\.face) }
            XCTAssertTrue(Player(score: 0, hand: faces).canWin())
        }
    }

    func testDiscardedWildcardAndVisibleCounts() {
        var game = Game()
        game.wildcard = 33
        game.players[0].hand = [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 4, 5]
        game.players[1] = Player(score: 0, hand: [3, 3, 9, 10, 11, 18, 19, 20, 27, 27, 28, 30, 31])
        game.players[2].hand = []
        game.players[3].hand = [33]
        game.turn = 3
        _ = game.discard(0)
        XCTAssertEqual(game.choices, [.win])
        XCTAssertNil(game.botBid)
        XCTAssertEqual(game.winningTiles(), [
            TileWait(tile: 3, remaining: 4), TileWait(tile: 6, remaining: 4), TileWait(tile: 33, remaining: 2),
        ])
        _ = game.choose(nil)
        XCTAssertTrue(game.players[1].melds.isEmpty)
        XCTAssertEqual(game.players[3].river.last?.taken, false)
        XCTAssertEqual(game.turn, 0)
    }

    func testRestoringPingdingRechecksPendingClaims() throws {
        var game = Game()
        game.wildcard = 33
        game.players[0].hand = [1, 1, 1, 33]
        game.choices = [.meld(Meld(kind: .hiddenKong, tiles: [1, 1, 1, 33], called: 1, represented: [1, 1, 1, 1]))]
        XCTAssertTrue(try Game(restoring: JSONEncoder().encode(game)).choices.isEmpty)
        game.turn = 3
        game.phase = .response
        game.players[3].river = [Discard(tile: 2)]
        game.players[0].hand = [0, 1, 2, 2]
        game.players[1].hand = [2, 33]
        game.players[2].hand = []
        game.choices = [.meld(Meld(kind: .chow, tiles: [0, 1, 2], called: 2))]
        game.botBid = Bid(seat: 1, choice: .meld(Meld(kind: .pong, tiles: [2, 2, 33], called: 2,
            represented: [2, 2, 2])))
        let restored = try Game(restoring: JSONEncoder().encode(game))
        XCTAssertNil(restored.botBid)
        XCTAssertEqual(restored.choices, [.meld(Meld(kind: .pong, tiles: [2, 2, 2], called: 2))])
    }

    func testCompleteRandomHandsAndRestoration() throws {
        for mode in Game.Mode.allCases { try playHands(mode: mode) }
    }

    private func playHands(mode: Game.Mode) throws {
        var game = Game(mode: mode)
        let initial = game.players[0].hand
        for hand in 0..<40 {
            var steps = 0
            while game.phase != .finished && steps < 400 {
                steps += 1
                if steps % 13 == 0 {
                    let data = try JSONEncoder().encode(game)
                    game = try Game(restoring: data)
                }
                if game.needsInput {
                    if let first = game.choices.first {
                        _ = game.choose(first)
                    } else {
                        _ = game.discard(game.opponent(at: 0).bestDiscard())
                    }
                } else {
                    _ = game.advance()
                }
                var tiles = game.wall
                XCTAssertEqual(game.mode, mode)
                if let wildcard = game.wildcard { tiles.append(wildcard) }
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
            if let wildcard = game.wildcard {
                for meld in game.players.flatMap(\.melds) {
                    XCTAssertNotEqual(meld.kind, .chow)
                    XCTAssertFalse(meld.tiles.contains(wildcard))
                }
            }
            if let winner = game.result?.winner {
                let player = game.players[winner]
                XCTAssertTrue(player.canWin(wildcard: game.wildcard))
                let groups = WinningLayout(player: player, wildcard: game.wildcard).groups
                XCTAssertEqual(groups.flatMap { $0.map(\.tile) }.sorted(),
                    (player.hand + player.melds.flatMap(\.tiles)).sorted())
                XCTAssertNotEqual(WinningLayout(player: player, wildcard: game.wildcard).name, "胡牌")
            }
            XCTAssertEqual(game.result?.changes.reduce(0, +), 0)
            game.pendingDifficulty = Difficulty.allCases[hand % Difficulty.allCases.count]
            game = game.nextHand()
            XCTAssertNotEqual(game.players[0].hand, initial)
        }
    }
}
