import SwiftUI

struct DetailsView: View {
    let item: Item
    @EnvironmentObject var store: Store
    @State private var backdrop = ""
    @State private var plot = ""
    @State private var cast = ""
    @State private var mins = 0
    @State private var similar: [Item] = []
    @State private var series: SeriesInfo? = nil
    @State private var seriesFailed = false
    @State private var season = -1

    private func fmt(_ s: Double) -> String { let t = Int(s); return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottom) {
                    Color.clear.aspectRatio(16/10, contentMode: .fit)
                        .overlay(Img(url: Api.img(backdrop.isEmpty ? item.poster : backdrop, "w780"))).clipped()
                    LinearGradient(stops: [.init(color: DW.bg.opacity(0.55), location: 0), .init(color: .clear, location: 0.3), .init(color: DW.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                }
                HStack(alignment: .bottom, spacing: 14) {
                    Color.clear.frame(width: 96).aspectRatio(2/3, contentMode: .fit).overlay(Img(url: Api.img(item.poster))).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.isSeries ? "مسلسل" : "فيلم").font(.cairo(12, .bold)).foregroundStyle(DW.am)
                        Text(item.title).font(.cairo(22, .heavy)).foregroundStyle(DW.tx).lineLimit(3)
                        if !meta.isEmpty { Text(meta).font(.cairo(12.5)).foregroundStyle(DW.tx2) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16).offset(y: -36).padding(.bottom, -36)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        playButton
                        Button { _ = store.toggle(item) } label: {
                            Label(store.isFav(item) ? "بقائمتي" : "قائمتي", systemImage: store.isFav(item) ? "heart.fill" : "heart")
                                .font(.cairo(15, .bold)).foregroundStyle(store.isFav(item) ? DW.am : .white)
                                .padding(.horizontal, 18).frame(height: 50).overlay(Capsule().stroke(store.isFav(item) ? DW.am : .white.opacity(0.2)))
                        }.buttonStyle(.plain)
                        // مشاركة: رابط مباشر يفتح نفس العمل بالموقع
                        if let u = URL(string: Cfg.base + "/?" + (item.isSeries ? "s=" : "m=") + Api.enc(item.id)) {
                            ShareLink(item: u, message: Text("شوف «\(item.title)» على دورلي")) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold)).foregroundStyle(DW.tx)
                                    .frame(width: 50, height: 50).overlay(Circle().stroke(Color(white: 1, opacity: 0.2)))
                            }.buttonStyle(.plain)
                        }
                    }
                    if !item.isSeries { DLButton(media: Media(kind: "movie", id: item.id, ext: item.ext, title: item.title, card: item)) }
                    if !plot.isEmpty { Text(plot).font(.cairo(14)).foregroundStyle(DW.tx2).lineSpacing(4) }
                    if !cast.isEmpty { Text("بطولة: " + cast).font(.cairo(12.5)).foregroundStyle(DW.tx3).lineLimit(2) }
                }
                .padding(.horizontal, 16).padding(.top, 18)

                if let s = series, !s.seasons.isEmpty { episodes(s) }
                FrTitleBlock(item: item).padding(.horizontal, 16).padding(.top, 20)   // 1.13 الأصدقاء
                AdBox(slot: "dw_detail")   // 1.12 إعلان (يختفي لبلس)
                if similar.count >= 3 { ItemRowView(title: "أعمال مشابهة", items: similar) }
                Spacer(minLength: 30)
            }
        }
        .background(DWBackground().ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            backdrop = item.backdrop
            if Api.isAr(item.plot) { plot = item.plot }
            async let bd = Api.backdrop(item)
            async let ap = Api.arPlot(item)
            if item.isSeries {
                do {
                    let s = try await Api.series(item.id); series = s; cast = s.cast; if plot.isEmpty { plot = s.plot }
                    // نجهّز الحلقة اللي راح تنضغط من هسه — حتى تفتح أسرع
                    if !s.eps.isEmpty {
                        let e = s.eps[lastEp(s)?.0 ?? 0]
                        Api.prewarm([Media(kind: "series", id: e.id, ext: e.ext, title: item.title, card: item)], series: item.id)
                    }
                } catch { seriesFailed = true }
            } else {
                Api.prewarm([Media(kind: "movie", id: item.id, ext: item.ext, title: item.title, card: item)])
                let inf = await Api.movieInfo(item.id); cast = inf.cast; mins = inf.mins; if plot.isEmpty { plot = inf.desc }
                similar = await Api.similar(item.id)
            }
            let b = await bd; if backdrop.isEmpty { backdrop = b }
            let p = await ap; if !p.isEmpty { plot = p }
        }
    }

    private var meta: String {
        var p = [String]()
        if !item.year.isEmpty { p.append(item.year) }
        if !item.q.isEmpty { p.append(item.q) }
        if item.rating > 0 { p.append(String(format: "★ %.1f", item.rating)) }
        if mins > 0 { p.append("\(mins) دقيقة") }
        if let s = series { p.append("\(s.seasons.count) موسم") }
        return p.joined(separator: "  •  ")
    }

    @ViewBuilder private var playButton: some View {
        let label: String = {
            if item.isSeries {
                guard let s = series, !s.eps.isEmpty else { return seriesFailed ? "الحلقات مو متوفّرة هسه" : "جارِ جلب الحلقات…" }
                if let le = lastEp(s) { let e = le.1; return "أكمل م\(e.season) ح\(e.num)" }
                return "شاهد الحلقة الأولى"
            }
            if let r = store.pos("movie", item.id), r.t > 30, r.t / max(1, r.d) < 0.92 { return "أكمل من " + fmt(r.t) }
            return "شاهد الآن"
        }()
        Button {
            if item.isSeries { if let s = series, !s.eps.isEmpty { Player.episodes(item, s.eps, lastEp(s)?.0 ?? 0) } }
            else { Player.movie(item) }
        } label: {
            HStack(spacing: 8) { Image(systemName: "play.fill"); Text(label).font(.cairo(15, .heavy)).lineLimit(1) }
                .foregroundStyle(DW.onAm).frame(maxWidth: .infinity).frame(height: 50).background(DW.am, in: Capsule())
        }.buttonStyle(.plain)
    }

    /// آخر حلقة انشافت بهذا المسلسل (وإذا خلصت ⇒ اللي بعدها)
    private func lastEp(_ s: SeriesInfo) -> (Int, Ep)? {
        var best: (Int, Double)? = nil
        for (i, e) in s.eps.enumerated() { if let r = store.pos("series", e.id), r.at > (best?.1 ?? 0) { best = (i, r.at) } }
        guard let b = best else { return nil }
        if let r = store.pos("series", s.eps[b.0].id), r.t / max(1, r.d) >= 0.92, b.0 + 1 < s.eps.count { return (b.0 + 1, s.eps[b.0 + 1]) }
        return (b.0, s.eps[b.0])
    }

    @ViewBuilder private func episodes(_ s: SeriesInfo) -> some View {
        let cur = s.seasons.contains(season) ? season : s.seasons[0]
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(s.seasons, id: \.self) { n in ChipView(title: "الموسم \(n)", on: n == cur) { season = n } } }.padding(.horizontal, 16)
        }.padding(.top, 20).padding(.bottom, 8)
        SeasonDL(show: item, eps: s.eps.filter { $0.season == cur }).padding(.horizontal, 16).padding(.bottom, 6)
        LazyVStack(spacing: 0) {
            ForEach(Array(s.eps.enumerated()).filter { $0.element.season == cur }, id: \.element.id) { i, e in
                Button { Player.episodes(item, s.eps, i) } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Color.clear.frame(width: 132).aspectRatio(16/9, contentMode: .fit).overlay(Img(url: Api.img(e.still, "w300"))).clipShape(RoundedRectangle(cornerRadius: 10))
                            Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(DW.tx).frame(width: 32, height: 32).background(DW.bg.opacity(0.6), in: Circle())
                        }
                        .overlay(alignment: .bottom) {
                            if let r = store.pos("series", e.id), r.d > 0 {
                                GeometryReader { g in ZStack(alignment: .leading) { Rectangle().fill(Color(white: 1, opacity: 0.25)); Rectangle().fill(DW.am).frame(width: g.size.width * min(1, r.t / r.d)) } }
                                    .frame(height: 3).environment(\.layoutDirection, .leftToRight)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("الحلقة \(e.num)").font(.cairo(12, .bold)).foregroundStyle(DW.am)
                            Text(e.title.isEmpty ? "الحلقة \(e.num)" : e.title).font(.cairo(14, .semibold)).foregroundStyle(DW.tx).lineLimit(2).multilineTextAlignment(.leading)
                            if e.dur > 0 { Text("\(e.dur / 60) دقيقة").font(.cairo(11.5)).foregroundStyle(DW.tx3) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 16).padding(.trailing, 96).padding(.vertical, 7).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .overlay(alignment: .trailing) {
                    DLButton(media: Media(kind: "series", id: e.id, ext: e.ext, title: item.title, card: item, label: "م\(e.season) ح\(e.num)", season: e.season, episode: e.num), compact: true)
                        .padding(.trailing, 8)
                }
            }
        }
    }
}
