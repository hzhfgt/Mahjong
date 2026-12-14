import Foundation
import JavaScriptCore

// m1...9, s1...9, p1...9, East/South/West/North, red/green/white, eight flowers.
typealias Tile = Int

enum Tiles {
    static let wall = Array(repeating: Array(0..<34), count: 4).flatMap { $0 } + Array(34..<42)
    static let winds = ["东", "南", "西", "北"]

    static func name(_ tile: Tile) -> String {
        if tile >= 27 { return (winds + ["中", "发", "白"])[tile - 27] }
        return String(Array("一二三四五六七八九")[tile % 9]) + ["万", "条", "筒"][tile / 9]
    }
}

enum HandEvaluator {
    // Only the hand solver of @kobalab/majiang-core 1.4.1 runs here, entirely offline.
    private static let evaluate: JSValue = {
        #if SWIFT_PACKAGE
            let bundle = Bundle.module
        #else
            let bundle = Bundle.main
        #endif
        let url = bundle.url(forResource: "xiangting.js", withExtension: "txt")!
        let context = JSContext()!
        context.evaluateScript("var module = {};")
        context.evaluateScript(try! String(contentsOf: url, encoding: .utf8))
        return context.evaluateScript(
            """
            (function(tiles, open) {
                const hand = { _bingpai: {}, _fulou: Array(open) };
                for (const s of "mspz") hand._bingpai[s] = Array(s === "z" ? 8 : 10).fill(0);
                for (const t of tiles) hand._bingpai["mspz"[Math.floor(t/9)]][t%9 + 1]++;
                return module.exports.xiangting(hand);
            })
            """)!
    }()

    // -1: won, 0: ready, positive: distance from a ready hand.
    static func distance(_ hand: [Tile], open: Int) -> Int {
        let value = Int(evaluate.call(withArguments: [hand, open]).toInt32())
        guard open == 0 else { return value }
        // In this variant four identical tiles can supply two of the seven pairs.
        let pairs = hand.count - Set(hand).count
        if pairs < 2 { return value }
        return min(value, 6 - counts(hand).reduce(0) { $0 + $1 / 2 })
    }

    static func counts(_ hand: [Tile]) -> [Int] {
        var counts = Array(repeating: 0, count: 34)
        for tile in hand { counts[tile] += 1 }
        return counts
    }
}
