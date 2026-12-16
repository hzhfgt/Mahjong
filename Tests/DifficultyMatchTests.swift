import XCTest

@testable import MahjongCore

struct DealRandom: RandomNumberGenerator {
    var seed: UInt64

    // SplitMix64: replay the same shuffled wall and wildcard at each level.
    mutating func next() -> UInt64 {
        seed &+= 0x9e3779b97f4a7c15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

final class DifficultyMatchTests: XCTestCase {
    private struct Outcome {
        var score = 0
        var win = 0
        var selfDraw = 0
        var dealtIn = 0
        var firstReady = [Int]()
        var moves = 0
        var nanos: UInt64 = 0
    }

    // Keep the human seat's policy fixed. Only the three opponents change level.
    private func play(_ game: inout Game, stats: inout Outcome) {
        var ready = Set<Int>()
        let start = DispatchTime.now().uptimeNanoseconds
        while game.phase != .finished {
            let event: Event?
            if game.needsInput {
                let bot = game.opponent(at: 0, level: .intermediate)
                if let choice = bot.preferredChoice(game.choices) {
                    event = game.choose(choice)
                } else if game.phase == .discard {
                    event = game.discard(bot.bestDiscard())
                } else {
                    event = game.choose(nil)
                }
            } else {
                event = game.advance()
            }
            if case .discarded(let seat, _) = event {
                stats.moves += 1
                let player = game.players[seat]
                if seat != 0 && !ready.contains(seat) &&
                    HandSearch.current.distance(.init(player.hand, wildcard: game.wildcard)) == 0 {
                    ready.insert(seat)
                    stats.firstReady.append(player.river.count)
                }
            }
        }
        stats.nanos += DispatchTime.now().uptimeNanoseconds - start
        let result = game.result!
        stats.score += result.changes[0]
        if result.winner == 0 {
            stats.win += 1
            if result.from == nil { stats.selfDraw += 1 }
        }
        if result.from == 0 { stats.dealtIn += 1 }
    }

    private func rotations(of deal: Game) -> Outcome {
        var stats = Outcome()
        for offset in 0..<4 {
            var game = deal
            game.players = (0..<4).map { deal.players[($0 + offset) % 4] }
            game.dealer = (deal.dealer + 4 - offset) % 4
            game.turn = game.dealer
            play(&game, stats: &stats)
        }
        return stats
    }

    func testMatchedDeals() throws {
        let env = ProcessInfo.processInfo.environment
        guard let count = Int(env["MAHJONG_DEALS"] ?? ""), count > 1 else {
            throw XCTSkip("Set MAHJONG_DEALS to run the paired difficulty benchmark")
        }
        let seed = UInt64(env["MAHJONG_SEED"] ?? "") ?? 0
        let workers = min(count, 8, ProcessInfo.processInfo.activeProcessorCount)
        let levels = Difficulty.allCases
        let lock = NSLock()
        for mode in Game.Mode.allCases {
            var deals = [[Outcome]]()
            DispatchQueue.concurrentPerform(iterations: workers) { worker in
                var batch = [[Outcome]]()
                for i in stride(from: worker, to: count, by: workers) {
                    batch.append(autoreleasepool {
                        levels.map { level in
                            let game = Game(dealer: i % 4, mode: mode, difficulty: level,
                                using: DealRandom(seed: seed &+ UInt64(i)))
                            return rotations(of: game)
                        }
                    })
                }
                lock.withLock { deals += batch }
            }
            print("\(mode.name), \(count) paired deals x 4 rotations, seed \(seed), fixed intermediate seat 0")
            let n = Double(count)
            let hands = n * 4
            for (index, level) in levels.enumerated() {
                let results = deals.map { $0[index] }
                func average(_ key: KeyPath<Outcome, Int>) -> Double {
                    Double(results.reduce(0) { $0 + $1[keyPath: key] }) / hands
                }
                let ready = results.flatMap(\.firstReady)
                let time = Double(results.reduce(0) { $0 + $1.nanos }) / hands / average(\.moves) / 1e6
                print(level.name, String(format: "win %.2f%% self-draw %.2f%% deal-in %.2f%% score %+.2f | opponents ready %.2f%% at %.2f | %.3f ms/move",
                    100 * average(\.win), 100 * average(\.selfDraw), 100 * average(\.dealtIn), average(\.score),
                    Double(ready.count) / (3 * hands) * 100, Double(ready.reduce(0, +)) / Double(max(1, ready.count)), time))
                guard index > 0 else { continue }
                for key in [\Outcome.win, \.score] {
                    // Rotations are correlated. Use one paired difference per independent deal.
                    let deltas = deals.map { Double($0[index - 1][keyPath: key] - $0[index][keyPath: key]) / 4 }
                    let mean = deltas.reduce(0, +) / n
                    let variance = deltas.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / (n - 1)
                    let margin = 1.96 * sqrt(variance / n)
                    print(key == \.win ? "win" : "score", String(format: "drop %.4f (95%% CI %.4f to %.4f)",
                        mean, mean - margin, mean + margin))
                    if env["MAHJONG_VERIFY"] == "1" { XCTAssertGreaterThan(mean - margin, 0) }
                }
            }
        }
    }
}
