import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ParentView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var pinInput = ""
    @State private var unlocked = false
    @State private var pinError = false
    @State private var newChildName = ""
    @State private var newDailyCount = ""
    @State private var newPin = ""
    @State private var rewardName = ""
    @State private var rewardCost = ""
    @State private var showImporter = false
    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var showClearConfirm = false

    private var st: Stats { store.stats() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !unlocked {
                        pinGate
                    } else {
                        dashboard
                        settings
                        exchangeSection
                        rewardSection
                        dataSection
                    }
                }
                .padding(16).padding(.bottom, 30)
            }
            .background(Palette.bg.ignoresSafeArea())
            .navigationTitle("家长模式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url), store.importData(data) {
                        store.showToast("网页版数据恢复成功")
                    } else { store.showToast("导入失败：请选择网页版导出的 JSON 备份") }
                case .failure:
                    store.showToast("导入失败")
                }
            }
            .sheet(isPresented: $showShare) {
                if let shareURL { ShareSheet(url: shareURL) }
            }
            .alert("确认清空全部数据？", isPresented: $showClearConfirm) {
                Button("清空", role: .destructive) {
                    store.resetAll()
                    store.showToast("已清空，重新开始")
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会删除本机所有已学词、积分、兑换与打卡记录，此操作不可恢复。建议先导出备份。")
            }
        }
        .onAppear {
            newChildName = store.state.childName
            newDailyCount = String(store.state.dailyCount)
        }
    }

    // MARK: - 密码

    private var pinGate: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "请输入 4 位家长密码", subtitle: "初始密码 1234，解锁后可在下方修改（仅防误触，不是加密）")
            SecureField("4 位数字", text: $pinInput)
                .keyboardType(.numberPad)
                .font(.system(size: 22, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(14)
                .background(Palette.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            if pinError { StatusBanner(text: "密码不对，再试一次", kind: "bad") }
            BigButton(title: "解锁", icon: "lock.open.fill") {
                if pinInput == store.state.pin { unlocked = true; pinError = false }
                else { pinError = true }
            }
        }
        .cardStyle()
    }

    // MARK: - 统计

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "学习统计")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statCard("当前积分", "\(st.points)", Palette.primary)
                statCard("已学会单词", "\(st.totalLearned)", Palette.ok)
                statCard("连续打卡", "\(st.streak) 天", Palette.accent)
                statCard("今日闯关", "\(st.challengesDone)/3 关", Palette.purple)
                statCard("今日跟读", "\(st.todayReadDone)/\(st.todayTotal) 词", Palette.primary)
                statCard("今日复习", "\(st.reviewToday) 词", Palette.ok)
            }
        }
        .cardStyle()
    }

    private func statCard(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundColor(Palette.muted)
            Text(value).font(.system(size: 21, weight: .heavy)).foregroundColor(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 设置

    private var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "基本设置")
            HStack {
                Text("孩子昵称").font(.system(size: 14))
                Spacer()
                TextField("宝贝", text: $newChildName)
                    .font(.system(size: 16)).multilineTextAlignment(.trailing).frame(width: 130)
            }
            HStack {
                Text("每天新词数").font(.system(size: 14))
                Spacer()
                TextField("5", text: $newDailyCount)
                    .keyboardType(.numberPad).font(.system(size: 16)).multilineTextAlignment(.trailing).frame(width: 130)
            }
            HStack {
                Text("家长密码（4 位）").font(.system(size: 14))
                Spacer()
                TextField(store.state.pin, text: $newPin)
                    .keyboardType(.numberPad).font(.system(size: 16)).multilineTextAlignment(.trailing).frame(width: 130)
            }
            BigButton(title: "保存设置", icon: "checkmark.circle.fill", color: Palette.ok) {
                store.state.childName = newChildName.isEmpty ? "宝贝" : newChildName
                if let n = Int(newDailyCount), n >= 1, n <= 20 { store.state.dailyCount = n }
                if newPin.count == 4, newPin.allSatisfy({ $0.isNumber }) { store.state.pin = newPin }
                store.save()
                store.showToast("设置已保存")
            }
        }
        .cardStyle()
    }

    // MARK: - 兑换确认

    private var exchangeSection: some View {
        let pending = store.state.exchanges.filter { $0.status == "pending" }
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "待确认兑换 · \(pending.count) 项")
            if pending.isEmpty {
                Text("暂无待确认兑换").font(.system(size: 13)).foregroundColor(Palette.muted)
            } else {
                ForEach(pending) { e in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.system(size: 14, weight: .bold))
                            Text(e.date + " · \(e.cost) 分").font(.system(size: 11)).foregroundColor(Palette.muted)
                        }
                        Spacer()
                        Button {
                            store.confirmExchange(e.id)
                            store.showToast("已确认兑换")
                        } label: {
                            Text("确认")
                                .font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Palette.ok).clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(10).background(Palette.bg).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .cardStyle()
    }

    // MARK: - 奖励管理

    private var rewardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "奖励管理")
            ForEach(store.state.rewards) { r in
                HStack {
                    Text(r.name).font(.system(size: 14))
                    Spacer()
                    Text("\(r.cost) 分").font(.system(size: 13, weight: .bold)).foregroundColor(Palette.primary)
                    Button { store.removeReward(r.id) } label: {
                        Image(systemName: "trash.fill").foregroundColor(Palette.danger)
                    }.buttonStyle(.plain)
                }
                .padding(10).background(Palette.bg).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            HStack {
                TextField("奖励名称", text: $rewardName).font(.system(size: 16))
                TextField("积分", text: $rewardCost).keyboardType(.numberPad).font(.system(size: 16)).frame(width: 70)
            }
            .padding(10).background(Palette.bg).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            BigButton(title: "添加奖励", icon: "plus.circle.fill") {
                guard !rewardName.isEmpty, let c = Int(rewardCost), c > 0 else { return }
                store.addReward(name: rewardName, cost: c)
                rewardName = ""; rewardCost = ""
                store.showToast("奖励已添加")
            }
        }
        .cardStyle()
    }

    // MARK: - 数据

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "数据备份", subtitle: "数据保存在本机；导入网页版备份可延续已学词与积分")
            BigButton(title: "导出 JSON 备份", icon: "square.and.arrow.up") { exportBackup() }
            BigButton(title: "导入网页版 JSON 备份", icon: "square.and.arrow.down", color: Palette.purple, filled: false) {
                showImporter = true
            }
            BigButton(title: "清空全部数据", icon: "trash.fill", color: Palette.danger, filled: false) {
                showClearConfirm = true
            }
            Text("提示：网页版数据存在资料库在线数据表中，App 数据存在本机，二者不会自动同步；用「导出 / 导入 JSON」手动迁移。")
                .font(.system(size: 12)).foregroundColor(Palette.muted)
        }
        .cardStyle()
    }

    private func exportBackup() {
        guard let data = store.exportData() else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("小英语探险岛备份_\(DateUtil.today()).json")
        try? data.write(to: url, options: .atomic)
        shareURL = url
        showShare = true
    }
}
