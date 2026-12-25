import SwiftUI

struct ReviewView: View {
    @EnvironmentObject var store: Store
    @State private var session = ReviewSession()

    private var learned: [Int] { store.learnedIndices() }
    private var currentIdx: Int { session.list.isEmpty ? 0 : session.list[min(session.idx, session.list.count - 1)] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "每日复习 · 20 词",
                              subtitle: "已学 \(learned.count) 词 · 今日已复习 \(store.state.reviewDone[DateUtil.today()] ?? 0) 词")

                VStack(alignment: .leading, spacing: 10) {
                    Text("从闯关三星已学会的 \(learned.count) 个单词中随机出 20 个" + (learned.count < Rules.reviewCount ? "（不足 20 个时随机循环补足）" : "") + "，英文、中文各读对一次（90 分）即通过。")
                        .font(.system(size: 13)).foregroundColor(Palette.muted)
                    BigButton(title: learned.isEmpty ? "暂无已学单词" : (session.started && !session.finished ? "重新开始本轮" : "开始每日复习"),
                              icon: "arrow.triangle.2.circlepath", color: Palette.purple,
                              disabled: learned.isEmpty) { start() }
                }
                .cardStyle()

                if learned.isEmpty {
                    StatusBanner(text: "还没有闯关三星通过的单词，去「闯关挑战」第 3 关把英文和中文都读满 90 分，就会加入已学词池。", kind: "info")
                } else if !session.started {
                    StatusBanner(text: "点击上方「开始每日复习」：固定 20 个词，每个词只需英文、中文各读对一次即通过，不用跟读 10 遍；未满 90 分可重读，最多重读 10 次。", kind: "info")
                } else if session.finished {
                    finishView
                } else if let w = store.word(currentIdx) {
                    questionView(w: w)
                }
            }
            .padding(16).padding(.bottom, 24)
        }
        .background(Palette.bg.ignoresSafeArea())
    }

    private var finishView: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatusBanner(text: "每日复习完成！\(session.passedCount) / \(session.list.count) 题通过（英文 + 中文各读对一次，均达三星）", kind: "ok")
            let failed = Array(Set(session.list.enumerated().compactMap { i, idx in
                (session.results[i] == false) ? idx : nil
            }))
            if !failed.isEmpty {
                Text("未达三星的词：" + failed.compactMap { store.word($0)?.en }.joined(separator: "、"))
                    .font(.system(size: 13)).foregroundColor(Palette.muted)
            }
            BigButton(title: "再复习一轮", icon: "arrow.triangle.2.circlepath", color: Palette.primary) { start() }
        }
        .cardStyle()
    }

    private func questionView(w: WordEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TagView(text: "每日复习 · 第 \(session.idx + 1) / \(session.list.count) 词 · \(session.step.title)", color: Palette.purple)
                Spacer()
                Text("已通过 \(session.passedCount) 题").font(.system(size: 12)).foregroundColor(Palette.muted)
            }
            MiniProgress(percent: session.list.isEmpty ? 0 : Double(session.idx) / Double(session.list.count), color: Palette.purple)
            VStack(spacing: 4) {
                Text(w.en).font(.system(size: 34, weight: .heavy)).foregroundColor(Palette.primary)
                if !w.phonetic.isEmpty { Text(w.phonetic).font(.system(size: 13)).foregroundColor(Palette.muted) }
            }
            .frame(maxWidth: .infinity)

            ReadControls(kind: session.step, word: w,
                         retries: session.retries, rate: session.rate,
                         explain: session.explain, explainKind: session.explainKind,
                         needSelfCheck: session.needSelfCheck, lock: session.lock,
                         passedStep: false,
                         onMic: { mic(w: w) },
                         onSelfCheck: { apply(w: w, res: Scoring.selfCheck(kind: session.step)) },
                         onRetry: { retry() },
                         onNext: {})
        }
        .cardStyle()
    }

    // MARK: - 逻辑

    private func start() {
        let list = store.makeReviewList()
        guard !list.isEmpty else { return }
        var s = ReviewSession()
        s.list = list
        s.results = Array(repeating: nil, count: list.count)
        s.started = true
        session = s
    }

    private func mic(w: WordEntry) {
        guard !session.lock, session.retries < Rules.maxRetries else { return }
        if session.triedOnce { session.retries += 1 }
        session.triedOnce = true
        session.lock = true
        session.explain = ""
        session.needSelfCheck = false
        let kind = session.step
        Task { @MainActor in
            do {
                let alts = try await SpeechService.shared.recognize(kind: kind)
                apply(w: w, res: Scoring.evaluate(alts, word: w, kind: kind))
            } catch {
                session.lock = false
                session.needSelfCheck = session.retries < Rules.maxRetries
                session.explain = "设备暂不支持自动辨识或未获得麦克风权限，可跟读后自评 90 分。"
                session.explainKind = "info"
            }
        }
    }

    private func apply(w: WordEntry, res: RateResult) {
        session.lock = false
        session.rate = res
        if res.pass {
            if session.step == .en {
                session.step = .zh
                session.retries = 0
                session.triedOnce = false
                session.explain = "英文三星通过！接着读出中文意思"
                session.explainKind = "ok"
            } else {
                store.reviewPassed(currentIdx)
                if !session.passed.contains(currentIdx) { session.passed.append(currentIdx) }
                session.passedCount += 1
                if session.results.indices.contains(session.idx) { session.results[session.idx] = true }
                nextWord()
            }
        } else {
            let left = Rules.maxRetries - session.retries
            session.explain = "\(res.stars) 星（\(res.score) 分，未满 90 分）" + (left > 0 ? "，还可重读 \(left) 次" : "，重读次数已用完")
            session.explainKind = "bad"
        }
    }

    private func nextWord() {
        session.idx += 1
        session.step = .en
        session.retries = 0
        session.triedOnce = false
        session.lock = false
        session.rate = nil
        session.explain = ""
        session.explainKind = ""
        session.needSelfCheck = false
        if session.idx >= session.list.count { session.finished = true }
    }

    private func retry() {
        session.retries = 0
        session.triedOnce = false
        session.rate = nil
        session.needSelfCheck = false
        session.explain = "已重来这一步"
        session.explainKind = "info"
    }
}
