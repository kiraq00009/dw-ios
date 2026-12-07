import SwiftUI

// MARK: الرئيسيّة
struct HomeView: View {
    @EnvironmentObject var store: Store
    @StateObject private var acc = Account.shared
    var body: some View {
        Loader(load: { try await Api.home() }, stale: { Api.homeStale() }, reload: { try await Api.home(fresh: true) }) { h in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !h.hero.isEmpty { HeroView(list: h.hero) }
                    NightBanner()
                    FrHomeRows()      // 1.13 الأصدقاء (ما يطلع شي إذا ماكو أصدقاء)
                    let cont = store.continueList
                    if !cont.isEmpty {
                        SectionHeader(title: "أكمل المشاهدة", count: cont.count)
                            .overlay(alignment: .trailing) { NavigationLink(value: Dest.resume) { AllPill(title: "إدارة") }.buttonStyle(.plain).padding(.trailing, 16).padding(.top, 14) }
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 10) {
                                ForEach(cont, id: \.key) { r in
                                    Button { Player.resume(r) } label: { PosterCard(item: r.card, progress: r.t / r.d, sub: r.label.isEmpty ? "بقي \(max(1, Int((r.d - r.t) / 60))) دقيقة" : r.label) }.buttonStyle(.plain)
                                        .overlay(alignment: .topTrailing) {
                                            Image(systemName: "xmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(DW.tx)
                                                .frame(width: 26, height: 26).background(Color.black.opacity(0.65), in: Circle()).overlay(Circle().stroke(Color(white: 1, opacity: 0.2)))
                                                .padding(6).contentShape(Circle())
                                                .highPriorityGesture(TapGesture().onEnded { withAnimation(.spring(response: 0.35)) { store.removeResume(r) } })
                                        }
                                        .contextMenu {
                                            Button { Player.resume(r) } label: { Label("كمّل المشاهدة", systemImage: "play.fill") }
                                            Button(role: .destructive) { withAnimation { store.removeResume(r) } } label: { Label("إزالة من «أكمل المشاهدة»", systemImage: "trash") }
                                        }
                                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                                }
                            }.padding(.horizontal, 16)
                        }
                    }
                    if !store.fav.isEmpty { ItemRowView(title: "قائمتي", items: Array(store.fav.prefix(20)), allDest: .mine) }
                    ForEach(Array(h.rows.enumerated()), id: \.element.id) { i, r in
                        if !r.cats.isEmpty { CatRowView(title: r.title, cats: r.cats) }
                        else { ItemRowView(title: r.title, items: r.items, allDest: r.all.isEmpty ? nil : .grid(id: r.all, kind: r.allKind, label: r.title), count: r.total > 0 ? r.total : nil) }
                        if i == 1 { AdBox(slot: "dw_home") }   // 1.12 إعلان بعد الصفّ الثاني (يختفي لبلس)
                    }
                    Spacer(minLength: 24)
                }
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                HStack(spacing: 8) {
                    DWMark().frame(width: 30, height: 30)
                    Text("دورلي").font(.cairo(21, .bold)).foregroundStyle(DW.tx)
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 8) {
                    FrHomeButton()
                    NavigationLink(value: Dest.downloads) { Image(systemName: "arrow.down.circle.fill").font(.system(size: 17)).foregroundStyle(DW.tx).frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle()) }
                    NavigationLink(value: Dest.frInbox) { Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(DW.am).frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle()) }
                    NavigationLink(value: Dest.profile) { Image(systemName: "person.crop.circle.fill").font(.system(size: 18)).foregroundStyle(DW.tx).frame(width: 36, height: 36).background(.ultraThinMaterial, in: Circle()) }
                }
            }
        }
        .dwDestinations()
        .task(id: acc.token) { await FrHub.shared.loadFeed() }   // خلاصة الأصدقاء لمّا تنفتح الرئيسيّة (كاش ٦٠ث)
    }
}

/// البنر بنمط الموقع: بطاقة بإطار وزوايا، شارة «حصريًا»، عنوان ضخم، معلومات بمربّعات، وأزرار
struct HeroView: View {
    let list: [Item]
    @EnvironmentObject var store: Store
    @State private var page = 0
    @State private var plots: [String: String] = [:]
    @State private var zoom = false
    let timer = Timer.publish(every: 7, on: .main, in: .common).autoconnect()
    var body: some View {
        VStack(spacing: 12) {
            TabView(selection: $page) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, it in card(it).tag(i)
                    .task { if plots[it.id] == nil { let p = await Api.arPlot(it); plots[it.id] = p.isEmpty ? it.plot : p } }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 600)
            // مؤشّر شرطات مثل الموقع: الحالي أطول وبرتقاليّ
            HStack(spacing: 5) {
                ForEach(0..<list.count, id: \.self) { i in
                    Capsule().fill(i == page ? DW.am : .white.opacity(0.22)).frame(width: i == page ? 26 : 10, height: 4)
                }
            }.animation(.easeOut(duration: 0.25), value: page)
        }
        .padding(.top, 4)
        .onReceive(timer) { _ in withAnimation(.easeInOut(duration: 0.5)) { page = (page + 1) % max(1, list.count) } }
    }

    /// نفس بنر الموقع الجديد: خلفيّة مغبّشة + بطاقة البوستر بالنصّ + شارة النوع والتقييم + عنوان كبير + «شاهد الآن» و«التفاصيل»
    private func card(_ it: Item) -> some View {
        ZStack(alignment: .top) {
            // الخلفيّة كطبقة بحجم الصفحة بالضبط (صورة fill لوحدها تكبّر العرض وتدفع النصّ برّا الشاشة)
            Color.clear.frame(maxWidth: .infinity).frame(height: 420)
                .overlay(Img(url: Api.img(it.backdrop.isEmpty ? it.poster : it.backdrop, "w780")).blur(radius: 18).opacity(0.55))
                .clipped()
                .overlay(LinearGradient(stops: [.init(color: DW.bg.opacity(0.2), location: 0), .init(color: DW.bg.opacity(0.75), location: 0.6), .init(color: DW.bg, location: 1)], startPoint: .top, endPoint: .bottom))
                .allowsHitTesting(false)
            VStack(spacing: 12) {
                NavigationLink(value: Dest.item(it)) {
                    Color.clear.frame(width: 196, height: 294)
                        .overlay(Img(url: Api.img(it.poster, "w500")).scaleEffect(zoom ? 1.06 : 1.0)
                            .animation(.easeInOut(duration: 9).repeatForever(autoreverses: true), value: zoom))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(white: 1, opacity: 0.14)))
                        .shadow(color: .black.opacity(0.6), radius: 22, y: 14)
                        .onAppear { zoom = true }
                }.buttonStyle(.plain)
                .padding(.top, 14)
                HStack(spacing: 10) {
                    Text(it.isSeries ? "مسلسل" : "فيلم").font(.cairo(12.5, .bold)).foregroundStyle(DW.onAm)
                        .padding(.horizontal, 10).padding(.vertical, 3).background(DW.am, in: RoundedRectangle(cornerRadius: 7))
                    if it.rating > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Color(hex: 0xF5B83D))
                            Text(String(format: "%.1f", it.rating)).font(.cairo(14, .bold)).foregroundStyle(DW.tx)
                        }.environment(\.layoutDirection, .leftToRight)
                    }
                    if !it.year.isEmpty { Text(it.year).font(.cairo(13)).foregroundStyle(DW.tx2) }
                }
                Text(it.title).font(.cairo(28, .bold)).foregroundStyle(DW.tx).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                if let p = plots[it.id] ?? (Api.isAr(it.plot) ? it.plot : nil), !p.isEmpty {
                    Text(p).font(.cairo(14)).foregroundStyle(DW.tx2).multilineTextAlignment(.center).lineLimit(2).lineSpacing(3).padding(.horizontal, 16)
                }
                HStack(spacing: 10) {
                    if it.isSeries {
                        NavigationLink(value: Dest.item(it)) { watchLabel }.buttonStyle(.plain)
                    } else {
                        Button { Player.movie(it) } label: { watchLabel }.buttonStyle(.plain)
                    }
                    NavigationLink(value: Dest.item(it)) {
                        Text("التفاصيل").font(.cairo(15, .bold)).foregroundStyle(DW.tx)
                            .frame(width: 104, height: 50)
                            .background(DW.bg.opacity(0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(white: 1, opacity: 0.2)))
                    }.buttonStyle(.plain)
                    Button { withAnimation(.spring(response: 0.3)) { _ = store.toggle(it) } } label: {
                        Image(systemName: store.isFav(it) ? "checkmark" : "plus").font(.system(size: 17, weight: .bold))
                            .foregroundStyle(store.isFav(it) ? DW.onAm : DW.tx).frame(width: 50, height: 50)
                            .background(store.isFav(it) ? AnyShapeStyle(DW.am) : AnyShapeStyle(DW.bg.opacity(0.4)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(white: 1, opacity: store.isFav(it) ? 0 : 0.2)))
                    }.buttonStyle(.plain)
                }
                .padding(.horizontal, 16).padding(.top, 4)
            }
        }
    }

    private var watchLabel: some View {
        HStack(spacing: 8) { Image(systemName: "play.fill").font(.system(size: 14)); Text("شاهد الآن").font(.cairo(16, .bold)) }
            .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 50)
            .background(DW.am, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: DW.am.opacity(0.35), radius: 14, y: 6)
    }
}

// MARK: الأفلام / المسلسلات
struct SectionView: View {
    let id: String
    var body: some View {
        Loader(load: { (try await Api.section(id), try await Api.home()) },
               stale: { () -> ([Row], Home)? in
                   guard let g = Api.sectionStale(id), let hh = Api.homeStale() else { return nil }
                   return (g, hh)
               },
               reload: { (try await Api.section(id, fresh: true), try await Api.home(fresh: true)) }) { (groups, h) in
            let want = id == "series" ? "series" : "movie"
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { g in CatRowView(title: g.title, cats: g.cats) }
                    ForEach(h.rows.filter { $0.items.filter { $0.kind == want }.count >= 6 }) { r in
                        ItemRowView(title: r.title, items: r.items.filter { $0.kind == want }, allDest: r.all.isEmpty ? nil : .grid(id: r.all, kind: r.allKind, label: r.title))
                    }
                    Spacer(minLength: 24)
                }
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(id == "series" ? "المسلسلات" : "الأفلام")
        .dwDestinations()
    }
}

// MARK: شبكة قسم مع تحميل تدريجيّ
struct GridView: View {
    let id: String, kind: String, label: String
    @State private var items: [Item] = []
    @State private var page = 0
    @State private var pages = 1
    @State private var total = 0
    @State private var busy = false
    @State private var failed = false
    let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]
    var body: some View {
        ScrollView {
            if items.isEmpty && failed {
                Button("تعذّر التحميل — إعادة المحاولة") { failed = false; Task { await more() } }.font(.cairo(14, .bold)).padding(.top, 80)
            } else if items.isEmpty { ProgressView().tint(DW.am).padding(.top, 80) }
            LazyVGrid(columns: cols, spacing: 14) {
                ForEach(items) { it in
                    NavigationLink(value: Dest.item(it)) { PosterCard(item: it, width: nil) }.buttonStyle(.plain)
                        .onAppear { if it.id == items.last?.id { Task { await more() } } }
                }
            }.padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(label).navigationBarTitleDisplayMode(.inline)
        .toolbar { if total > 0 { ToolbarItem(placement: .navigationBarLeading) { Text("\(total) عمل").font(.cairo(12)).foregroundStyle(DW.tx3) } } }
        .task { if items.isEmpty { await more() } }
    }
    private func more() async {
        guard !busy, page < pages else { return }
        busy = true; defer { busy = false }
        do {
            let r = try await Api.cat(id, kind, page: page + 1)
            let known = Set(items.map(\.id)); items += r.items.filter { !known.contains($0.id) }
            pages = r.pages; total = r.total; page += 1
        } catch { failed = true }
    }
}

// MARK: البحث
struct SearchView: View {
    @State private var q = ""
    @State private var hits: [Hit]? = nil
    @State private var loading = false
    @State private var recent: [String] = []
    @State private var kind = 0            // 0 الكلّ · 1 أفلام · 2 مسلسلات
    @State private var grp = ""
    @State private var stats: [String: Int] = [:]
    @State private var sugg: [String] = []
    @State private var memo: [String: [Hit]] = [:]
    let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]
    private let tiles = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var shown: [Hit] {
        (hits ?? []).filter { (kind == 0 || (kind == 2) == $0.item.isSeries) && (grp.isEmpty || $0.grp == grp) }
    }
    private var presentGroups: [String] {
        var seen = Set<String>(), out = [String]()
        for h in hits ?? [] where !h.grp.isEmpty && seen.insert(h.grp).inserted { out.append(h.grp) }
        return out
    }

    var body: some View {
        ScrollView {
            if hits == nil { idle } else { results }
        }
        .scrollDismissesKeyboard(.immediately)
        .overlay(alignment: .top) { if loading { ProgressView().tint(DW.am).padding(8).background(.ultraThinMaterial, in: Circle()).padding(.top, 6) } }
        .onAppear { recent = Prefs.recent }
        .onSubmit(of: .search) { Prefs.addRecent(q); recent = Prefs.recent }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("البحث")
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "اسم فيلم، مسلسل، أو ممثّل…")
        .task { if stats.isEmpty { stats = await Api.groupStats() } }
        .task(id: q) {
            let t = q.trimmingCharacters(in: .whitespaces)
            guard t.count >= 2 else { hits = nil; sugg = []; loading = false; return }
            if let m = memo[t] { hits = m; fixFilters(); return }        // بحثته قبل شوي ⇒ فورًا
            try? await Task.sleep(nanoseconds: 260_000_000)
            if Task.isCancelled { return }
            loading = true
            let r = try? await Api.searchX(t)
            if Task.isCancelled { return }
            loading = false
            hits = r ?? []
            if let r { memo[t] = r }
            fixFilters()
            if (r ?? []).isEmpty { sugg = await Api.suggest(t) } else { sugg = [] }
        }
        .dwDestinations()
    }

    /// الفلتر المختار ما إله نتائج بالبحث الجديد ⇒ نرجّعه «الكلّ»
    private func fixFilters() {
        if !grp.isEmpty && !presentGroups.contains(grp) { grp = "" }
        if shown.isEmpty { kind = 0 }
    }

    @ViewBuilder private var idle: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !recent.isEmpty {
                HStack {
                    Text("آخر ما بحثت عنه").font(.cairo(15, .heavy)).foregroundStyle(DW.tx)
                    Spacer()
                    Button("مسح") { Prefs.recent = []; recent = [] }.font(.cairo(12.5, .bold)).foregroundStyle(DW.tx3)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(recent, id: \.self) { r in
                            Button { q = r } label: {
                                HStack(spacing: 6) { Image(systemName: "clock.arrow.circlepath").font(.system(size: 12)); Text(r).font(.cairo(13.5, .semibold)).lineLimit(1) }
                                    .foregroundStyle(DW.tx).padding(.horizontal, 14).frame(height: 36).background(DW.s2, in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 20)
                }.padding(.horizontal, -20)
            }
            Text("تصفّح المكتبة").font(.cairo(15, .heavy)).foregroundStyle(DW.tx).padding(.top, recent.isEmpty ? 0 : 10)
            LazyVGrid(columns: tiles, spacing: 10) {
                ForEach(Api.groups, id: \.id) { g in
                    NavigationLink(value: Dest.browse(grp: g.id, label: g.name)) {
                        HStack(spacing: 10) {
                            Image(systemName: g.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(DW.am)
                                .frame(width: 38, height: 38).background(DW.am.opacity(0.13), in: RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 0) {
                                Text(g.name).font(.cairo(14.5, .bold)).foregroundStyle(DW.tx)
                                if let n = stats[g.id], n > 0 { Text("\(n) عمل").font(.cairo(11)).foregroundStyle(DW.tx3) }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(9).background(DW.s1, in: RoundedRectangle(cornerRadius: 15))
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(white: 1, opacity: 0.08)))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(20)
    }

    @ViewBuilder private var results: some View {
        let all = hits ?? []
        if !all.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ChipView(title: "الكلّ \(all.count)", on: kind == 0 && grp.isEmpty) { kind = 0; grp = "" }
                    ChipView(title: "أفلام", on: kind == 1) { kind = kind == 1 ? 0 : 1 }
                    ChipView(title: "مسلسلات", on: kind == 2) { kind = kind == 2 ? 0 : 2 }
                    if presentGroups.count > 1 {
                        Rectangle().fill(Color(white: 1, opacity: 0.12)).frame(width: 1, height: 20)
                        ForEach(presentGroups, id: \.self) { g in ChipView(title: Api.groupName(g), on: grp == g) { grp = grp == g ? "" : g } }
                    }
                }.padding(.horizontal, 16)
            }.padding(.top, 6)
        }
        if shown.isEmpty && !loading {
            VStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 36)).foregroundStyle(DW.tx3)
                Text(all.isEmpty ? "ما لكينا شي بهذا الاسم" : "ما أكو نتائج بهذا الفلتر").font(.cairo(16, .heavy)).foregroundStyle(DW.tx)
                if !sugg.isEmpty {
                    Text("يمكن قصدك:").font(.cairo(13)).foregroundStyle(DW.tx3)
                    ForEach(sugg, id: \.self) { s in
                        Button { q = s } label: {
                            Text(s).font(.cairo(14, .bold)).foregroundStyle(DW.am).frame(maxWidth: .infinity).frame(height: 42)
                                .background(DW.am.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                        }.buttonStyle(.plain)
                    }
                }
                if all.isEmpty {
                    NavigationLink(value: Dest.chat) {
                        HStack(spacing: 6) { Image(systemName: "message.fill"); Text("اطلبه من الدعم").font(.cairo(14, .bold)) }
                            .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 46).background(DW.am, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain).padding(.top, 4)
                }
            }.padding(.horizontal, 28).padding(.top, 36)
        }
        LazyVGrid(columns: cols, spacing: 14) {
            ForEach(shown) { h in
                NavigationLink(value: Dest.item(h.item)) { PosterCard(item: h.item, width: nil) }.buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { Prefs.addRecent(q) })
            }
        }.padding(16)
    }
}

// MARK: تصفّح صنف كامل
struct BrowseView: View {
    let grp: String; let label: String
    @State private var kind = "movie"
    @State private var items: [Item] = []
    @State private var off = 0
    @State private var total = 0
    @State private var loading = false
    @State private var done = false
    @State private var gen = 0
    let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]
    var body: some View {
        ScrollView {
            HStack(spacing: 8) {
                ChipView(title: "أفلام", on: kind == "movie") { kind = "movie" }
                ChipView(title: "مسلسلات", on: kind == "series") { kind = "series" }
                Spacer()
                if total > 0 { Text("\(total) عمل").font(.cairo(12.5, .bold)).foregroundStyle(DW.tx3) }
            }.padding(.horizontal, 16).padding(.top, 6)
            LazyVGrid(columns: cols, spacing: 14) {
                ForEach(items) { it in
                    NavigationLink(value: Dest.item(it)) { PosterCard(item: it, width: nil) }.buttonStyle(.plain)
                        .onAppear { if it.id == items.last?.id { Task { await more() } } }
                }
            }.padding(16)
            if loading { ProgressView().tint(DW.am).padding(20) }
            if done && items.isEmpty { Text("ما أكو أعمال بهذا الصنف هسه.").font(.cairo(14)).foregroundStyle(DW.tx3).padding(.top, 40) }
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle(label).navigationBarTitleDisplayMode(.inline)
        .task(id: kind) {
            gen += 1; items = []; off = 0; total = 0; done = false; loading = false
            await more()
        }
    }
    private func more() async {
        guard !loading, !done else { return }
        let my = gen
        loading = true
        let r = try? await Api.browse(grp, kind: kind, off: off)
        guard my == gen else { return }
        loading = false
        guard let r else { done = true; return }
        if r.raw == 0 { done = true; return }
        off += r.raw; total = r.total
        var seen = Set(items.map { $0.id })
        items += r.items.filter { seen.insert($0.id).inserted }
        if off >= r.total { done = true }
    }
}

// MARK: قائمتي
struct MineView: View {
    @EnvironmentObject var store: Store
    let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]
    var body: some View {
        ScrollView {
            if store.fav.isEmpty && store.continueList.isEmpty {
                Text("قائمتك فاضية. افتح أيّ فيلم أو مسلسل واضغط «قائمتي».").font(.cairo(14)).foregroundStyle(DW.tx3).padding(24)
            }
            LazyVGrid(columns: cols, spacing: 14) {
                ForEach(store.continueList, id: \.key) { r in Button { Player.resume(r) } label: { PosterCard(item: r.card, progress: r.t / r.d, sub: r.label, width: nil) }.buttonStyle(.plain) }
                ForEach(store.fav) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it, width: nil) }.buttonStyle(.plain) }
            }.padding(16)
        }
        .background(DWBackground().ignoresSafeArea())
        .navigationTitle("قائمتي")
    }
}
