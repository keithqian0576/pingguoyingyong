import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var selection = 0
    @State private var showParent = false

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                TodayView(selection: $selection)
                    .tabItem { Label("今天", systemImage: "sun.max.fill") }.tag(0)
                StudyView()
                    .tabItem { Label("学习", systemImage: "book.fill") }.tag(1)
                ChallengeView()
                    .tabItem { Label("闯关", systemImage: "flag.fill") }.tag(2)
                ReviewView()
                    .tabItem { Label("复习", systemImage: "arrow.triangle.2.circlepath") }.tag(3)
                RewardsView()
                    .tabItem { Label("积分", systemImage: "gift.fill") }.tag(4)
            }
            .accentColor(Palette.primary)
            .navigationTitle("小英语探险岛")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 5) {
                        Image(systemName: "star.circle.fill").foregroundColor(Palette.accent)
                        Text("\(store.state.points)").font(.system(size: 17, weight: .heavy))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showParent = true } label: {
                        Image(systemName: "gearshape.fill").foregroundColor(Palette.primary)
                    }
                    .accessibilityLabel("家长模式")
                }
            }
            .background(Palette.bg.ignoresSafeArea())
            .overlay(ToastOverlay(text: store.toast), alignment: .bottom)
            .sheet(isPresented: $showParent) { ParentView() }
        }
    }
}
