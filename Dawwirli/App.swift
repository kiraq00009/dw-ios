import SwiftUI

/// دورلي للآيفون — تطبيق أصليّ بالكامل (SwiftUI + مشغّل آبل AVPlayer)، بلا WebView.
@main
struct DawwirliApp: App {
    @StateObject private var store = Store.shared
    init() {
        let tb = UITabBarAppearance(); tb.configureWithOpaqueBackground(); tb.backgroundColor = UIColor(DW.s1)
        UITabBar.appearance().standardAppearance = tb; UITabBar.appearance().scrollEdgeAppearance = tb
        let nb = UINavigationBarAppearance(); nb.configureWithTransparentBackground()
        nb.titleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont(name: "Cairo-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)]
        nb.largeTitleTextAttributes = [.foregroundColor: UIColor.white, .font: UIFont(name: "Cairo-ExtraBold", size: 30) ?? .boldSystemFont(ofSize: 30)]
        UINavigationBar.appearance().standardAppearance = nb; UINavigationBar.appearance().scrollEdgeAppearance = nb
        UINavigationBar.appearance().tintColor = UIColor(DW.am)
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .preferredColorScheme(.dark)
                .tint(DW.am)
        }
    }
}

struct RootView: View {
    @State private var tab = 0
    @State private var splash = true
    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                NavigationStack { HomeView() }.dwTab().tag(0)
                NavigationStack { SectionView(id: "movies") }.dwTab().tag(1)
                NavigationStack { SectionView(id: "series") }.dwTab().tag(2)
                // البثّ يشتغل بس لمّا قسم المباشر هو الظاهر — مو بمجرّد ما ينبني التبويب
                NavigationStack { LiveView(active: tab == 3 && !splash) }.dwTab().tag(3)
                NavigationStack { SearchView() }.dwTab().tag(4)
            }
            .overlay(alignment: .bottom) { FloatingTabBar(tab: $tab) }
            .scaleEffect(splash ? 0.96 : 1)

            if splash { SplashView { withAnimation(.easeOut(duration: 0.45)) { splash = false } }.transition(.opacity.combined(with: .scale(scale: 1.08))).zIndex(1) }
        }
        .background(DW.bg.ignoresSafeArea())
    }
}

/// شريط تبويب زجاجيّ عائم — نفس شريط الموقع على الموبايل (التبويب الحالي بخلفيّة برتقاليّة شفّافة)
struct FloatingTabBar: View {
    @Binding var tab: Int
    private let items: [(String, String)] = [("الرئيسيّة", "house.fill"), ("أفلام", "film.fill"), ("مسلسلات", "tv.fill"),
                                             ("مباشر", "dot.radiowaves.left.and.right"), ("بحث", "magnifyingglass")]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                let on = tab == i
                Button {
                    if tab != i { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { tab = i }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: items[i].1).font(.system(size: 18, weight: .semibold))
                        Text(items[i].0).font(.cairo(11, .bold)).lineLimit(1)
                    }
                    .foregroundStyle(on ? DW.am : DW.tx3)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background { if on { RoundedRectangle(cornerRadius: 16).fill(DW.am.opacity(0.15)).overlay(RoundedRectangle(cornerRadius: 16).stroke(DW.am.opacity(0.25))) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .background(DW.s1.opacity(0.7), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color(white: 1, opacity: 0.1)))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        .padding(.horizontal, 12).padding(.bottom, 4)
    }
}

/// وجهات التنقّل
enum Dest: Hashable { case item(Item), grid(id: String, kind: String, label: String), mine }

extension View {
    /// نخفي شريط التبويب الأصليّ (عندنا شريط عائم) ونترك له مكان تحت المحتوى
    func dwTab() -> some View {
        toolbar(.hidden, for: .tabBar).safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 74) }
    }
    func dwDestinations() -> some View {
        navigationDestination(for: Dest.self) { d in
            switch d {
            case .item(let it): DetailsView(item: it)
            case .grid(let id, let kind, let label): GridView(id: id, kind: kind, label: label)
            case .mine: MineView()
            }
        }
    }
}
