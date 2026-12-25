import SwiftUI

struct RewardsView: View {
    @EnvironmentObject var store: Store
    private var st: Stats { store.stats() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("我的积分").font(.system(size: 14, weight: .bold)).foregroundColor(.white.opacity(0.85))
                        Text("\(st.points)").font(.system(size: 38, weight: .heavy)).foregroundColor(.white)
                        Text("分").font(.system(size: 13)).foregroundColor(.white.opacity(0.8))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        TagView(text: "连续 \(st.streak) 天", color: .white)
                        TagView(text: "已学会 \(st.totalLearned) 词", color: .white)
                    }
                }
                .padding(18)
                .background(LinearGradient(colors: [Palette.primary, Palette.purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                SectionHeader(title: "奖励商城", subtitle: "攒够积分就能兑换，兑换后由家长确认")

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(store.state.rewards) { r in
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: "gift.fill").font(.system(size: 26)).foregroundColor(Palette.accent)
                            Text(r.name).font(.system(size: 15, weight: .bold)).foregroundColor(Palette.ink)
                            Text("\(r.cost) 分").font(.system(size: 13, weight: .bold)).foregroundColor(Palette.primary)
                            BigButton(title: st.points >= r.cost ? "兑换" : "积分不够",
                                      color: Palette.accent, disabled: st.points < r.cost) {
                                if store.redeem(r) { store.showToast("兑换申请已提交，等家长确认") }
                            }
                        }
                        .cardStyle(12)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "兑换记录")
                    if store.state.exchanges.isEmpty {
                        Text("还没有兑换过奖励").font(.system(size: 13)).foregroundColor(Palette.muted)
                    } else {
                        ForEach(store.state.exchanges.suffix(12).reversed()) { e in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.name).font(.system(size: 14, weight: .bold))
                                    Text(e.date + " · \(e.cost) 分").font(.system(size: 11)).foregroundColor(Palette.muted)
                                }
                                Spacer()
                                TagView(text: e.status == "pending" ? "待家长确认" : "已确认",
                                        color: e.status == "pending" ? Palette.accent : Palette.ok)
                            }
                            .padding(10).background(Palette.bg).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
                .cardStyle()

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "积分流水")
                    ForEach(store.state.ledger.prefix(12)) { l in
                        HStack {
                            Text(l.title).font(.system(size: 13)).foregroundColor(Palette.ink)
                            Spacer(minLength: 4)
                            Text(l.delta >= 0 ? "+\(l.delta)" : "\(l.delta)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(l.delta >= 0 ? Palette.ok : Palette.danger)
                        }
                        .padding(.vertical, 4)
                    }
                    if store.state.ledger.isEmpty {
                        Text("还没有积分记录").font(.system(size: 13)).foregroundColor(Palette.muted)
                    }
                }
                .cardStyle()
            }
            .padding(16).padding(.bottom, 24)
        }
        .background(Palette.bg.ignoresSafeArea())
    }
}
