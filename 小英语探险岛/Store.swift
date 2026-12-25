import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var state: AppState
    @Published var toast: String = ""
    private let vocab = Vocabulary.shared
    private var toastTask: Task<Void, Never>?

    private init() {
        if let data = try? Data(contentsOf: Store.stateURL),
           let s = try? JSONDecoder().decode(AppState.self, from: data) {
            state = s
        } else {
            state = Store.makeSampleState()
            Store.persist(state)
        }
        ensureTodayPlan()
    }

    private static var stateURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("xiaoyingyu_state.json")
    }

    private static func persist(_ s: AppState) {
        guard let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: stateURL, options: .atomic)
    }

    // MARK: - 持久化

    func save() {
        state.updatedAt = ISO8601DateFormatter().string(from: Date())
        Store.persist(state)
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            self?.toast = ""
        }
    }

    func exportData() -> Data? { try? JSONEncoder().encode(state) }

    /// 导入网页版导出的 JSON 备份（结构完全一致）
    func importData(_ data: Data) -> Bool {
        guard let incoming = try? JSONDecoder().decode(AppState.self, from: data) else { return false }
        var s = incoming
        if s.bankVersion != 3 {
            // 老版本按索引存的计划无法对应新词库，保留按单词键的数据并重建今日计划
            s.dayPlans = [:]
            s.challengeCursor = 0
        }
        state = mergeStates(state, s)
        state.bankVersion = 3
        state.isSample = false
        ensureTodayPlan()
        save()
        return true
    }

    private func mergeStates(_ local: AppState, _ remote: AppState) -> AppState {
        let base = (local.updatedAt >= remote.updatedAt) ? local : remote
        let other = (local.updatedAt >= remote.updatedAt) ? remote : local
        var m = base
        for (k, v) in other.learned where m.learned[k] == nil { m.learned[k] = v }
        for (k, v) in other.dayPlans where m.dayPlans[k] == nil { m.dayPlans[k] = v }
        for (k, v) in other.challenges where m.challenges[k] == nil { m.challenges[k] = v }
        for (k, v) in other.readRounds { m.readRounds[k] = max(m.readRounds[k] ?? 0, v) }
        for (k, v) in other.dailyAwards { m.dailyAwards[k] = (m.dailyAwards[k] ?? [:]).merging(v) { a, _ in a } }
        for (k, v) in other.reviewDone { m.reviewDone[k] = max(m.reviewDone[k] ?? 0, v) }
        let ids = Set(m.ledger.map { $0.id })
        m.ledger.append(contentsOf: other.ledger.filter { !ids.contains($0.id) })
        let eids = Set(m.exchanges.map { $0.id })
        m.exchanges.append(contentsOf: other.exchanges.filter { !eids.contains($0.id) })
        m.checkins = Array(Set(m.checkins + other.checkins)).sorted()
        return m
    }

    func clearSample() {
        state = Store.makeBlankState()
        ensureTodayPlan()
        save()
    }

    func resetAll() {
        state = Store.makeBlankState()
        ensureTodayPlan()
        save()
    }

    // MARK: - 示例与空状态

    private static func makeSampleState() -> AppState {
        let t = DateUtil.today(), d1 = DateUtil.add(t, -1), d2 = DateUtil.add(t, -2)
        var s = AppState()
        s.bankVersion = 3
        s.isSample = true
        s.points = 46
        s.streak = 3
        s.lastCheckin = d1
        s.challengeCursor = 15
        let v = Vocabulary.shared
        var learned: [String: LearnedRecord] = [:]
        for i in 0...4 { if let w = v.word(i) { learned[w.en] = LearnedRecord(date: d2, rounds: 10) } }
        for i in 5...7 { if let w = v.word(i) { learned[w.en] = LearnedRecord(date: d1, rounds: 10) } }
        s.learned = learned
        s.dayPlans = [d2: [0, 1, 2, 3, 4], d1: [5, 6, 7, 8, 9], t: [10, 11, 12, 13, 14]]
        if let w10 = v.word(10) { s.readRounds[w10.en] = 3 }
        if let w11 = v.word(11) { s.readRounds[w11.en] = 1 }
        s.dailyAwards = [d1: ["challengeAll": true, "review": true]]
        s.challenges = [d2: ["l1": true, "l2": true, "l3": false], d1: ["l1": true, "l2": true, "l3": true]]
        s.checkins = [d2, d1]
        s.ledger = [
            LedgerItem(id: "s1", date: d2, title: "学会 5 个新词", delta: 10, type: "learn"),
            LedgerItem(id: "s2", date: d2, title: "完成今日 5 词 + 打卡", delta: 9, type: "bonus"),
            LedgerItem(id: "s3", date: d1, title: "学会 3 个新词", delta: 6, type: "learn"),
            LedgerItem(id: "s4", date: d1, title: "闯关第 1 关通过", delta: 5, type: "challenge"),
            LedgerItem(id: "s5", date: d1, title: "闯关第 2 关通过", delta: 8, type: "challenge"),
            LedgerItem(id: "s6", date: d1, title: "闯关第 3 关通过", delta: 8, type: "challenge")
        ]
        s.exchanges = [Exchange(id: "s7", date: d1, rewardId: "r1", name: "看动画片 15 分钟", cost: 30, status: "pending")]
        s.updatedAt = ISO8601DateFormatter().string(from: Date())
        return s
    }

    private static func makeBlankState() -> AppState {
        var s = AppState()
        s.bankVersion = 3
        s.isSample = false
        s.updatedAt = ISO8601DateFormatter().string(from: Date())
        return s
    }

    // MARK: - 计划与计算层

    func ensureTodayPlan() {
        let t = DateUtil.today()
        if let p = state.dayPlans[t], !p.isEmpty { return }
        var used = Set<Int>()
        for arr in state.dayPlans.values { used.formUnion(arr) }
        for w in state.learned.keys { if let i = vocab.indexByWord[w.lowercased()] { used.insert(i) } }
        for w in state.readRounds.keys { if let i = vocab.indexByWord[w.lowercased()] { used.insert(i) } }
        var next: [Int] = []
        var i = 0
        while i < vocab.words.count && next.count < state.dailyCount {
            if !used.contains(i) { next.append(i) }
            i += 1
        }
        state.dayPlans[t] = next
        save()
    }

    func todayPlan() -> [Int] { state.dayPlans[DateUtil.today()] ?? [] }

    func overdue() -> [OverdueItem] {
        let t = DateUtil.today()
        var out: [OverdueItem] = []
        for d in state.dayPlans.keys.sorted() where d < t {
            for i in state.dayPlans[d] ?? [] {
                if let w = vocab.word(i), state.learned[w.en] == nil {
                    out.append(OverdueItem(idx: i, planDate: d))
                }
            }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0.id).inserted }
    }

    func word(_ idx: Int) -> WordEntry? { vocab.word(idx) }
    func level(of idx: Int) -> Level { vocab.level(of: idx) }

    func readRounds(_ idx: Int) -> Int {
        guard let w = vocab.word(idx) else { return 0 }
        return min(Rules.learnRounds, state.readRounds[w.en] ?? 0)
    }

    func isReadDone(_ idx: Int) -> Bool { readRounds(idx) >= Rules.learnRounds }

    func isWordLearned(_ idx: Int) -> Bool {
        guard let w = vocab.word(idx) else { return false }
        return state.learned[w.en] != nil
    }

    func stats() -> Stats {
        let t = DateUtil.today(), plan = todayPlan()
        let todayDone = plan.filter { isWordLearned($0) }.count
        let todayReadDone = plan.filter { isReadDone($0) }.count
        let ch = state.challenges[t] ?? [:]
        let award = state.dailyAwards[t] ?? [:]
        return Stats(points: state.points, streak: state.streak,
                     totalLearned: state.learned.count, todayDone: todayDone, todayTotal: plan.count,
                     todayReadDone: todayReadDone, todayOverdue: overdue().count,
                     todayRounds: plan.reduce(0) { $0 + readRounds($1) },
                     award: award, reviewToday: state.reviewDone[t] ?? 0,
                     challengesDone: (ch["l1"] == true ? 1 : 0) + (ch["l2"] == true ? 1 : 0) + (ch["l3"] == true ? 1 : 0),
                     pendingExchanges: state.exchanges.filter { $0.status == "pending" }.count)
    }

    func addPoints(_ delta: Int, _ title: String, _ type: String) {
        state.points = max(0, state.points + delta)
        state.ledger.insert(LedgerItem(id: DateUtil.uid(), date: DateUtil.today(), title: title, delta: delta, type: type), at: 0)
        if state.ledger.count > 300 { state.ledger = Array(state.ledger.prefix(300)) }
        save()
    }

    // MARK: - 学习（10 遍跟读）

    func completeLearnRound(_ idx: Int) -> Bool {
        guard let w = vocab.word(idx) else { return false }
        let n = min(Rules.learnRounds, (state.readRounds[w.en] ?? 0) + 1)
        state.readRounds[w.en] = n
        if n >= Rules.learnRounds {
            handleLearnComplete(idx)
            return true
        }
        save()
        return false
    }

    private func handleLearnComplete(_ idx: Int) {
        guard let w = vocab.word(idx) else { return }
        let t = DateUtil.today()
        state.readRounds[w.en] = Rules.learnRounds
        addPoints(5, "完成 10 遍跟读 " + w.en, "learn")
        let plan = todayPlan()
        var aw = state.dailyAwards[t] ?? [:]
        if !plan.isEmpty, plan.allSatisfy({ isReadDone($0) }), aw["study"] != true {
            aw["study"] = true
            state.dailyAwards[t] = aw
            if !state.checkins.contains(t) {
                state.checkins.append(t)
                state.streak = (state.lastCheckin == DateUtil.add(t, -1)) ? state.streak + 1 : 1
                state.lastCheckin = t
                addPoints(10, "完成今日 \(plan.count) 词学习", "bonus")
                if state.streak >= 2 { addPoints(3, "连续打卡 \(state.streak) 天奖励", "bonus") }
            }
            showToast("今日跟读完成并打卡！去闯关读满三星，把它们变成已学会单词吧")
        }
        save()
    }

    // MARK: - 闯关

    func challengeWords(extraWords: [Int]) -> [Int] {
        if !extraWords.isEmpty { return extraWords }
        let plan = todayPlan()
        if plan.isEmpty { return Array(0..<min(Rules.dailyCount, vocab.words.count)) }
        return Array(plan.prefix(Rules.dailyCount))
    }

    func levelPassed(_ n: Int, extra: Bool, extraLevels: [String: Bool]) -> Bool {
        if extra { return extraLevels["l\(n)"] == true }
        return state.challenges[DateUtil.today()]?["l\(n)"] == true
    }

    func dailyChallengeAllPassed() -> Bool {
        let ch = state.challenges[DateUtil.today()] ?? [:]
        return ch["l1"] == true && ch["l2"] == true && ch["l3"] == true
    }

    func nextChallengeBatch(_ count: Int) -> [Int] {
        var used = Set<Int>()
        for arr in state.dayPlans.values { used.formUnion(arr) }
        for w in state.learned.keys { if let i = vocab.indexByWord[w.lowercased()] { used.insert(i) } }
        for w in state.readRounds.keys { if let i = vocab.indexByWord[w.lowercased()] { used.insert(i) } }
        var c = min(vocab.words.count, max(0, state.challengeCursor))
        var batch: [Int] = []
        while batch.count < count && c < vocab.words.count {
            if !used.contains(c) { batch.append(c) }
            c += 1
        }
        state.challengeCursor = c
        save()
        return batch
    }

    func markWordLearned(_ idx: Int) -> Bool {
        guard let w = vocab.word(idx), state.learned[w.en] == nil else { return false }
        state.learned[w.en] = LearnedRecord(date: DateUtil.today(), rounds: readRounds(idx))
        addPoints(2, "闯关三星学会新词 " + w.en, "challenge")
        return true
    }

    func completeLevel(_ n: Int, extra: Bool, extraLevels: [String: Bool]) -> (String, [String: Bool]) {
        let t = DateUtil.today()
        var ch = state.challenges[t] ?? [:]
        if extra {
            var lv = extraLevels
            lv["l\(n)"] = true
            return ("加练第 \(n) 关通过！" + (n == 3 ? "本组 5 词挑战完成，可继续挑战下一组。" : "下一关已解锁。"), lv)
        }
        if ch["l\(n)"] != true {
            ch["l\(n)"] = true
            state.challenges[t] = ch
            let reward = n == 1 ? 5 : 8
            addPoints(reward, "闯关第 \(n) 关通过", "challenge")
            if ch["l1"] == true, ch["l2"] == true, ch["l3"] == true {
                var aw = state.dailyAwards[t] ?? [:]
                if aw["challengeAll"] != true {
                    aw["challengeAll"] = true
                    state.dailyAwards[t] = aw
                    addPoints(5, "每日三关全通奖励", "bonus")
                }
            }
            showToast("第 \(n) 关通关！+\(reward) 分")
        }
        save()
        return ("恭喜通关！下一关已解锁。", extraLevels)
    }

    // MARK: - 复习（固定 20 词）

    func learnedIndices() -> [Int] {
        state.learned.keys.compactMap { vocab.indexByWord[$0.lowercased()] }
    }

    func makeReviewList() -> [Int] {
        let learned = learnedIndices()
        guard !learned.isEmpty else { return [] }
        var list: [Int] = []
        for _ in 0..<Rules.reviewCount {
            let pool: [Int]
            if learned.count >= Rules.reviewCount {
                pool = learned.filter { !list.contains($0) }
            } else {
                pool = learned.filter { $0 != list.last }
            }
            if let pick = pool.randomElement() { list.append(pick) }
            else if let pick = learned.randomElement() { list.append(pick) }
        }
        return list
    }

    func reviewPassed(_ idx: Int) {
        guard let w = vocab.word(idx) else { return }
        let t = DateUtil.today()
        state.reviewDone[t] = (state.reviewDone[t] ?? 0) + 1
        addPoints(1, "复习通过 " + w.en, "review")
        var aw = state.dailyAwards[t] ?? [:]
        if aw["review"] != true {
            aw["review"] = true
            state.dailyAwards[t] = aw
            addPoints(5, "每日复习通过奖励", "bonus")
        }
        save()
    }

    // MARK: - 奖励

    func redeem(_ reward: Reward) -> Bool {
        guard state.points >= reward.cost else { return false }
        addPoints(-reward.cost, "兑换 " + reward.name, "redeem")
        state.exchanges.append(Exchange(id: DateUtil.uid(), date: DateUtil.today(), rewardId: reward.id, name: reward.name, cost: reward.cost))
        save()
        return true
    }

    func confirmExchange(_ id: String) {
        if let i = state.exchanges.firstIndex(where: { $0.id == id }) {
            state.exchanges[i].status = "done"
            save()
        }
    }

    func addReward(name: String, cost: Int) {
        state.rewards.append(Reward(id: DateUtil.uid(), name: name, cost: cost))
        save()
    }

    func removeReward(_ id: String) {
        state.rewards.removeAll { $0.id == id }
        save()
    }
}

struct Stats {
    var points: Int
    var streak: Int
    var totalLearned: Int
    var todayDone: Int
    var todayTotal: Int
    var todayReadDone: Int
    var todayOverdue: Int
    var todayRounds: Int
    var award: [String: Bool]
    var reviewToday: Int
    var challengesDone: Int
    var pendingExchanges: Int
}
