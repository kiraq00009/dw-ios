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
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }.tabItem { Label("الرئيسيّة", systemImage: "house.fill") }.tag(0)
            NavigationStack { SectionView(id: "movies") }.tabItem { Label("أفلام", systemImage: "film") }.tag(1)
            NavigationStack { SectionView(id: "series") }.tabItem { Label("مسلسلات", systemImage: "tv") }.tag(2)
            NavigationStack { LiveView() }.tabItem { Label("مباشر", systemImage: "dot.radiowaves.left.and.right") }.tag(3)
            NavigationStack { SearchView() }.tabItem { Label("بحث", systemImage: "magnifyingglass") }.tag(4)
        }
        .background(DW.bg)
    }
}

/// وجهات التنقّل
enum Dest: Hashable { case item(Item), grid(id: String, kind: String, label: String), mine }

extension View {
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
