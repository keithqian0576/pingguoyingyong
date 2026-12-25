import Foundation

enum WordKind: String {
    case en
    case zh
    var title: String { self == .en ? "英文" : "中文" }
    var locale: String { self == .en ? "en-US" : "zh-CN" }
}

struct RateResult {
    var score: Int
    var stars: Int
    var pass: Bool
    var heard: String
}

enum Rules {
    static let maxRetries = 10
    static let learnRounds = 10
    static let dailyCount = 5
    static let reviewCount = 20
}

// 与网页版完全一致的评分口径：文本相似度对比标准发音，非声学波形评测
enum Scoring {

    static func normEn(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        let m = a.count, n = b.count
        if m == 0 { return n }
        if n == 0 { return m }
        var prev = Array(0...n)
        var cur = Array(repeating: 0, count: n + 1)
        for i in 1...m {
            cur[0] = i
            for j in 1...n {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            let t = prev; prev = cur; cur = t
        }
        return prev[n]
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        let m = max(x.count, y.count)
        if m == 0 { return 1 }
        return 1 - Double(editDistance(x, y)) / Double(m)
    }

    static func scoreEn(_ alts: [String], target: String) -> (score: Int, heard: String) {
        let w = normEn(target)
        var best = 0.0
        var heard = alts.first ?? ""
        let pattern = "(^|\\s)" + NSRegularExpression.escapedPattern(for: w) + "($|\\s)"
        for a in alts {
            let n = normEn(a)
            var s = similarity(n, w)
            if !n.isEmpty, !w.isEmpty,
               n.range(of: pattern, options: .regularExpression) != nil { s = 1 }
            if s > best { best = s; heard = a }
        }
        return (Int((best * 100).rounded()), heard)
    }

    static func scoreZh(_ alts: [String], acceptStr: String) -> (score: Int, heard: String) {
        let accepts = acceptStr.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var best = 0.0
        var heard = alts.first ?? ""
        let punctuation = "[\\s，。！？、,.!?；;：:]"
        for a in alts {
            let n = String(a).replacingOccurrences(of: punctuation, with: "", options: .regularExpression)
            for ac0 in accepts {
                let k = ac0.replacingOccurrences(of: "[\\s；;]", with: "", options: .regularExpression)
                var s = 0.0
                if n == k || (n.count >= 2 && (k.contains(n) || n.contains(k))) { s = 1 }
                else { s = similarity(n, k) * 0.9 }
                if s > best { best = s; heard = a }
            }
        }
        return (Int((best * 100).rounded()), heard)
    }

    static func rate(_ score: Int) -> RateResult {
        let n = max(0, min(100, score))
        if n >= 90 { return RateResult(score: n, stars: 3, pass: true, heard: "") }
        if n >= 80 { return RateResult(score: n, stars: 2, pass: false, heard: "") }
        if n >= 60 { return RateResult(score: n, stars: 1, pass: false, heard: "") }
        return RateResult(score: n, stars: 0, pass: false, heard: "")
    }

    static func evaluate(_ alts: [String], word: WordEntry, kind: WordKind) -> RateResult {
        let raw = kind == .en ? scoreEn(alts, target: word.en) : scoreZh(alts, acceptStr: word.zhAccept)
        var r = rate(raw.score)
        r.heard = raw.heard
        return r
    }

    static func selfCheck(kind: WordKind) -> RateResult {
        RateResult(score: 90, stars: 3, pass: true, heard: "自评通过")
    }
}
