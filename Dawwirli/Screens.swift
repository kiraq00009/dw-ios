import SwiftUI

// MARK: الرئيسيّة
struct HomeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Loader(load: { try await Api.home() }) { h in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !h.hero.isEmpty { HeroView(list: h.hero) }
                    let cont = store.continueList
                    if !cont.isEmpty {
                        SectionHeader(title: "أكمل المشاهدة")
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 10) {
                                ForEach(cont, id: \.key) { r in
                                    Button { Player.resume(r) } label: { PosterCard(item: r.card, progress: r.t / r.d, sub: r.label.isEmpty ? "بقي \(max(1, Int((r.d - r.t) / 60))) دقيقة" : r.label) }.buttonStyle(.plain)
                                }
                            }.padding(.horizontal, 16)
                        }
                    }
                    if !store.fav.isEmpty { ItemRowView(title: "قائمتي", items: Array(store.fav.prefix(20)), allDest: .mine) }
                    ForEach(h.rows) { r in
                        if !r.cats.isEmpty { CatRowView(title: r.title, cats: r.cats) }
                        else { ItemRowView(title: r.title, items: r.items, allDest: r.all.isEmpty ? nil : .grid(id: r.all, kind: r.allKind, label: r.title)) }
                    }
                    Spacer(minLength: 24)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(DW.bg.ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) { Text("دورلي").font(.cairo(20, .heavy)).foregroundStyle(.white) }
            ToolbarItem(placement: .navigationBarTrailing) { NavigationLink(value: Dest.mine) { Image(systemName: "bookmark").foregroundStyle(.white) } }
        }
        .dwDestinations()
    }
}

struct HeroView: View {
    let list: [Item]
    @State private var page = 0
    @State private var plots: [String: String] = [:]
    let timer = Timer.publish(every: 6.5, on: .main, in: .common).autoconnect()
    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, it in
                NavigationLink(value: Dest.item(it)) {
                    ZStack(alignment: .bottom) {
                        Img(url: Api.img(it.poster, "w780"))
                        LinearGradient(stops: [.init(color: DW.bg.opacity(0.6), location: 0), .init(color: .clear, location: 0.25),
                                               .init(color: DW.bg.opacity(0.4), location: 0.55), .init(color: DW.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                        VStack(spacing: 8) {
                            Text(it.isSeries ? "مسلسل" : "فيلم").font(.cairo(12, .bold)).foregroundStyle(DW.am).padding(.horizontal, 12).padding(.vertical, 2).background(DW.am.opacity(0.16), in: Capsule())
                            Text(it.title).font(.cairo(28, .heavy)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
                            if let p = plots[it.id] ?? (Api.isAr(it.plot) ? it.plot : nil), !p.isEmpty {
                                Text(p).font(.cairo(13)).foregroundStyle(DW.tx2).multilineTextAlignment(.center).lineLimit(2)
                            }
                            HStack(spacing: 6) { Image(systemName: "play.fill"); Text("شاهد").font(.cairo(15, .heavy)) }
                                .foregroundStyle(DW.onAm).padding(.horizontal, 28).padding(.vertical, 10).background(DW.am, in: Capsule())
                        }
                        .padding(.horizontal, 20).padding(.bottom, 34)
                    }
                    .clipped()
                }
                .buttonStyle(.plain)
                .tag(i)
                .task { if plots[it.id] == nil { let p = await Api.arPlot(it); plots[it.id] = p.isEmpty ? it.plot : p } }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .frame(height: 520)
        .onReceive(timer) { _ in withAnimation { page = (page + 1) % max(1, list.count) } }
    }
}

// MARK: الأفلام / المسلسلات
struct SectionView: View {
    let id: String
    var body: some View {
        Loader(load: { (try await Api.section(id), try await Api.home()) }) { (groups, h) in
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
        .background(DW.bg.ignoresSafeArea())
        .navigationTitle(id == "series" ? "المسلسلات" : "الأفلام")
        .dwDestinations()
    }
}

// MARK: شبكة قسم مع تحميل تدريجيّ
struct GridView: View {
    let id: String, kind: String, label: String
    @State private var items: [Item] = []
    @State private var page = 0, pages = 1, total = 0
    @State private var busy = false, failed = false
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
        .background(DW.bg.ignoresSafeArea())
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
    @State private var res: [Item]? = nil
    @State private var loading = false
    let cols = [GridItem(.adaptive(minimum: 104), spacing: 10)]
    var body: some View {
        ScrollView {
            if loading && res == nil { ProgressView().tint(DW.am).padding(.top, 60) }
            else if let r = res, r.isEmpty { Text("ما لكينا شي بهذا الاسم. جرّب كتابة ثانية.").font(.cairo(14)).foregroundStyle(DW.tx3).padding(.top, 40) }
            else if res == nil { Text("اكتب اسم فيلم، مسلسل، أو ممثّل — والنتائج تطلع مباشرة.").font(.cairo(14)).foregroundStyle(DW.tx3).padding(24) }
            LazyVGrid(columns: cols, spacing: 14) {
                ForEach(res ?? []) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it, width: nil) }.buttonStyle(.plain) }
            }.padding(16)
        }
        .background(DW.bg.ignoresSafeArea())
        .navigationTitle("البحث")
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "اسم فيلم، مسلسل، أو ممثّل…")
        .task(id: q) {
            let t = q.trimmingCharacters(in: .whitespaces)
            guard t.count >= 2 else { res = nil; return }
            try? await Task.sleep(nanoseconds: 420_000_000)
            if Task.isCancelled { return }
            loading = true; res = (try? await Api.search(t)) ?? []; loading = false
        }
        .dwDestinations()
    }
}

// MARK: البثّ المباشر
struct LiveView: View {
    @State private var foreign = false
    @State private var gi = 0
    let cols = [GridItem(.adaptive(minimum: 100), spacing: 10)]
    var body: some View {
        Loader(load: { try await Api.live() }) { data in
            let groups = foreign ? data.fr : data.ar
            let g = groups.indices.contains(gi) ? groups[gi] : groups.first
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) { ChipView(title: "عربي", on: !foreign) { foreign = false; gi = 0 }; ChipView(title: "أجنبي", on: foreign) { foreign = true; gi = 0 } }.padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(Array(groups.enumerated()), id: \.offset) { i, gr in ChipView(title: "\(gr.title)  \(gr.channels.count)", on: i == gi) { gi = i } } }.padding(.horizontal, 16)
                    }
                    if let g {
                        LazyVGrid(columns: cols, spacing: 10) {
                            ForEach(g.channels) { ch in
                                Button { Player.live(ch) } label: {
                                    VStack(spacing: 6) {
                                        Img(url: Api.img(ch.logo), mode: .fit).frame(height: 56)
                                        Text(Api.clean(ch.name).isEmpty ? ch.name : Api.clean(ch.name)).font(.cairo(11.5, .bold)).foregroundStyle(DW.tx2).lineLimit(2).multilineTextAlignment(.center)
                                    }.padding(10).frame(maxWidth: .infinity, minHeight: 112).background(DW.s1, in: RoundedRectangle(cornerRadius: 14))
                                }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal, 16)
                    }
                }.padding(.top, 6)
            }
        }
        .background(DW.bg.ignoresSafeArea())
        .navigationTitle("البثّ المباشر")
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
        .background(DW.bg.ignoresSafeArea())
        .navigationTitle("قائمتي")
    }
}
