import SwiftUI

enum CategoryStyle {
    static func symbol(_ cat: String) -> String {
        switch cat {
        case "feeling": return "face.smiling"
        case "family", "people": return "person.2.fill"
        case "animal": return "pawprint.fill"
        case "food": return "fork.knife"
        case "color": return "paintpalette.fill"
        case "number": return "number.circle.fill"
        case "school": return "backpack.fill"
        case "body": return "figure.walk"
        case "nature": return "leaf.fill"
        case "transport": return "car.fill"
        case "action", "verb": return "bolt.fill"
        case "time": return "clock.fill"
        case "place": return "mappin.circle.fill"
        default: return "sparkles"
        }
    }
    static func color(_ cat: String) -> Color {
        switch cat {
        case "feeling": return Color(hex: "#ec4899")
        case "family", "people": return Color(hex: "#f59e0b")
        case "animal": return Color(hex: "#10b981")
        case "food": return Color(hex: "#f97316")
        case "color": return Color(hex: "#8b5cf6")
        case "number": return Color(hex: "#0ea5e9")
        case "school": return Color(hex: "#3b6ef6")
        case "body": return Color(hex: "#14b8a6")
        case "nature": return Color(hex: "#22c55e")
        case "transport": return Color(hex: "#6366f1")
        case "action", "verb": return Color(hex: "#ef4444")
        case "time": return Color(hex: "#a855f7")
        case "place": return Color(hex: "#0891b2")
        default: return Palette.primary
        }
    }
}

struct WordArt: View {
    let category: String
    var size: CGFloat = 60
    var body: some View {
        let c = CategoryStyle.color(category)
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(c.opacity(0.13)).frame(width: size, height: size)
            Image(systemName: CategoryStyle.symbol(category))
                .font(.system(size: size * 0.48, weight: .semibold)).foregroundColor(c)
        }
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 19, weight: .heavy)).foregroundColor(Palette.ink)
            if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundColor(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 三处跟读（词卡 / 闯关第 3 关 / 复习）共用的录音打分区域
struct ReadControls: View {
    let kind: WordKind
    let word: WordEntry
    let retries: Int
    let rate: RateResult?
    let explain: String
    let explainKind: String
    let needSelfCheck: Bool
    let lock: Bool
    let passedStep: Bool
    var hideStd: Bool = false
    var nextTitle: String? = nil
    let onMic: () -> Void
    let onSelfCheck: () -> Void
    let onRetry: () -> Void
    let onNext: () -> Void

    private var std: String { kind == .en ? word.en : word.zhDisplay }
    private var left: Int { max(0, Rules.maxRetries - retries) }

    var body: some View {
        VStack(spacing: 12) {
            if !hideStd {
                Text("标准发音：\(std)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Palette.muted)
            }
            HStack(spacing: 14) {
                if kind == .en {
                    Button { onListen() } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(Palette.accent)
                            .frame(width: 60, height: 60)
                            .background(Palette.accentSoft)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                MicButton(active: lock, disabled: lock || passedStep || left <= 0, action: onMic)
                Text(lock ? "正在听你读…" : passedStep ? "本步完成！" : "点麦克风读\(kind.title)，满 90 分（三星）通过")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Palette.muted)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            Text("本步已重读 \(retries) / \(Rules.maxRetries) 次\(left > 0 ? "，还可重读 \(left) 次" : "")")
                .font(.system(size: 12))
                .foregroundColor(Palette.muted)

            if let r = rate { RateBox(result: r, showStd: !hideStd, std: std) }
            if !explain.isEmpty { StatusBanner(text: explain, kind: explainKind) }

            if needSelfCheck || (retries >= Rules.maxRetries && !passedStep) {
                HStack(spacing: 8) {
                    BigButton(title: "我读对了（自评 90 分）", icon: "hand.thumbsup.fill", color: Palette.ok, action: onSelfCheck)
                    BigButton(title: "重来这一步", color: Palette.muted, filled: false, action: onRetry)
                }
            }
            if passedStep, let nextTitle {
                BigButton(title: nextTitle, icon: "arrow.right.circle.fill", color: Palette.ok, action: onNext)
            }
        }
    }

    private func onListen() {
        Task { await SpeechService.shared.speak(word.en, kind: .en, rate: 0.8) }
    }
}
