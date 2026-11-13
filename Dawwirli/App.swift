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
        _ = DL.shared    // يكمّل التنزيلات اللي كانت شغّالة قبل ما ينسدّ التطبيق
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
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var chrome = Chrome.shared
    /// مسار كلّ تبويب — نضغط تبويبنا الحاليّ مرّة ثانية ⇒ يرجع لأوّل صفحته (مثل تطبيقات آبل)
    @State private var paths = Array(repeating: NavigationPath(), count: 5)
    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                NavigationStack(path: $paths[0]) { HomeView() }.dwTab().tag(0)
                NavigationStack(path: $paths[1]) { SectionView(id: "movies") }.dwTab().tag(1)
                NavigationStack(path: $paths[2]) { SectionView(id: "series") }.dwTab().tag(2)
                // البثّ يشتغل بس لمّا قسم المباشر هو الظاهر — مو بمجرّد ما ينبني التبويب
                NavigationStack(path: $paths[3]) { LiveView(active: tab == 3 && !splash) }.dwTab().tag(3)
                NavigationStack(path: $paths[4]) { SearchView() }.dwTab().tag(4)
            }
            .overlay(alignment: .bottom) {
                if !chrome.hideTabs {
                    FloatingTabBar(tab: $tab) { i in
                        // نفس التبويب ⇒ رجوع لأوّل الصفحة؛ تبويب ثاني ⇒ انتقال عادي
                        if i == tab { withAnimation { paths[i] = NavigationPath() } }
                    }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .scaleEffect(splash ? 0.96 : 1)

            // الإعلانات المنبثقة + إعلان الموقع + تنبيه التحديث — بعد الترحيب
            if !splash {
                NoticeOverlay { it in
                    withAnimation { tab = 0 }
                    paths[0].append(Dest.item(it))
                }.zIndex(2)
            }

            if splash { SplashView { withAnimation(.easeOut(duration: 0.45)) { splash = false } }.transition(.opacity.combined(with: .scale(scale: 1.08))).zIndex(3) }
        }
        .background(DW.bg.ignoresSafeArea())
        .task(id: splash) {
            guard !splash else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            await Notices.shared.check()
            await Account.shared.sync()
        }
        .onChange(of: phase) { p in if p == .background { Task { await Account.shared.sync() } } }
    }
}

/// شريط تبويب زجاجيّ عائم — نفس شريط الموقع على الموبايل (التبويب الحالي بخلفيّة برتقاليّة شفّافة)
struct FloatingTabBar: View {
    @Binding var tab: Int
    var onTap: (Int) -> Void = { _ in }
    private let items: [(String, String)] = [("الرئيسيّة", "house.fill"), ("أفلام", "film.fill"), ("مسلسلات", "tv.fill"),
                                             ("مباشر", "dot.radiowaves.left.and.right"), ("بحث", "magnifyingglass")]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                let on = tab == i
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onTap(i)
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
enum Dest: Hashable { case item(Item), grid(id: String, kind: String, label: String), mine, profile, chat, bot, resume, settings, account, downloads, browse(grp: String, label: String) }

extension View {
    /// نخفي شريط التبويب الأصليّ (عندنا شريط عائم) ونترك له مكان تحت المحتوى
    func dwTab() -> some View {
        modifier(TabInset())
    }
    /// شاشات المحادثة: شريط التبويب ينخفي حتى ما يصير شريطين فوق بعض
    func hidesTabs() -> some View {
        onAppear { Chrome.shared.push() }.onDisappear { Chrome.shared.pop() }
    }
    func dwDestinations() -> some View {
        navigationDestination(for: Dest.self) { d in
            switch d {
            case .item(let it): DetailsView(item: it)
            case .grid(let id, let kind, let label): GridView(id: id, kind: kind, label: label)
            case .mine: MineView()
            case .profile: ProfileView()
            case .chat: ChatView()
            case .bot: BotView()
            case .resume: ResumeView()
            case .settings: SettingsView()
            case .account: AccountView()
            case .downloads: DownloadsView()
            case .browse(let g, let l): BrowseView(grp: g, label: l)
            }
        }
    }
}

/// حالة الواجهة العامّة (إخفاء شريط التبويب)
final class Chrome: ObservableObject {
    static let shared = Chrome()
    @Published var hideTabs = false
    private var n = 0
    func push() { n += 1; withAnimation(.easeOut(duration: 0.2)) { hideTabs = n > 0 } }
    func pop() { n = max(0, n - 1); withAnimation(.easeOut(duration: 0.2)) { hideTabs = n > 0 } }
}
private struct TabInset: ViewModifier {
    @ObservedObject private var c = Chrome.shared
    func body(content: Content) -> some View {
        content.toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: c.hideTabs ? 0 : 74) }
    }
}
