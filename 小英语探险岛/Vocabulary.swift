import Foundation
import SwiftUI

struct WordEntry: Identifiable {
    let index: Int
    let en: String
    let zh: String
    let phonetic: String
    let category: String
    let example: String
    let tip: String
    let zhAccept: String
    var id: Int { index }

    var zhDisplay: String {
        zh.split(separator: "；").first.map(String.init)?.split(separator: "|").first.map(String.init) ?? zh
    }
    var zhSpeak: String { zhDisplay }
}

private struct LevelRow: Codable {
    let key: String
    let name: String
    let desc: String
    let count: Int
    let color: String
    let from: Int
    let to: Int
}

struct Level: Identifiable {
    let key: String
    let name: String
    let desc: String
    let count: Int
    let colorHex: String
    let from: Int
    let to: Int
    var id: String { key }
    var color: Color { Color(hex: colorHex) }
}

final class Vocabulary {
    static let shared = Vocabulary()

    let words: [WordEntry]
    let levels: [Level]
    let indexByWord: [String: Int]

    private init() {
        let bundle = Bundle.main
        var loaded: [WordEntry] = []
        var loadedLevels: [Level] = []

        if let url = bundle.url(forResource: "vocabulary", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let rows = try? JSONDecoder().decode([[String]].self, from: data) {
            loaded = rows.enumerated().map { i, r in
                WordEntry(index: i,
                          en: r.count > 0 ? r[0] : "",
                          zh: r.count > 1 ? r[1] : "",
                          phonetic: r.count > 2 ? r[2] : "",
                          category: r.count > 3 ? r[3] : "",
                          example: r.count > 4 ? r[4] : "",
                          tip: r.count > 5 ? r[5] : "",
                          zhAccept: r.count > 6 ? r[6] : "")
            }
        }
        if let url = bundle.url(forResource: "levels", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let rows = try? JSONDecoder().decode([LevelRow].self, from: data) {
            loadedLevels = rows.map { d in
                Level(key: d.key, name: d.name, desc: d.desc, count: d.count,
                      colorHex: d.color, from: d.from, to: d.to)
            }
        }

        // 资源缺失时给一个可用的最小词库，保证界面不会空白
        if loaded.isEmpty {
            loaded = [
                WordEntry(index: 0, en: "happy", zh: "快乐的", phonetic: "/ˈhæpi/", category: "feeling", example: "Happy birthday!", tip: "笑眯眯真开心", zhAccept: "快乐的|开心|高兴")
            ]
            loadedLevels = [Level(key: "L1", name: "小学 · 三年级", desc: "入门基础词", count: 1, colorHex: "#3b6ef6", from: 0, to: 0)]
        }

        words = loaded
        levels = loadedLevels
        var map: [String: Int] = [:]
        for w in loaded { map[w.en.lowercased()] = w.index }
        indexByWord = map
    }

    func word(_ idx: Int) -> WordEntry? {
        guard idx >= 0 && idx < words.count else { return nil }
        return words[idx]
    }

    func level(of idx: Int) -> Level {
        for l in levels where idx >= l.from && idx <= l.to { return l }
        return levels.last ?? Level(key: "L1", name: "", desc: "", count: words.count, colorHex: "#3b6ef6", from: 0, to: max(0, words.count - 1))
    }

    func makeOptions(_ idx: Int, kind: WordKind) -> [String] {
        guard let target = word(idx) else { return [] }
        let display: (Int) -> String = { i in
            guard let w = self.word(i) else { return "" }
            return kind == .en ? w.en : w.zhDisplay
        }
        let answer = display(idx)
        var pool: [String] = []
        let lo = max(0, idx - 80), hi = min(words.count - 1, idx + 80)
        var guardCount = 0
        while pool.count < 3 && guardCount < 400 && hi > lo {
            guardCount += 1
            let r = Int.random(in: lo...hi)
            if r == idx { continue }
            let cand = display(r)
            if !cand.isEmpty, cand != answer, !pool.contains(cand),
               abs(cand.count - answer.count) <= max(3, answer.count) { pool.append(cand) }
        }
        guardCount = 0
        while pool.count < 3 && guardCount < 400 && words.count > 1 {
            guardCount += 1
            let r = Int.random(in: 0...(words.count - 1))
            if r == idx { continue }
            let cand = display(r)
            if !cand.isEmpty, cand != answer, !pool.contains(cand) { pool.append(cand) }
        }
        var opts = pool + [answer]
        opts.shuffle()
        return opts
    }
}

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        _ = Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
