import SwiftUI

struct StudyView: View {
    @EnvironmentObject var store: Store
    @State private var cardRead: [Int: CardReadState] = [:]

    private var plan: [Int] { store.todayPlan() }
    private var overdue: [OverdueItem] { store.overdue() }
    private var st: Stats { store.stats() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "今日学习 · 5 词小卡片",
                              subtitle: "闯关已学会 \(st.todayDone) / \(plan.count) 个 · 跟读完成 \(st.todayReadDone) / \(plan.count) 个")
                StatusBanner(text: "喇叭 = 教读（先读英文再读中文）；跟读英文三星后解锁跟读中文，两项都满 90 分算 1 遍，每词 10 遍。", kind: "info")

                ForEach(plan, id: \.self) { idx in
                    if let w = store.word(idx) { wordCard(idx: idx, w: w, overdue: false) }
                }

                // 逾期补学区（昨天没做完的自动顺延）
                if !overdue.isEmpty {
                    SectionHeader(title: "逾期补学 · \(overdue.count) 个待补学", subtitle: "会自动顺延到今天，不会凭空消失")
                    ForEach(overdue) { o in
                        if let w = store.word(o.idx) { wordCard(idx: o.idx, w: w, overdue: true) }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "词库进度", subtitle: "共 \(Vocabulary.shared.words.count) 词 · 沪教版 2024 新教材 + 人教/外研/北师分册顺序")
                    ForEach(Vocabulary.shared.levels) { lv in
                        let lo = max(lv.from, 0), hi = min(lv.to, Vocabulary.shared.words.count - 1)
                        let done = lo <= hi ? (lo...hi).reduce(0) { acc, i in
                            acc + (store.isWordLearned(i) ? 1 : 0)
                        } : 0
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(lv.name).font(.system(size: 13, weight: .bold)).foregroundColor(lv.color)
                                Text(lv.desc).font(.system(size: 11)).foregroundColor(Palette.muted).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(done)/\(lv.count)").font(.system(size: 12, weight: .bold))
                            }
                            MiniProgress(percent: lv.count > 0 ? Double(done) / Double(lv.count) : 0, color: lv.color)
                        }
                    }
                }
                .cardStyle()
            }
            .padding(16).padding(.bottom, 24)
        }
        .background(Palette.bg.ignoresSafeArea())
    }

    // MARK: - 词卡

    private func wordCard(idx: Int, w: WordEntry, overdue: Bool) -> some View {
        let rd = cardRead[idx] ?? CardReadState()
        let done = store.isWordLearned(idx)
        let readDone = store.isReadDone(idx)
        let rounds = store.readRounds(idx)
        let lv = store.level(of: idx)
        let statusText = overdue ? "逾期补学" : done ? "已学会" : readDone ? "待闯关三星" : lv.key
        let statusColor: Color = overdue ? Palette.danger : done ? Palette.ok : readDone ? Palette.accent : Palette.primary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                TagView(text: statusText, color: statusColor)
                Spacer()
                Text("跟读 \(rounds) / \(Rules.learnRounds) 遍")
                    .font(.system(size: 12)).foregroundColor(Palette.muted)
            }
            HStack(alignment: .center, spacing: 12) {
                WordArt(category: w.category)
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.en).font(.system(size: 27, weight: .heavy)).foregroundColor(Palette.primary)
                    if !w.phonetic.isEmpty { Text(w.phonetic).font(.system(size: 13)).foregroundColor(Palette.muted) }
                    Text(w.zh).font(.system(size: 17, weight: .bold)).foregroundColor(Palette.ok)
                }
                Spacer(minLength: 0)
            }
            if !w.example.isEmpty {
                Text(w.example).font(.system(size: 13, design: .serif)).italic().foregroundColor(Palette.ink)
            }
            if !w.tip.isEmpty {
                Text(w.tip).font(.system(size: 12)).foregroundColor(Palette.muted)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.purpleSoft).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            ProgressDots(done: rounds)

            if rd.teaching {
                StatusBanner(text: "正在教读：\(rd.teachStep == "zh" ? "中文意思" : "英文单词")…", kind: "info")
            } else if readDone {
                StatusBanner(text: "10 遍跟读已完成！" + (done ? "闯关三星也已通过，正式标记为已学会。" : "再去「闯关挑战」把英文和中文都读满三星，就标记为已学会。"), kind: "ok")
            }

            HStack(spacing: 8) {
                BigButton(title: "教读", icon: "speaker.wave.2.fill", color: Palette.accent,
                          disabled: rd.teaching || rd.lock) { teach(idx: idx, w: w) }
                BigButton(title: rd.enPassed ? "英文已过" : "跟读英文", icon: "mic.fill",
                          color: rd.enPassed ? Palette.muted : Palette.primary,
                          filled: !rd.enPassed, disabled: rd.lock || rd.teaching || readDone) { startMic(idx: idx, w: w, kind: .en) }
                BigButton(title: "跟读中文", icon: "mic.fill", color: Palette.ok,
                          filled: rd.enPassed, disabled: !rd.enPassed || rd.lock || rd.teaching || readDone) { startMic(idx: idx, w: w, kind: .zh) }
            }

            if !readDone {
                ReadControls(kind: rd.enPassed ? .zh : .en, word: w,
                             retries: rd.retries, rate: rd.rate,
                             explain: rd.explain, explainKind: rd.explainKind,
                             needSelfCheck: rd.needSelfCheck, lock: rd.lock,
                             passedStep: false,
                             onMic: { startMic(idx: idx, w: w, kind: rd.enPassed ? .zh : .en) },
                             onSelfCheck: { selfCheck(idx: idx, w: w, kind: rd.enPassed ? .zh : .en) },
                             onRetry: { retry(idx: idx, kind: rd.enPassed ? .zh : .en) },
                             onNext: {})
            }
        }
        .cardStyle()
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(overdue ? Palette.danger.opacity(0.5) : (done ? Palette.ok.opacity(0.4) : Color.clear), lineWidth: 2))
    }

    // MARK: - 交互

    private func readState(_ idx: Int) -> CardReadState { cardRead[idx] ?? CardReadState() }
    private func setReadState(_ idx: Int, _ v: CardReadState) { cardRead[idx] = v }

    private func teach(idx: Int, w: WordEntry) {
        var rd = readState(idx)
        guard !rd.teaching, !rd.lock else { return }
        rd.teaching = true
        rd.teachStep = "en"
        setReadState(idx, rd)
        Task { @MainActor in
            await SpeechService.shared.teach(en: w.en, zh: w.zhSpeak)
            var r = readState(idx)
            r.teaching = false
            r.teachStep = ""
            setReadState(idx, r)
        }
    }

    private func startMic(idx: Int, w: WordEntry, kind: WordKind) {
        var rd = readState(idx)
        if kind == .zh && !rd.enPassed { return }
        guard !rd.lock, !rd.teaching, store.readRounds(idx) < Rules.learnRounds else { return }
        if rd.retries >= Rules.maxRetries { return }
        if rd.triedOnce { rd.retries += 1 }
        rd.triedOnce = true
        rd.lock = true
        rd.explain = ""
        rd.needSelfCheck = false
        setReadState(idx, rd)
        Task { @MainActor in
            do {
                let alts = try await SpeechService.shared.recognize(kind: kind)
                let res = Scoring.evaluate(alts, word: w, kind: kind)
                apply(idx: idx, w: w, kind: kind, res: res)
            } catch {
                var r = readState(idx)
                r.lock = false
                r.needSelfCheck = r.retries < Rules.maxRetries
                r.explain = "设备暂不支持自动辨识或未获得麦克风权限，可跟读后自评 90 分。"
                r.explainKind = "info"
                setReadState(idx, r)
            }
        }
    }

    private func apply(idx: Int, w: WordEntry, kind: WordKind, res: RateResult) {
        var rd = readState(idx)
        rd.lock = false
        rd.rate = res
        if res.pass {
            if kind == .en {
                rd.enPassed = true
                rd.retries = 0
                rd.triedOnce = false
                rd.explain = "英文三星通过！接着读中文意思"
                rd.explainKind = "ok"
                setReadState(idx, rd)
            } else {
                let finished = store.completeLearnRound(idx)
                rd = CardReadState()
                rd.rate = res
                rd.explain = finished ? "10 遍全部完成！+5 分" : "中英都三星，完成 1 遍！继续下一遍（先英文后中文）"
                rd.explainKind = "ok"
                setReadState(idx, rd)
            }
        } else {
            let left = Rules.maxRetries - rd.retries
            rd.explain = "\(res.stars) 星（\(res.score) 分，未满 90 分）" + (left > 0 ? "，还可重读 \(left) 次" : "，重读次数已用完，可重来这一步")
            rd.explainKind = "bad"
            setReadState(idx, rd)
        }
    }

    private func selfCheck(idx: Int, w: WordEntry, kind: WordKind) {
        apply(idx: idx, w: w, kind: kind, res: Scoring.selfCheck(kind: kind))
    }

    private func retry(idx: Int, kind: WordKind) {
        var rd = readState(idx)
        rd.retries = 0
        rd.triedOnce = false
        rd.rate = nil
        rd.explain = "已重来这一步，不计入 10 遍进度"
        rd.explainKind = "info"
        rd.needSelfCheck = false
        setReadState(idx, rd)
    }
}
