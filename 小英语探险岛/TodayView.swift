import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: Store
    @Binding var selection: Int

    private var st: Stats { store.stats() }
    private var overdue: [OverdueItem] { store.overdue() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 顶部：今天要处理
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TagView(text: dateLabel, color: Palette.primary)
                        Spacer()
                        TagView(text: "本机保存", color: Palette.ok)
                    }
                    Text("今天要处理")
                        .font(.system(size: 24, weight: .heavy)).foregroundColor(Palette.ink)
                    Text("今日进度：跟读完成 \(st.todayReadDone)/\(st.todayTotal) 词 · 闯关三星已学会 \(st.todayDone)/\(st.todayTotal) 词 · 闯关 \(st.challengesDone)/3 关 · 复习 \(st.reviewToday) 词")
                        .font(.system(size: 14)).foregroundColor(Palette.muted)
                }
                .cardStyle()

                if store.state.isSample {
                    StatusBanner(text: "当前为示例数据（含逾期补学、待家长确认的兑换），方便先体验效果。", kind: "info")
                    BigButton(title: "清空示例数据", icon: "trash.fill", color: Palette.danger, filled: false) {
                        store.clearSample()
                        store.showToast("已清空示例数据，开始真实学习吧")
                    }
                } else if st.totalLearned >= 30 {
                    StatusBanner(text: "已积累 \(st.totalLearned) 条学习记录，建议在家长模式导出一次备份。", kind: "info")
                }

                // 逾期项标红 + 一键处理
                if !overdue.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Palette.danger)
                            Text("逾期补学（\(overdue.count) 词，已自动顺延）")
                                .font(.system(size: 16, weight: .heavy)).foregroundColor(Palette.danger)
                        }
                        ForEach(Array(overdue.prefix(6))) { o in
                            HStack {
                                if let w = store.word(o.idx) {
                                    Text(w.en).font(.system(size: 15, weight: .bold))
                                    Text(w.zhDisplay).font(.system(size: 13)).foregroundColor(Palette.muted)
                                }
                                Spacer(minLength: 4)
                                Button {
                                    selection = 1
                                    store.showToast("已跳到学习页，在「逾期补学」区继续")
                                } label: {
                                    Text("去补学")
                                        .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(Palette.danger).clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(10)
                            .background(Palette.dangerSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        if overdue.count > 6 {
                            Text("还有 \(overdue.count - 6) 个，可在学习页下方继续")
                                .font(.system(size: 12)).foregroundColor(Palette.muted)
                        }
                    }
                    .cardStyle()
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "book.fill").foregroundColor(Palette.primary)
                        Text("今日学习 · \(st.todayTotal) 词 × 10 遍").font(.system(size: 16, weight: .heavy))
                    }
                    Text("跟读完成 \(st.todayReadDone) / \(st.todayTotal) 词 · \(st.todayRounds) / \(st.todayTotal * Rules.learnRounds) 遍（每词 +5 分，全完成 +10 分）")
                        .font(.system(size: 13)).foregroundColor(Palette.muted)
                    MiniProgress(percent: st.todayTotal * Rules.learnRounds > 0 ? Double(st.todayRounds) / Double(st.todayTotal * Rules.learnRounds) : 0)
                    if st.todayReadDone < st.todayTotal {
                        BigButton(title: "继续跟读", icon: "mic.fill", action: { selection = 1 })
                    } else {
                        StatusBanner(text: "今日跟读已通过，去闯关拿三星", kind: "ok")
                    }
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "flag.fill").foregroundColor(Palette.accent)
                        Text("今日闯关 & 复习").font(.system(size: 16, weight: .heavy))
                    }
                    Text("三关均为今日 5 词 · 闯关 \(st.challengesDone)/3 关\(st.award["challengeAll"] == true ? "（全通 +5 已得）" : "（全通再 +5 分）") · 三星已学会 \(st.todayDone)/\(st.todayTotal) 词 · 复习 \(st.reviewToday) 词\(st.award["review"] == true ? "（每日复习 +5 已得）" : "（首次通过 +5 分）")")
                        .font(.system(size: 13)).foregroundColor(Palette.muted)
                    HStack(spacing: 8) {
                        BigButton(title: st.challengesDone < 3 ? "去闯关" : "继续挑战下一组", icon: "flag.fill", color: Palette.accent) { selection = 2 }
                        BigButton(title: "去复习", color: Palette.purple, filled: false) { selection = 3 }
                    }
                    if st.pendingExchanges > 0 {
                        StatusBanner(text: "有 \(st.pendingExchanges) 项兑换等待家长确认", kind: "info")
                    }
                }
                .cardStyle()
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Palette.bg.ignoresSafeArea())
    }

    private var dateLabel: String {
        let p = DateUtil.today().split(separator: "-")
        return p.count == 3 ? "\(p[1])月\(p[2])日" : "今天"
    }
}
