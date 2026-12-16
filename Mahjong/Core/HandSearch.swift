import Foundation

// The search evaluates many hands differing by one tile. Cache the vendor
// solver's per-suit alternatives rather than crossing into JS for every draw.
final class HandSearch {
    static var current: HandSearch {
        let storage = Thread.current.threadDictionary
        let key = "Mahjong.HandSearch"
        if let search = storage[key] as? HandSearch { return search }
        let search = HandSearch()
        storage[key] = search
        return search
    }

    private struct Groups: Equatable {
        var complete = 0
        var partial = 0
        var single = 0
        var head = 0

        static func + (lhs: Self, rhs: Self) -> Self {
            Groups(complete: lhs.complete + rhs.complete, partial: lhs.partial + rhs.partial,
                single: lhs.single + rhs.single, head: lhs.head + rhs.head)
        }
    }

    private struct Suit {
        var options: [Groups] = []
        var pairs = 0
        var orphans = 0
        var orphanPair = false
    }

    private var cache = [Int: Suit]()

    private func suit(_ code: Int, honors: Bool, hasWild: Bool) -> Suit {
        let key = code | (honors ? (hasWild ? 2 : 1) << 27 : 0)
        if let cached = cache[key] { return cached }
        var suit = Suit()
        var ranks = [0] + (0..<(honors ? 7 : 9)).map { code >> ($0 * 3) & 7 }
        for index in 1..<ranks.count where ranks[index] > 0 {
            suit.pairs += ranks[index] / 2
            if honors || index == 1 || index == 9 {
                suit.orphans += 1
                if ranks[index] >= 2 { suit.orphanPair = true }
            }
        }
        // Option zero leaves the head to another suit. Other options reserve a pair.
        for index in ranks.indices where index == 0 || ranks[index] >= 2 {
            let head = index == 0 ? 0 : 1
            ranks[index] -= 2 * head
            if honors {
                var groups = Groups(head: head)
                for count in ranks {
                    if count >= 3 { groups.complete += 1 }
                    if count == 2 { groups.partial += 1 }
                    if count == 1 || (count == 4 && hasWild) { groups.single += 1 }
                }
                if !suit.options.contains(groups) { suit.options.append(groups) }
            } else {
                for parts in HandEvaluator.suitGroups(ranks) {
                    let groups = Groups(complete: parts[0], partial: parts[1], single: parts[2], head: head)
                    if !suit.options.contains(groups) { suit.options.append(groups) }
                }
            }
            ranks[index] += 2 * head
        }
        if cache.count >= 32_768 { cache.removeAll(keepingCapacity: true) }
        cache[key] = suit
        return suit
    }

    // Same group caps as xiangting.js's _xiangting: a complete set contributes
    // three tiles, a partial set two, and a leftover single at most one.
    private func distance(_ codes: SIMD4<Int>, open: Int, wilds: Int, size: Int) -> Int {
        let m = suit(codes[0], honors: false, hasWild: false)
        let s = suit(codes[1], honors: false, hasWild: false)
        let p = suit(codes[2], honors: false, hasWild: false)
        let z = suit(codes[3], honors: true, hasWild: wilds > 0)
        var best = 13
        for a in m.options {
            for b in s.options where a.head + b.head <= 1 {
                let ab = a + b
                for c in p.options where ab.head + c.head <= 1 {
                    let abc = ab + c
                    for d in z.options where abc.head + d.head <= 1 {
                        let g = abc + d
                        let sets = open + g.complete
                        let blocks = sets + g.partial
                        let used = sets + min(4, blocks) + min(5 - g.head, blocks + g.single) + 2 * g.head
                        best = min(best, 13 - used - wilds)
                    }
                }
            }
        }
        guard open == 0 else { return best }
        let pairs = m.pairs + s.pairs + p.pairs + z.pairs
        let orphans = m.orphans + s.orphans + p.orphans + z.orphans
        let head = m.orphanPair || s.orphanPair || p.orphanPair || z.orphanPair
        return min(best, 6 - min(size / 2, pairs + wilds), 13 - orphans - (head ? 1 : 0) - wilds)
    }

    // Three bits per rank, one lane per suit. A simulated draw changes just one lane.
    struct Hand {
        var codes = SIMD4<Int>()
        var wilds = 0
        let open: Int

        init(_ tiles: [Tile], wildcard: Tile?) {
            open = (13 - tiles.count) / 3
            for tile in tiles {
                if tile == wildcard { wilds += 1 }
                else { codes[tile / 9] += 1 << (tile % 9 * 3) }
            }
        }
    }

    func distance(_ hand: Hand) -> Int {
        distance(hand.codes, open: hand.open, wilds: hand.wilds, size: 13)
    }

    func improvingDraws(_ hand: Hand, distance target: Int, wildcard: Tile?, unseen: [Int]) -> [Tile] {
        unseen.indices.filter { tile in
            guard unseen[tile] > 0 else { return false }
            var codes = hand.codes
            var wilds = hand.wilds
            if tile == wildcard { wilds += 1 }
            else { codes[tile / 9] += 1 << (tile % 9 * 3) }
            return distance(codes, open: hand.open, wilds: wilds, size: 14) < target
        }
    }
}
