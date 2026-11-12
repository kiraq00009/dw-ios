import SwiftUI

enum DW {
    static let bg = Color(red: 4/255, green: 7/255, blue: 14/255)
    static let s1 = Color(red: 11/255, green: 17/255, blue: 28/255)
    static let s2 = Color(red: 19/255, green: 27/255, blue: 42/255)
    static let tx2 = Color.white.opacity(0.72), tx3 = Color.white.opacity(0.46)
    static let am = Color(red: 1, green: 172/255, blue: 45/255)
    static let onAm = Color(red: 23/255, green: 16/255, blue: 9/255)
    static let red = Color(red: 229/255, green: 32/255, blue: 46/255)
    static let green = Color(red: 49/255, green: 208/255, blue: 122/255)
}

extension Font {
    /// خطّ Cairo (متغيّر الوزن) — مسجّل بـ UIAppFonts
    static func cairo(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .custom("Cairo", size: size).weight(w) }
}

/// كاش الصور: بالذاكرة (ترجع فورًا عند التمرير والرجوع) + على القرص (تفتح بلا تنزيل بالمرّة الجاية)
final class ImgCache {
    static let shared = ImgCache()
    private let mem = NSCache<NSURL, UIImage>()
    private let cache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 400 << 20)
    private let session: URLSession
    private init() {
        mem.totalCostLimit = 140 << 20
        let c = URLSessionConfiguration.default
        c.urlCache = cache
        c.requestCachePolicy = .returnCacheDataElseLoad
        c.httpMaximumConnectionsPerHost = 10
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "Dawwirli-iOS/1.5"]
        session = URLSession(configuration: c)
    }
    func cached(_ u: URL) -> UIImage? { mem.object(forKey: u as NSURL) }
    func load(_ u: URL) async -> UIImage? {
        if let i = cached(u) { return i }
        guard let r = try? await session.data(from: u), let raw = UIImage(data: r.0) else { return nil }
        // فكّ الضغط خارج الخيط الرئيسيّ حتى التمرير يبقى ناعم
        let img = await raw.byPreparingForDisplay() ?? raw
        mem.setObject(img, forKey: u as NSURL, cost: Int(img.size.width * img.size.height * img.scale * img.scale) * 4)
        return img
    }
    func clear() { mem.removeAllObjects(); cache.removeAllCachedResponses() }
}

/// صورة من سيرفرنا مع بديل أنيق لو ما وصلت
struct Img: View {
    let url: URL?; var mode: ContentMode = .fill
    @State private var ui: UIImage? = nil
    var body: some View {
        Group {
            if let i = ui { Image(uiImage: i).resizable().aspectRatio(contentMode: mode) }
            else { Rectangle().fill(DW.s2) }
        }
        .task(id: url) {
            guard let u = url else { ui = nil; return }
            if let c = ImgCache.shared.cached(u) { ui = c; return }
            ui = nil
            let i = await ImgCache.shared.load(u)
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.2)) { ui = i }
        }
    }
}

/// بطاقة بوستر بنفس شكل الموقع: زوايا ١٦، زرّ «+» زجاجيّ لقائمتي، شارة الجودة، والاسم بالوسط
struct PosterCard: View {
    let item: Item; var progress: Double? = nil; var sub: String? = nil; var width: CGFloat? = 128
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 6) {
            Color.clear.aspectRatio(2/3, contentMode: .fit)
                .overlay(Img(url: Api.img(item.poster)))
                .overlay { if item.poster.isEmpty { Text(item.title).font(.cairo(12)).foregroundStyle(DW.tx3).multilineTextAlignment(.center).padding(8) } }
                .overlay(LinearGradient(colors: [Color.clear, Color.black.opacity(0.45)], startPoint: .center, endPoint: .bottom))
                .overlay(alignment: .topLeading) {
                    let on = store.isFav(item)
                    Image(systemName: on ? "checkmark" : "plus").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(on ? DW.onAm : .white).frame(width: 32, height: 32)
                        .background(on ? AnyShapeStyle(DW.am) : AnyShapeStyle(.ultraThinMaterial), in: Circle())
                        .overlay(Circle().stroke(Color(white: 1, opacity: 0.18)))
                        .padding(7).contentShape(Circle())
                        .highPriorityGesture(TapGesture().onEnded { withAnimation(.spring(response: 0.3)) { _ = store.toggle(item) } })
                }
                .overlay(alignment: .bottomLeading) {
                    if progress == nil, !item.ext.isEmpty {
                        Text(item.ext.uppercased()).font(.system(size: 9.5, weight: .heavy)).foregroundStyle(DW.green)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 5)).padding(7)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if item.isSeries {
                        Text("مسلسل").font(.cairo(10, .bold)).foregroundStyle(DW.am).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(DW.bg.opacity(0.8), in: RoundedRectangle(cornerRadius: 6)).padding(8)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let p = progress {
                        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(white: 1, opacity: 0.25)); Capsule().fill(DW.am).frame(width: g.size.width * max(0.03, min(1, p))) } }
                            .frame(height: 4).padding(8).environment(\.layoutDirection, .leftToRight)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(white: 1, opacity: 0.08)))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
            Text(item.title).font(.cairo(12.5, .semibold)).foregroundStyle(.white).lineLimit(1).frame(maxWidth: .infinity)
            if let s = sub { Text(s).font(.cairo(11)).foregroundStyle(DW.tx3).lineLimit(1).frame(maxWidth: .infinity) }
        }
        .frame(width: width)
    }
}

struct CatCard: View {
    let cat: Cat
    var brand: Color { Color(hex: cat.brand) ?? DW.s2 }
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            brand
            Img(url: Api.img(cat.art, "w500"))
            LinearGradient(colors: [.clear, DW.bg.opacity(0.95)], startPoint: .center, endPoint: .bottom)
            Text(cat.label).font(.cairo(15, .heavy)).foregroundStyle(.white).lineLimit(1).padding(12)
        }
        .frame(width: 200, height: 112).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct SectionHeader: View {
    let title: String; var count: Int? = nil; var action: String? = nil; var onAction: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.cairo(19, .heavy)).foregroundStyle(.white).lineLimit(1)
            if let c = count, c > 0 { CountPill(n: c) }
            Spacer()
            if let a = action, let f = onAction { Button(action: f) { AllPill(title: a) }.buttonStyle(.plain) }
        }
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 10)
    }
}

struct CountPill: View {
    let n: Int
    var body: some View {
        Text("\(n)").font(.system(size: 11.5, weight: .bold)).foregroundStyle(DW.tx2)
            .padding(.horizontal, 9).padding(.vertical, 3).background(.white.opacity(0.07), in: Capsule()).overlay(Capsule().stroke(Color(white: 1, opacity: 0.1)))
    }
}

struct AllPill: View {
    var title = "عرض الكلّ"
    var body: some View {
        HStack(spacing: 4) { Text(title).font(.cairo(12.5, .bold)); Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold)) }
            .foregroundStyle(DW.tx2).padding(.horizontal, 12).padding(.vertical, 6).overlay(Capsule().stroke(Color(white: 1, opacity: 0.16)))
    }
}

struct ItemRowView: View {
    let title: String; let items: [Item]; var allDest: Dest? = nil; var count: Int? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(.cairo(19, .heavy)).foregroundStyle(.white).lineLimit(1)
                CountPill(n: count ?? items.count)
                Spacer()
                if let d = allDest { NavigationLink(value: d) { AllPill() }.buttonStyle(.plain) }
            }.padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(items) { it in NavigationLink(value: Dest.item(it)) { PosterCard(item: it) }.buttonStyle(.plain) }
                }.padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
    }
}

/// خلفيّة الموقع: داكن مع توهّج كحليّ خفيف من فوق
struct DWBackground: View {
    var body: some View {
        ZStack {
            DW.bg
            RadialGradient(colors: [Color(red: 0.09, green: 0.13, blue: 0.27).opacity(0.75), .clear], center: .top, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [DW.am.opacity(0.06), .clear], center: .bottomLeading, startRadius: 0, endRadius: 420)
        }
    }
}

struct CatRowView: View {
    let title: String; let cats: [Cat]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(cats) { c in NavigationLink(value: Dest.grid(id: c.id, kind: c.kind, label: c.label)) { CatCard(cat: c) }.buttonStyle(.plain) }
                }.padding(.horizontal, 16)
            }
        }
    }
}

struct ChipView: View {
    let title: String; let on: Bool; let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.cairo(13.5, .bold)).lineLimit(1).padding(.horizontal, 16).padding(.vertical, 7)
                .foregroundStyle(on ? DW.onAm : DW.tx2).background(on ? DW.am : DW.s2, in: Capsule())
        }.buttonStyle(.plain)
    }
}

/// تحميل بحالات (جارٍ/خطأ/جاهز) مع إعادة المحاولة
struct Loader<T, C: View>: View {
    let load: () async throws -> T
    /// نسخة محفوظة تنعرض فورًا لحدّ ما يوصل الجديد
    var stale: (() -> T?)? = nil
    /// سحب للتحديث: يجيب من السيرفر مباشرة
    var reload: (() async throws -> T)? = nil
    @ViewBuilder let content: (T) -> C
    @State private var value: T?
    @State private var failed = false
    var body: some View {
        Group {
            if let v = value { content(v) }
            else if failed {
                VStack(spacing: 10) {
                    Text("تعذّر الاتّصال بسيرفر دورلي").font(.cairo(15)).foregroundStyle(DW.tx2)
                    Text("تأكّد من الإنترنت وجرّب مرّة ثانية").font(.cairo(13)).foregroundStyle(DW.tx3)
                    Button("إعادة المحاولة") { Task { await run() } }.font(.cairo(14, .bold)).buttonStyle(.borderedProminent).tint(DW.am).foregroundStyle(DW.onAm)
                    if !DL.shared.done.isEmpty {
                        NavigationLink(value: Dest.downloads) {
                            Label("تنزيلاتي — شوفها بلا نت", systemImage: "arrow.down.circle.fill").font(.cairo(14, .bold)).foregroundStyle(Color.white)
                                .padding(.horizontal, 18).frame(height: 44).overlay(Capsule().stroke(Color(white: 1, opacity: 0.25)))
                        }.buttonStyle(.plain).padding(.top, 6)
                    }
                }.frame(maxWidth: .infinity).padding(.top, 80)
            } else { ProgressView().tint(DW.am).frame(maxWidth: .infinity).padding(.top, 80) }
        }
        .task {
            if value == nil {
                if let s = stale?() { value = s }
                await run()
            }
        }
        .refreshable { if let r = reload, let v = try? await r() { value = v } }
    }
    private func run() async {
        failed = false
        do { value = try await load() } catch { if value == nil { failed = true } }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces); if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
