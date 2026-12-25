import SwiftUI

struct ChallengeView: View {
    @EnvironmentObject var store: Store

    @State private var activeLevel = 1
    @State private var cIdx = 0
    @State private var options: [String] = []
    @State private var picked: String? = nil
    @State private var cStep: WordKind = .en
    @State private var cEnPassed = false
    @State private var retries = 0
    @State private var triedOnce = false
    @State private var lock = false
    @State private var rate: RateResult? = nil
    @State private var explain = ""
    @State private var explainKind = ""
    @State private var needSelfCheck = false
    @State private var cPassed = false
    @State private var extraRound = 0
    @State private var extraWords: [Int] = []
    @State private var extraLevels: [String: Bool] = [:]
    @State private var initialized = false

    private var words: [Int] { store.challengeWords(extraWords: extraWords) }
    private var isExtra: Bool { extraRound > 0 }
    private var currentIdx: Int { words.isEmpty ? 0 : words[min(cIdx, words.count - 1)] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "闯关挑战",
                              subtitle: isExtra ? "加练第 \(extraRound) 组 · 新 5 词" : "今日 5 词 · 三关都是同一组词")

                HStack(spacing: 8) {
                    ForEach(1...3, id: \.self) { n in
                        Button {
                            if unlocked(n) { selectLevel(n) }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: store.levelPassed(n, extra: isExtra, extraLevels: extraLevels) ? "checkmark.circle.fill" : (unlocked(n) ? "flag.fill" : "lock.fill"))
                                    .font(.system(size: 19, weight: .bold))
                                Text("第 \(n) 关").font(.system(size: 12, weight: .bold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundColor(activeLevel == n ? .white : (unlocked(n) ? Palette.primary : Palette.muted))
                            .background(activeLevel == n ? Palette.primary : Palette.primarySoft)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked(n))
                    }
                }

                Text(levelRule).font(.system(size: 13)).foregroundColor(Palette.muted)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if let w = store.word(currentIdx) {
                    stageView(w: w)
                }

                if isExtra {
                    BigButton(title: "回到今日 5 词", color: Palette.muted, filled: false) { backToDaily() }
                } else if store.dailyChallengeAllPassed() {
                    VStack(alignment: .leading, spacing: 8) {
                        StatusBanner(text: "今日三关全通！可以继续挑战下一组 5 词，累积已学会单词。", kind: "ok")
                        BigButton(title: "继续挑战下一组 5 词", icon: "arrow.right.circle.fill", color: Palette.accent) { startExtraRound() }
                    }
                    .cardStyle()
                }
            }
            .padding(16).padding(.bottom, 24)
        }
        .background(Palette.bg.ignoresSafeArea())
        .onAppear { if !initialized { initialized = true; resetQuestion() } }
    }

    private var levelRule: String {
        switch activeLevel {
        case 1: return "第 1 关 · 听英文选中文：听标准英文发音，从 4 个中文意思里选对的。"
        case 2: return "第 2 关 · 听中文找英文：听标准中文意思，从 4 个英文单词里选对的。"
        default: return "第 3 关 · 看词读中英：只显示英文，先读英文再说中文，两项都三星，该词才标记为已学会。"
        }
    }

    private func unlocked(_ n: Int) -> Bool {
        if n == 1 { return true }
        return store.levelPassed(n - 1, extra: isExtra, extraLevels: extraLevels)
    }

    // MARK: - 题目区

    @ViewBuilder
    private func stageView(w: WordEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TagView(text: "第 \(cIdx + 1) / \(words.count) 题", color: Palette.accent)
                Spacer()
                Text(cPassed ? "本题已通过" : "本题进行中").font(.system(size: 12)).foregroundColor(Palette.muted)
            }
            MiniProgress(percent: words.isEmpty ? 0 : Double(cIdx) / Double(words.count), color: Palette.accent)

            if activeLevel == 1 {
                VStack(spacing: 8) {
                    Text(w.en).font(.system(size: 34, weight: .heavy)).foregroundColor(Palette.primary)
                    Button { Task { await SpeechService.shared.speak(w.en, kind: .en, rate: 0.8) } } label: {
                        Label("听英文", systemImage: "speaker.wave.2.fill")
                            .font(.system(size: 15, weight: .bold)).foregroundColor(Palette.accent)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Palette.accentSoft).clipShape(Capsule())
                    }.buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                optionGrid(kind: .zh)
            } else if activeLevel == 2 {
                VStack(spacing: 8) {
                    Text(w.zhDisplay).font(.system(size: 28, weight: .heavy)).foregroundColor(Palette.ok)
                    Button { Task { await SpeechService.shared.speak(w.zhSpeak, kind: .zh, rate: 0.86) } } label: {
                        Label("听中文", systemImage: "speaker.wave.2.fill")
                            .font(.system(size: 15, weight: .bold)).foregroundColor(Palette.accent)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Palette.accentSoft).clipShape(Capsule())
                    }.buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                optionGrid(kind: .en)
            } else {
                VStack(spacing: 6) {
                    Text(w.en).font(.system(size: 36, weight: .heavy)).foregroundColor(Palette.primary)
                    TagView(text: cStep == .en ? "第 1 步：读英文单词" : "第 2 步：说出中文意思", color: cStep == .en ? Palette.primary : Palette.ok)
                }
                .frame(maxWidth: .infinity)
                ReadControls(kind: cStep, word: w,
                             retries: retries, rate: rate,
                             explain: explain, explainKind: explainKind,
                             needSelfCheck: needSelfCheck, lock: lock,
                             passedStep: cPassed, hideStd: cStep == .zh,
                             nextTitle: cIdx + 1 >= words.count ? "完成本关" : "下一题",
                             onMic: { startMic(w: w, kind: cStep) },
                             onSelfCheck: { apply(w: w, kind: cStep, res: Scoring.selfCheck(kind: cStep)) },
                             onRetry: { retryChallenge() },
                             onNext: { advanceQuestion() })
            }
        }
        .cardStyle()
    }

    private func optionGrid(kind: WordKind) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            ForEach(options, id: \.self) { opt in
                Button {
                    pick(opt, kind: kind)
                } label: {
                    Text(opt)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(picked == opt ? .white : Palette.ink)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(picked == opt ? Palette.primary : Palette.bg)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(picked == opt ? Palette.primary : Palette.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 逻辑

    private func selectLevel(_ n: Int) {
        activeLevel = n
        resetQuestion()
    }

    private func resetQuestion() {
        cIdx = 0
        picked = nil
        options = []
        cStep = .en
        cEnPassed = false
        retries = 0
        triedOnce = false
        lock = false
        rate = nil
        explain = ""
        explainKind = ""
        needSelfCheck = false
        cPassed = false
        if let w = store.word(currentIdx), activeLevel < 3 {
            options = Vocabulary.shared.makeOptions(currentIdx, kind: activeLevel == 1 ? .zh : .en)
        }
    }

    private func pick(_ opt: String, kind: WordKind) {
        guard let w = store.word(currentIdx), picked == nil else { return }
        let answer = kind == .zh ? w.zhDisplay : w.en
        picked = opt
        if opt == answer {
            explain = "选对啦！三星通过，继续下一题"
            explainKind = "ok"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                advanceQuestion()
            }
        } else {
            explain = "再想想～听听发音，选另一个试试"
            explainKind = "bad"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                picked = nil
            }
        }
    }

    private func advanceQuestion() {
        if cIdx + 1 < words.count {
            cIdx += 1
            picked = nil
            options = []
            cStep = .en
            cEnPassed = false
            retries = 0
            triedOnce = false
            lock = false
            rate = nil
            explain = ""
            explainKind = ""
            needSelfCheck = false
            cPassed = false
            if activeLevel < 3 {
                options = Vocabulary.shared.makeOptions(currentIdx, kind: activeLevel == 1 ? .zh : .en)
            }
        } else {
            let (msg, lv) = store.completeLevel(activeLevel, extra: isExtra, extraLevels: extraLevels)
            extraLevels = lv
            explain = msg
            explainKind = "ok"
            let next = activeLevel + 1
            if next <= 3 {
                activeLevel = next
                resetQuestion()
                explain = msg
                explainKind = "ok"
            } else {
                resetQuestion()
                explain = msg + " 本组 5 词挑战完成！"
                explainKind = "ok"
            }
        }
    }

    private func startMic(w: WordEntry, kind: WordKind) {
        guard !lock, !cPassed else { return }
        if triedOnce { retries += 1 }
        triedOnce = true
        lock = true
        explain = ""
        needSelfCheck = false
        Task { @MainActor in
            do {
                let alts = try await SpeechService.shared.recognize(kind: kind)
                apply(w: w, kind: kind, res: Scoring.evaluate(alts, word: w, kind: kind))
            } catch {
                lock = false
                needSelfCheck = retries < Rules.maxRetries
                explain = "设备暂不支持自动辨识或未获得麦克风权限，可跟读后自评 90 分。"
                explainKind = "info"
            }
        }
    }

    private func apply(w: WordEntry, kind: WordKind, res: RateResult) {
        lock = false
        rate = res
        if res.pass {
            if activeLevel == 3 && cStep == .en {
                cStep = .zh
                cEnPassed = true
                retries = 0
                triedOnce = false
                needSelfCheck = false
                explain = "英文三星通过！接着说出中文意思"
                explainKind = "ok"
            } else {
                var newLearned = false
                if activeLevel == 3 && cStep == .zh { newLearned = store.markWordLearned(currentIdx) }
                cPassed = true
                needSelfCheck = false
                explain = activeLevel == 3
                    ? (newLearned ? "英文 + 中文都三星通过！该词已标记为已学会（+2 分）" : "英文 + 中文都三星通过！该词已在已学词池")
                    : "三星通过！点下方按钮继续"
                explainKind = "ok"
            }
        } else {
            let left = Rules.maxRetries - retries
            explain = "\(res.stars) 星（\(res.score) 分，未满 90 分）" + (left > 0 ? "，还可重读 \(left) 次" : "，重读次数已用完")
            explainKind = "bad"
        }
    }

    private func retryChallenge() {
        retries = 0
        triedOnce = false
        rate = nil
        needSelfCheck = false
        explain = "已重来这一步"
        explainKind = "info"
    }

    private func startExtraRound() {
        let batch = store.nextChallengeBatch(Rules.dailyCount)
        guard !batch.isEmpty else { store.showToast("词库已全部挑战完，太厉害啦"); return }
        extraRound += 1
        extraWords = batch
        extraLevels = [:]
        activeLevel = 1
        resetQuestion()
        store.showToast("加练第 \(extraRound) 组：" + batch.compactMap { store.word($0)?.en }.joined(separator: "、"))
    }

    private func backToDaily() {
        extraRound = 0
        extraWords = []
        extraLevels = [:]
        activeLevel = 1
        resetQuestion()
    }
}
