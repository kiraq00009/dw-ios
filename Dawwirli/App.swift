import SwiftUI

/// دورلي للآيفون — تطبيق أصليّ بالكامل (SwiftUI + مشغّل آبل AVPlayer)، بلا WebView.
@main
struct DawwirliApp: App {
    @StateObject private var store = Store.shared
    init() {
        let tb = UITabBarAppearance(); tb.configureWithOpaqueBackground(); tb.backgroundColor = UIColor(DW.s1)
        UITabBar.appearance().standardAppearance = tb; UITabBar.appearance().scrollEdgeAppearance = tb
        let nb = UINavigationBarAppearance(); nb.configureWithTransparentBackground()
        nb.titleTextAttributes = [.foregroundColor: UIColor(DW.tx), .font: DWFont.ui(17)]
        nb.largeTitleTextAttributes = [.foregroundColor: UIColor(DW.tx), .font: DWFont.ui(30)]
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
    /// صور المحاكي بالبناء السحابيّ: DW_SHOT=home يتخطّى الترحيب والإعلانات، DW_TAB يختار التبويب
    private static let shot = ProcessInfo.processInfo.environment["DW_SHOT"]
    @State private var tab = Int(ProcessInfo.processInfo.environment["DW_TAB"] ?? "") ?? 0
    @State private var splash = RootView.shot != "home"
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var chrome = Chrome.shared
    /// 1.14: الحلقة الفوريّة للأصدقاء تمشي بس والتطبيق قدّام وبيه حساب
    @ObservedObject private var acc = Account.shared
    private var liveKey: String { (phase == .active && !splash && RootView.shot == nil) ? acc.token : "" }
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
            if !splash && RootView.shot == nil {
                NoticeOverlay { it in
                    withAnimation { tab = 0 }
                    paths[0].append(Dest.item(it))
                }.zIndex(2)
            }

            // 1.14 إشعار الأصدقاء الفوريّ (رسالة / طلب صداقة) فوك الشاشة
            if !splash && RootView.shot == nil {
                FrBannerHost { d in
                    withAnimation { tab = 0 }
                    paths[0].append(d)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .zIndex(2.5)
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
        .task(id: liveKey) {
            let t = liveKey
            if t.isEmpty { return }
            await FrPulse.shared.run(token: t)
        }
    }
}

/// الشريط السفليّ بنفس شكل الموقع الجديد: أفلام · مسلسلات · (الرئيسيّة بدائرة رمّانيّة بالنصّ) · التلفزيون · بحث
struct FloatingTabBar: View {
    @Binding var tab: Int
    var onTap: (Int) -> Void = { _ in }
    /// (رقم التبويب، الاسم، الأيقونة) بالترتيب من اليمين
    private let side: [(Int, String, String)] = [(1, "أفلام", "film"), (2, "مسلسلات", "tv"), (0, "الرئيسيّة", "house.fill"), (3, "التلفزيون", "dot.radiowaves.left.and.right"), (4, "بحث", "magnifyingglass")]
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(side, id: \.0) { t in
                if t.0 == 0 { homeButton } else { item(t.0, t.1, t.2) }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 62)
        .background(alignment: .top) {
            DW.bg.opacity(0.94)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) { Rectangle().fill(DW.line).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func tap(_ i: Int) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onTap(i)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) { tab = i }
    }

    private func item(_ i: Int, _ title: String, _ icon: String) -> some View {
        let on = tab == i
        return Button { tap(i) } label: {
            VStack(spacing: 4) {
                Image(systemName: on && (icon == "film" || icon == "tv") ? icon + ".fill" : icon).font(.system(size: 19, weight: on ? .semibold : .regular))
                    .frame(height: 22)
                Text(title).font(.cairo(11, on ? .bold : .medium)).lineLimit(1)
            }
            .foregroundStyle(on ? DW.am : DW.tx2)
            .frame(maxWidth: .infinity).frame(height: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var homeButton: some View {
        let on = tab == 0
        return Button { tap(0) } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle().fill(DW.bg).frame(width: 70, height: 70)
                    Circle().fill(on ? AnyShapeStyle(DW.accGrad) : AnyShapeStyle(DW.s2)).frame(width: 58, height: 58)
                        .shadow(color: DW.am.opacity(on ? 0.55 : 0), radius: 14, y: 4)
                        .overlay(Circle().stroke(DW.am.opacity(on ? 0.0 : 0.5), lineWidth: 1.5))
                    Image(systemName: "house.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(on ? DW.onAm : DW.am)
                }
                .offset(y: -6)
                Text("الرئيسيّة").font(.cairo(11, .bold)).foregroundStyle(on ? DW.tx : DW.tx2).offset(y: -6)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// وجهات التنقّل
enum Dest: Hashable { case item(Item), grid(id: String, kind: String, label: String), mine, profile, chat, bot, resume, settings, account, downloads, browse(grp: String, label: String)
    // 1.13 الأصدقاء
    case friends, frInbox, frThread(user: String, name: String), frList(id: Int)
    // 1.14 الملفّ الشخصيّ
    case frProfile(user: String) }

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
            case .friends: FrFriendsView()
            case .frInbox: FrInboxView()
            case .frThread(let u, let n): FrThreadView(user: u, name: n)
            case .frList(let id): FrListView(id: id)
            case .frProfile(let u): FrProfileView(user: u)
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
