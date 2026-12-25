import Foundation

// 与网页版导出的 JSON 结构保持一致，方便把网页备份直接导入到 App
private extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decode(T.self, forKey: key)) ?? fallback
    }
}

struct LearnedRecord: Codable {
    var date: String = ""
    var enScore: Double = 1
    var zhScore: Double = 1
    var source: String = "challenge"
    var rounds: Int? = nil

    init() {}
    init(date: String, rounds: Int) {
        self.date = date
        self.rounds = rounds
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.value(.date, "")
        enScore = c.value(.enScore, 1)
        zhScore = c.value(.zhScore, 1)
        source = c.value(.source, "challenge")
        rounds = try? c.decode(Int.self, forKey: .rounds)
    }
}

struct LedgerItem: Codable, Identifiable {
    var id: String = UUID().uuidString
    var date: String = ""
    var title: String = ""
    var delta: Int = 0
    var type: String = "other"

    init(id: String = UUID().uuidString, date: String, title: String, delta: Int, type: String) {
        self.id = id
        self.date = date
        self.title = title
        self.delta = delta
        self.type = type
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID().uuidString)
        date = c.value(.date, "")
        title = c.value(.title, "")
        delta = c.value(.delta, 0)
        type = c.value(.type, "other")
    }
}

struct Reward: Codable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var cost: Int = 30

    init(id: String = UUID().uuidString, name: String, cost: Int) {
        self.id = id
        self.name = name
        self.cost = cost
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID().uuidString)
        name = c.value(.name, "")
        cost = c.value(.cost, 30)
    }
}

struct Exchange: Codable, Identifiable {
    var id: String = UUID().uuidString
    var date: String = ""
    var rewardId: String = ""
    var name: String = ""
    var cost: Int = 0
    var status: String = "pending"

    init(id: String = UUID().uuidString, date: String, rewardId: String, name: String, cost: Int, status: String = "pending") {
        self.id = id
        self.date = date
        self.rewardId = rewardId
        self.name = name
        self.cost = cost
        self.status = status
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID().uuidString)
        date = c.value(.date, "")
        rewardId = c.value(.rewardId, "")
        name = c.value(.name, "")
        cost = c.value(.cost, 0)
        status = c.value(.status, "pending")
    }
}

struct AppState: Codable {
    var version: Int = 1
    var bankVersion: Int = 3
    var isSample: Bool = false
    var childName: String = "宝贝"
    var pin: String = "1234"
    var dailyCount: Int = 5
    var points: Int = 0
    var streak: Int = 0
    var lastCheckin: String = ""
    var learned: [String: LearnedRecord] = [:]
    var dayPlans: [String: [Int]] = [:]
    var challenges: [String: [String: Bool]] = [:]
    var readRounds: [String: Int] = [:]
    var dailyAwards: [String: [String: Bool]] = [:]
    var challengeCursor: Int = 0
    var reviewDone: [String: Int] = [:]
    var checkins: [String] = []
    var ledger: [LedgerItem] = []
    var rewards: [Reward] = Reward.defaults
    var exchanges: [Exchange] = []
    var updatedAt: String = ISO8601DateFormatter().string(from: Date())

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.value(.version, 1)
        bankVersion = c.value(.bankVersion, 3)
        isSample = c.value(.isSample, false)
        childName = c.value(.childName, "宝贝")
        pin = c.value(.pin, "1234")
        dailyCount = c.value(.dailyCount, 5)
        points = c.value(.points, 0)
        streak = c.value(.streak, 0)
        lastCheckin = c.value(.lastCheckin, "")
        learned = c.value(.learned, [:])
        dayPlans = c.value(.dayPlans, [:])
        challenges = c.value(.challenges, [:])
        readRounds = c.value(.readRounds, [:])
        dailyAwards = c.value(.dailyAwards, [:])
        challengeCursor = c.value(.challengeCursor, 0)
        reviewDone = c.value(.reviewDone, [:])
        checkins = c.value(.checkins, [])
        ledger = c.value(.ledger, [])
        rewards = c.value(.rewards, Reward.defaults)
        exchanges = c.value(.exchanges, [])
        updatedAt = c.value(.updatedAt, ISO8601DateFormatter().string(from: Date()))
        if dailyCount < 1 { dailyCount = 5 }
        if rewards.isEmpty { rewards = Reward.defaults }
    }
}

extension Reward {
    static let defaults: [Reward] = [
        Reward(id: "r1", name: "看动画片 15 分钟", cost: 30),
        Reward(id: "r2", name: "挑一本新绘本", cost: 50),
        Reward(id: "r3", name: "周末去公园玩", cost: 80),
        Reward(id: "r4", name: "小玩具盲盒", cost: 120)
    ]
}

struct OverdueItem: Identifiable {
    let idx: Int
    let planDate: String
    var id: String { "\(idx)-\(planDate)" }
}

// 只保存在内存里的交互状态，不写入磁盘
struct CardReadState {
    var enPassed: Bool = false
    var retries: Int = 0
    var triedOnce: Bool = false
    var lock: Bool = false
    var rate: RateResult? = nil
    var explain: String = ""
    var explainKind: String = ""
    var needSelfCheck: Bool = false
    var teaching: Bool = false
    var teachStep: String = ""
}

struct ReviewSession {
    var list: [Int] = []
    var idx: Int = 0
    var step: WordKind = .en
    var passed: [Int] = []
    var passedCount: Int = 0
    var results: [Bool?] = []
    var retries: Int = 0
    var triedOnce: Bool = false
    var rate: RateResult? = nil
    var explain: String = ""
    var explainKind: String = ""
    var needSelfCheck: Bool = false
    var lock: Bool = false
    var finished: Bool = false
    var started: Bool = false
}

enum DateUtil {
    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
    static func today() -> String { fmt.string(from: Date()) }
    static func add(_ str: String, _ n: Int) -> String {
        guard let d = fmt.date(from: str),
              let out = Calendar.current.date(byAdding: .day, value: n, to: d) else { return str }
        return fmt.string(from: out)
    }
    static func uid() -> String { UUID().uuidString }
}
