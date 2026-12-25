import SwiftUI

enum Palette {
    static let primary = Color(hex: "#3b6ef6")
    static let primarySoft = Color(hex: "#e8efff")
    static let accent = Color(hex: "#f59e0b")
    static let accentSoft = Color(hex: "#fff2d9")
    static let ok = Color(hex: "#059669")
    static let okSoft = Color(hex: "#e7f8f0")
    static let danger = Color(hex: "#ef4444")
    static let dangerSoft = Color(hex: "#feecec")
    static let purple = Color(hex: "#8b5cf6")
    static let purpleSoft = Color(hex: "#f1eaff")
    static let ink = Color(hex: "#1e293b")
    static let muted = Color(hex: "#64748b")
    static let line = Color(hex: "#e6edff")
    static let bg = Color(hex: "#f5f8ff")
    static let card = Color.white
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Palette.card)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.line, lineWidth: 1))
            .shadow(color: Color(hex: "#1e3a8a").opacity(0.06), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func cardStyle(_ padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }
}

struct BigButton: View {
    let title: String
    var icon: String? = nil
    var color: Color = Palette.primary
    var filled: Bool = true
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 17, weight: .bold)) }
                Text(title).font(.system(size: 16, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundColor(filled ? .white : color)
            .background(filled ? color : color.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(disabled ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

struct TagView: View {
    let text: String
    var color: Color = Palette.primary
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.13))
            .clipShape(Capsule())
    }
}

struct StarsView: View {
    let count: Int
    var size: CGFloat = 20
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...3, id: \.self) { i in
                Image(systemName: i <= count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundColor(i <= count ? Palette.accent : Color(hex: "#cbd5e1"))
            }
        }
    }
}

struct MiniProgress: View {
    let percent: Double
    var color: Color = Palette.primary
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.line)
                Capsule().fill(color).frame(width: max(0, min(1, percent)) * g.size.width)
            }
        }
        .frame(height: 10)
    }
}

struct ProgressDots: View {
    let done: Int
    var total: Int = Rules.learnRounds
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < done ? Palette.ok : (i == done ? Palette.accent : Palette.line))
                    .frame(width: i == done ? 10 : 8, height: i == done ? 10 : 8)
            }
        }
    }
}

struct StatusBanner: View {
    let text: String
    var kind: String = "info" // ok / bad / info
    var body: some View {
        let c: Color = kind == "ok" ? Palette.ok : kind == "bad" ? Palette.danger : Palette.primary
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: kind == "ok" ? "checkmark.circle.fill" : kind == "bad" ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundColor(c)
            Text(text).font(.system(size: 14, weight: .medium)).foregroundColor(Palette.ink)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(c.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct RateBox: View {
    let result: RateResult
    var showStd: Bool = true
    var std: String = ""
    var body: some View {
        VStack(spacing: 6) {
            Text("\(result.score) 分 · \(result.stars) 星")
                .font(.system(size: 20, weight: .heavy))
                .foregroundColor(result.pass ? Palette.ok : Palette.accent)
            StarsView(count: result.stars, size: 24)
            Text((showStd ? "标准发音：\(std) ｜ " : "") + "识别到：\(result.heard.isEmpty ? "未听清" : result.heard)")
                .font(.system(size: 12))
                .foregroundColor(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(Palette.bg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MicButton: View {
    var active: Bool = false
    var disabled: Bool = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(active ? Palette.danger : Palette.primary).frame(width: 78, height: 78)
                Image(systemName: active ? "waveform.circle.fill" : "mic.fill")
                    .font(.system(size: 32, weight: .bold)).foregroundColor(.white)
            }
            .opacity(disabled ? 0.45 : 1)
            .scaleEffect(active ? 1.06 : 1.0)
            .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: active)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

struct ToastOverlay: View {
    let text: String
    var body: some View {
        Group {
            if !text.isEmpty {
                VStack {
                    Spacer()
                    Text(text)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Color.black.opacity(0.78))
                        .clipShape(Capsule())
                        .padding(.bottom, 80)
                }
                .transition(.opacity)
                .animation(.easeInOut, value: text)
            }
        }
    }
}
